import CoreImage
import Foundation
import Metal

public final class MetalKernelLibrary: @unchecked Sendable {
    public static let shared = MetalKernelLibrary()

    public let device: MTLDevice?
    public let ciContext: CIContext
    private let lock = NSLock()
    private var compiledLibrary: MTLLibrary?
    private var pipelines: [String: MTLComputePipelineState] = [:]

    private init() {
        let dev = MTLCreateSystemDefaultDevice()
        self.device = dev
        if let dev {
            self.ciContext = CIContext(mtlDevice: dev, options: [
                .workingColorSpace: CGColorSpace(name: CGColorSpace.extendedLinearDisplayP3)!,
                .workingFormat: CIFormat.RGBAh
            ])
        } else {
            self.ciContext = CIContext(options: [
                .workingColorSpace: CGColorSpace(name: CGColorSpace.extendedLinearDisplayP3)!,
                .workingFormat: CIFormat.RGBAh
            ])
        }
    }

    public func pipeline(named name: String) -> MTLComputePipelineState? {
        lock.lock()
        defer { lock.unlock() }
        if let cached = pipelines[name] { return cached }
        guard let dev = device else { return nil }
        if compiledLibrary == nil {
            compiledLibrary = try? dev.makeLibrary(source: Self.metalSource, options: nil)
        }
        guard let fn = compiledLibrary?.makeFunction(name: name),
              let state = try? dev.makeComputePipelineState(function: fn) else {
            return nil
        }
        pipelines[name] = state
        return state
    }

    private static let metalSource = """
    #include <metal_stdlib>
    using namespace metal;

    struct HSLParams {
        float hueShift[8];
        float satShift[8];
        float lumShift[8];
    };

    struct ColorGradingParams {
        float4 shadows;
        float4 midtones;
        float4 highlights;
        float4 global;
        float balance;
        float blending;
    };

    struct FilmGrainParams {
        float amount;
        float size;
        float roughness;
        float shadowWeight;
        float midtoneWeight;
        float highlightWeight;
        float chromaticity;
        uint seed;
    };

    static float3 rgbToHsl(float3 c) {
        float mx = max(c.r, max(c.g, c.b));
        float mn = min(c.r, min(c.g, c.b));
        float l = (mx + mn) * 0.5;
        float d = mx - mn;
        if (d < 1e-5) return float3(0.0, 0.0, l);
        float s = l > 0.5 ? d / max(2.0 - mx - mn, 1e-5) : d / max(mx + mn, 1e-5);
        float h = 0.0;
        if (mx == c.r) h = (c.g - c.b) / d + (c.g < c.b ? 6.0 : 0.0);
        else if (mx == c.g) h = (c.b - c.r) / d + 2.0;
        else h = (c.r - c.g) / d + 4.0;
        return float3(h / 6.0, s, l);
    }

    static float hueToRgb(float p, float q, float t) {
        float tt = fract(t);
        if (tt < 1.0 / 6.0) return p + (q - p) * 6.0 * tt;
        if (tt < 0.5) return q;
        if (tt < 2.0 / 3.0) return p + (q - p) * (2.0 / 3.0 - tt) * 6.0;
        return p;
    }

    static float3 hslToRgb(float3 hsl) {
        if (hsl.y < 1e-5) return float3(hsl.z);
        float q = hsl.z < 0.5 ? hsl.z * (1.0 + hsl.y) : hsl.z + hsl.y - hsl.z * hsl.y;
        float p = 2.0 * hsl.z - q;
        return float3(
            hueToRgb(p, q, hsl.x + 1.0 / 3.0),
            hueToRgb(p, q, hsl.x),
            hueToRgb(p, q, hsl.x - 1.0 / 3.0)
        );
    }

    kernel void hslMixerKernel(
        texture2d<float, access::read> inTex [[texture(0)]],
        texture2d<float, access::write> outTex [[texture(1)]],
        constant HSLParams &p [[buffer(0)]],
        uint2 gid [[thread_position_at_grid]]
    ) {
        if (gid.x >= outTex.get_width() || gid.y >= outTex.get_height()) return;
        float4 px = inTex.read(gid);
        float3 clamped = clamp(px.rgb, 0.0, 1.0);
        float3 hsl = rgbToHsl(clamped);
        float centers[8] = {0.0, 0.083, 0.166, 0.333, 0.5, 0.666, 0.777, 0.888};
        float dh = 0.0, ds = 0.0, dl = 0.0;
        for (int i = 0; i < 8; i++) {
            float dist = abs(hsl.x - centers[i]);
            dist = min(dist, 1.0 - dist);
            float w = max(0.0, 1.0 - dist * 7.5);
            dh += p.hueShift[i] * w;
            ds += p.satShift[i] * w;
            dl += p.lumShift[i] * w;
        }
        hsl.x = fract(hsl.x + dh * 0.1);
        hsl.y = clamp(hsl.y * (1.0 + ds), 0.0, 1.0);
        hsl.z = clamp(hsl.z + dl * 0.25 * hsl.y, 0.0, 1.0);
        float3 outRgb = mix(px.rgb, hslToRgb(hsl), clamp(hsl.y * 2.0, 0.0, 1.0));
        outTex.write(float4(max(outRgb, 0.0), px.a), gid);
    }

    static float3 wheelTint(float4 w) {
        float rad = w.x * 0.0174532925;
        return float3(cos(rad), cos(rad - 2.094395), cos(rad + 2.094395)) * w.y * 0.35 + w.z * 0.25;
    }

    kernel void colorGradingKernel(
        texture2d<float, access::read> inTex [[texture(0)]],
        texture2d<float, access::write> outTex [[texture(1)]],
        constant ColorGradingParams &p [[buffer(0)]],
        uint2 gid [[thread_position_at_grid]]
    ) {
        if (gid.x >= outTex.get_width() || gid.y >= outTex.get_height()) return;
        float4 px = inTex.read(gid);
        float lum = dot(clamp(px.rgb, 0.0, 1.0), float3(0.2126, 0.7152, 0.0722));
        float pivot = clamp(0.5 + p.balance * 0.25, 0.15, 0.85);
        float softness = max(p.blending, 0.1);
        float wShad = 1.0 - smoothstep(0.0, pivot + softness * 0.4, lum);
        float wHigh = smoothstep(pivot - softness * 0.4, 1.0, lum);
        float wMid = max(0.0, 1.0 - wShad - wHigh);
        float3 tint = wheelTint(p.shadows) * wShad
                    + wheelTint(p.midtones) * wMid
                    + wheelTint(p.highlights) * wHigh
                    + wheelTint(p.global);
        outTex.write(float4(max(px.rgb + tint, 0.0), px.a), gid);
    }

    static float hash21(float2 p, uint seed) {
        int2 ip = int2(floor(p));
        uint n = uint(ip.x) * 1597334677u ^ uint(ip.y) * 3812015801u ^ seed * 2798796415u;
        n = (n ^ (n >> 15)) * 2246822519u;
        n = (n ^ (n >> 13)) * 3266489917u;
        return float((n ^ (n >> 16)) & 0x00FFFFFFu) / float(0x01000000u);
    }

    static float quinticNoise(float2 uv, uint seed) {
        float2 i = floor(uv);
        float2 f = fract(uv);
        float2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
        float a = hash21(i, seed);
        float b = hash21(i + float2(1.0, 0.0), seed);
        float c = hash21(i + float2(0.0, 1.0), seed);
        float d = hash21(i + float2(1.0, 1.0), seed);
        return mix(mix(a, b, u.x), mix(c, d, u.x), u.y) - 0.5;
    }

    static float2 rot2(float2 p, float c, float s) {
        return float2(p.x * c - p.y * s, p.x * s + p.y * c);
    }

    static float3 linearToSRGB3(float3 c) {
        float3 clamped = max(c, 0.0);
        float3 lo = clamped * 12.92;
        float3 hi = 1.055 * pow(clamped, float3(1.0 / 2.4)) - 0.055;
        return select(hi, lo, clamped <= 0.0031308);
    }

    static float3 srgbToLinear3(float3 c) {
        float3 clamped = max(c, 0.0);
        float3 lo = clamped / 12.92;
        float3 hi = pow((clamped + 0.055) / 1.055, float3(2.4));
        return select(hi, lo, clamped <= 0.04045);
    }

    kernel void filmGrainKernel(
        texture2d<float, access::read> inTex [[texture(0)]],
        texture2d<float, access::write> outTex [[texture(1)]],
        constant FilmGrainParams &p [[buffer(0)]],
        uint2 gid [[thread_position_at_grid]]
    ) {
        uint w = outTex.get_width();
        uint h = outTex.get_height();
        if (gid.x >= w || gid.y >= h) return;
        float4 px = inTex.read(gid);
        float resScale = max(min(float(w), float(h)), 512.0) / 1440.0;
        float grainPeriod = mix(1.15, 4.6, clamp(p.size, 0.0, 1.0)) * resScale;
        float2 seedOff = float2(float(p.seed % 997u) * 13.7, float((p.seed / 997u) % 997u) * 17.3);
        float2 uv = (float2(gid) + seedOff) / max(grainPeriod, 0.65);
        float rgh = clamp(p.roughness, 0.0, 1.0);
        float n1 = quinticNoise(uv * 1.28, p.seed);
        float n2 = quinticNoise(rot2(uv, 0.7986, 0.6018) * 0.78, p.seed ^ 0x9E3779B9u);
        float n3 = quinticNoise(rot2(uv, 0.2924, 0.9563) * 0.40, p.seed ^ 0x517CC1B7u);
        float nClump = quinticNoise(rot2(uv, -0.3907, 0.9205) * 0.30, p.seed ^ 0x27D4EB2Du);
        float w1 = mix(0.68, 0.46, rgh);
        float w2 = 0.44;
        float w3 = mix(0.22, 0.48, rgh);
        float clumpMod = mix(1.0, 0.60 + 1.35 * (nClump + 0.5), rgh);
        float mono = (n1 * w1 + n2 * w2 + n3 * w3) * clumpMod * 1.25;
        float3 srgb = linearToSRGB3(px.rgb);
        float lum = clamp(dot(srgb, float3(0.2126, 0.7152, 0.0722)), 0.0, 1.0);
        float wShad = max(0.0, 1.0 - lum * 2.5) * p.shadowWeight;
        float wHigh = max(0.0, (lum - 0.6) * 2.5) * p.highlightWeight;
        float wMid = max(0.0, 1.0 - max(0.0, 1.0 - lum * 2.5) - max(0.0, (lum - 0.6) * 2.5)) * p.midtoneWeight;
        float rolloff = smoothstep(0.0, 0.06, lum) * (1.0 - smoothstep(0.92, 1.0, lum));
        float env = clamp((wShad + wMid + wHigh) * rolloff, 0.02, 1.30);
        float2 dyeUV = rot2(uv, 0.8660, 0.5000) * 0.72;
        float3 dye = float3(
            quinticNoise(dyeUV, p.seed + 11u),
            quinticNoise(dyeUV, p.seed + 23u),
            quinticNoise(dyeUV, p.seed + 37u)
        );
        float dyeLum = dot(dye, float3(0.2126, 0.7152, 0.0722));
        float3 dyeChroma = (dye - dyeLum) * 1.35;
        float3 grain = float3(mono) + dyeChroma * clamp(p.chromaticity, 0.0, 1.0);
        float strength = clamp(p.amount, 0.0, 1.0) * (0.40 + 0.16 * rgh) * env;
        float3 grainedSRGB = clamp(srgb + grain * strength, 0.0, 1.0);
        float3 outRgb = mix(srgbToLinear3(grainedSRGB), px.rgb, step(1.001, max(px.r, max(px.g, px.b))));
        outTex.write(float4(max(outRgb, 0.0), px.a), gid);
    }
    """
}
