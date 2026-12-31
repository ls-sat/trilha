import Foundation

/// Lado físico de uma tecla modificadora no teclado macOS.
public enum ModifierSide: String, Codable, CaseIterable, Sendable, Hashable {
    case left
    case right
    case either

    public var displayName: String {
        switch self {
        case .left: return "Esquerdo"
        case .right: return "Direito"
        case .either: return "Qualquer lado"
        }
    }
}

/// Família da tecla modificadora suportada para ativar a camada do trackpad.
public enum ModifierKeyKind: String, Codable, CaseIterable, Sendable, Hashable {
    case command
    case option
    case control
    case shift
    case fn

    public var displayName: String {
        switch self {
        case .command: return "Command (⌘)"
        case .option: return "Option (⌥)"
        case .control: return "Control (⌃)"
        case .shift: return "Shift (⇧)"
        case .fn: return "Fn / Globo (🌐)"
        }
    }

    /// Indica se a tecla possui distinção física entre lado esquerdo e direito.
    public var supportsSideSelection: Bool {
        self != .fn
    }
}

/// Uma especificação individual de modificador (ex.: Command direito).
public struct ModifierKeySpec: Codable, Equatable, Hashable, Sendable, Identifiable {
    public var kind: ModifierKeyKind
    public var side: ModifierSide

    public var id: String { "\(kind.rawValue)-\(effectiveSide.rawValue)" }

    public var effectiveSide: ModifierSide {
        kind.supportsSideSelection ? side : .either
    }

    public init(kind: ModifierKeyKind, side: ModifierSide = .either) {
        self.kind = kind
        self.side = kind.supportsSideSelection ? side : .either
    }

    public var shortLabel: String {
        switch kind {
        case .command:
            switch effectiveSide {
            case .left: return "⌘ Esq."
            case .right: return "⌘ Dir."
            case .either: return "⌘"
            }
        case .option:
            switch effectiveSide {
            case .left: return "⌥ Esq."
            case .right: return "⌥ Dir."
            case .either: return "⌥"
            }
        case .control:
            switch effectiveSide {
            case .left: return "⌃ Esq."
            case .right: return "⌃ Dir."
            case .either: return "⌃"
            }
        case .shift:
            switch effectiveSide {
            case .left: return "⇧ Esq."
            case .right: return "⇧ Dir."
            case .either: return "⇧"
            }
        case .fn:
            return "Fn"
        }
    }

    public static let rightCommand = ModifierKeySpec(kind: .command, side: .right)
    public static let leftCommand = ModifierKeySpec(kind: .command, side: .left)
    public static let rightOption = ModifierKeySpec(kind: .option, side: .right)
    public static let leftOption = ModifierKeySpec(kind: .option, side: .left)
    public static let rightControl = ModifierKeySpec(kind: .control, side: .right)
    public static let leftControl = ModifierKeySpec(kind: .control, side: .left)
    public static let rightShift = ModifierKeySpec(kind: .shift, side: .right)
    public static let leftShift = ModifierKeySpec(kind: .shift, side: .left)
    public static let fnKey = ModifierKeySpec(kind: .fn, side: .either)
}

/// Estado instantâneo das teclas modificadoras físicas capturadas pelo sistema.
///
/// Usa flags independentes de lado quando disponíveis via máscaras de dispositivo
/// do Quartz (`NX_DEVICELCMDKEYMASK`, `NX_DEVICERCMDKEYMASK`, etc.).
public struct ModifierState: Equatable, Hashable, Sendable {
    public var leftCommand: Bool
    public var rightCommand: Bool
    public var leftOption: Bool
    public var rightOption: Bool
    public var leftControl: Bool
    public var rightControl: Bool
    public var leftShift: Bool
    public var rightShift: Bool
    public var fn: Bool

    public init(
        leftCommand: Bool = false,
        rightCommand: Bool = false,
        leftOption: Bool = false,
        rightOption: Bool = false,
        leftControl: Bool = false,
        rightControl: Bool = false,
        leftShift: Bool = false,
        rightShift: Bool = false,
        fn: Bool = false
    ) {
        self.leftCommand = leftCommand
        self.rightCommand = rightCommand
        self.leftOption = leftOption
        self.rightOption = rightOption
        self.leftControl = leftControl
        self.rightControl = rightControl
        self.leftShift = leftShift
        self.rightShift = rightShift
        self.fn = fn
    }

    public static let none = ModifierState()

    public var isEmpty: Bool {
        self == .none
    }

    /// Resumo legível em pt-BR dos modificadores físicos atualmente pressionados.
    public var activeSummaryPTBR: String {
        var parts: [String] = []
        if leftCommand && rightCommand {
            parts.append("⌘ Esq. + ⌘ Dir.")
        } else if leftCommand {
            parts.append("⌘ Esq.")
        } else if rightCommand {
            parts.append("⌘ Dir.")
        }
        if leftOption && rightOption {
            parts.append("⌥ Esq. + ⌥ Dir.")
        } else if leftOption {
            parts.append("⌥ Esq.")
        } else if rightOption {
            parts.append("⌥ Dir.")
        }
        if leftControl && rightControl {
            parts.append("⌃ Esq. + ⌃ Dir.")
        } else if leftControl {
            parts.append("⌃ Esq.")
        } else if rightControl {
            parts.append("⌃ Dir.")
        }
        if leftShift && rightShift {
            parts.append("⇧ Esq. + ⇧ Dir.")
        } else if leftShift {
            parts.append("⇧ Esq.")
        } else if rightShift {
            parts.append("⇧ Dir.")
        }
        if fn {
            parts.append("Fn")
        }
        return parts.isEmpty ? "Nenhum" : parts.joined(separator: " + ")
    }

    public func satisfies(_ spec: ModifierKeySpec) -> Bool {
        switch spec.kind {
        case .command:
            switch spec.effectiveSide {
            case .left: return leftCommand
            case .right: return rightCommand
            case .either: return leftCommand || rightCommand
            }
        case .option:
            switch spec.effectiveSide {
            case .left: return leftOption
            case .right: return rightOption
            case .either: return leftOption || rightOption
            }
        case .control:
            switch spec.effectiveSide {
            case .left: return leftControl
            case .right: return rightControl
            case .either: return leftControl || rightControl
            }
        case .shift:
            switch spec.effectiveSide {
            case .left: return leftShift
            case .right: return rightShift
            case .either: return leftShift || rightShift
            }
        case .fn:
            return fn
        }
    }

    /// Converte flags brutas do Quartz (`CGEventFlags.rawValue` / `NSEvent.ModifierFlags.rawValue`)
    /// preservando os bits de lado físico da IOKit (`NX_DEVICE*KEYMASK`).
    public static func fromQuartzRawFlags(_ rawFlags: UInt64) -> ModifierState {
        // Constantes públicas de IOKit/hidsystem/IOLLEvent.h:
        let deviceLControl: UInt64 = 0x0000_0001
        let deviceLShift: UInt64 = 0x0000_0002
        let deviceRShift: UInt64 = 0x0000_0004
        let deviceLCommand: UInt64 = 0x0000_0008
        let deviceRCommand: UInt64 = 0x0000_0010
        let deviceLOption: UInt64 = 0x0000_0020
        let deviceROption: UInt64 = 0x0000_0040
        let deviceRControl: UInt64 = 0x0000_2000

        let maskShift: UInt64 = 0x0002_0000
        let maskControl: UInt64 = 0x0004_0000
        let maskOption: UInt64 = 0x0008_0000
        let maskCommand: UInt64 = 0x0010_0000
        let maskSecondaryFn: UInt64 = 0x0080_0000

        var leftCmd = (rawFlags & deviceLCommand) != 0
        var rightCmd = (rawFlags & deviceRCommand) != 0
        if (rawFlags & maskCommand) != 0 && !leftCmd && !rightCmd {
            // Fallback quando o hardware/evento sintético não popula bits de lado
            leftCmd = true
            rightCmd = true
        }

        var leftOpt = (rawFlags & deviceLOption) != 0
        var rightOpt = (rawFlags & deviceROption) != 0
        if (rawFlags & maskOption) != 0 && !leftOpt && !rightOpt {
            leftOpt = true
            rightOpt = true
        }

        var leftCtrl = (rawFlags & deviceLControl) != 0
        var rightCtrl = (rawFlags & deviceRControl) != 0
        if (rawFlags & maskControl) != 0 && !leftCtrl && !rightCtrl {
            leftCtrl = true
            rightCtrl = true
        }

        var leftSh = (rawFlags & deviceLShift) != 0
        var rightSh = (rawFlags & deviceRShift) != 0
        if (rawFlags & maskShift) != 0 && !leftSh && !rightSh {
            leftSh = true
            rightSh = true
        }

        return ModifierState(
            leftCommand: leftCmd,
            rightCommand: rightCmd,
            leftOption: leftOpt,
            rightOption: rightOpt,
            leftControl: leftCtrl,
            rightControl: rightCtrl,
            leftShift: leftSh,
            rightShift: rightSh,
            fn: (rawFlags & maskSecondaryFn) != 0
        )
    }
}

/// Modo de combinação quando múltiplos modificadores estão configurados.
public enum ModifierMatchMode: String, Codable, CaseIterable, Sendable, Hashable {
    /// Qualquer um dos modificadores configurados ativa a camada (OU).
    case anyConfigured
    /// Todos os modificadores configurados precisam estar pressionados juntos (E).
    case allConfigured

    public var displayName: String {
        switch self {
        case .anyConfigured: return "Qualquer modificador selecionado"
        case .allConfigured: return "Todos os modificadores juntos"
        }
    }
}

/// Configuração de ativação por teclas modificadoras.
public struct ModifierTriggerConfig: Codable, Equatable, Hashable, Sendable {
    public var triggers: [ModifierKeySpec]
    public var matchMode: ModifierMatchMode

    /// Se verdadeiro, impede ativação caso outro modificador não configurado também esteja pressionado.
    public var requireExactModifiers: Bool

    public init(
        triggers: [ModifierKeySpec] = [.rightCommand],
        matchMode: ModifierMatchMode = .anyConfigured,
        requireExactModifiers: Bool = false
    ) {
        self.triggers = triggers.isEmpty ? [.rightCommand] : triggers
        self.matchMode = matchMode
        self.requireExactModifiers = requireExactModifiers
    }

    public static let `default` = ModifierTriggerConfig(
        triggers: [.rightCommand],
        matchMode: .anyConfigured,
        requireExactModifiers: false
    )

    public func isActive(for state: ModifierState) -> Bool {
        guard !triggers.isEmpty, !state.isEmpty else { return false }

        let matched: Bool
        switch matchMode {
        case .anyConfigured:
            matched = triggers.contains { state.satisfies($0) }
        case .allConfigured:
            matched = triggers.allSatisfy { state.satisfies($0) }
        }

        guard matched else { return false }

        if requireExactModifiers {
            let allowsLeftCommand = triggers.contains { $0.kind == .command && ($0.effectiveSide == .left || $0.effectiveSide == .either) }
            let allowsRightCommand = triggers.contains { $0.kind == .command && ($0.effectiveSide == .right || $0.effectiveSide == .either) }
            let allowsLeftOption = triggers.contains { $0.kind == .option && ($0.effectiveSide == .left || $0.effectiveSide == .either) }
            let allowsRightOption = triggers.contains { $0.kind == .option && ($0.effectiveSide == .right || $0.effectiveSide == .either) }
            let allowsLeftControl = triggers.contains { $0.kind == .control && ($0.effectiveSide == .left || $0.effectiveSide == .either) }
            let allowsRightControl = triggers.contains { $0.kind == .control && ($0.effectiveSide == .right || $0.effectiveSide == .either) }
            let allowsLeftShift = triggers.contains { $0.kind == .shift && ($0.effectiveSide == .left || $0.effectiveSide == .either) }
            let allowsRightShift = triggers.contains { $0.kind == .shift && ($0.effectiveSide == .right || $0.effectiveSide == .either) }
            let allowsFn = triggers.contains { $0.kind == .fn }

            if state.leftCommand && !allowsLeftCommand { return false }
            if state.rightCommand && !allowsRightCommand { return false }
            if state.leftOption && !allowsLeftOption { return false }
            if state.rightOption && !allowsRightOption { return false }
            if state.leftControl && !allowsLeftControl { return false }
            if state.rightControl && !allowsRightControl { return false }
            if state.leftShift && !allowsLeftShift { return false }
            if state.rightShift && !allowsRightShift { return false }
            if state.fn && !allowsFn { return false }
        }

        return true
    }

    public var summaryText: String {
        let separator = matchMode == .anyConfigured ? " ou " : " + "
        return triggers.map(\.shortLabel).joined(separator: separator)
    }
}
