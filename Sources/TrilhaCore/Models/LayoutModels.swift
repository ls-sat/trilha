import Foundation

/// Ponto normalizado no trackpad (0.0...1.0 em X da esquerda para direita e Y de baixo para cima).
public struct TrackpadPoint: Codable, Equatable, Hashable, Sendable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }

    public func distance(to other: TrackpadPoint) -> Double {
        let dx = x - other.x
        let dy = y - other.y
        return (dx * dx + dy * dy).squareRoot()
    }
}

/// Modo de apresentação do overlay flutuante.
public enum OverlayMode: String, Codable, CaseIterable, Sendable {
    case compact
    case full
    case off

    public var displayName: String {
        switch self {
        case .compact: return "Compacto"
        case .full: return "Completo"
        case .off: return "Desativado"
        }
    }
}

/// Posicionamento do overlay na tela.
public enum OverlayPlacement: String, Codable, CaseIterable, Sendable {
    case pointer
    case bottom

    public var displayName: String {
        switch self {
        case .pointer: return "Próximo ao ponteiro"
        case .bottom: return "Base da tela"
        }
    }
}

/// Borda associada a um deslizador contínuo.
public enum SliderEdge: String, Codable, CaseIterable, Sendable, Hashable {
    case left
    case right
    case bottom

    public var displayName: String {
        switch self {
        case .left: return "Borda esquerda"
        case .right: return "Borda direita"
        case .bottom: return "Borda inferior"
        }
    }

    public var isVertical: Bool {
        self == .left || self == .right
    }
}

/// Configuração de um deslizador individual.
public struct SliderConfig: Codable, Equatable, Hashable, Sendable {
    public var action: SliderAction
    /// Passo normalizado necessário para disparar um incremento (ex.: 0.06 = ~16 passos na altura).
    public var stepDistance: Double
    /// Inverte a direção do movimento.
    public var inverted: Bool

    public init(
        action: SliderAction,
        stepDistance: Double = 0.065,
        inverted: Bool = false
    ) {
        self.action = action
        self.stepDistance = max(0.02, min(0.30, stepDistance))
        self.inverted = inverted
    }

    public var isEnabled: Bool {
        action.isEnabled
    }

    public static let defaultLeft = SliderConfig(action: .brightness, stepDistance: 0.065)
    public static let defaultRight = SliderConfig(action: .volume, stepDistance: 0.065)
    public static let defaultBottom = SliderConfig(action: .disabled, stepDistance: 0.08)
}

/// Botão configurável na fileira superior (1 a 8 botões).
public struct TopRowButton: Codable, Equatable, Hashable, Sendable, Identifiable {
    public var id: String
    public var label: String
    public var symbolName: String
    public var action: TrilhaAction
    /// Largura relativa opcional aplicada quando a fileira possui até 3 botões.
    public var relativeWidth: Double?

    public init(
        id: String = UUID().uuidString,
        label: String,
        symbolName: String? = nil,
        action: TrilhaAction,
        relativeWidth: Double? = nil
    ) {
        self.id = id
        self.label = label
        self.symbolName = symbolName ?? action.systemSymbolName
        self.action = action
        self.relativeWidth = relativeWidth
    }

    public static let defaultButtons: [TopRowButton] = [
        TopRowButton(id: "btn-prev", label: "Anterior", symbolName: "backward.end.fill", action: .mediaPrevious),
        TopRowButton(id: "btn-play", label: "Reproduzir", symbolName: "playpause.fill", action: .mediaPlayPause),
        TopRowButton(id: "btn-next", label: "Próxima", symbolName: "forward.end.fill", action: .mediaNext)
    ]
}

/// Um traço de exemplo normalizado usado no reconhecimento de formas no centro.
public struct StrokeExample: Codable, Equatable, Hashable, Sendable, Identifiable {
    public var id: String
    public var points: [TrackpadPoint]
    public var createdAt: Date

    public init(id: String = UUID().uuidString, points: [TrackpadPoint], createdAt: Date = Date()) {
        self.id = id
        self.points = points
        self.createdAt = createdAt
    }
}

/// Forma desenhada de traço único treinada com no mínimo 3 exemplos (e suporte a exemplos extras).
public struct DrawnGestureTemplate: Codable, Equatable, Hashable, Sendable, Identifiable {
    public var id: String
    public var name: String
    public var action: TrilhaAction
    public var examples: [StrokeExample]
    public var isEnabled: Bool

    public init(
        id: String = UUID().uuidString,
        name: String,
        action: TrilhaAction,
        examples: [StrokeExample],
        isEnabled: Bool = true
    ) {
        self.id = id
        self.name = name
        self.action = action
        self.examples = examples
        self.isEnabled = isEnabled
    }
}

/// Configuração completa de um layout (global ou específico por Bundle ID).
public struct TrackpadLayout: Codable, Equatable, Hashable, Sendable, Identifiable {
    public static let maxTopButtons = 8
    public static let minTopButtons = 1

    public var id: String
    public var name: String
    public var category: String
    public var description: String
    /// `nil` representa o layout global (fallback). Um valor como `"com.apple.Safari"` vincula ao app.
    public var bundleIdentifier: String?
    public var appDisplayName: String?
    public var leftSlider: SliderConfig
    public var rightSlider: SliderConfig
    public var bottomSlider: SliderConfig
    public var topRowEnabled: Bool
    public var topButtons: [TopRowButton]
    public var centerGesturesEnabled: Bool
    public var gestures: [DrawnGestureTemplate]
    public var isBuiltInPreset: Bool

    public init(
        id: String = UUID().uuidString,
        name: String,
        category: String = "Geral",
        description: String = "",
        bundleIdentifier: String? = nil,
        appDisplayName: String? = nil,
        leftSlider: SliderConfig = .defaultLeft,
        rightSlider: SliderConfig = .defaultRight,
        bottomSlider: SliderConfig = .defaultBottom,
        topRowEnabled: Bool = true,
        topButtons: [TopRowButton] = TopRowButton.defaultButtons,
        centerGesturesEnabled: Bool = true,
        gestures: [DrawnGestureTemplate] = [],
        isBuiltInPreset: Bool = false
    ) {
        self.id = id
        self.name = name
        self.category = category
        self.description = description
        self.bundleIdentifier = bundleIdentifier
        self.appDisplayName = appDisplayName
        self.leftSlider = leftSlider
        self.rightSlider = rightSlider
        self.bottomSlider = bottomSlider
        self.topRowEnabled = topRowEnabled
        self.topButtons = topButtons
        self.centerGesturesEnabled = centerGesturesEnabled
        self.gestures = gestures
        self.isBuiltInPreset = isBuiltInPreset
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case name
        case category
        case description
        case bundleIdentifier
        case appDisplayName
        case leftSlider
        case rightSlider
        case bottomSlider
        case topRowEnabled
        case topButtons
        case centerGesturesEnabled
        case gestures
        case isBuiltInPreset
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(String.self, forKey: .id)
        self.name = try container.decode(String.self, forKey: .name)
        self.category = try container.decodeIfPresent(String.self, forKey: .category) ?? "Geral"
        self.description = try container.decodeIfPresent(String.self, forKey: .description) ?? ""
        self.bundleIdentifier = try container.decodeIfPresent(String.self, forKey: .bundleIdentifier)
        self.appDisplayName = try container.decodeIfPresent(String.self, forKey: .appDisplayName)
        self.leftSlider = try container.decode(SliderConfig.self, forKey: .leftSlider)
        self.rightSlider = try container.decode(SliderConfig.self, forKey: .rightSlider)
        self.bottomSlider = try container.decode(SliderConfig.self, forKey: .bottomSlider)
        self.topRowEnabled = try container.decodeIfPresent(Bool.self, forKey: .topRowEnabled) ?? true
        self.topButtons = try container.decode([TopRowButton].self, forKey: .topButtons)
        self.centerGesturesEnabled = try container.decodeIfPresent(Bool.self, forKey: .centerGesturesEnabled) ?? true
        self.gestures = try container.decode([DrawnGestureTemplate].self, forKey: .gestures)
        self.isBuiltInPreset = try container.decodeIfPresent(Bool.self, forKey: .isBuiltInPreset) ?? false
    }

    public var isGlobalFallback: Bool {
        bundleIdentifier == nil || bundleIdentifier?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == true
    }

    public func sliderConfig(for edge: SliderEdge) -> SliderConfig {
        switch edge {
        case .left: return leftSlider
        case .right: return rightSlider
        case .bottom: return bottomSlider
        }
    }
}

/// Preferências globais do aplicativo Trilha.
public struct TrilhaSettings: Codable, Equatable, Hashable, Sendable {
    public var modifierConfig: ModifierTriggerConfig
    public var overlayMode: OverlayMode
    public var overlayPlacement: OverlayPlacement
    public var hapticsEnabled: Bool
    public var launchAtLogin: Bool
    public var leftEdgeWidth: Double
    public var rightEdgeWidth: Double
    public var bottomEdgeHeight: Double
    public var topRowHeight: Double
    /// Distância mínima normalizada para sair de um clique estacionário no centro e iniciar traço.
    public var centerDragThreshold: Double
    /// Pontuação mínima (0...1) para aceitar um traço desenhado.
    public var strokeMatchThreshold: Double

    public init(
        modifierConfig: ModifierTriggerConfig = .default,
        overlayMode: OverlayMode = .compact,
        overlayPlacement: OverlayPlacement = .pointer,
        hapticsEnabled: Bool = true,
        launchAtLogin: Bool = false,
        leftEdgeWidth: Double = 0.14,
        rightEdgeWidth: Double = 0.14,
        bottomEdgeHeight: Double = 0.14,
        topRowHeight: Double = 0.18,
        centerDragThreshold: Double = 0.045,
        strokeMatchThreshold: Double = 0.78
    ) {
        self.modifierConfig = modifierConfig
        self.overlayMode = overlayMode
        self.overlayPlacement = overlayPlacement
        self.hapticsEnabled = hapticsEnabled
        self.launchAtLogin = launchAtLogin
        self.leftEdgeWidth = leftEdgeWidth
        self.rightEdgeWidth = rightEdgeWidth
        self.bottomEdgeHeight = bottomEdgeHeight
        self.topRowHeight = topRowHeight
        self.centerDragThreshold = centerDragThreshold
        self.strokeMatchThreshold = strokeMatchThreshold
    }

    public static let `default` = TrilhaSettings()
}

/// Pacote exportável/importável em JSON com versionamento de esquema.
public struct TrilhaConfigurationBundle: Codable, Equatable, Sendable {
    public static let currentSchemaVersion = 1

    public var schemaVersion: Int
    public var exportedAt: Date
    public var settings: TrilhaSettings
    public var globalLayoutId: String
    public var layouts: [TrackpadLayout]

    public init(
        schemaVersion: Int = TrilhaConfigurationBundle.currentSchemaVersion,
        exportedAt: Date = Date(),
        settings: TrilhaSettings = .default,
        globalLayoutId: String,
        layouts: [TrackpadLayout]
    ) {
        self.schemaVersion = schemaVersion
        self.exportedAt = exportedAt
        self.settings = settings
        self.globalLayoutId = globalLayoutId
        self.layouts = layouts
    }
}
