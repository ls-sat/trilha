import Foundation
import TrilhaCore

/// Persistência local em `~/Library/Application Support/Trilha/config.json`.
public final class AppPersistence {
    private let fileManager: FileManager
    private let codec: ConfigurationCodec
    public let configURL: URL

    public init(fileManager: FileManager = .default, codec: ConfigurationCodec = ConfigurationCodec()) {
        self.fileManager = fileManager
        self.codec = codec
        let appSupport = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support", isDirectory: true)
        let dir = appSupport.appendingPathComponent("Trilha", isDirectory: true)
        self.configURL = dir.appendingPathComponent("config.json")
    }

    public func loadOrSeedDefault() -> TrilhaConfigurationBundle {
        if let data = try? Data(contentsOf: configURL),
           let decoded = try? codec.decode(from: data) {
            return decoded
        }

        let seeded = TrilhaConfigurationBundle(
            settings: .default,
            globalLayoutId: PresetCatalog.defaultGlobalID,
            layouts: PresetCatalog.allPresets
        )
        try? save(seeded)
        return seeded
    }

    public func save(_ bundle: TrilhaConfigurationBundle) throws {
        let dir = configURL.deletingLastPathComponent()
        if !fileManager.fileExists(atPath: dir.path) {
            try fileManager.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        let data = try codec.encode(bundle)
        try data.write(to: configURL, options: [.atomic])
    }

    public func exportJSON(bundle: TrilhaConfigurationBundle) throws -> Data {
        try codec.encode(bundle)
    }

    public func importJSON(from data: Data) throws -> TrilhaConfigurationBundle {
        let validated = try codec.decode(from: data)
        try save(validated)
        return validated
    }
}
