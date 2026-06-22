import SwiftUI
import DicyaninVFXBudget

@main
struct DicyaninVFXBudgetDemoApp: App {

    init() {
        // Drain DeferredVFXQueue.shared once per RealityKit frame.
        DeferredVFXQueueSystem.registerSystem()
    }

    var body: some Scene {
        WindowGroup(id: "control") {
            ControlPanelView()
        }
        .windowResizability(.contentSize)

        ImmersiveSpace(id: "demo") {
            DemoImmersiveView()
        }
    }
}
