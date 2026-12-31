import Foundation

/// Contadores estruturados locais do fluxo real de hardware e do simulador.
/// Nunca registra coordenadas brutas de toque nem teclas comuns digitadas pelo usuário.
public struct LiveInputCounters: Equatable, Sendable {
    public var modifierEventsReceived: UInt64
    public var modifierArmedTransitions: UInt64
    public var touchFramesReceived: UInt64
    public var touchFramesWithActiveContacts: UInt64
    public var touchFramesProcessedWhileArmed: UInt64
    public var simulatorEventsProcessed: UInt64
    public var lastHardwareDeviceID: String?
    public var lastActiveTouchCount: Int
    public var lastHardwareBindingMatched: Bool

    // Etapas observáveis do Teste ao Vivo passo a passo (somente hardware real).
    public var sawHardwareModifierArmed: Bool
    public var sawHardwareSingleTouchWhileArmed: Bool
    public var sawHardwareZoneCapture: Bool
    public var sawHardwareFailOpenRelease: Bool

    public init(
        modifierEventsReceived: UInt64 = 0,
        modifierArmedTransitions: UInt64 = 0,
        touchFramesReceived: UInt64 = 0,
        touchFramesWithActiveContacts: UInt64 = 0,
        touchFramesProcessedWhileArmed: UInt64 = 0,
        simulatorEventsProcessed: UInt64 = 0,
        lastHardwareDeviceID: String? = nil,
        lastActiveTouchCount: Int = 0,
        lastHardwareBindingMatched: Bool = false,
        sawHardwareModifierArmed: Bool = false,
        sawHardwareSingleTouchWhileArmed: Bool = false,
        sawHardwareZoneCapture: Bool = false,
        sawHardwareFailOpenRelease: Bool = false
    ) {
        self.modifierEventsReceived = modifierEventsReceived
        self.modifierArmedTransitions = modifierArmedTransitions
        self.touchFramesReceived = touchFramesReceived
        self.touchFramesWithActiveContacts = touchFramesWithActiveContacts
        self.touchFramesProcessedWhileArmed = touchFramesProcessedWhileArmed
        self.simulatorEventsProcessed = simulatorEventsProcessed
        self.lastHardwareDeviceID = lastHardwareDeviceID
        self.lastActiveTouchCount = lastActiveTouchCount
        self.lastHardwareBindingMatched = lastHardwareBindingMatched
        self.sawHardwareModifierArmed = sawHardwareModifierArmed
        self.sawHardwareSingleTouchWhileArmed = sawHardwareSingleTouchWhileArmed
        self.sawHardwareZoneCapture = sawHardwareZoneCapture
        self.sawHardwareFailOpenRelease = sawHardwareFailOpenRelease
    }
}

/// Resultado determinístico de um passo no pipeline (hardware real ou simulador).
public struct PipelineStepResult: Equatable, Sendable {
    public let effects: [StateMachineEffect]
    public let stateChanged: Bool
    /// Supressão real de ponteiro/cliques no Quartz Event Tap.
    /// É SEMPRE `false` para eventos do Simulador e durante o Teste ao Vivo somente leitura.
    public let shouldSuppressHardwarePointer: Bool
    /// Quando `true`, efeitos de ação/rolagem/háptico não devem disparar comandos reais no macOS.
    public let suppressSystemActions: Bool
    public let isFromSimulator: Bool

    public init(
        effects: [StateMachineEffect],
        stateChanged: Bool,
        shouldSuppressHardwarePointer: Bool,
        suppressSystemActions: Bool,
        isFromSimulator: Bool
    ) {
        self.effects = effects
        self.stateChanged = stateChanged
        self.shouldSuppressHardwarePointer = shouldSuppressHardwarePointer
        self.suppressSystemActions = suppressSystemActions
        self.isFromSimulator = isFromSimulator
    }
}

/// Coordena duas máquinas de estados completamente isoladas:
/// - **Hardware real**: eventos do Quartz Event Tap + MultitouchSupport.framework.
/// - **Simulador**: pré-visualização interativa pelo ponteiro, sem jamais bloquear hardware
///   nem acionar supressão de ponteiro no sistema.
public final class TrilhaInputPipeline {
    private let hardwareMachine: TrilhaStateMachine
    private let simulatorMachine: TrilhaStateMachine

    public var isEngineEnabled: Bool = true
    public var simulatorDryRun: Bool = true
    public var isLiveDiagnosticTestActive: Bool = false

    public var settings: TrilhaSettings {
        didSet {
            hardwareMachine.settings = settings
            simulatorMachine.settings = settings
        }
    }

    public var hardwareLayout: TrackpadLayout {
        didSet {
            hardwareMachine.activeLayout = hardwareLayout
        }
    }

    public var simulatorLayout: TrackpadLayout {
        didSet {
            simulatorMachine.activeLayout = simulatorLayout
        }
    }

    public private(set) var counters = LiveInputCounters()

    public var hardwareState: TrilhaInteractionState { hardwareMachine.state }
    public var hardwareModifierState: ModifierState { hardwareMachine.modifierState }
    public var simulatorState: TrilhaInteractionState { simulatorMachine.state }
    public var simulatorModifierState: ModifierState { simulatorMachine.modifierState }

    public init(
        settings: TrilhaSettings = .default,
        hardwareLayout: TrackpadLayout = TrackpadLayout(name: "Padrão Global"),
        simulatorLayout: TrackpadLayout? = nil
    ) {
        let initialSimLayout = simulatorLayout ?? hardwareLayout
        self.settings = settings
        self.hardwareLayout = hardwareLayout
        self.simulatorLayout = initialSimLayout
        self.hardwareMachine = TrilhaStateMachine(settings: settings, activeLayout: hardwareLayout)
        self.simulatorMachine = TrilhaStateMachine(settings: settings, activeLayout: initialSimLayout)
    }

    /// Processa entrada vinda do hardware real (Quartz Event Tap ou MultitouchSupport).
    /// Nunca é bloqueado pelo estado do Simulador.
    @discardableResult
    public func handleHardware(_ input: StateMachineInput) -> PipelineStepResult {
        hardwareMachine.settings = settings
        hardwareMachine.activeLayout = hardwareLayout

        let previousState = hardwareMachine.state

        switch input {
        case .modifierChanged(let flags, _):
            counters.modifierEventsReceived += 1
            counters.lastHardwareBindingMatched = settings.modifierConfig.isActive(for: flags)

            guard isEngineEnabled else {
                return PipelineStepResult(
                    effects: [],
                    stateChanged: false,
                    shouldSuppressHardwarePointer: false,
                    suppressSystemActions: isLiveDiagnosticTestActive,
                    isFromSimulator: false
                )
            }

            let effects = hardwareMachine.handle(input)
            let newState = hardwareMachine.state
            let stateChanged = newState != previousState

            if previousState == .idle && newState == .armed {
                counters.modifierArmedTransitions += 1
                counters.sawHardwareModifierArmed = true
            } else if previousState != .idle && newState == .idle {
                counters.sawHardwareFailOpenRelease = true
            }

            return PipelineStepResult(
                effects: effects,
                stateChanged: stateChanged,
                shouldSuppressHardwarePointer: newState.shouldSuppressPointerAndClicks && !isLiveDiagnosticTestActive,
                suppressSystemActions: isLiveDiagnosticTestActive,
                isFromSimulator: false
            )

        case .touchFrame(let frame):
            counters.touchFramesReceived += 1
            counters.lastHardwareDeviceID = frame.deviceID
            let activeCount = frame.activeTouches.count
            counters.lastActiveTouchCount = activeCount
            if activeCount > 0 {
                counters.touchFramesWithActiveContacts += 1
            }

            guard isEngineEnabled else {
                return PipelineStepResult(
                    effects: [],
                    stateChanged: false,
                    shouldSuppressHardwarePointer: false,
                    suppressSystemActions: isLiveDiagnosticTestActive,
                    isFromSimulator: false
                )
            }

            guard hardwareMachine.state != .idle else {
                return PipelineStepResult(
                    effects: [],
                    stateChanged: false,
                    shouldSuppressHardwarePointer: false,
                    suppressSystemActions: isLiveDiagnosticTestActive,
                    isFromSimulator: false
                )
            }

            counters.touchFramesProcessedWhileArmed += 1
            if activeCount == 1 {
                counters.sawHardwareSingleTouchWhileArmed = true
            }

            let effects = hardwareMachine.handle(input)
            let newState = hardwareMachine.state
            let stateChanged = newState != previousState

            switch newState {
            case .sliderActive, .topButtonActive, .drawingStroke, .centerPending:
                counters.sawHardwareZoneCapture = true
            case .passthroughMultiTouch:
                counters.sawHardwareFailOpenRelease = true
            case .idle, .armed:
                break
            }

            return PipelineStepResult(
                effects: effects,
                stateChanged: stateChanged,
                shouldSuppressHardwarePointer: newState.shouldSuppressPointerAndClicks && !isLiveDiagnosticTestActive,
                suppressSystemActions: isLiveDiagnosticTestActive,
                isFromSimulator: false
            )

        case .cancelAndReset:
            let effects = hardwareMachine.handle(input)
            let stateChanged = hardwareMachine.state != previousState
            counters.lastHardwareBindingMatched = false
            return PipelineStepResult(
                effects: effects,
                stateChanged: stateChanged,
                shouldSuppressHardwarePointer: false,
                suppressSystemActions: true,
                isFromSimulator: false
            )
        }
    }

    /// Processa entrada isolada do Simulador interativo.
    /// Nunca altera o estado de hardware, nunca suprime ponteiro real e nunca bloqueia entrada real.
    @discardableResult
    public func handleSimulator(_ input: StateMachineInput) -> PipelineStepResult {
        simulatorMachine.settings = settings
        simulatorMachine.activeLayout = simulatorLayout

        counters.simulatorEventsProcessed += 1
        let previousState = simulatorMachine.state
        let effects = simulatorMachine.handle(input)
        let stateChanged = simulatorMachine.state != previousState

        return PipelineStepResult(
            effects: effects,
            stateChanged: stateChanged,
            shouldSuppressHardwarePointer: false,
            suppressSystemActions: simulatorDryRun,
            isFromSimulator: true
        )
    }

    /// Reseta somente a máquina de hardware (fail-open), preservando o estado do Simulador.
    @discardableResult
    public func resetHardware(reason: String) -> PipelineStepResult {
        handleHardware(.cancelAndReset(reason: reason))
    }

    /// Reseta somente a máquina do Simulador, preservando o estado de hardware.
    @discardableResult
    public func resetSimulator(reason: String) -> PipelineStepResult {
        handleSimulator(.cancelAndReset(reason: reason))
    }

    /// Reinicia apenas as marcas de progresso do checklist do Teste ao Vivo.
    public func resetLiveTestChecklist() {
        counters.sawHardwareModifierArmed = false
        counters.sawHardwareSingleTouchWhileArmed = false
        counters.sawHardwareZoneCapture = false
        counters.sawHardwareFailOpenRelease = false
    }
}
