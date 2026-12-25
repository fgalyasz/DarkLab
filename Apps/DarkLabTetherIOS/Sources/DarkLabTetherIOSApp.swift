import SwiftUI
import UIKit

@main
struct DarkLabTetherIOSApp: App {
    @State private var model = TetherCompanionModel()

    var body: some Scene {
        WindowGroup {
            TetherCompanionView(model: model)
                .preferredColorScheme(.dark)
                .onAppear {
                    UIApplication.shared.isIdleTimerDisabled = true
                    model.start()
                }
        }
    }
}
