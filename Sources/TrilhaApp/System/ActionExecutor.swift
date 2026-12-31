import AppKit
import CoreGraphics
import Foundation
import TrilhaCore

/// Resultado da execução de uma ação do catálogo no macOS.
public struct ActionExecutionReport: Sendable {
    public let action: TrilhaAction
    public let succeeded: Bool
    public let detail: String

    public init(action: TrilhaAction, succeeded: Bool, detail: String) {
        self.action = action
        self.succeeded = succeeded
        self.detail = detail
    }
}

/// Executor real do catálogo de ações do Trilha no macOS 13+.
/// Todos os eventos sintéticos carregam `TrilhaSyntheticEventTag.magic` para bypass no Event Tap.
public final class ActionExecutor {
    private let shortcutsQueue = DispatchQueue(label: "br.com.trilha.shortcuts", qos: .userInitiated)

    public init() {}

    @discardableResult
    public func execute(_ action: TrilhaAction) -> ActionExecutionReport {
        switch action {
        // MARK: - Mídia / Áudio / Brilho / Iluminação do Teclado (NX_KEYTYPE via evento de sistema)
        case .mediaPlayPause:
            return postSystemKey(16, action: action) // NX_KEYTYPE_PLAY
        case .mediaNext:
            return postSystemKey(17, action: action) // NX_KEYTYPE_NEXT
        case .mediaPrevious:
            return postSystemKey(18, action: action) // NX_KEYTYPE_PREVIOUS
        case .mediaFastForward:
            return postSystemKey(19, action: action) // NX_KEYTYPE_FAST
        case .mediaRewind:
            return postSystemKey(20, action: action) // NX_KEYTYPE_REWIND
        case .volumeUp:
            return postSystemKey(0, action: action)  // NX_KEYTYPE_SOUND_UP
        case .volumeDown:
            return postSystemKey(1, action: action)  // NX_KEYTYPE_SOUND_DOWN
        case .volumeMute:
            return postSystemKey(7, action: action)  // NX_KEYTYPE_MUTE
        case .brightnessUp:
            return postSystemKey(2, action: action)  // NX_KEYTYPE_BRIGHTNESS_UP
        case .brightnessDown:
            return postSystemKey(3, action: action)  // NX_KEYTYPE_BRIGHTNESS_DOWN
        case .keyboardBrightnessUp:
            return postSystemKey(21, action: action) // NX_KEYTYPE_ILLUMINATION_UP
        case .keyboardBrightnessDown:
            return postSystemKey(22, action: action) // NX_KEYTYPE_ILLUMINATION_DOWN

        // MARK: - Sistema e Tela
        case .screenSleep:
            return runProcessAsync(executable: "/usr/bin/pmset", arguments: ["displaysleepnow"], action: action)
        case .lockScreen:
            return postKeyCombo(KeyCombo(keyCode: MacKeyCode.q, modifiers: [.control, .command], keyLabel: "Q"), action: action)
        case .screenshotFull:
            return postKeyCombo(KeyCombo(keyCode: MacKeyCode.three, modifiers: [.command, .shift], keyLabel: "3"), action: action)
        case .screenshotSelection:
            return postKeyCombo(KeyCombo(keyCode: MacKeyCode.four, modifiers: [.command, .shift], keyLabel: "4"), action: action)
        case .screenshotWindow:
            return runProcessAsync(executable: "/usr/sbin/screencapture", arguments: ["-i", "-W", "-c"], action: action)

        // MARK: - Mission Control / Janelas / Mesa / Spotlight
        case .missionControl:
            return postKeyCombo(KeyCombo(keyCode: MacKeyCode.upArrow, modifiers: [.control], keyLabel: "↑"), action: action)
        case .appWindows:
            return postKeyCombo(KeyCombo(keyCode: MacKeyCode.downArrow, modifiers: [.control], keyLabel: "↓"), action: action)
        case .showDesktop:
            return postKeyCombo(KeyCombo(keyCode: MacKeyCode.f11, modifiers: [], keyLabel: "F11"), action: action)
        case .spotlight:
            return postKeyCombo(KeyCombo(keyCode: MacKeyCode.space, modifiers: [.command], keyLabel: "Espaço"), action: action)

        // MARK: - Edição
        case .editCut:
            return postKeyCombo(KeyCombo(keyCode: MacKeyCode.x, modifiers: [.command], keyLabel: "X"), action: action)
        case .editCopy:
            return postKeyCombo(KeyCombo(keyCode: MacKeyCode.c, modifiers: [.command], keyLabel: "C"), action: action)
        case .editPaste:
            return postKeyCombo(KeyCombo(keyCode: MacKeyCode.v, modifiers: [.command], keyLabel: "V"), action: action)
        case .editPasteAndMatchStyle:
            return postKeyCombo(KeyCombo(keyCode: MacKeyCode.v, modifiers: [.command, .option, .shift], keyLabel: "V"), action: action)
        case .editUndo:
            return postKeyCombo(KeyCombo(keyCode: MacKeyCode.z, modifiers: [.command], keyLabel: "Z"), action: action)
        case .editRedo:
            return postKeyCombo(KeyCombo(keyCode: MacKeyCode.z, modifiers: [.command, .shift], keyLabel: "Z"), action: action)
        case .editSelectAll:
            return postKeyCombo(KeyCombo(keyCode: MacKeyCode.a, modifiers: [.command], keyLabel: "A"), action: action)
        case .editFind:
            return postKeyCombo(KeyCombo(keyCode: MacKeyCode.f, modifiers: [.command], keyLabel: "F"), action: action)

        // MARK: - Abas, Janelas e Navegação
        case .tabNew:
            return postKeyCombo(KeyCombo(keyCode: MacKeyCode.t, modifiers: [.command], keyLabel: "T"), action: action)
        case .tabClose:
            return postKeyCombo(KeyCombo(keyCode: MacKeyCode.w, modifiers: [.command], keyLabel: "W"), action: action)
        case .tabReopenClosed:
            return postKeyCombo(KeyCombo(keyCode: MacKeyCode.t, modifiers: [.command, .shift], keyLabel: "T"), action: action)
        case .tabNext:
            return postKeyCombo(KeyCombo(keyCode: MacKeyCode.tab, modifiers: [.control], keyLabel: "Tab"), action: action)
        case .tabPrevious:
            return postKeyCombo(KeyCombo(keyCode: MacKeyCode.tab, modifiers: [.control, .shift], keyLabel: "Tab"), action: action)
        case .windowNew:
            return postKeyCombo(KeyCombo(keyCode: MacKeyCode.n, modifiers: [.command], keyLabel: "N"), action: action)
        case .windowClose:
            return postKeyCombo(KeyCombo(keyCode: MacKeyCode.w, modifiers: [.command, .shift], keyLabel: "W"), action: action)
        case .windowMinimize:
            return postKeyCombo(KeyCombo(keyCode: MacKeyCode.m, modifiers: [.command], keyLabel: "M"), action: action)
        case .windowToggleFullscreen:
            return postKeyCombo(KeyCombo(keyCode: MacKeyCode.f, modifiers: [.control, .command], keyLabel: "F"), action: action)
        case .navigateBack:
            return postKeyCombo(KeyCombo(keyCode: MacKeyCode.leftBracket, modifiers: [.command], keyLabel: "["), action: action)
        case .navigateForward:
            return postKeyCombo(KeyCombo(keyCode: MacKeyCode.rightBracket, modifiers: [.command], keyLabel: "]"), action: action)
        case .navigateReload:
            return postKeyCombo(KeyCombo(keyCode: MacKeyCode.r, modifiers: [.command], keyLabel: "R"), action: action)

        // MARK: - Aplicativos, Arquivos e Links
        case .switchApp(let bundleID, _):
            return activateOrOpenApp(bundleIdentifier: bundleID, launchIfClosed: true, action: action)
        case .switchLastApp:
            return postKeyCombo(KeyCombo(keyCode: MacKeyCode.tab, modifiers: [.command], keyLabel: "Tab"), action: action)
        case .openApp(let bundleID, _):
            return activateOrOpenApp(bundleIdentifier: bundleID, launchIfClosed: true, action: action)
        case .openFile(let path):
            let url = URL(fileURLWithPath: (path as NSString).expandingTildeInPath)
            let ok = NSWorkspace.shared.open(url)
            return ActionExecutionReport(action: action, succeeded: ok, detail: ok ? "Arquivo aberto." : "Não foi possível abrir o arquivo.")
        case .openFolder(let path):
            let url = URL(fileURLWithPath: (path as NSString).expandingTildeInPath, isDirectory: true)
            let ok = NSWorkspace.shared.open(url)
            return ActionExecutionReport(action: action, succeeded: ok, detail: ok ? "Pasta aberta no Finder." : "Não foi possível abrir a pasta.")
        case .openURL(let urlString):
            guard let url = URL(string: urlString) else {
                return ActionExecutionReport(action: action, succeeded: false, detail: "URL inválida: \(urlString)")
            }
            let ok = NSWorkspace.shared.open(url)
            return ActionExecutionReport(action: action, succeeded: ok, detail: ok ? "Link aberto." : "Falha ao abrir link.")

        // MARK: - Teclado, Unicode e Atalhos Apple
        case .keyCombo(let combo):
            return postKeyCombo(combo, action: action)
        case .typeUnicode(let text):
            return postUnicodeText(text, action: action)
        case .runShortcut(let name):
            let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else {
                return ActionExecutionReport(action: action, succeeded: false, detail: "Nome do Atalho Apple está vazio.")
            }
            return runProcessAsync(executable: "/usr/bin/shortcuts", arguments: ["run", trimmed], action: action)

        case .none:
            return ActionExecutionReport(action: action, succeeded: true, detail: "Nenhuma ação configurada.")
        }
    }

    /// Emite rolagem contínua sintética (vertical ou horizontal) com tag de bypass.
    public func postScroll(horizontal: Bool, normalizedDelta: Double) {
        let scaled = Int32((normalizedDelta * 120.0).rounded())
        guard scaled != 0 else { return }

        let wheel1: Int32 = horizontal ? 0 : scaled
        let wheel2: Int32 = horizontal ? scaled : 0

        guard let event = CGEvent(
            scrollWheelEvent2Source: nil,
            units: .pixel,
            wheelCount: 2,
            wheel1: wheel1,
            wheel2: wheel2,
            wheel3: 0
        ) else { return }

        event.setIntegerValueField(.eventSourceUserData, value: TrilhaSyntheticEventTag.magic)
        event.post(tap: .cghidEventTap)
    }

    /// Dispara feedback háptico sutil no trackpad (Force Touch / Magic Trackpad compatível).
    public func performHaptic(_ style: HapticStyle) {
        let pattern: NSHapticFeedbackManager.FeedbackPattern
        switch style {
        case .sliderStep:
            pattern = .alignment
        case .buttonHover:
            pattern = .alignment
        case .buttonCommit, .gestureMatched:
            pattern = .levelChange
        case .gestureRejected:
            pattern = .generic
        }
        NSHapticFeedbackManager.defaultPerformer.perform(pattern, performanceTime: .now)
    }

    // MARK: - Helpers de baixo nível

    private func postSystemKey(_ keyType: Int, action: TrilhaAction) -> ActionExecutionReport {
        func send(keyDown: Bool) -> Bool {
            let flags = NSEvent.ModifierFlags(rawValue: keyDown ? 0xA00 : 0xB00)
            let data1 = (keyType << 16) | ((keyDown ? 0xA : 0xB) << 8)
            guard let nsEvent = NSEvent.otherEvent(
                with: .systemDefined,
                location: .zero,
                modifierFlags: flags,
                timestamp: 0,
                windowNumber: 0,
                context: nil,
                subtype: 8,
                data1: data1,
                data2: -1
            ), let cgEvent = nsEvent.cgEvent else {
                return false
            }
            cgEvent.setIntegerValueField(.eventSourceUserData, value: TrilhaSyntheticEventTag.magic)
            cgEvent.post(tap: .cghidEventTap)
            return true
        }

        let downOK = send(keyDown: true)
        let upOK = send(keyDown: false)
        if downOK && upOK {
            return ActionExecutionReport(action: action, succeeded: true, detail: "Evento de sistema enviado.")
        }
        return ActionExecutionReport(action: action, succeeded: false, detail: "Falha ao emitir evento de mídia/sistema.")
    }

    private func postKeyCombo(_ combo: KeyCombo, action: TrilhaAction) -> ActionExecutionReport {
        var cgFlags: CGEventFlags = []
        if combo.modifiers.contains(.command) { cgFlags.insert(.maskCommand) }
        if combo.modifiers.contains(.option) { cgFlags.insert(.maskAlternate) }
        if combo.modifiers.contains(.control) { cgFlags.insert(.maskControl) }
        if combo.modifiers.contains(.shift) { cgFlags.insert(.maskShift) }
        if combo.modifiers.contains(.fn) { cgFlags.insert(.maskSecondaryFn) }

        guard let source = CGEventSource(stateID: .hidSystemState),
              let down = CGEvent(keyboardEventSource: source, virtualKey: combo.keyCode, keyDown: true),
              let up = CGEvent(keyboardEventSource: source, virtualKey: combo.keyCode, keyDown: false) else {
            return ActionExecutionReport(action: action, succeeded: false, detail: "Não foi possível criar evento de teclado.")
        }

        down.flags = cgFlags
        up.flags = cgFlags
        down.setIntegerValueField(.eventSourceUserData, value: TrilhaSyntheticEventTag.magic)
        up.setIntegerValueField(.eventSourceUserData, value: TrilhaSyntheticEventTag.magic)

        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
        return ActionExecutionReport(action: action, succeeded: true, detail: "Atalho \(combo.displayString) enviado.")
    }

    private func postUnicodeText(_ text: String, action: TrilhaAction) -> ActionExecutionReport {
        guard !text.isEmpty else {
            return ActionExecutionReport(action: action, succeeded: false, detail: "Texto vazio.")
        }
        guard let source = CGEventSource(stateID: .hidSystemState) else {
            return ActionExecutionReport(action: action, succeeded: false, detail: "Falha ao inicializar fonte HID.")
        }

        let utf16 = Array(text.utf16)
        let chunkSize = 16
        var offset = 0
        while offset < utf16.count {
            var end = min(offset + chunkSize, utf16.count)
            if end < utf16.count, (0xD800...0xDBFF).contains(utf16[end - 1]) {
                end -= 1
            }
            let chunk = Array(utf16[offset..<end])
            guard let down = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: true),
                  let up = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: false) else {
                return ActionExecutionReport(action: action, succeeded: false, detail: "Não foi possível concluir a digitação.")
            }
            down.flags = []
            up.flags = []
            down.keyboardSetUnicodeString(stringLength: chunk.count, unicodeString: chunk)
            up.keyboardSetUnicodeString(stringLength: chunk.count, unicodeString: chunk)
            down.setIntegerValueField(.eventSourceUserData, value: TrilhaSyntheticEventTag.magic)
            up.setIntegerValueField(.eventSourceUserData, value: TrilhaSyntheticEventTag.magic)
            down.post(tap: .cghidEventTap)
            up.post(tap: .cghidEventTap)
            offset = end
        }
        return ActionExecutionReport(action: action, succeeded: true, detail: "Texto Unicode digitado (\(text.count) caracteres).")
    }

    private func activateOrOpenApp(
        bundleIdentifier: String,
        launchIfClosed: Bool,
        action: TrilhaAction
    ) -> ActionExecutionReport {
        let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundleIdentifier)
        if let app = running.first {
            let ok = app.activate(options: [.activateIgnoringOtherApps])
            return ActionExecutionReport(
                action: action,
                succeeded: ok,
                detail: ok ? "Aplicativo trazido para frente." : "Não foi possível ativar o aplicativo."
            )
        }

        guard launchIfClosed,
              let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier) else {
            return ActionExecutionReport(
                action: action,
                succeeded: false,
                detail: "Aplicativo '\(bundleIdentifier)' não encontrado neste Mac."
            )
        }

        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        NSWorkspace.shared.openApplication(at: appURL, configuration: config, completionHandler: nil)
        return ActionExecutionReport(action: action, succeeded: true, detail: "Abrindo \(bundleIdentifier)...")
    }

    private func runProcessAsync(executable: String, arguments: [String], action: TrilhaAction) -> ActionExecutionReport {
        guard FileManager.default.isExecutableFile(atPath: executable) else {
            return ActionExecutionReport(
                action: action,
                succeeded: false,
                detail: "Executável não encontrado: \(executable)"
            )
        }
        shortcutsQueue.async {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: executable)
            process.arguments = arguments
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            try? process.run()
        }
        return ActionExecutionReport(action: action, succeeded: true, detail: "Comando disparado em segundo plano.")
    }
}
