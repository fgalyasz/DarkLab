import DarkLabCore
import SwiftUI

public struct MaskCanvasOverlayView: View {
    @Bindable var vm: StudioViewModel
    public let imageRect: CGRect
    @State private var liveBrushPoints: [CurvePoint] = []

    public init(vm: StudioViewModel, imageRect: CGRect) {
        self.vm = vm
        self.imageRect = imageRect
    }

    private var activeMask: LocalMask? {
        guard let sel = vm.selectedMaskId else { return nil }
        return vm.activeRecipe.masks.first(where: { $0.id == sel })
    }

    public var body: some View {
        if let mask = activeMask, !vm.isCropMode, !vm.isStraightenMode, !vm.isEyedropperActive {
            switch mask.kind {
            case .radialGradient:
                radialHandles(mask)
            case .linearGradient:
                linearHandles(mask)
            case .brush:
                brushOverlay(mask)
            case .subject, .sky, .background, .skin:
                EmptyView()
            }
        }
    }

    private func radialHandles(_ mask: LocalMask) -> some View {
        let cx = imageRect.minX + mask.centerX * imageRect.width
        let cy = imageRect.minY + mask.centerY * imageRect.height
        let rx = max(mask.radiusX * imageRect.width, 16)
        let ry = max(mask.radiusY * imageRect.height, 16)
        return ZStack {
            Ellipse()
                .stroke(Color.white.opacity(0.75), style: StrokeStyle(lineWidth: 1.2, dash: [4, 4]))
                .frame(width: rx * 2, height: ry * 2)
                .position(x: cx, y: cy)
                .allowsHitTesting(false)

            handleDot(x: cx, y: cy, color: .yellow)
                .gesture(DragGesture(minimumDistance: 1).onChanged { val in
                    let nx = min(max((val.location.x - imageRect.minX) / max(imageRect.width, 1), 0), 1)
                    let ny = min(max((val.location.y - imageRect.minY) / max(imageRect.height, 1), 0), 1)
                    vm.updateMask(id: mask.id, label: "Move Radial Mask") { m in
                        m.centerX = nx; m.centerY = ny
                    }
                })

            handleDot(x: cx + rx, y: cy, color: .white)
                .gesture(DragGesture(minimumDistance: 1).onChanged { val in
                    let nr = min(max(abs(val.location.x - cx) / max(imageRect.width, 1), 0.05), 0.9)
                    vm.updateMask(id: mask.id, label: "Resize Radial Mask") { m in
                        m.radiusX = nr; m.radiusY = nr
                    }
                })
        }
    }

    private func linearHandles(_ mask: LocalMask) -> some View {
        let x0 = imageRect.minX + mask.centerX * imageRect.width
        let y0 = imageRect.minY + mask.centerY * imageRect.height
        let x1 = imageRect.minX + mask.endX * imageRect.width
        let y1 = imageRect.minY + mask.endY * imageRect.height
        return ZStack {
            Path { p in
                p.move(to: CGPoint(x: x0, y: y0))
                p.addLine(to: CGPoint(x: x1, y: y1))
            }
            .stroke(Color.white.opacity(0.75), style: StrokeStyle(lineWidth: 1.2, dash: [4, 4]))
            .allowsHitTesting(false)

            handleDot(x: x0, y: y0, color: .green)
                .gesture(DragGesture(minimumDistance: 1).onChanged { val in
                    let nx = min(max((val.location.x - imageRect.minX) / max(imageRect.width, 1), 0), 1)
                    let ny = min(max((val.location.y - imageRect.minY) / max(imageRect.height, 1), 0), 1)
                    vm.updateMask(id: mask.id, label: "Linear Gradient Start") { m in
                        m.centerX = nx; m.centerY = ny
                    }
                })

            handleDot(x: x1, y: y1, color: .white)
                .gesture(DragGesture(minimumDistance: 1).onChanged { val in
                    let nx = min(max((val.location.x - imageRect.minX) / max(imageRect.width, 1), 0), 1)
                    let ny = min(max((val.location.y - imageRect.minY) / max(imageRect.height, 1), 0), 1)
                    vm.updateMask(id: mask.id, label: "Linear Gradient End") { m in
                        m.endX = nx; m.endY = ny
                    }
                })
        }
    }

    private func brushOverlay(_ mask: LocalMask) -> some View {
        ZStack {
            Canvas { ctx, _ in
                guard liveBrushPoints.count > 1 else { return }
                var p = Path()
                for (i, pt) in liveBrushPoints.enumerated() {
                    let x = imageRect.minX + pt.x * imageRect.width
                    let y = imageRect.minY + pt.y * imageRect.height
                    if i == 0 { p.move(to: CGPoint(x: x, y: y)) } else { p.addLine(to: CGPoint(x: x, y: y)) }
                }
                let strokeW = max(CGFloat(vm.brushRadius) * min(imageRect.width, imageRect.height) * 2, 6)
                ctx.stroke(p, with: .color(vm.brushErase ? .black.opacity(0.45) : .red.opacity(0.45)), style: StrokeStyle(lineWidth: strokeW, lineCap: .round, lineJoin: .round))
            }
            .allowsHitTesting(false)

            Color.clear
                .contentShape(Rectangle())
                .frame(width: imageRect.width, height: imageRect.height)
                .position(x: imageRect.midX, y: imageRect.midY)
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { val in
                            let nx = min(max((val.location.x) / max(imageRect.width, 1), 0), 1)
                            let ny = min(max((val.location.y) / max(imageRect.height, 1), 0), 1)
                            liveBrushPoints.append(CurvePoint(x: nx, y: ny))
                        }
                        .onEnded { _ in
                            if !liveBrushPoints.isEmpty {
                                let stroke = MaskBrushStroke(points: liveBrushPoints, radius: vm.brushRadius, feather: 0.5, erase: vm.brushErase)
                                vm.appendBrushStroke(maskId: mask.id, stroke: stroke)
                            }
                            liveBrushPoints.removeAll()
                        }
                )
        }
    }

    private func handleDot(x: CGFloat, y: CGFloat, color: Color) -> some View {
        Circle()
            .fill(color)
            .frame(width: 11, height: 11)
            .overlay(Circle().stroke(Color.black.opacity(0.75), lineWidth: 1.5))
            .position(x: x, y: y)
    }
}
