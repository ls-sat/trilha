import AppKit
import SwiftUI
import TrilhaCore

/// Painel flutuante não-ativável (`NSPanel`) que exibe o HUD do Trilha no modo compacto ou completo,
/// posicionado próximo ao ponteiro ou na base da tela, sem roubar foco do aplicativo atual.
@MainActor
public final class OverlayWindowController {
    private var panel: NSPanel?
    private let hostingController = NSHostingController(rootView: OverlayHUDView(
        layout: PresetCatalog.defaultGlobalLayout,
        state: .idle,
        mode: .compact,
        feedback: nil
    ))

    public init() {}

    public func show(
        layout: TrackpadLayout,
        state: TrilhaInteractionState,
        settings: TrilhaSettings,
        feedback: String?
    ) {
        guard settings.overlayMode != .off else {
            hide()
            return
        }

        let targetSize = sizeForMode(settings.overlayMode)
        let panel = ensurePanel(size: targetSize)
        hostingController.rootView = OverlayHUDView(
            layout: layout,
            state: state,
            mode: settings.overlayMode,
            feedback: feedback
        )
        panel.setContentSize(targetSize)
        reposition(panel: panel, placement: settings.overlayPlacement, size: targetSize)
        panel.orderFrontRegardless()
    }

    public func update(
        layout: TrackpadLayout,
        state: TrilhaInteractionState,
        settings: TrilhaSettings,
        feedback: String?
    ) {
        guard settings.overlayMode != .off, state.isOverlayActive else {
            hide()
            return
        }
        show(layout: layout, state: state, settings: settings, feedback: feedback)
    }

    public func hide() {
        panel?.orderOut(nil)
    }

    private func ensurePanel(size: NSSize) -> NSPanel {
        if let existing = panel {
            return existing
        }

        let newPanel = NSPanel(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        newPanel.level = .floating
        newPanel.backgroundColor = .clear
        newPanel.isOpaque = false
        newPanel.hasShadow = true
        newPanel.ignoresMouseEvents = true
        newPanel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        newPanel.contentViewController = hostingController
        self.panel = newPanel
        return newPanel
    }

    private func sizeForMode(_ mode: OverlayMode) -> NSSize {
        switch mode {
        case .compact:
            return NSSize(width: 280, height: 94)
        case .full:
            return NSSize(width: 390, height: 245)
        case .off:
            return .zero
        }
    }

    private func reposition(panel: NSPanel, placement: OverlayPlacement, size: NSSize) {
        let mouseLocation = NSEvent.mouseLocation
        let screen = NSScreen.screens.first(where: { NSMouseInRect(mouseLocation, $0.frame, false) }) ?? NSScreen.main
        let visibleFrame = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)

        var origin: NSPoint
        switch placement {
        case .pointer:
            origin = NSPoint(
                x: mouseLocation.x - size.width * 0.5,
                y: mouseLocation.y + 24
            )
        case .bottom:
            origin = NSPoint(
                x: visibleFrame.midX - size.width * 0.5,
                y: visibleFrame.minY + 34
            )
        }

        // Mantém o HUD sempre dentro dos limites visíveis da tela.
        origin.x = max(visibleFrame.minX + 12, min(visibleFrame.maxX - size.width - 12, origin.x))
        origin.y = max(visibleFrame.minY + 12, min(visibleFrame.maxY - size.height - 12, origin.y))
        panel.setFrameOrigin(origin)
    }
}

/// Visual SwiftUI do overlay flutuante (identidade visual própria do Trilha: ardósia, esmeralda e âmbar).
private struct OverlayHUDView: View {
    let layout: TrackpadLayout
    let state: TrilhaInteractionState
    let mode: OverlayMode
    let feedback: String?

    var body: some View {
        Group {
            if mode == .compact {
                compactBody
            } else {
                fullBody
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color(red: 0.09, green: 0.11, blue: 0.13).opacity(0.92))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(Color(red: 0.20, green: 0.78, blue: 0.58).opacity(0.45), lineWidth: 1)
                )
        )
        .foregroundStyle(.white)
    }

    private var compactBody: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Circle()
                    .fill(state.shouldSuppressPointerAndClicks ? Color.orange : Color.mint)
                    .frame(width: 8, height: 8)
                Text(layout.name)
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(1)
                Spacer()
                Text("TRILHA")
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundStyle(.mint.opacity(0.85))
            }

            Text(feedback ?? state.statusLabelPTBR)
                .font(.system(size: 11.5))
                .foregroundStyle(.white.opacity(0.85))
                .lineLimit(1)

            HStack(spacing: 8) {
                if layout.leftSlider.isEnabled {
                    Label(layout.leftSlider.action.title, systemImage: layout.leftSlider.action.systemSymbolName)
                        .font(.system(size: 10))
                        .foregroundStyle(.white.opacity(0.7))
                        .lineLimit(1)
                }
                Spacer()
                if layout.rightSlider.isEnabled {
                    Label(layout.rightSlider.action.title, systemImage: layout.rightSlider.action.systemSymbolName)
                        .font(.system(size: 10))
                        .foregroundStyle(.white.opacity(0.7))
                        .lineLimit(1)
                }
            }
        }
        .padding(12)
    }

    private var fullBody: some View {
        VStack(spacing: 8) {
            HStack {
                Text(layout.name)
                    .font(.system(size: 13, weight: .semibold))
                Spacer()
                Text(feedback ?? state.statusLabelPTBR)
                    .font(.system(size: 11))
                    .foregroundStyle(.mint)
                    .lineLimit(1)
            }

            // Fileira superior de botões (1..8) com larguras proporcionais
            if layout.topRowEnabled && !layout.topButtons.isEmpty {
                let slots = ZoneGeometry.topButtonSlots(for: layout.topButtons)
                GeometryReader { geo in
                    ZStack(alignment: .topLeading) {
                        ForEach(Array(layout.topButtons.enumerated()), id: \.element.id) { idx, button in
                            if idx < slots.count {
                                let slot = slots[idx]
                                let isHighlighted: Bool = {
                                    if case .topButtonActive(_, _, let activeIdx, _) = state {
                                        return activeIdx == idx
                                    }
                                    return false
                                }()
                                VStack(spacing: 2) {
                                    Image(systemName: button.symbolName)
                                        .font(.system(size: 11, weight: .semibold))
                                    Text(button.label)
                                        .font(.system(size: 9.5))
                                        .lineLimit(1)
                                }
                                .frame(width: max(20, geo.size.width * slot.width - 4), height: 36)
                                .background(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(isHighlighted ? Color.mint.opacity(0.35) : Color.white.opacity(0.08))
                                )
                                .offset(x: geo.size.width * slot.minX + 2, y: 0)
                            }
                        }
                    }
                }
                .frame(height: 36)
            }

            // Área principal: borda esquerda + centro + borda direita
            HStack(spacing: 6) {
                edgePill(
                    title: layout.leftSlider.action.title,
                    symbol: layout.leftSlider.action.systemSymbolName,
                    enabled: layout.leftSlider.isEnabled,
                    active: isSliderActive(.left)
                )
                .frame(width: 58)

                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.white.opacity(0.05))
                    VStack(spacing: 4) {
                        Image(systemName: "scribble.variable")
                            .font(.system(size: 18))
                            .foregroundStyle(.mint.opacity(0.8))
                        Text(
                            !layout.centerGesturesEnabled
                                ? "Centro (uso normal)"
                                : (layout.gestures.isEmpty ? "Centro (clique nativo)" : "\(layout.gestures.count) forma(s) treinada(s)")
                        )
                            .font(.system(size: 10.5))
                            .foregroundStyle(.white.opacity(0.75))
                    }
                }

                edgePill(
                    title: layout.rightSlider.action.title,
                    symbol: layout.rightSlider.action.systemSymbolName,
                    enabled: layout.rightSlider.isEnabled,
                    active: isSliderActive(.right)
                )
                .frame(width: 58)
            }
            .frame(height: 112)

            if layout.bottomSlider.isEnabled {
                HStack {
                    Image(systemName: layout.bottomSlider.action.systemSymbolName)
                    Text(layout.bottomSlider.action.title)
                }
                .font(.system(size: 10.5, weight: .medium))
                .frame(maxWidth: .infinity)
                .frame(height: 24)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(isSliderActive(.bottom) ? Color.orange.opacity(0.38) : Color.white.opacity(0.08))
                )
            }
        }
        .padding(12)
    }

    private func isSliderActive(_ edge: SliderEdge) -> Bool {
        if case .sliderActive(_, _, let activeEdge, _, _, _) = state {
            return activeEdge == edge
        }
        return false
    }

    private func edgePill(title: String, symbol: String, enabled: Bool, active: Bool) -> some View {
        VStack(spacing: 4) {
            Image(systemName: symbol)
                .font(.system(size: 12))
            Text(title)
                .font(.system(size: 9))
                .multilineTextAlignment(.center)
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(4)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(active ? Color.orange.opacity(0.38) : Color.white.opacity(enabled ? 0.09 : 0.03))
        )
        .opacity(enabled ? 1.0 : 0.35)
    }
}
