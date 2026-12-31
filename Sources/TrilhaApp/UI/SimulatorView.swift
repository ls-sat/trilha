import SwiftUI
import TrilhaCore

/// Simulador interativo acionado pelo ponteiro, conectado diretamente à `TrilhaStateMachine` real.
/// Permite testar com segurança sliders, botões superiores, traços desenhados, cliques nativos no centro
/// e passagem de 2 dedos sem precisar de trackpad físico ou permissão de Acessibilidade.
@MainActor
public struct SimulatorView: View {
    @ObservedObject var controller: TrilhaAppController
    @State private var modifierLocked: Bool = true
    @State private var isPointerDown: Bool = false
    @State private var currentPoint: TrackpadPoint?
    @State private var activeTouchID: Int = 100

    public init(controller: TrilhaAppController) {
        self.controller = controller
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            headerControls

            HStack(alignment: .top, spacing: 16) {
                trackpadSurface
                    .frame(minWidth: 420, minHeight: 300)

                VStack(alignment: .leading, spacing: 10) {
                    statusCard
                    logCard
                }
                .frame(width: 290)
            }
        }
        .padding(20)
        .onAppear {
            if modifierLocked {
                applySimulatedModifier(true)
            }
        }
        .onDisappear {
            applySimulatedModifier(false)
        }
    }

    private var headerControls: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Simulador Interativo de Trackpad")
                    .font(.title2.bold())
                Text("Arraste com o ponteiro sobre as bordas, botões superiores ou desenhe uma forma no centro.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()

            Toggle("Modo Seguro (sem disparar no macOS)", isOn: $controller.simulatorDryRun)
                .toggleStyle(.switch)
                .font(.caption)
        }
    }

    private var trackpadSurface: some View {
        VStack(spacing: 10) {
            HStack {
                Toggle("Simular modificador pressionado (\(controller.settings.modifierConfig.summaryText))", isOn: $modifierLocked)
                    .onChange(of: modifierLocked) { _, newValue in
                        applySimulatedModifier(newValue)
                    }

                Spacer()

                Button("Simular 2 dedos (Fail-Open)") {
                    simulateTwoFingerPassThrough()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Button("Reset") {
                    controller.emergencyFailOpenReset(reason: "Reset manual no Simulador")
                    if modifierLocked {
                        applySimulatedModifier(true)
                    }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }

            GeometryReader { geo in
                let size = geo.size
                ZStack {
                    // Fundo da superfície do trackpad
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(Color(red: 0.11, green: 0.13, blue: 0.16))
                        .overlay(
                            RoundedRectangle(cornerRadius: 20, style: .continuous)
                                .strokeBorder(
                                    controller.interactionState.shouldSuppressPointerAndClicks ? Color.orange : Color.mint.opacity(0.6),
                                    lineWidth: 2
                                )
                        )

                    // Regiões visuais proporcionais às configurações reais
                    zonesOverlay(in: size)

                    // Traço desenhado em tempo real
                    if controller.simulatorStrokePreview.count >= 2 {
                        Path { path in
                            for (idx, pt) in controller.simulatorStrokePreview.enumerated() {
                                let cg = toViewPoint(pt, in: size)
                                if idx == 0 { path.move(to: cg) } else { path.addLine(to: cg) }
                            }
                        }
                        .stroke(Color.mint, style: StrokeStyle(lineWidth: 3.5, lineCap: .round, lineJoin: .round))
                    }

                    // Indicador do dedo simulado
                    if let pt = currentPoint, isPointerDown {
                        let cg = toViewPoint(pt, in: size)
                        Circle()
                            .fill(Color.orange.opacity(0.85))
                            .frame(width: 20, height: 20)
                            .position(cg)
                    }
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            let norm = toNormalizedPoint(value.location, in: size)
                            if !isPointerDown {
                                isPointerDown = true
                                activeTouchID += 1
                            }
                            currentPoint = norm
                            let frame = TouchFrame(
                                deviceID: "simulator",
                                timestamp: Date().timeIntervalSinceReferenceDate,
                                touches: [TouchSample(id: activeTouchID, point: norm, isTouching: true)]
                            )
                            controller.processInput(.touchFrame(frame), dryRun: controller.simulatorDryRun, fromSimulator: true)
                        }
                        .onEnded { _ in
                            isPointerDown = false
                            currentPoint = nil
                            let frame = TouchFrame(
                                deviceID: "simulator",
                                timestamp: Date().timeIntervalSinceReferenceDate,
                                touches: []
                            )
                            controller.processInput(.touchFrame(frame), dryRun: controller.simulatorDryRun, fromSimulator: true)
                        }
                )
            }
            .aspectRatio(1.45, contentMode: .fit)
        }
    }

    private func zonesOverlay(in size: CGSize) -> some View {
        let layout = controller.activeLayout
        let s = controller.settings
        let hasTopRow = layout.topRowEnabled && !layout.topButtons.isEmpty
        let topH = hasTopRow ? size.height * s.topRowHeight : 0
        let leftW = size.width * s.leftEdgeWidth
        let rightW = size.width * s.rightEdgeWidth
        let bottomH = size.height * s.bottomEdgeHeight

        return ZStack(alignment: .topLeading) {
            // Fileira superior (1..8 botões com larguras dinâmicas)
            if hasTopRow {
                let slots = ZoneGeometry.topButtonSlots(for: layout.topButtons)
                ForEach(Array(layout.topButtons.enumerated()), id: \.element.id) { idx, btn in
                    if idx < slots.count {
                        let slot = slots[idx]
                        let isActive: Bool = {
                            if case .topButtonActive(_, _, let activeIdx, _) = controller.interactionState {
                                return activeIdx == idx
                            }
                            return false
                        }()
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(isActive ? Color.mint.opacity(0.45) : Color.white.opacity(0.10))
                            .overlay(
                                VStack(spacing: 2) {
                                    Image(systemName: btn.symbolName).font(.caption)
                                    Text(btn.label).font(.system(size: 10)).lineLimit(1)
                                }
                                .foregroundStyle(.white)
                            )
                            .frame(width: max(20, size.width * slot.width - 6), height: max(24, topH - 8))
                            .offset(x: size.width * slot.minX + 3, y: 4)
                    }
                }
            }

            // Borda esquerda
            if layout.leftSlider.isEnabled {
                let active = isSliderActive(.left)
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(active ? Color.orange.opacity(0.42) : Color.mint.opacity(0.14))
                    .overlay(
                        VStack(spacing: 4) {
                            Image(systemName: layout.leftSlider.action.systemSymbolName)
                            Text(layout.leftSlider.action.title)
                                .font(.system(size: 9.5))
                                .multilineTextAlignment(.center)
                        }
                        .foregroundStyle(.white)
                        .padding(4)
                    )
                    .frame(width: max(24, leftW - 6), height: max(40, size.height - topH - 12))
                    .offset(x: 4, y: topH + 4)
            }

            // Borda direita
            if layout.rightSlider.isEnabled {
                let active = isSliderActive(.right)
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(active ? Color.orange.opacity(0.42) : Color.mint.opacity(0.14))
                    .overlay(
                        VStack(spacing: 4) {
                            Image(systemName: layout.rightSlider.action.systemSymbolName)
                            Text(layout.rightSlider.action.title)
                                .font(.system(size: 9.5))
                                .multilineTextAlignment(.center)
                        }
                        .foregroundStyle(.white)
                        .padding(4)
                    )
                    .frame(width: max(24, rightW - 6), height: max(40, size.height - topH - 12))
                    .offset(x: size.width - rightW + 2, y: topH + 4)
            }

            // Borda inferior opcional
            if layout.bottomSlider.isEnabled {
                let active = isSliderActive(.bottom)
                let startX = layout.leftSlider.isEnabled ? leftW + 4 : 8
                let endX = layout.rightSlider.isEnabled ? size.width - rightW - 4 : size.width - 8
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(active ? Color.orange.opacity(0.42) : Color.amberAccent.opacity(0.18))
                    .overlay(
                        HStack(spacing: 6) {
                            Image(systemName: layout.bottomSlider.action.systemSymbolName)
                            Text(layout.bottomSlider.action.title).font(.system(size: 10))
                        }
                        .foregroundStyle(.white)
                    )
                    .frame(width: max(40, endX - startX), height: max(22, bottomH - 8))
                    .offset(x: startX, y: size.height - bottomH + 4)
            }

            // Rótulo da área central
            VStack(spacing: 4) {
                Text("Área Central")
                    .font(.caption.bold())
                    .foregroundStyle(.white.opacity(0.55))
                Text(
                    layout.centerGesturesEnabled
                        ? "Clique parado = nativo • Arraste = forma desenhada"
                        : "Gestos no centro desativados • Uso normal do trackpad"
                )
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.40))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var statusCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Estado da Máquina")
                .font(.headline)
            Text(controller.interactionState.statusLabelPTBR)
                .font(.subheadline.bold())
                .foregroundStyle(.mint)

            HStack {
                Text("Supressão de ponteiro:")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Text(controller.interactionState.shouldSuppressPointerAndClicks ? "ATIVA" : "LIBERADA")
                    .font(.caption.bold())
                    .foregroundStyle(controller.interactionState.shouldSuppressPointerAndClicks ? .orange : .green)
            }

            HStack {
                Text("Layout ativo:")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Text(controller.activeLayout.name)
                    .font(.caption.bold())
                    .lineLimit(1)
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.secondary.opacity(0.10)))
    }

    private var logCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Registro de Eventos")
                    .font(.headline)
                Spacer()
                Button("Limpar") {
                    controller.eventLog.removeAll()
                }
                .buttonStyle(.link)
                .font(.caption)
            }

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 4) {
                    ForEach(controller.eventLog.prefix(25)) { entry in
                        Text(entry.message)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(entry.isWarning ? .orange : .primary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            .frame(height: 185)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.secondary.opacity(0.10)))
    }

    private func isSliderActive(_ edge: SliderEdge) -> Bool {
        if case .sliderActive(_, _, let activeEdge, _, _, _) = controller.interactionState {
            return activeEdge == edge
        }
        return false
    }

    private func toNormalizedPoint(_ location: CGPoint, in size: CGSize) -> TrackpadPoint {
        let nx = max(0.0, min(1.0, Double(location.x / max(1, size.width))))
        // Inverte Y para convenção do trackpad (0 na base, 1 no topo)
        let ny = max(0.0, min(1.0, 1.0 - Double(location.y / max(1, size.height))))
        return TrackpadPoint(x: nx, y: ny)
    }

    private func toViewPoint(_ pt: TrackpadPoint, in size: CGSize) -> CGPoint {
        CGPoint(
            x: CGFloat(pt.x) * size.width,
            y: CGFloat(1.0 - pt.y) * size.height
        )
    }

    private func applySimulatedModifier(_ active: Bool) {
        let state: ModifierState
        if active {
            state = sampleActiveModifierState(for: controller.settings.modifierConfig)
        } else {
            state = .none
        }
        controller.processInput(
            .modifierChanged(state, timestamp: Date().timeIntervalSinceReferenceDate),
            dryRun: controller.simulatorDryRun,
            fromSimulator: true
        )
    }

    private func simulateTwoFingerPassThrough() {
        let frame = TouchFrame(
            deviceID: "simulator",
            timestamp: Date().timeIntervalSinceReferenceDate,
            touches: [
                TouchSample(id: 1, point: TrackpadPoint(x: 0.40, y: 0.50), isTouching: true),
                TouchSample(id: 2, point: TrackpadPoint(x: 0.60, y: 0.50), isTouching: true)
            ]
        )
        controller.processInput(.touchFrame(frame), dryRun: controller.simulatorDryRun, fromSimulator: true)
    }

    private func sampleActiveModifierState(for config: ModifierTriggerConfig) -> ModifierState {
        var state = ModifierState.none
        let specs = config.matchMode == .allConfigured ? config.triggers : Array(config.triggers.prefix(1))
        for spec in specs {
            switch spec.kind {
            case .command:
                if spec.effectiveSide == .left { state.leftCommand = true } else { state.rightCommand = true }
            case .option:
                if spec.effectiveSide == .left { state.leftOption = true } else { state.rightOption = true }
            case .control:
                if spec.effectiveSide == .left { state.leftControl = true } else { state.rightControl = true }
            case .shift:
                if spec.effectiveSide == .left { state.leftShift = true } else { state.rightShift = true }
            case .fn:
                state.fn = true
            }
        }
        return state
    }
}

private extension Color {
    static let amberAccent = Color(red: 0.96, green: 0.66, blue: 0.19)
}
