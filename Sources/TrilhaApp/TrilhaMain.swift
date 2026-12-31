import AppKit
import SwiftUI
import TrilhaCore

/// Ponto de entrada principal do aplicativo nativo macOS 13+ **Trilha**.
@main
@MainActor
struct TrilhaApplication: App {
    @Environment(\.openWindow) private var openWindow
    @StateObject private var controller = TrilhaAppController()

    var body: some Scene {
        Window("Trilha — Controle de Trackpad", id: "main-window") {
            MainWindowView(controller: controller)
        }
        .defaultSize(width: 940, height: 620)

        MenuBarExtra("Trilha", systemImage: controller.isEngineEnabled ? "hand.draw.fill" : "hand.draw") {
            Text("Layout: \(controller.activeLayout.name)")
            Text("Hardware: \(controller.hardwareInteractionState.statusLabelPTBR)")
            Divider()

            Toggle("Ativar Trilha", isOn: Binding(
                get: { controller.isEngineEnabled },
                set: { controller.setEngineEnabled($0) }
            ))

            Button("Abrir Trilha") {
                NSApp.activate(ignoringOtherApps: true)
                openWindow(id: "main-window")
            }

            Button("Reset Fail-Open") {
                controller.emergencyFailOpenReset(reason: "Acionado pela Barra de Menus")
            }

            Divider()

            Button("Sair do Trilha") {
                controller.emergencyFailOpenReset(reason: "Encerrando aplicativo")
                NSApp.terminate(nil)
            }
            .keyboardShortcut("q")
        }
    }
}
