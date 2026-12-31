import Foundation

/// Zona lógica atingida por um toque no trackpad normalizado (0...1).
public enum TrackpadZone: Equatable, Hashable, Sendable {
    case topRow(buttonIndex: Int)
    case leftSlider
    case rightSlider
    case bottomSlider
    case center
}

/// Faixa horizontal normalizada de um botão da fileira superior.
public struct TopButtonSlot: Equatable, Hashable, Sendable {
    public let index: Int
    public let minX: Double
    public let maxX: Double
    public var width: Double { maxX - minX }
    public var centerX: Double { (minX + maxX) * 0.5 }

    public init(index: Int, minX: Double, maxX: Double) {
        self.index = index
        self.minX = minX
        self.maxX = maxX
    }
}

/// Cálculos geométricos determinísticos para zonas do trackpad e larguras dos botões superiores.
public enum ZoneGeometry {
    /// Calcula os slots horizontais normalizados (0...1) para 1 a 8 botões superiores.
    ///
    /// Quando há até 3 botões (`<= 3`), aplica larguras ergonômicas diferenciadas:
    /// - 1 botão: pill central amplo (`0.18...0.82`)
    /// - 2 botões: dois botões amplos balanceados (`0.04...0.49` e `0.51...0.96`)
    /// - 3 botões: laterais de 30% e botão central ampliado de 40% (ideal para Anterior / Reproduzir / Próxima)
    /// - 4 a 8 botões: distribuição uniforme ocupando toda a largura (`0.0...1.0`)
    public static func topButtonSlots(count: Int) -> [TopButtonSlot] {
        let clamped = max(0, min(TrackpadLayout.maxTopButtons, count))
        guard clamped > 0 else { return [] }

        switch clamped {
        case 1:
            return [TopButtonSlot(index: 0, minX: 0.18, maxX: 0.82)]
        case 2:
            return [
                TopButtonSlot(index: 0, minX: 0.04, maxX: 0.49),
                TopButtonSlot(index: 1, minX: 0.51, maxX: 0.96)
            ]
        case 3:
            return [
                TopButtonSlot(index: 0, minX: 0.0, maxX: 0.30),
                TopButtonSlot(index: 1, minX: 0.30, maxX: 0.70),
                TopButtonSlot(index: 2, minX: 0.70, maxX: 1.0)
            ]
        default:
            let step = 1.0 / Double(clamped)
            return (0..<clamped).map { idx in
                TopButtonSlot(
                    index: idx,
                    minX: Double(idx) * step,
                    maxX: Double(idx + 1) * step
                )
            }
        }
    }

    /// Calcula os slots horizontais considerando larguras relativas personalizadas quando há até 3 botões.
    public static func topButtonSlots(for buttons: [TopRowButton]) -> [TopButtonSlot] {
        let clamped = max(0, min(TrackpadLayout.maxTopButtons, buttons.count))
        guard clamped > 0 else { return [] }
        let slice = Array(buttons.prefix(clamped))

        guard clamped <= 3, slice.contains(where: { $0.relativeWidth != nil }) else {
            return topButtonSlots(count: clamped)
        }

        if clamped == 1 {
            let raw = slice[0].relativeWidth ?? 0.64
            let width = max(0.20, min(1.0, raw.isFinite ? raw : 0.64))
            let minX = (1.0 - width) * 0.5
            return [TopButtonSlot(index: 0, minX: minX, maxX: minX + width)]
        }

        let defaults = topButtonSlots(count: clamped)
        let weights: [Double] = slice.enumerated().map { idx, btn in
            let fallback = idx < defaults.count ? defaults[idx].width : (1.0 / Double(clamped))
            let raw = btn.relativeWidth ?? fallback
            return max(0.15, min(4.0, raw.isFinite ? raw : fallback))
        }
        let total = weights.reduce(0.0, +)
        guard total > 0 else { return topButtonSlots(count: clamped) }

        var cursor = 0.0
        return weights.enumerated().map { idx, weight in
            let next = idx == clamped - 1 ? 1.0 : min(1.0, cursor + (weight / total))
            let slot = TopButtonSlot(index: idx, minX: cursor, maxX: next)
            cursor = next
            return slot
        }
    }

    /// Determina em qual botão superior um ponto horizontal `x` (0...1) recai.
    public static func topButtonIndex(atX x: Double, buttonCount: Int) -> Int? {
        guard buttonCount > 0 else { return nil }
        let slots = topButtonSlots(count: buttonCount)
        return topButtonIndex(atX: x, in: slots)
    }

    /// Determina em qual botão superior um ponto horizontal `x` (0...1) recai usando larguras personalizadas.
    public static func topButtonIndex(atX x: Double, buttons: [TopRowButton]) -> Int? {
        guard !buttons.isEmpty else { return nil }
        let slots = topButtonSlots(for: buttons)
        return topButtonIndex(atX: x, in: slots)
    }

    private static func topButtonIndex(atX x: Double, in slots: [TopButtonSlot]) -> Int? {
        guard !slots.isEmpty else { return nil }
        let clampedX = max(0.0, min(1.0, x))
        if let exact = slots.first(where: { clampedX >= $0.minX && clampedX <= $0.maxX }) {
            return exact.index
        }
        // Para 1 ou 2 botões com margens laterais ou fenda central, escolhe o slot mais próximo.
        return slots.min(by: { abs($0.centerX - clampedX) < abs($1.centerX - clampedX) })?.index
    }

    /// Classifica um ponto normalizado `(x: 0...1, y: 0...1)` na zona correspondente do layout ativo.
    ///
    /// Convenção de coordenadas (mesma do MultitouchSupport do macOS):
    /// `x = 0` esquerda, `x = 1` direita; `y = 0` base, `y = 1` topo.
    public static func classify(
        point: TrackpadPoint,
        layout: TrackpadLayout,
        settings: TrilhaSettings
    ) -> TrackpadZone {
        let x = max(0.0, min(1.0, point.x))
        let y = max(0.0, min(1.0, point.y))

        // 1. Fileira superior tem prioridade quando está ativada e há botões configurados.
        if layout.topRowEnabled && !layout.topButtons.isEmpty && y >= (1.0 - settings.topRowHeight) {
            if let idx = topButtonIndex(atX: x, buttons: layout.topButtons) {
                return .topRow(buttonIndex: idx)
            }
        }

        // 2. Deslizadores laterais (esquerda e direita) se habilitados.
        if layout.leftSlider.isEnabled && x <= settings.leftEdgeWidth {
            return .leftSlider
        }
        if layout.rightSlider.isEnabled && x >= (1.0 - settings.rightEdgeWidth) {
            return .rightSlider
        }

        // 3. Deslizador inferior opcional se habilitado.
        if layout.bottomSlider.isEnabled && y <= settings.bottomEdgeHeight {
            return .bottomSlider
        }

        // 4. Região central (cliques nativos estacionários ou traço desenhado).
        return .center
    }
}
