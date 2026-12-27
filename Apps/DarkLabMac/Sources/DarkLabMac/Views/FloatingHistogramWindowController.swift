import AppKit
import DarkLabCore
import SwiftUI

public final class FloatingHistogramPanel: NSPanel {
    public override var canBecomeKey: Bool { false }
    public override var canBecomeMain: Bool { false }
}

public struct FloatingHistogramHUDView: View {
    @Bindable var vm: StudioViewModel
    public let onClose: () -> Void
    public let onResetPosition: () -> Void
    @State private var isHovered = false

    public init(vm: StudioViewModel, onClose: @escaping () -> Void, onResetPosition: @escaping () -> Void) {
        self.vm = vm
        self.onClose = onClose
        self.onResetPosition = onResetPosition
    }

    public var body: some View {
        ZStack(alignment: .topTrailing) {
            HistogramOverlayView(histogram: vm.histogram, sampledRGB: vm.hoveredRGB?.tuple)
                .frame(width: FloatingHistogramWindowMath.panelSize.width, height: FloatingHistogramWindowMath.panelSize.height)

            Button(action: onClose) {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .padding(6)
            }
            .buttonStyle(.plain)
            .opacity(isHovered ? 0.92 : 0.0)
            .animation(.easeInOut(duration: 0.14), value: isHovered)
            .help("Hide Histogram Window (H)")
        }
        .onHover { isHovered = $0 }
        .onTapGesture(count: 2) { onResetPosition() }
        .help("Drag to move histogram • Double-click to reset position")
    }
}

@MainActor
public final class FloatingHistogramWindowController {
    public private(set) var panel: FloatingHistogramPanel?
    private var moveObserver: NSObjectProtocol?
    private var isProgrammaticMove = false
    private var lastResetToken = -1

    public init() {}

    public var isVisible: Bool { panel?.isVisible ?? false }

    public func sync(
        vm: StudioViewModel,
        isVisible shouldShow: Bool,
        canvasScreenFrame: CGRect,
        visibleScreenFrames: [CGRect]
    ) {
        guard shouldShow else {
            hide()
            return
        }
        let hudPanel = ensurePanel(vm: vm)
        let shouldReposition = shouldUpdateOrigin(vm: vm, hudPanel: hudPanel)
        if shouldReposition {
            let origin = FloatingHistogramWindowMath.resolvedOrigin(
                savedOrigin: vm.floatingHistogramOrigin,
                canvasScreenFrame: canvasScreenFrame,
                visibleScreenFrames: visibleScreenFrames
            )
            applyOrigin(origin, to: hudPanel)
            lastResetToken = vm.histogramPositionResetToken
        }
        hudPanel.orderFront(nil)
        hudPanel.invalidateShadow()
    }

    public func hide() {
        panel?.orderOut(nil)
    }

    public func close() {
        if let moveObserver {
            NotificationCenter.default.removeObserver(moveObserver)
            self.moveObserver = nil
        }
        panel?.close()
        panel = nil
    }

    private func shouldUpdateOrigin(vm: StudioViewModel, hudPanel: FloatingHistogramPanel) -> Bool {
        !hudPanel.isVisible
            || vm.histogramPositionResetToken != lastResetToken
            || vm.floatingHistogramOrigin == nil
    }

    private func applyOrigin(_ origin: CGPoint, to hudPanel: FloatingHistogramPanel) {
        isProgrammaticMove = true
        defer { isProgrammaticMove = false }
        hudPanel.setFrameOrigin(origin)
    }

    private func ensurePanel(vm: StudioViewModel) -> FloatingHistogramPanel {
        if let existing = panel { return existing }
        let created = makePanel(vm: vm)
        observePanelMove(created, vm: vm)
        panel = created
        return created
    }

    private func makePanel(vm: StudioViewModel) -> FloatingHistogramPanel {
        let size = FloatingHistogramWindowMath.panelSize
        let created = FloatingHistogramPanel(
            contentRect: CGRect(origin: .zero, size: size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        configurePanel(created, vm: vm)
        return created
    }

    private func configurePanel(_ created: FloatingHistogramPanel, vm: StudioViewModel) {
        created.isFloatingPanel = true
        created.level = .floating
        created.hidesOnDeactivate = true
        created.isMovableByWindowBackground = true
        created.backgroundColor = .clear
        created.isOpaque = false
        created.hasShadow = true
        created.acceptsMouseMovedEvents = true
        created.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        created.contentView = makeHostingView(vm: vm)
    }

    private func makeHostingView(vm: StudioViewModel) -> NSView {
        let root = FloatingHistogramHUDView(
            vm: vm,
            onClose: { vm.showHistogramWindow = false },
            onResetPosition: { vm.resetFloatingHistogramPosition() }
        )
        let host = NSHostingView(rootView: root.preferredColorScheme(.dark))
        host.appearance = NSAppearance(named: .darkAqua)
        return host
    }

    private func observePanelMove(_ hudPanel: FloatingHistogramPanel, vm: StudioViewModel) {
        moveObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didMoveNotification,
            object: hudPanel,
            queue: .main
        ) { [weak self, weak hudPanel] _ in
            MainActor.assumeIsolated {
                guard let self, let hudPanel, !self.isProgrammaticMove, hudPanel.isVisible else { return }
                let origin = hudPanel.frame.origin
                vm.setFloatingHistogramOrigin(FloatingWindowOrigin(x: Double(origin.x), y: Double(origin.y)))
            }
        }
    }
}

public struct FloatingHistogramAnchorBridge: NSViewRepresentable {
    public let vm: StudioViewModel
    public let isVisible: Bool

    public init(vm: StudioViewModel, isVisible: Bool) {
        self.vm = vm
        self.isVisible = isVisible
    }

    public func makeCoordinator() -> Coordinator { Coordinator() }

    public func makeNSView(context: Context) -> NSView {
        let view = NSView(frame: .zero)
        view.wantsLayer = false
        return view
    }

    public func updateNSView(_ nsView: NSView, context: Context) {
        context.coordinator.update(anchorView: nsView, vm: vm, isVisible: isVisible)
    }

    public static func dismantleNSView(_ nsView: NSView, coordinator: Coordinator) {
        coordinator.teardown()
    }

    @MainActor
    public final class Coordinator {
        private let controller = FloatingHistogramWindowController()
        private weak var observedWindow: NSWindow?
        private var observers: [NSObjectProtocol] = []

        func update(anchorView: NSView, vm: StudioViewModel, isVisible: Bool) {
            guard let hostWindow = anchorView.window else {
                controller.hide()
                return
            }
            attachObservers(to: hostWindow, anchorView: anchorView, vm: vm, isVisible: isVisible)
            syncPanel(anchorView: anchorView, hostWindow: hostWindow, vm: vm, isVisible: isVisible)
        }

        func teardown() {
            clearObservers()
            observedWindow = nil
            controller.close()
        }

        private func syncPanel(anchorView: NSView, hostWindow: NSWindow, vm: StudioViewModel, isVisible: Bool) {
            let localRect = anchorView.convert(anchorView.bounds, to: nil)
            let screenFrame = hostWindow.convertToScreen(localRect)
            let screens = NSScreen.screens.map(\.visibleFrame)
            controller.sync(vm: vm, isVisible: isVisible, canvasScreenFrame: screenFrame, visibleScreenFrames: screens)
        }

        private func attachObservers(to window: NSWindow, anchorView: NSView, vm: StudioViewModel, isVisible: Bool) {
            guard observedWindow !== window else { return }
            clearObservers()
            observedWindow = window
            let names: [Notification.Name] = [
                NSWindow.didMoveNotification,
                NSWindow.didResizeNotification,
                NSWindow.willCloseNotification
            ]
            observers = names.map { name in
                registerObserver(name: name, window: window, anchorView: anchorView, vm: vm, isVisible: isVisible)
            }
        }

        private func registerObserver(
            name: Notification.Name,
            window: NSWindow,
            anchorView: NSView,
            vm: StudioViewModel,
            isVisible: Bool
        ) -> NSObjectProtocol {
            NotificationCenter.default.addObserver(forName: name, object: window, queue: .main) { [weak self, weak anchorView] _ in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    if name == NSWindow.willCloseNotification {
                        self.controller.close()
                    } else if let anchorView, let hostWindow = anchorView.window {
                        self.syncPanel(anchorView: anchorView, hostWindow: hostWindow, vm: vm, isVisible: isVisible && vm.workspaceMode == .develop && vm.showHistogramWindow)
                    }
                }
            }
        }

        private func clearObservers() {
            observers.forEach { NotificationCenter.default.removeObserver($0) }
            observers.removeAll()
        }
    }
}
