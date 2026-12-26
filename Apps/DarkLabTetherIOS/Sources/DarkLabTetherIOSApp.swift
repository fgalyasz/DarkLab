import SwiftUI
import UIKit

@main
struct DarkLabTetherIOSApp: App {
    @State private var model = TetherCompanionModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            TetherCompanionView(model: model)
                .preferredColorScheme(.dark)
                .onAppear {
                    UIApplication.shared.isIdleTimerDisabled = true
                    model.start()
                }
                .onOpenURL { url in
                    model.applyQRCode(url.absoluteString)
                }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active {
                        model.handleSceneActive()
                    }
                }
        }
    }
}
