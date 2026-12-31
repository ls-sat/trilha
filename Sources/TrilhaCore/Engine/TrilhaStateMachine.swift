import Foundation

/// Toque individual em um quadro multitouch (trackpad integrado, Magic Trackpad ou simulador).
public struct TouchSample: Equatable, Hashable, Sendable {
    public var id: Int
    public var point: TrackpadPoint
    public var isTouching: Bool

    public init(id: Int, point: TrackpadPoint, isTouching: Bool = true) {
        self.id = id
        self.point = point
        self.isTouching = isTouching
    }
}

/// Quadro de toques vindo de um dispositivo específico.
public struct TouchFrame: Equatable, Sendable {
    public var deviceID: String
    public var timestamp: TimeInterval
    public var touches: [TouchSample]

    public init(deviceID: String, timestamp: TimeInterval, touches: [TouchSample]) {
        self.deviceID = deviceID
        self.timestamp = timestamp
        self.touches = touches
    }

    public var activeTouches: [TouchSample] {
        touches.filter(\.isTouching)
    }
}

/// Eventos que alimentam a máquina de estados do Trilha.
public enum StateMachineInput: Equatable, Sendable {
    case modifierChanged(ModifierState, timestamp: TimeInterval)
    case touchFrame(TouchFrame)
    case cancelAndReset(reason: String)
}

/// Estilo de retorno háptico sutil.
public enum HapticStyle: Equatable, Sendable {
    case sliderStep
    case buttonHover
    case buttonCommit
    case gestureMatched
    case gestureRejected
}

/// Origem de disparo de uma ação para fins de auditoria e overlay.
public enum ActionTriggerSource: Equatable, Sendable {
    case topButton(index: Int, label: String)
    case slider(edge: SliderEdge)
    case drawnGesture(name: String, score: Double)
}

/// Feedback textual/visual exibido temporariamente no overlay ou simulador.
public enum GestureFeedback: Equatable, Sendable {
    case buttonTriggered(label: String)
    case sliderStepped(edge: SliderEdge, title: String, direction: Int)
    case gestureMatched(name: String, score: Double)
    case gestureAmbiguous(candidates: [String])
    case gestureUnrecognized
    case passedThroughMultiTouch
    case resetFailOpen(reason: String)
}

/// Efeitos puros emitidos pela máquina de estados para serem executados pela camada de sistema.
public enum StateMachineEffect: Equatable, Sendable {
    case setOverlayVisible(Bool)
    case triggerAction(TrilhaAction, source: ActionTriggerSource)
    case triggerScroll(edge: SliderEdge, delta: Double, horizontal: Bool)
    case haptic(HapticStyle)
    case feedback(GestureFeedback)
}

/// Estados explícitos e testáveis da camada de um dedo do Trilha.
public enum TrilhaInteractionState: Equatable, Sendable {
    /// Camada inativa (modificador solto). Tudo passa nativamente ao macOS.
    case idle
    /// Modificador pressionado, aguardando um único dedo na superfície do trackpad.
    case armed
    /// Um dedo tocou na área central mas ainda não ultrapassou o limiar de arrasto;
    /// cliques estacionários no centro continuam passando nativamente ao macOS.
    case centerPending(touchID: Int, origin: TrackpadPoint, deviceID: String)
    /// Um dedo está controlando um deslizador de borda habilitado.
    case sliderActive(
        touchID: Int,
        deviceID: String,
        edge: SliderEdge,
        action: SliderAction,
        anchorAxis: Double,
        totalSteps: Int
    )
    /// Um dedo está sobre a fileira superior de botões.
    case topButtonActive(
        touchID: Int,
        deviceID: String,
        buttonIndex: Int,
        button: TopRowButton
    )
    /// Um dedo superou o limiar de arrasto no centro e está desenhando uma forma.
    case drawingStroke(
        touchID: Int,
        deviceID: String,
        points: [TrackpadPoint]
    )
    /// Dois ou mais dedos detectados: fail-open imediato preservando gestos nativos do macOS.
    case passthroughMultiTouch

    /// Indica se o Quartz Event Tap deve suprimir movimento de ponteiro e cliques nativos.
    ///
    /// - `idle`, `armed`, `centerPending` e `passthroughMultiTouch` NUNCA suprimem entrada.
    /// - Apenas gestos ativamente capturados (`sliderActive`, `topButtonActive`, `drawingStroke`) suprimem.
    public var shouldSuppressPointerAndClicks: Bool {
        switch self {
        case .sliderActive, .topButtonActive, .drawingStroke:
            return true
        case .idle, .armed, .centerPending, .passthroughMultiTouch:
            return false
        }
    }

    public var isOverlayActive: Bool {
        switch self {
        case .idle, .passthroughMultiTouch:
            return false
        case .armed, .centerPending, .sliderActive, .topButtonActive, .drawingStroke:
            return true
        }
    }

    public var statusLabelPTBR: String {
        switch self {
        case .idle: return "Inativo (passagem nativa)"
        case .armed: return "Armado (aguardando 1 dedo)"
        case .centerPending: return "Centro (clique nativo preservado)"
        case .sliderActive(_, _, let edge, let action, _, _):
            return "Deslizador \(edge.displayName): \(action.title)"
        case .topButtonActive(_, _, _, let button):
            return "Botão superior: \(button.label)"
        case .drawingStroke(_, _, let points):
            return "Desenhando forma (\(points.count) pts)"
        case .passthroughMultiTouch:
            return "Multitoque nativo (2+ dedos liberados)"
        }
    }
}

/// Máquina de estados central do Trilha: determinística, testável e orientada a fail-open.
public final class TrilhaStateMachine {
    public private(set) var state: TrilhaInteractionState = .idle
    public private(set) var modifierState: ModifierState = .none
    public var settings: TrilhaSettings
    public var activeLayout: TrackpadLayout
    private let recognizer: StrokeRecognizer
    private var passthroughDeviceID: String?

    public init(
        settings: TrilhaSettings = .default,
        activeLayout: TrackpadLayout = TrackpadLayout(name: "Padrão Global"),
        recognizer: StrokeRecognizer = StrokeRecognizer()
    ) {
        self.settings = settings
        self.activeLayout = activeLayout
        self.recognizer = recognizer
    }

    /// Processa um evento de entrada e retorna os efeitos colaterais a executar.
    public func handle(_ input: StateMachineInput) -> [StateMachineEffect] {
        switch input {
        case .modifierChanged(let newModifiers, _):
            return handleModifierChange(newModifiers)
        case .touchFrame(let frame):
            return handleTouchFrame(frame)
        case .cancelAndReset(let reason):
            return resetToIdle(reason: reason)
        }
    }

    private func handleModifierChange(_ newModifiers: ModifierState) -> [StateMachineEffect] {
        modifierState = newModifiers
        let shouldBeArmed = settings.modifierConfig.isActive(for: newModifiers)

        if !shouldBeArmed {
            // Fail-open imediato ao soltar o modificador: cancela qualquer captura sem disparar ações pendentes.
            passthroughDeviceID = nil
            guard state != .idle else { return [] }
            state = .idle
            return [.setOverlayVisible(false)]
        }

        // Modificador ativo: só arma se estiver em `.idle`.
        if state == .idle {
            state = .armed
            return [.setOverlayVisible(true)]
        }

        return []
    }

    private func handleTouchFrame(_ frame: TouchFrame) -> [StateMachineEffect] {
        guard state != .idle else { return [] }

        let active = frame.activeTouches

        // Regra de ouro: 2 ou mais dedos SEMPRE liberam a camada (fail-open para gestos nativos).
        if active.count >= 2 {
            passthroughDeviceID = frame.deviceID
            if state != .passthroughMultiTouch {
                state = .passthroughMultiTouch
                return [.setOverlayVisible(false), .feedback(.passedThroughMultiTouch)]
            }
            return []
        }

        // Todos os dedos levantaram.
        if active.isEmpty {
            return handleAllTouchesLifted(deviceID: frame.deviceID)
        }

        // Exatamente 1 dedo ativo.
        let touch = active[0]

        switch state {
        case .idle:
            return []

        case .passthroughMultiTouch:
            // Permanece em passthrough até todos os dedos levantarem para evitar saltos no meio de um gesto de 2 dedos.
            return []

        case .armed:
            return beginSingleTouch(touch, deviceID: frame.deviceID)

        case .centerPending(let touchID, let origin, let deviceID):
            guard touchID == touch.id && deviceID == frame.deviceID else { return [] }
            guard activeLayout.centerGesturesEnabled else { return [] }
            let dist = origin.distance(to: touch.point)
            if dist >= settings.centerDragThreshold {
                // Saiu do clique estacionário e entrou no modo de traço desenhado.
                state = .drawingStroke(touchID: touchID, deviceID: deviceID, points: [origin, touch.point])
            }
            return []

        case .sliderActive(let touchID, let deviceID, let edge, let action, let anchorAxis, let totalSteps):
            guard touchID == touch.id && deviceID == frame.deviceID else { return [] }
            return updateSlider(
                touch: touch,
                deviceID: deviceID,
                edge: edge,
                action: action,
                anchorAxis: anchorAxis,
                totalSteps: totalSteps
            )

        case .topButtonActive(let touchID, let deviceID, let previousIndex, _):
            guard touchID == touch.id && deviceID == frame.deviceID else { return [] }
            return updateTopButton(touch: touch, deviceID: deviceID, previousIndex: previousIndex)

        case .drawingStroke(let touchID, let deviceID, var points):
            guard touchID == touch.id && deviceID == frame.deviceID else { return [] }
            if let last = points.last, last.distance(to: touch.point) >= 0.008 {
                points.append(touch.point)
                state = .drawingStroke(touchID: touchID, deviceID: deviceID, points: points)
            }
            return []
        }
    }

    private func beginSingleTouch(_ touch: TouchSample, deviceID: String) -> [StateMachineEffect] {
        let zone = ZoneGeometry.classify(point: touch.point, layout: activeLayout, settings: settings)
        switch zone {
        case .topRow(let buttonIndex):
            guard buttonIndex >= 0 && buttonIndex < activeLayout.topButtons.count else {
                state = .centerPending(touchID: touch.id, origin: touch.point, deviceID: deviceID)
                return []
            }
            let button = activeLayout.topButtons[buttonIndex]
            state = .topButtonActive(touchID: touch.id, deviceID: deviceID, buttonIndex: buttonIndex, button: button)
            return settings.hapticsEnabled ? [.haptic(.buttonHover)] : []

        case .leftSlider:
            let cfg = activeLayout.leftSlider
            guard cfg.isEnabled else {
                state = .centerPending(touchID: touch.id, origin: touch.point, deviceID: deviceID)
                return []
            }
            state = .sliderActive(
                touchID: touch.id,
                deviceID: deviceID,
                edge: .left,
                action: cfg.action,
                anchorAxis: touch.point.y,
                totalSteps: 0
            )
            return []

        case .rightSlider:
            let cfg = activeLayout.rightSlider
            guard cfg.isEnabled else {
                state = .centerPending(touchID: touch.id, origin: touch.point, deviceID: deviceID)
                return []
            }
            state = .sliderActive(
                touchID: touch.id,
                deviceID: deviceID,
                edge: .right,
                action: cfg.action,
                anchorAxis: touch.point.y,
                totalSteps: 0
            )
            return []

        case .bottomSlider:
            let cfg = activeLayout.bottomSlider
            guard cfg.isEnabled else {
                state = .centerPending(touchID: touch.id, origin: touch.point, deviceID: deviceID)
                return []
            }
            state = .sliderActive(
                touchID: touch.id,
                deviceID: deviceID,
                edge: .bottom,
                action: cfg.action,
                anchorAxis: touch.point.x,
                totalSteps: 0
            )
            return []

        case .center:
            // Preserva cliques estacionários no centro até o dedo se mover além do limiar.
            state = .centerPending(touchID: touch.id, origin: touch.point, deviceID: deviceID)
            return []
        }
    }

    private func updateSlider(
        touch: TouchSample,
        deviceID: String,
        edge: SliderEdge,
        action: SliderAction,
        anchorAxis: Double,
        totalSteps: Int
    ) -> [StateMachineEffect] {
        let cfg = activeLayout.sliderConfig(for: edge)
        let currentAxis = edge.isVertical ? touch.point.y : touch.point.x
        let rawDelta = currentAxis - anchorAxis
        let directedDelta = cfg.inverted ? -rawDelta : rawDelta

        // Rolagem contínua emite delta proporcional diretamente.
        if action == .scrollVertical || action == .scrollHorizontal {
            guard abs(directedDelta) >= 0.008 else { return [] }
            state = .sliderActive(
                touchID: touch.id,
                deviceID: deviceID,
                edge: edge,
                action: action,
                anchorAxis: currentAxis,
                totalSteps: totalSteps
            )
            return [.triggerScroll(edge: edge, delta: directedDelta, horizontal: action == .scrollHorizontal)]
        }

        let stepDist = max(0.02, min(0.30, cfg.stepDistance))
        guard abs(directedDelta) >= stepDist else { return [] }

        let stepsNow = Int(directedDelta / stepDist)
        guard stepsNow != 0 else { return [] }

        let direction = stepsNow > 0 ? 1 : -1
        let consumed = Double(stepsNow) * stepDist
        let newAnchor = anchorAxis + (cfg.inverted ? -consumed : consumed)
        let newTotal = totalSteps + stepsNow

        state = .sliderActive(
            touchID: touch.id,
            deviceID: deviceID,
            edge: edge,
            action: action,
            anchorAxis: newAnchor,
            totalSteps: newTotal
        )

        var effects: [StateMachineEffect] = []
        if let stepAction = action.stepAction(positive: direction > 0) {
            for _ in 0..<abs(stepsNow) {
                effects.append(.triggerAction(stepAction, source: .slider(edge: edge)))
            }
        }
        if settings.hapticsEnabled {
            effects.append(.haptic(.sliderStep))
        }
        effects.append(.feedback(.sliderStepped(edge: edge, title: action.title, direction: direction)))
        return effects
    }

    private func updateTopButton(
        touch: TouchSample,
        deviceID: String,
        previousIndex: Int
    ) -> [StateMachineEffect] {
        guard activeLayout.topRowEnabled else {
            state = .armed
            return []
        }
        // Permite deslizar horizontalmente entre botões enquanto o dedo permanece na faixa superior (com folga vertical).
        let exitThresholdY = 1.0 - settings.topRowHeight - 0.08
        guard touch.point.y >= exitThresholdY else {
            // Usuário arrastou para fora da barra superior: cancela o botão sem disparar.
            state = .armed
            return []
        }

        guard let newIdx = ZoneGeometry.topButtonIndex(atX: touch.point.x, buttons: activeLayout.topButtons),
              newIdx < activeLayout.topButtons.count else {
            return []
        }

        if newIdx != previousIndex {
            let button = activeLayout.topButtons[newIdx]
            state = .topButtonActive(touchID: touch.id, deviceID: deviceID, buttonIndex: newIdx, button: button)
            return settings.hapticsEnabled ? [.haptic(.buttonHover)] : []
        }
        return []
    }

    private func handleAllTouchesLifted(deviceID: String) -> [StateMachineEffect] {
        let shouldRemainArmed = settings.modifierConfig.isActive(for: modifierState)
        let nextRestState: TrilhaInteractionState = shouldRemainArmed ? .armed : .idle

        switch state {
        case .idle:
            return []

        case .armed:
            state = nextRestState
            return shouldRemainArmed ? [] : [.setOverlayVisible(false)]

        case .passthroughMultiTouch:
            guard passthroughDeviceID == nil || passthroughDeviceID == deviceID else { return [] }
            passthroughDeviceID = nil
            state = nextRestState
            return shouldRemainArmed ? [.setOverlayVisible(true)] : [.setOverlayVisible(false)]

        case .centerPending(_, _, let ownerDevice):
            guard ownerDevice == deviceID else { return [] }
            // Clique estacionário concluído nativamente sem interferência.
            state = nextRestState
            return shouldRemainArmed ? [] : [.setOverlayVisible(false)]

        case .sliderActive(_, let ownerDevice, _, _, _, _):
            guard ownerDevice == deviceID else { return [] }
            state = nextRestState
            return shouldRemainArmed ? [] : [.setOverlayVisible(false)]

        case .topButtonActive(_, let ownerDevice, let idx, let button):
            guard ownerDevice == deviceID else { return [] }
            state = nextRestState
            var effects: [StateMachineEffect] = []
            if button.action != .none {
                effects.append(.triggerAction(button.action, source: .topButton(index: idx, label: button.label)))
            }
            if settings.hapticsEnabled {
                effects.append(.haptic(.buttonCommit))
            }
            effects.append(.feedback(.buttonTriggered(label: button.label)))
            if !shouldRemainArmed {
                effects.append(.setOverlayVisible(false))
            }
            return effects

        case .drawingStroke(_, let ownerDevice, let points):
            guard ownerDevice == deviceID else { return [] }
            state = nextRestState
            var effects: [StateMachineEffect] = []

            let recognition = recognizer.recognize(
                rawPoints: points,
                templates: activeLayout.gestures,
                threshold: settings.strokeMatchThreshold
            )
            switch recognition {
            case .matched(let template, let score):
                if template.action != .none {
                    effects.append(.triggerAction(
                        template.action,
                        source: .drawnGesture(name: template.name, score: score)
                    ))
                }
                if settings.hapticsEnabled {
                    effects.append(.haptic(.gestureMatched))
                }
                effects.append(.feedback(.gestureMatched(name: template.name, score: score)))

            case .ambiguous(let candidates, _):
                if settings.hapticsEnabled {
                    effects.append(.haptic(.gestureRejected))
                }
                effects.append(.feedback(.gestureAmbiguous(candidates: candidates)))

            case .noMatch:
                if settings.hapticsEnabled {
                    effects.append(.haptic(.gestureRejected))
                }
                effects.append(.feedback(.gestureUnrecognized))

            case .tooShort:
                break
            }

            if !shouldRemainArmed {
                effects.append(.setOverlayVisible(false))
            }
            return effects
        }
    }

    private func resetToIdle(reason: String) -> [StateMachineEffect] {
        let wasActive = state != .idle
        passthroughDeviceID = nil
        state = .idle
        modifierState = .none
        if wasActive {
            return [.setOverlayVisible(false), .feedback(.resetFailOpen(reason: reason))]
        }
        return []
    }
}
