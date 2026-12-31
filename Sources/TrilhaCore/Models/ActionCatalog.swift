import Foundation

/// Modificadores para atalhos de teclado sintéticos (`KeyCombo`).
public struct KeyComboModifiers: OptionSet, Codable, Hashable, Sendable {
    public let rawValue: UInt8

    public init(rawValue: UInt8) {
        self.rawValue = rawValue
    }

    public static let command = KeyComboModifiers(rawValue: 1 << 0)
    public static let option = KeyComboModifiers(rawValue: 1 << 1)
    public static let control = KeyComboModifiers(rawValue: 1 << 2)
    public static let shift = KeyComboModifiers(rawValue: 1 << 3)
    public static let fn = KeyComboModifiers(rawValue: 1 << 4)

    public var displaySymbols: String {
        var out = ""
        if contains(.control) { out += "⌃" }
        if contains(.option) { out += "⌥" }
        if contains(.shift) { out += "⇧" }
        if contains(.command) { out += "⌘" }
        if contains(.fn) { out += "🌐" }
        return out
    }
}

/// Combinação configurável de tecla virtual macOS (`CGKeyCode`) + modificadores.
public struct KeyCombo: Codable, Equatable, Hashable, Sendable {
    public var keyCode: UInt16
    public var modifiers: KeyComboModifiers
    public var keyLabel: String

    public init(keyCode: UInt16, modifiers: KeyComboModifiers = [], keyLabel: String) {
        self.keyCode = keyCode
        self.modifiers = modifiers
        self.keyLabel = keyLabel
    }

    public var displayString: String {
        "\(modifiers.displaySymbols)\(keyLabel)"
    }
}

/// Nível de suporte real e honesto de uma ação no macOS 14+.
public enum ActionSupportLevel: String, Codable, Sendable {
    /// Funciona amplamente no macOS com permissões padrão/Acessibilidade.
    case full
    /// Depende de hardware, monitor interno ou suporte do aplicativo em foco.
    case conditional
    /// Usa atalho de teclado padrão do macOS/app e pode variar por idioma ou remapeamento.
    case shortcutDependent
}

/// Catálogo completo de ações instantâneas suportadas pelo Trilha.
public enum TrilhaAction: Codable, Equatable, Hashable, Sendable {
    // MARK: - Mídia
    case mediaPlayPause
    case mediaNext
    case mediaPrevious
    case mediaFastForward
    case mediaRewind

    // MARK: - Áudio e Brilho
    case volumeUp
    case volumeDown
    case volumeMute
    case brightnessUp
    case brightnessDown
    case keyboardBrightnessUp
    case keyboardBrightnessDown

    // MARK: - Sistema e Tela
    case screenSleep
    case lockScreen
    case screenshotFull
    case screenshotSelection
    case screenshotWindow

    // MARK: - Espaços e Janelas do Sistema
    case missionControl
    case appWindows
    case showDesktop
    case spotlight

    // MARK: - Edição
    case editCut
    case editCopy
    case editPaste
    case editPasteAndMatchStyle
    case editUndo
    case editRedo
    case editSelectAll
    case editFind

    // MARK: - Abas, Janelas e Navegação
    case tabNew
    case tabClose
    case tabReopenClosed
    case tabNext
    case tabPrevious
    case windowNew
    case windowClose
    case windowMinimize
    case windowToggleFullscreen
    case navigateBack
    case navigateForward
    case navigateReload

    // MARK: - Aplicativos, Arquivos e Links
    case switchApp(bundleIdentifier: String, displayName: String)
    case switchLastApp
    case openApp(bundleIdentifier: String, displayName: String)
    case openFile(path: String)
    case openFolder(path: String)
    case openURL(urlString: String)

    // MARK: - Entrada e Automação
    case keyCombo(KeyCombo)
    case typeUnicode(text: String)
    case runShortcut(name: String)

    // MARK: - Nenhuma
    case none

    public var title: String {
        switch self {
        case .mediaPlayPause: return "Reproduzir / Pausar"
        case .mediaNext: return "Próxima faixa"
        case .mediaPrevious: return "Faixa anterior"
        case .mediaFastForward: return "Avançar mídia"
        case .mediaRewind: return "Retroceder mídia"
        case .volumeUp: return "Aumentar volume"
        case .volumeDown: return "Diminuir volume"
        case .volumeMute: return "Silenciar áudio"
        case .brightnessUp: return "Aumentar brilho"
        case .brightnessDown: return "Diminuir brilho"
        case .keyboardBrightnessUp: return "Aumentar luz do teclado"
        case .keyboardBrightnessDown: return "Diminuir luz do teclado"
        case .screenSleep: return "Apagar tela"
        case .lockScreen: return "Bloquear tela"
        case .screenshotFull: return "Captura de tela cheia"
        case .screenshotSelection: return "Captura de seleção"
        case .screenshotWindow: return "Captura de janela"
        case .missionControl: return "Mission Control"
        case .appWindows: return "Janelas do app (Exposé)"
        case .showDesktop: return "Mostrar Mesa"
        case .spotlight: return "Spotlight"
        case .editCut: return "Recortar"
        case .editCopy: return "Copiar"
        case .editPaste: return "Colar"
        case .editPasteAndMatchStyle: return "Colar sem formatação"
        case .editUndo: return "Desfazer"
        case .editRedo: return "Refazer"
        case .editSelectAll: return "Selecionar tudo"
        case .editFind: return "Buscar"
        case .tabNew: return "Nova aba"
        case .tabClose: return "Fechar aba"
        case .tabReopenClosed: return "Reabrir aba fechada"
        case .tabNext: return "Próxima aba"
        case .tabPrevious: return "Aba anterior"
        case .windowNew: return "Nova janela"
        case .windowClose: return "Fechar janela"
        case .windowMinimize: return "Minimizar janela"
        case .windowToggleFullscreen: return "Tela cheia"
        case .navigateBack: return "Voltar"
        case .navigateForward: return "Avançar"
        case .navigateReload: return "Recarregar"
        case .switchApp(_, let name): return "Alternar para \(name)"
        case .switchLastApp: return "Último aplicativo"
        case .openApp(_, let name): return "Abrir \(name)"
        case .openFile(let path): return "Abrir arquivo (\(URL(fileURLWithPath: path).lastPathComponent))"
        case .openFolder(let path): return "Abrir pasta (\(URL(fileURLWithPath: path).lastPathComponent))"
        case .openURL(let url): return "Abrir link (\(url))"
        case .keyCombo(let combo): return "Atalho \(combo.displayString)"
        case .typeUnicode(let text): return "Digitar \"\(text.prefix(18))\""
        case .runShortcut(let name): return "Atalho Apple: \(name)"
        case .none: return "Sem ação"
        }
    }

    public var systemSymbolName: String {
        switch self {
        case .mediaPlayPause: return "playpause.fill"
        case .mediaNext: return "forward.end.fill"
        case .mediaPrevious: return "backward.end.fill"
        case .mediaFastForward: return "goforward.10"
        case .mediaRewind: return "gobackward.10"
        case .volumeUp: return "speaker.wave.3.fill"
        case .volumeDown: return "speaker.wave.1.fill"
        case .volumeMute: return "speaker.slash.fill"
        case .brightnessUp: return "sun.max.fill"
        case .brightnessDown: return "sun.min.fill"
        case .keyboardBrightnessUp: return "light.max"
        case .keyboardBrightnessDown: return "light.min"
        case .screenSleep: return "moon.zzz.fill"
        case .lockScreen: return "lock.fill"
        case .screenshotFull, .screenshotSelection, .screenshotWindow: return "camera.viewfinder"
        case .missionControl: return "rectangle.3.group"
        case .appWindows: return "macwindow.on.rectangle"
        case .showDesktop: return "menubar.dock.rectangle"
        case .spotlight: return "magnifyingglass"
        case .editCut: return "scissors"
        case .editCopy: return "doc.on.doc"
        case .editPaste, .editPasteAndMatchStyle: return "doc.on.clipboard"
        case .editUndo: return "arrow.uturn.backward"
        case .editRedo: return "arrow.uturn.forward"
        case .editSelectAll: return "selection.pin.in.out"
        case .editFind: return "text.magnifyingglass"
        case .tabNew: return "plus.square"
        case .tabClose: return "xmark.square"
        case .tabReopenClosed: return "arrow.counterclockwise.circle"
        case .tabNext: return "arrow.right.to.line"
        case .tabPrevious: return "arrow.left.to.line"
        case .windowNew: return "macwindow.badge.plus"
        case .windowClose: return "xmark.circle"
        case .windowMinimize: return "minus.circle"
        case .windowToggleFullscreen: return "arrow.up.left.and.arrow.down.right"
        case .navigateBack: return "chevron.left"
        case .navigateForward: return "chevron.right"
        case .navigateReload: return "arrow.clockwise"
        case .switchApp, .switchLastApp: return "app.badge.checkmark"
        case .openApp: return "app.dashed"
        case .openFile: return "doc"
        case .openFolder: return "folder"
        case .openURL: return "link"
        case .keyCombo: return "keyboard"
        case .typeUnicode: return "textformat"
        case .runShortcut: return "bolt.horizontal.circle"
        case .none: return "circle.dashed"
        }
    }

    public var supportLevel: ActionSupportLevel {
        switch self {
        case .brightnessUp, .brightnessDown:
            return .conditional
        case .keyboardBrightnessUp, .keyboardBrightnessDown:
            return .conditional
        case .mediaFastForward, .mediaRewind:
            return .conditional
        case .missionControl, .appWindows, .showDesktop, .spotlight,
             .screenshotFull, .screenshotSelection, .screenshotWindow,
             .tabNew, .tabClose, .tabReopenClosed, .tabNext, .tabPrevious,
             .windowNew, .windowClose, .windowMinimize, .windowToggleFullscreen,
             .navigateBack, .navigateForward, .navigateReload,
             .editCut, .editCopy, .editPaste, .editPasteAndMatchStyle,
             .editUndo, .editRedo, .editSelectAll, .editFind,
             .switchLastApp, .keyCombo:
            return .shortcutDependent
        case .mediaPlayPause, .mediaNext, .mediaPrevious,
             .volumeUp, .volumeDown, .volumeMute,
             .screenSleep, .lockScreen,
             .switchApp, .openApp, .openFile, .openFolder, .openURL,
             .typeUnicode, .runShortcut, .none:
            return .full
        }
    }

    public var limitationNote: String? {
        switch self {
        case .brightnessUp, .brightnessDown:
            return "Controla o brilho de telas Apple/integradas via tecla de sistema; monitores externos sem DDC/CI podem não responder."
        case .keyboardBrightnessUp, .keyboardBrightnessDown:
            return "Disponível apenas em MacBooks ou teclados com retroiluminação compatível com o macOS."
        case .mediaFastForward, .mediaRewind:
            return "O avanço/retrocesso fino depende de o reprodutor em foco aceitar eventos de mídia ou setas."
        case .runShortcut:
            return "Executa via /usr/bin/shortcuts; o atalho precisa existir no app Atalhos da conta atual."
        case .missionControl, .appWindows, .showDesktop:
            return "Depende dos atalhos padrão do Mission Control estarem habilitados em Ajustes do Sistema."
        case .lockScreen:
            return "Usa o atalho padrão ⌃⌘Q do macOS; requer permissão de Acessibilidade."
        default:
            return nil
        }
    }
}

/// Ações contínuas atribuíveis aos deslizadores das bordas (esquerda, direita, inferior).
public enum SliderAction: Codable, Equatable, Hashable, Sendable {
    case volume
    case brightness
    case keyboardIllumination
    case scrollVertical
    case scrollHorizontal
    case zoom
    case switchApps
    case switchTabs
    case switchSpaces
    case undoRedo
    case mediaSeek
    case customPair(negative: TrilhaAction, positive: TrilhaAction, label: String)
    case disabled

    public var title: String {
        switch self {
        case .volume: return "Volume"
        case .brightness: return "Brilho da tela"
        case .keyboardIllumination: return "Luz do teclado"
        case .scrollVertical: return "Rolagem vertical"
        case .scrollHorizontal: return "Rolagem horizontal"
        case .zoom: return "Zoom (+ / -)"
        case .switchApps: return "Alternar aplicativos"
        case .switchTabs: return "Alternar abas"
        case .switchSpaces: return "Alternar Spaces"
        case .undoRedo: return "Desfazer / Refazer"
        case .mediaSeek: return "Avançar / Retroceder mídia"
        case .customPair(_, _, let label): return label.isEmpty ? "Par personalizado" : label
        case .disabled: return "Desativado"
        }
    }

    public var systemSymbolName: String {
        switch self {
        case .volume: return "speaker.wave.2.fill"
        case .brightness: return "sun.max.fill"
        case .keyboardIllumination: return "light.max"
        case .scrollVertical: return "arrow.up.arrow.down"
        case .scrollHorizontal: return "arrow.left.arrow.right"
        case .zoom: return "plus.magnifyingglass"
        case .switchApps: return "square.stack.3d.up"
        case .switchTabs: return "rectangle.stack"
        case .switchSpaces: return "rectangle.split.3x1"
        case .undoRedo: return "arrow.uturn.backward.circle"
        case .mediaSeek: return "gobackward.10"
        case .customPair: return "slider.horizontal.3"
        case .disabled: return "slash.circle"
        }
    }

    public var isEnabled: Bool {
        if case .disabled = self { return false }
        return true
    }

    /// Converte um passo discreto (+1 positivo, -1 negativo) na ação equivalente quando aplicável.
    public func stepAction(positive: Bool) -> TrilhaAction? {
        switch self {
        case .volume:
            return positive ? .volumeUp : .volumeDown
        case .brightness:
            return positive ? .brightnessUp : .brightnessDown
        case .keyboardIllumination:
            return positive ? .keyboardBrightnessUp : .keyboardBrightnessDown
        case .zoom:
            return .keyCombo(KeyCombo(keyCode: positive ? 24 : 27, modifiers: [.command], keyLabel: positive ? "+" : "-"))
        case .switchApps:
            return .keyCombo(KeyCombo(keyCode: 48, modifiers: positive ? [.command] : [.command, .shift], keyLabel: "Tab"))
        case .switchTabs:
            return positive ? .tabNext : .tabPrevious
        case .switchSpaces:
            return .keyCombo(KeyCombo(keyCode: positive ? 124 : 123, modifiers: [.control], keyLabel: positive ? "→" : "←"))
        case .undoRedo:
            return positive ? .editRedo : .editUndo
        case .mediaSeek:
            return positive ? .mediaFastForward : .mediaRewind
        case .customPair(let negative, let positiveAction, _):
            return positive ? positiveAction : negative
        case .scrollVertical, .scrollHorizontal, .disabled:
            return nil
        }
    }
}

/// Códigos de tecla virtual macOS (Carbon HIToolbox) usados nos presets e atalhos.
public enum MacKeyCode {
    public static let a: UInt16 = 0
    public static let s: UInt16 = 1
    public static let d: UInt16 = 2
    public static let f: UInt16 = 3
    public static let h: UInt16 = 4
    public static let g: UInt16 = 5
    public static let z: UInt16 = 6
    public static let x: UInt16 = 7
    public static let c: UInt16 = 8
    public static let v: UInt16 = 9
    public static let b: UInt16 = 11
    public static let q: UInt16 = 12
    public static let w: UInt16 = 13
    public static let e: UInt16 = 14
    public static let r: UInt16 = 15
    public static let y: UInt16 = 16
    public static let t: UInt16 = 17
    public static let one: UInt16 = 18
    public static let two: UInt16 = 19
    public static let three: UInt16 = 20
    public static let four: UInt16 = 21
    public static let five: UInt16 = 23
    public static let equal: UInt16 = 24
    public static let minus: UInt16 = 27
    public static let zero: UInt16 = 29
    public static let rightBracket: UInt16 = 30
    public static let o: UInt16 = 31
    public static let u: UInt16 = 32
    public static let leftBracket: UInt16 = 33
    public static let i: UInt16 = 34
    public static let p: UInt16 = 35
    public static let returnKey: UInt16 = 36
    public static let l: UInt16 = 37
    public static let j: UInt16 = 38
    public static let k: UInt16 = 40
    public static let n: UInt16 = 45
    public static let m: UInt16 = 46
    public static let slash: UInt16 = 44
    public static let backslash: UInt16 = 42
    public static let comma: UInt16 = 43
    public static let period: UInt16 = 47
    public static let tab: UInt16 = 48
    public static let space: UInt16 = 49
    public static let grave: UInt16 = 50
    public static let delete: UInt16 = 51
    public static let escape: UInt16 = 53
    public static let f11: UInt16 = 103
    public static let leftArrow: UInt16 = 123
    public static let rightArrow: UInt16 = 124
    public static let downArrow: UInt16 = 125
    public static let upArrow: UInt16 = 126
}
