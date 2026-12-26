import AppKit
import SwiftUI

public enum EyedropperCursor {
    public static func makeCursor() -> NSCursor {
        let size = NSSize(width: 24, height: 24)
        let image = NSImage(size: size, flipped: false) { rect in
            guard let symbol = NSImage(systemSymbolName: "eyedropper", accessibilityDescription: "WB Eyedropper") else {
                return false
            }
            let config = NSImage.SymbolConfiguration(pointSize: 17, weight: .semibold)
            let configured = symbol.withSymbolConfiguration(config) ?? symbol
            let drawRect = NSRect(x: 3, y: 3, width: rect.width - 6, height: rect.height - 6)
            NSColor.black.withAlphaComponent(0.65).set()
            configured.draw(in: drawRect.offsetBy(dx: 1, dy: -1))
            let whiteTinted = configured.tinted(with: .white)
            whiteTinted.draw(in: drawRect)
            return true
        }
        return NSCursor(image: image, hotSpot: NSPoint(x: 3, y: 20))
    }
}

private extension NSImage {
    func tinted(with color: NSColor) -> NSImage {
        let copy = self.copy() as! NSImage
        copy.lockFocus()
        color.set()
        NSRect(origin: .zero, size: copy.size).fill(using: .sourceAtop)
        copy.unlockFocus()
        return copy
    }
}

public struct CanvasCursorOverlay: NSViewRepresentable {
    public let cursor: NSCursor

    public init(cursor: NSCursor) {
        self.cursor = cursor
    }

    public func makeNSView(context: Context) -> CursorTrackingNSView {
        let view = CursorTrackingNSView()
        view.activeCursor = cursor
        return view
    }

    public func updateNSView(_ nsView: CursorTrackingNSView, context: Context) {
        nsView.activeCursor = cursor
        nsView.window?.invalidateCursorRects(for: nsView)
    }
}

public final class CursorTrackingNSView: NSView {
    var activeCursor: NSCursor = .arrow

    public override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }

    public override func resetCursorRects() {
        discardCursorRects()
        addCursorRect(bounds, cursor: activeCursor)
    }
}
