import Foundation

/// Erros detalhados de validação ao importar ou exportar configurações JSON do Trilha.
public enum ConfigurationValidationError: Error, Equatable, LocalizedError, Sendable {
    case invalidJSON(String)
    case unsupportedSchemaVersion(found: Int, supported: Int)
    case emptyLayouts
    case duplicateLayoutID(String)
    case emptyLayoutName(layoutID: String)
    case invalidTopButtonCount(layoutName: String, count: Int)
    case duplicateButtonID(layoutName: String, buttonID: String)
    case invalidGestureTemplate(layoutName: String, gestureName: String, reason: String)
    case missingGlobalLayout(globalLayoutId: String)
    case invalidEdgeGeometry(String)
    case emptyModifierTriggers

    public var errorDescription: String? {
        switch self {
        case .invalidJSON(let detail):
            return "JSON inválido ou corrompido: \(detail)"
        case .unsupportedSchemaVersion(let found, let supported):
            return "Versão de esquema não suportada (\(found)). Esta versão do Trilha suporta até a versão \(supported)."
        case .emptyLayouts:
            return "O arquivo de configuração não contém nenhum layout."
        case .duplicateLayoutID(let id):
            return "ID de layout duplicado encontrado: \(id)."
        case .emptyLayoutName(let id):
            return "O layout '\(id)' está sem nome."
        case .invalidTopButtonCount(let name, let count):
            return "O layout '\(name)' possui \(count) botões superiores (permitido: \(TrackpadLayout.minTopButtons) a \(TrackpadLayout.maxTopButtons))."
        case .duplicateButtonID(let name, let btnID):
            return "O layout '\(name)' contém ID de botão duplicado: \(btnID)."
        case .invalidGestureTemplate(let layoutName, let gestureName, let reason):
            return "Forma '\(gestureName)' no layout '\(layoutName)' é inválida: \(reason)."
        case .missingGlobalLayout(let globalID):
            return "O layout global referenciado ('\(globalID)') não existe na lista de layouts."
        case .invalidEdgeGeometry(let reason):
            return "Geometria de bordas inválida: \(reason)."
        case .emptyModifierTriggers:
            return "Pelo menos uma tecla modificadora precisa estar configurada."
        }
    }
}

/// Codificador/decodificador JSON com validação estrita de esquema e integridade.
public struct ConfigurationCodec: Sendable {
    public init() {}

    public func encode(_ bundle: TrilhaConfigurationBundle) throws -> Data {
        try validate(bundle)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(bundle)
    }

    public func decode(from data: Data) throws -> TrilhaConfigurationBundle {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let bundle: TrilhaConfigurationBundle
        do {
            bundle = try decoder.decode(TrilhaConfigurationBundle.self, from: data)
        } catch {
            throw ConfigurationValidationError.invalidJSON(error.localizedDescription)
        }
        try validate(bundle)
        return bundle
    }

    public func validate(_ bundle: TrilhaConfigurationBundle) throws {
        guard bundle.schemaVersion >= 1 && bundle.schemaVersion <= TrilhaConfigurationBundle.currentSchemaVersion else {
            throw ConfigurationValidationError.unsupportedSchemaVersion(
                found: bundle.schemaVersion,
                supported: TrilhaConfigurationBundle.currentSchemaVersion
            )
        }

        guard !bundle.settings.modifierConfig.triggers.isEmpty else {
            throw ConfigurationValidationError.emptyModifierTriggers
        }

        let s = bundle.settings
        if s.leftEdgeWidth < 0.05 || s.leftEdgeWidth > 0.35 ||
           s.rightEdgeWidth < 0.05 || s.rightEdgeWidth > 0.35 ||
           s.bottomEdgeHeight < 0.05 || s.bottomEdgeHeight > 0.35 ||
           s.topRowHeight < 0.08 || s.topRowHeight > 0.35 {
            throw ConfigurationValidationError.invalidEdgeGeometry(
                "As dimensões de borda devem estar entre 5% e 35% da superfície."
            )
        }
        if (s.leftEdgeWidth + s.rightEdgeWidth) >= 0.70 {
            throw ConfigurationValidationError.invalidEdgeGeometry(
                "As bordas esquerda e direita juntas não podem ocupar 70% ou mais do trackpad."
            )
        }

        guard !bundle.layouts.isEmpty else {
            throw ConfigurationValidationError.emptyLayouts
        }

        var seenLayoutIDs = Set<String>()
        for layout in bundle.layouts {
            if !seenLayoutIDs.insert(layout.id).inserted {
                throw ConfigurationValidationError.duplicateLayoutID(layout.id)
            }
            if layout.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                throw ConfigurationValidationError.emptyLayoutName(layoutID: layout.id)
            }
            if layout.topButtons.count > TrackpadLayout.maxTopButtons ||
               (layout.topRowEnabled && layout.topButtons.count < TrackpadLayout.minTopButtons) {
                throw ConfigurationValidationError.invalidTopButtonCount(
                    layoutName: layout.name,
                    count: layout.topButtons.count
                )
            }
            var seenButtonIDs = Set<String>()
            for btn in layout.topButtons {
                if !seenButtonIDs.insert(btn.id).inserted {
                    throw ConfigurationValidationError.duplicateButtonID(layoutName: layout.name, buttonID: btn.id)
                }
            }
            for gesture in layout.gestures {
                if gesture.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    throw ConfigurationValidationError.invalidGestureTemplate(
                        layoutName: layout.name,
                        gestureName: "(sem nome)",
                        reason: "nome vazio"
                    )
                }
                if gesture.examples.count < StrokeRecognizer.minimumTrainingExamples {
                    throw ConfigurationValidationError.invalidGestureTemplate(
                        layoutName: layout.name,
                        gestureName: gesture.name,
                        reason: "exige no mínimo \(StrokeRecognizer.minimumTrainingExamples) exemplos"
                    )
                }
            }
        }

        guard seenLayoutIDs.contains(bundle.globalLayoutId) else {
            throw ConfigurationValidationError.missingGlobalLayout(globalLayoutId: bundle.globalLayoutId)
        }
    }
}
