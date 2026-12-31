import XCTest
@testable import TrilhaCore

final class PresetsAndPersistenceTests: XCTestCase {
    func testFortyTwoOriginalPresetsAreValidAndUnique() throws {
        let presets = PresetCatalog.allPresets
        XCTAssertEqual(presets.count, 42, "O catálogo deve conter exatamente 42 presets originais.")

        let bundle = TrilhaConfigurationBundle(
            settings: .default,
            globalLayoutId: PresetCatalog.defaultGlobalID,
            layouts: presets
        )
        let codec = ConfigurationCodec()
        let encoded = try codec.encode(bundle)
        let decoded = try codec.decode(from: encoded)
        XCTAssertEqual(decoded.layouts.count, 42)
        XCTAssertEqual(decoded.globalLayoutId, PresetCatalog.defaultGlobalID)
    }

    func testLayoutResolverMatchesBundleIDAndFallsBackToGlobal() {
        let resolver = LayoutResolver()
        let layouts = PresetCatalog.allPresets

        let safari = resolver.resolve(
            frontmostBundleID: "com.apple.Safari",
            layouts: layouts,
            globalLayoutId: PresetCatalog.defaultGlobalID
        )
        XCTAssertEqual(safari.id, "preset-06-safari")

        let unknown = resolver.resolve(
            frontmostBundleID: "com.empresa.app-desconhecido",
            layouts: layouts,
            globalLayoutId: PresetCatalog.defaultGlobalID
        )
        XCTAssertEqual(unknown.id, PresetCatalog.defaultGlobalID)
    }

    func testConfigurationCodecRejectsInvalidPayloads() {
        let codec = ConfigurationCodec()

        // 1. JSON malformado
        XCTAssertThrowsError(try codec.decode(from: Data("{invalido".utf8)))

        // 2. Mais de 8 botões superiores
        var badLayout = PresetCatalog.defaultGlobalLayout
        badLayout.topButtons = (0..<9).map { TopRowButton(id: "b\($0)", label: "B\($0)", action: .spotlight) }
        let badBundle = TrilhaConfigurationBundle(
            settings: .default,
            globalLayoutId: badLayout.id,
            layouts: [badLayout]
        )
        XCTAssertThrowsError(try codec.validate(badBundle)) { error in
            guard case ConfigurationValidationError.invalidTopButtonCount = error else {
                return XCTFail("Erro inesperado: \(error)")
            }
        }

        // 3. GlobalLayoutId inexistente
        let missingGlobal = TrilhaConfigurationBundle(
            settings: .default,
            globalLayoutId: "id-que-nao-existe",
            layouts: [PresetCatalog.defaultGlobalLayout]
        )
        XCTAssertThrowsError(try codec.validate(missingGlobal)) { error in
            guard case ConfigurationValidationError.missingGlobalLayout = error else {
                return XCTFail("Erro inesperado: \(error)")
            }
        }
    }

    func testLegacyJSONWithoutNewOptionalFieldsDecodesWithDefaults() throws {
        let codec = ConfigurationCodec()
        let baseBundle = TrilhaConfigurationBundle(
            settings: .default,
            globalLayoutId: PresetCatalog.defaultGlobalID,
            layouts: [PresetCatalog.defaultGlobalLayout]
        )
        let data = try codec.encode(baseBundle)
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        var layouts = try XCTUnwrap(json["layouts"] as? [[String: Any]])
        layouts[0].removeValue(forKey: "topRowEnabled")
        layouts[0].removeValue(forKey: "centerGesturesEnabled")
        json["layouts"] = layouts
        let legacyData = try JSONSerialization.data(withJSONObject: json)

        let decoded = try codec.decode(from: legacyData)
        let layout = try XCTUnwrap(decoded.layouts.first)
        XCTAssertTrue(layout.topRowEnabled)
        XCTAssertTrue(layout.centerGesturesEnabled)
        XCTAssertNil(layout.topButtons.first?.relativeWidth)
    }
}
