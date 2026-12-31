import Foundation

/// Resolve qual layout deve ficar ativo a partir do `bundleIdentifier` do aplicativo em foco,
/// aplicando sempre o layout global como fallback seguro.
public struct LayoutResolver: Sendable {
    public init() {}

    public func resolve(
        frontmostBundleID: String?,
        layouts: [TrackpadLayout],
        globalLayoutId: String
    ) -> TrackpadLayout {
        if let bundle = frontmostBundleID?.trimmingCharacters(in: .whitespacesAndNewlines),
           !bundle.isEmpty,
           let matched = layouts.first(where: {
               $0.bundleIdentifier?.caseInsensitiveCompare(bundle) == .orderedSame
           }) {
            return matched
        }

        if let explicitGlobal = layouts.first(where: { $0.id == globalLayoutId }) {
            return explicitGlobal
        }

        if let firstGlobal = layouts.first(where: { $0.isGlobalFallback }) {
            return firstGlobal
        }

        return layouts.first ?? PresetCatalog.defaultGlobalLayout
    }
}
