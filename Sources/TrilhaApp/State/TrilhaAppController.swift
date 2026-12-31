import AppKit
import Combine
import Foundation
import TrilhaCore

/// Entrada do log de eventos exibida no Simulador e no Diagnóstico.
public struct TrilhaLogEntry: Identifiable, Sendable {
    public let id = UUID()
    public let timestamp: Date
    public let message: String
    public let isWarning: Bool

    public init(message: String, isWarning: Bool = false, timestamp: Date = Date()) {
        self.message = message
        self.isWarning = isWarning
        self.timestamp = timestamp
    }
}

/// Controlador principal (`@MainActor`) que conecta:
/// - `MultitouchBridge` (trackpad integrado + Magic Trackpad simultâneos)
/// - `QuartzEventTapBridge` (modificadores + supressão seletiva fail-open)
/// - `NSWorkspace` (observação do Bundle ID do app em foco + fallback global)
/// - `TrilhaStateMachine` + `StrokeRecognizer`
/// - `ActionExecutor` + `OverlayWindowController` + `AppPersistence`
@MainActor
public final class TrilhaAppController: ObservableObject {
    @Published public var settings: TrilhaSettings
    @Published public var layouts: [TrackpadLayout]
    @Published public var globalLayoutId: String
    @Published public var activeLayout: TrackpadLayout
    @Published public var frontmostBundleID: String?
    @Published public var frontmostAppName: String = "Nenhum"

    @Published public var isEngineEnabled: Bool = true
    @Published public var accessibilityGranted: Bool = false
    @Published public var multitouchStatus: MultitouchBridgeStatus = .stopped
    @Published public var eventTapStatus: EventTapStatus = .stopped
    @Published public var interactionState: TrilhaInteractionState = .idle
    @Published public var latestFeedbackMessage: String?
    @Published public var eventLog: [TrilhaLogEntry] = []

    /// No Simulador, `true` registra e mostra efeitos sem disparar comandos no macOS;
    /// `false` despacha as ações reais pelo `ActionExecutor`.
    @Published public var simulatorDryRun: Bool = true
    @Published public var simulatorStrokePreview: [TrackpadPoint] = []

    private let persistence: AppPersistence
    private let resolver = LayoutResolver()
    private let recognizer = StrokeRecognizer()
    private let stateMachine: TrilhaStateMachine
    private let multitouchBridge = MultitouchBridge()
    private let eventTapBridge = QuartzEventTapBridge()
    private let actionExecutor = ActionExecutor()
    private let overlayController = OverlayWindowController()
    private var workspaceObserver: NSObjectProtocol?
    private var sleepObserver: NSObjectProtocol?
    private var isSimulating = false

    public init(persistence: AppPersistence = AppPersistence()) {
        self.persistence = persistence
        let loaded = persistence.loadOrSeedDefault()
        self.settings = loaded.settings
        self.layouts = loaded.layouts
        self.globalLayoutId = loaded.globalLayoutId

        let initialLayout = resolver.resolve(
            frontmostBundleID: NSWorkspace.shared.frontmostApplication?.bundleIdentifier,
            layouts: loaded.layouts,
            globalLayoutId: loaded.globalLayoutId
        )
        self.activeLayout = initialLayout
        self.frontmostBundleID = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        self.frontmostAppName = NSWorkspace.shared.frontmostApplication?.localizedName ?? "Desktop"
        self.stateMachine = TrilhaStateMachine(settings: loaded.settings, activeLayout: initialLayout)

        setupObservers()
        setupBridges()
        refreshSystemStatusAndStartIfPermitted()
    }

    deinit {
        if let observer = workspaceObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
        }
        if let sleepObs = sleepObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(sleepObs)
        }
        multitouchBridge.stop()
        eventTapBridge.stop()
    }

    // MARK: - Ciclo de vida dos bridges

    private func setupObservers() {
        workspaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            Task { @MainActor in
                self?.handleFrontmostAppChanged(app)
            }
        }

        // Fail-open ao suspender o Mac.
        sleepObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.willSleepNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.emergencyFailOpenReset(reason: "Sistema entrando em repouso")
            }
        }
    }

    private func setupBridges() {
        eventTapBridge.onModifierFlagsChanged = { [weak self] modState, timestamp in
            Task { @MainActor in
                self?.processInput(.modifierChanged(modState, timestamp: timestamp), dryRun: false)
            }
        }

        eventTapBridge.onFailOpenReset = { [weak self] reason in
            Task { @MainActor in
                self?.emergencyFailOpenReset(reason: reason)
            }
        }

        multitouchBridge.onTouchFrame = { [weak self] frame in
            Task { @MainActor in
                self?.processInput(.touchFrame(frame), dryRun: false)
            }
        }
    }

    public func refreshSystemStatusAndStartIfPermitted() {
        accessibilityGranted = QuartzEventTapBridge.isAccessibilityTrusted(prompt: false)
        guard isEngineEnabled else {
            stopBridges()
            return
        }

        eventTapStatus = eventTapBridge.start()
        if eventTapStatus == .running {
            multitouchStatus = multitouchBridge.start()
        } else {
            multitouchBridge.stop()
            multitouchStatus = .stopped
        }

        appendLog("Status atualizado — Acessibilidade: \(accessibilityGranted ? "OK" : "Pendente"), Trackpad: \(multitouchStatus.descriptionPTBR)")
    }

    public func requestAccessibilityPermission() {
        accessibilityGranted = QuartzEventTapBridge.isAccessibilityTrusted(prompt: true)
        if !accessibilityGranted,
           let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
        refreshSystemStatusAndStartIfPermitted()
    }

    public func setEngineEnabled(_ enabled: Bool) {
        isEngineEnabled = enabled
        if enabled {
            refreshSystemStatusAndStartIfPermitted()
        } else {
            emergencyFailOpenReset(reason: "Motor pausado pelo usuário")
            stopBridges()
        }
    }

    private func stopBridges() {
        eventTapBridge.stop()
        multitouchBridge.stop()
        eventTapStatus = .stopped
        multitouchStatus = .stopped
        overlayController.hide()
    }

    public func emergencyFailOpenReset(reason: String) {
        eventTapBridge.setSuppressPointerAndClicks(false)
        let effects = stateMachine.handle(.cancelAndReset(reason: reason))
        interactionState = stateMachine.state
        simulatorStrokePreview = []
        applyEffects(effects, dryRun: true)
        overlayController.hide()
        appendLog("Reset fail-open: \(reason)", isWarning: true)
    }

    // MARK: - Resolução de Layout por App em Foco

    private func handleFrontmostAppChanged(_ app: NSRunningApplication?) {
        frontmostBundleID = app?.bundleIdentifier
        frontmostAppName = app?.localizedName ?? "Desktop"
        resolveActiveLayout()
    }

    public func resolveActiveLayout() {
        let resolved = resolver.resolve(
            frontmostBundleID: frontmostBundleID,
            layouts: layouts,
            globalLayoutId: globalLayoutId
        )
        activeLayout = resolved
        stateMachine.activeLayout = resolved
        stateMachine.settings = settings
        overlayController.update(layout: resolved, state: interactionState, settings: settings, feedback: latestFeedbackMessage)
    }

    /// Permite pré-visualizar um layout específico manualmente (usado no Simulador).
    public func selectLayoutForPreview(_ layout: TrackpadLayout) {
        activeLayout = layout
        stateMachine.activeLayout = layout
        overlayController.update(layout: layout, state: interactionState, settings: settings, feedback: latestFeedbackMessage)
    }

    // MARK: - Processamento da Máquina de Estados (Real e Simulador)

    public func processInput(_ input: StateMachineInput, dryRun: Bool, fromSimulator: Bool = false) {
        if fromSimulator, case .modifierChanged(let flags, _) = input {
            let armed = settings.modifierConfig.isActive(for: flags)
            if armed && !isSimulating {
                emergencyFailOpenReset(reason: "Simulador ativado")
            }
            isSimulating = armed
        }
        guard fromSimulator || (!isSimulating && isEngineEnabled) else { return }
        if case .touchFrame = input, stateMachine.state == .idle { return }

        stateMachine.settings = settings
        stateMachine.activeLayout = activeLayout

        let effects = stateMachine.handle(input)
        let stateChanged = interactionState != stateMachine.state
        if stateChanged {
            interactionState = stateMachine.state
        }

        if !fromSimulator {
            eventTapBridge.setSuppressPointerAndClicks(stateMachine.state.shouldSuppressPointerAndClicks)
        } else {
            eventTapBridge.setSuppressPointerAndClicks(false)
        }

        if stateChanged {
            if case .drawingStroke(_, _, let pts) = stateMachine.state {
                simulatorStrokePreview = pts
            } else if !simulatorStrokePreview.isEmpty {
                simulatorStrokePreview = []
            }
        }

        guard stateChanged || !effects.isEmpty else { return }
        applyEffects(effects, dryRun: dryRun)
        overlayController.update(
            layout: activeLayout,
            state: interactionState,
            settings: settings,
            feedback: latestFeedbackMessage
        )
    }

    private func applyEffects(_ effects: [StateMachineEffect], dryRun: Bool) {
        for effect in effects {
            switch effect {
            case .setOverlayVisible(let visible):
                if visible && settings.overlayMode != .off {
                    overlayController.show(
                        layout: activeLayout,
                        state: interactionState,
                        settings: settings,
                        feedback: latestFeedbackMessage
                    )
                } else {
                    overlayController.hide()
                }

            case .triggerAction(let action, let source):
                if dryRun {
                    appendLog("[Simulação] Ação '\(action.title)' via \(describe(source))")
                } else {
                    let report = actionExecutor.execute(action)
                    appendLog(
                        "[\(report.succeeded ? "OK" : "Aviso")] \(action.title) — \(report.detail)",
                        isWarning: !report.succeeded
                    )
                }

            case .triggerScroll(let edge, let delta, let horizontal):
                if dryRun {
                    appendLog(String(format: "[Simulação] Rolagem %@ (Δ=%.3f)", edge.displayName, delta))
                } else {
                    actionExecutor.postScroll(horizontal: horizontal, normalizedDelta: delta)
                }

            case .haptic(let style):
                if settings.hapticsEnabled && !dryRun {
                    actionExecutor.performHaptic(style)
                }

            case .feedback(let fb):
                switch fb {
                case .buttonTriggered(let label):
                    latestFeedbackMessage = "Botão: \(label)"
                case .sliderStepped(_, let title, let dir):
                    latestFeedbackMessage = "\(title) \(dir > 0 ? "+" : "−")"
                case .gestureMatched(let name, let score):
                    latestFeedbackMessage = String(format: "Forma '%@' (%.0f%%)", name, score * 100)
                case .gestureAmbiguous(let candidates):
                    latestFeedbackMessage = "Forma ambígua: \(candidates.joined(separator: " / "))"
                    appendLog("Traço rejeitado por ambiguidade entre: \(candidates.joined(separator: ", "))", isWarning: true)
                case .gestureUnrecognized:
                    latestFeedbackMessage = "Forma não reconhecida"
                case .passedThroughMultiTouch:
                    latestFeedbackMessage = "Multitoque nativo (2+ dedos)"
                case .resetFailOpen(let reason):
                    latestFeedbackMessage = "Resetado: \(reason)"
                }
            }
        }
    }

    private func describe(_ source: ActionTriggerSource) -> String {
        switch source {
        case .topButton(_, let label): return "Botão '\(label)'"
        case .slider(let edge): return edge.displayName
        case .drawnGesture(let name, let score): return String(format: "Forma '%@' (%.0f%%)", name, score * 100)
        }
    }

    // MARK: - Edição de Layouts, Formas e Persistência

    public func updateLayout(_ updated: TrackpadLayout) {
        if let idx = layouts.firstIndex(where: { $0.id == updated.id }) {
            layouts[idx] = updated
        } else {
            layouts.append(updated)
        }
        if activeLayout.id == updated.id {
            activeLayout = updated
            stateMachine.activeLayout = updated
        }
        saveConfiguration()
    }

    public func duplicateLayout(_ source: TrackpadLayout) -> TrackpadLayout {
        var copy = source
        copy.id = "custom-\(UUID().uuidString.prefix(8))"
        copy.name = "\(source.name) (Cópia)"
        copy.isBuiltInPreset = false
        layouts.insert(copy, at: 0)
        saveConfiguration()
        return copy
    }

    public func deleteLayout(id: String) {
        guard layouts.count > 1, id != globalLayoutId else { return }
        layouts.removeAll { $0.id == id }
        resolveActiveLayout()
        saveConfiguration()
    }

    public func trainNewGesture(
        in layoutID: String,
        name: String,
        action: TrilhaAction,
        rawExamples: [[TrackpadPoint]]
    ) -> Result<DrawnGestureTemplate, StrokeTrainingError> {
        guard let idx = layouts.firstIndex(where: { $0.id == layoutID }) else {
            return .failure(.insufficientExamples(required: StrokeRecognizer.minimumTrainingExamples, provided: 0))
        }
        let result = recognizer.buildValidatedTemplate(
            name: name,
            action: action,
            rawExamples: rawExamples,
            existingTemplates: layouts[idx].gestures
        )
        if case .success(let template) = result {
            layouts[idx].gestures.append(template)
            if activeLayout.id == layoutID {
                activeLayout = layouts[idx]
                stateMachine.activeLayout = activeLayout
            }
            saveConfiguration()
            appendLog("Nova forma '\(template.name)' treinada com \(template.examples.count) exemplos.")
        }
        return result
    }

    public func addExtraExampleToGesture(
        in layoutID: String,
        gestureID: String,
        rawPoints: [TrackpadPoint]
    ) -> Result<DrawnGestureTemplate, StrokeTrainingError> {
        guard let lIdx = layouts.firstIndex(where: { $0.id == layoutID }),
              let gIdx = layouts[lIdx].gestures.firstIndex(where: { $0.id == gestureID }) else {
            return .failure(.strokeTooShort(exampleIndex: 0))
        }
        let current = layouts[lIdx].gestures[gIdx]
        let result = recognizer.appendValidatedExample(
            rawPoints: rawPoints,
            to: current,
            existingTemplates: layouts[lIdx].gestures
        )
        if case .success(let updated) = result {
            layouts[lIdx].gestures[gIdx] = updated
            if activeLayout.id == layoutID {
                activeLayout = layouts[lIdx]
                stateMachine.activeLayout = activeLayout
            }
            saveConfiguration()
            appendLog("Exemplo extra adicionado à forma '\(updated.name)' (total: \(updated.examples.count)).")
        }
        return result
    }

    public func saveConfiguration() {
        let bundle = TrilhaConfigurationBundle(
            settings: settings,
            globalLayoutId: globalLayoutId,
            layouts: layouts
        )
        do {
            try persistence.save(bundle)
        } catch {
            appendLog("Erro ao salvar configuração: \(error.localizedDescription)", isWarning: true)
        }
    }

    public func exportConfigurationData() throws -> Data {
        let bundle = TrilhaConfigurationBundle(
            settings: settings,
            globalLayoutId: globalLayoutId,
            layouts: layouts
        )
        return try persistence.exportJSON(bundle: bundle)
    }

    public func importConfigurationData(_ data: Data) throws {
        let imported = try persistence.importJSON(from: data)
        settings = imported.settings
        layouts = imported.layouts
        globalLayoutId = imported.globalLayoutId
        resolveActiveLayout()
        appendLog("Configuração JSON importada com sucesso (\(layouts.count) layouts).")
    }

    public func appendLog(_ message: String, isWarning: Bool = false) {
        eventLog.insert(TrilhaLogEntry(message: message, isWarning: isWarning), at: 0)
        if eventLog.count > 80 {
            eventLog.removeLast(eventLog.count - 80)
        }
    }
}
