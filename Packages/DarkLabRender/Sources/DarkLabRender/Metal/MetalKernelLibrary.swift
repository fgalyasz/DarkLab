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
        uint3 q = uint3(uint(p.x), uint(p.y), seed);
        uint n = q.x * 1597334677u ^ q.y * 3812015801u ^ q.z * 2798796415u;
        n = (n ^ (n >> 15)) * 2246822519u;
        n = (n ^ (n >> 13)) * 3266489917u;
        return float((n ^ (n >> 16)) & 0x00FFFFFFu) / float(0x01000000u);
    }

    static float smoothNoise(float2 uv, uint seed) {
        float2 i = floor(uv);
        float2 f = fract(uv);
        f = f * f * (3.0 - 2.0 * f);
        float a = hash21(i, seed);
        float b = hash21(i + float2(1.0, 0.0), seed);
        float c = hash21(i + float2(0.0, 1.0), seed);
        float d = hash21(i + float2(1.0, 1.0), seed);
        return mix(mix(a, b, f.x), mix(c, d, f.x), f.y) - 0.5;
    }

    kernel void filmGrainKernel(
        texture2d<float, access::read> inTex [[texture(0)]],
        texture2d<float, access::write> outTex [[texture(1)]],
        constant FilmGrainParams &p [[buffer(0)]],
        uint2 gid [[thread_position_at_grid]]
    ) {
        if (gid.x >= outTex.get_width() || gid.y >= outTex.get_height()) return;
        float4 px = inTex.read(gid);
        float scale = mix(1.0, 0.32, clamp(p.size, 0.0, 1.0));
        float2 uv = float2(gid) * scale;
        float fine = smoothNoise(uv * 1.4, p.seed);
        float coarse = smoothNoise(uv * 0.55, p.seed ^ 0x9E3779B9u);
        float mono = mix(fine, coarse, clamp(p.roughness, 0.0, 1.0));
        float lum = clamp(dot(px.rgb, float3(0.2126, 0.7152, 0.0722)), 0.0, 1.0);
        float wShad = (1.0 - smoothstep(0.0, 0.45, lum)) * p.shadowWeight;
        float wMid = (1.0 - abs(lum - 0.5) * 2.0) * p.midtoneWeight;
        float wHigh = smoothstep(0.55, 1.0, lum) * p.highlightWeight;
        float env = max(wShad + max(wMid, 0.0) + wHigh, 0.05);
        float3 chromaNoise = float3(
            smoothNoise(uv * 1.2, p.seed + 11u),
            smoothNoise(uv * 1.2, p.seed + 23u),
            smoothNoise(uv * 1.2, p.seed + 37u)
        );
        float3 grain = mix(float3(mono), chromaNoise, clamp(p.chromaticity, 0.0, 1.0));
        float3 outRgb = max(px.rgb + grain * p.amount * 0.16 * env, 0.0);
        outTex.write(float4(outRgb, px.a), gid);
    }
    """
}
