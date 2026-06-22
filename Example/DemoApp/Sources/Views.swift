import SwiftUI
import RealityKit

struct ControlPanelView: View {
    @StateObject private var model = DemoModel()
    @Environment(\.openImmersiveSpace) private var openImmersive
    @State private var open = false

    var body: some View {
        VStack(spacing: 16) {
            Text("DicyaninVFXBudget Demo")
                .font(.largeTitle).bold()

            Text("muzzle (ephemeral, max 3, TTL 0.5s): \(model.muzzleCount)")
            Text("bullet holes (persistent decal, max 12, ring buffer): \(model.holeCount)")
            Text(model.lastAction)
                .font(.footnote).foregroundStyle(.secondary)

            HStack(spacing: 12) {
                Button("Muzzle Flash") { model.fireMuzzleFlash() }
                Button("Bullet Hole") { model.fireBulletHole() }
                Button("Burst x8") { model.fireBurst() }
                Button("Reset", role: .destructive) { model.resetAll() }
            }
            .buttonStyle(.borderedProminent)

            Button(open ? "Immersive Open" : "Enter Immersive Space") {
                Task {
                    if !open { _ = await openImmersive(id: "demo"); open = true }
                }
            }
            .padding(.top, 8)
        }
        .padding(40)
        .environmentObject(model)
        .frame(minWidth: 520)
    }
}

struct DemoImmersiveView: View {
    @EnvironmentObject private var model: DemoModel

    var body: some View {
        RealityView { content in
            content.add(model.contentRoot)
        }
    }
}
