import AppKit
import Combine
import Foundation
import TrilhaCore

/// Entrada do log estruturado de eventos exibida no Simulador e no Diagnóstico.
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

/// Gate thread-safe usado no callback da thread HID do Multitouch para evitar inundar a
/// MainActor com quadros ociosos (120 Hz) sem perder entrega imediata quando armado ou em teste ao vivo.
private final class TouchDispatchGate: @unchecked Sendable {
    private let lock = NSLock()
    private var needsImmediateDelivery: Bool = false
    private var lastIdleDiagnosticsPing: TimeInterval = 0

    func setNeedsImmediateDelivery(_ enabled: Bool) {
        lock.lock()
        needsImmediateDelivery = enabled
        lock.unlock()
    }

    func shouldDispatchImmediately() -> Bool {
        lock.lock()
        let immediate = needsImmediateDelivery
        lock.unlock()
        return immediate
    }

    func shouldPingIdleDiagnostics(minInterval: TimeInterval = 0.20) -> Bool {
        let now = ProcessInfo.processInfo.systemUptime
        lock.lock()
        defer { lock.unlock() }
        if now - lastIdleDiagnosticsPing >= minInterval {
            lastIdleDiagnosticsPing = now
            return true
        }
        return false
    }
}

/// Controlador principal (`@MainActor`) que conecta:
/// - `MultitouchBridge` (trackpad integrado + Magic Trackpad simultâneos)
/// - `QuartzEventTapBridge` (modificadores + supressão seletiva fail-open)
/// - `NSWorkspace` (observação do Bundle ID do app em foco + fallback global)
/// - `TrilhaInputPipeline` (máquinas de estados completamente isoladas para Hardware Real e Simulador)
/// - `ActionExecutor` + `OverlayWindowController` + `AppPersistence`
@MainActor
public final class TrilhaAppController: ObservableObject {
    @Published public var settings: TrilhaSettings {
        didSet {
            pipeline.settings = settings
        }
    }
    @Published public var layouts: [TrackpadLayout]
    @Published public var globalLayoutId: String

    // MARK: - Estado Real (Hardware)
    @Published public var activeLayout: TrackpadLayout
    @Published public var frontmostBundleID: String?
    @Published public var frontmostAppName: String = "Nenhum"
    @Published public var isEngineEnabled: Bool = true
    @Published public var accessibilityGranted: Bool = false
    @Published public var multitouchStatus: MultitouchBridgeStatus = .stopped
    @Published public var eventTapStatus: EventTapStatus = .stopped
    @Published public var hardwareInteractionState: TrilhaInteractionState = .idle
    @Published public var hardwareModifierState: ModifierState = .none
    @Published public var latestHardwareFeedback: String?
    @Published public var hardwareEventLog: [TrilhaLogEntry] = []

    /// Alias compatível para leituras do estado real da camada de hardware.
    public var interactionState: TrilhaInteractionState { hardwareInteractionState }

    // MARK: - Estado Isolado do Simulador (Pré-visualização)
    @Published public var simulatorLayout: TrackpadLayout
    @Published public var simulatorInteractionState: TrilhaInteractionState = .idle
    @Published public var simulatorModifierState: ModifierState = .none
    /// No Simulador, `true` registra efeitos sem disparar comandos no macOS;
    /// `false` despacha as ações pelo `ActionExecutor`. Nunca bloqueia o hardware nem suprime o ponteiro.
    @Published public var simulatorDryRun: Bool = true {
        didSet {
            pipeline.simulatorDryRun = simulatorDryRun
        }
    }
    @Published public var simulatorStrokePreview: [TrackpadPoint] = []
    @Published public var latestSimulatorFeedback: String?
    @Published public var simulatorEventLog: [TrilhaLogEntry] = []

    // MARK: - Diagnóstico ao Vivo e Retry Observável de Permissão
    @Published public var isLiveDiagnosticTestActive: Bool = false
    @Published public var liveCounters: LiveInputCounters = LiveInputCounters()
    @Published public var multitouchDiagnostics: MultitouchBridgeDiagnostics = MultitouchBridgeDiagnostics()
    @Published public var eventTapDiagnostics: EventTapDiagnostics = EventTapDiagnostics()
    @Published public var isWatchingAccessibilityRetry: Bool = false
    @Published public var lastPermissionCheckAt: Date?
    @Published public var lastHardwareRefreshAt: Date?

    private let persistence: AppPersistence
    private let resolver = LayoutResolver()
    private let recognizer = StrokeRecognizer()
    private let pipeline: TrilhaInputPipeline
    private let multitouchBridge = MultitouchBridge()
    private let eventTapBridge = QuartzEventTapBridge()
    private let actionExecutor = ActionExecutor()
    private let overlayController = OverlayWindowController()
    private let touchDispatchGate = TouchDispatchGate()

    private var workspaceObserver: NSObjectProtocol?
    private var sleepObserver: NSObjectProtocol?
    private var wakeObserver: NSObjectProtocol?
    private var appActiveObserver: NSObjectProtocol?
    private var permissionRetryTimer: Timer?
    private var lastDiagnosticsUpdate: TimeInterval = 0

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
        self.simulatorLayout = initialLayout
        self.frontmostBundleID = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        self.frontmostAppName = NSWorkspace.shared.frontmostApplication?.localizedName ?? "Desktop"
        self.pipeline = TrilhaInputPipeline(
            settings: loaded.settings,
            hardwareLayout: initialLayout,
            simulatorLayout: initialLayout
        )

        setupObservers()
        setupBridges()
        refreshSystemStatusAndStartIfPermitted(reason: "Inicialização")
    }

    deinit {
        permissionRetryTimer?.invalidate()
        if let observer = workspaceObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
        }
        if let sleepObs = sleepObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(sleepObs)
        }
        if let wakeObs = wakeObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(wakeObs)
        }
        if let appObs = appActiveObserver {
            NotificationCenter.default.removeObserver(appObs)
        }
        multitouchBridge.stop()
        eventTapBridge.stop()
    }

    // MARK: - Ciclo de vida dos bridges e retry observável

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

        // Reconecta bridges ao acordar do repouso.
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.isEngineEnabled else { return }
                self.refreshSystemStatusAndStartIfPermitted(reason: "Retorno do repouso")
            }
        }

        // Revalida permissão automaticamente quando o usuário volta dos Ajustes do Sistema.
        appActiveObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.recheckAccessibilityIfNeeded(trigger: "Aplicativo reativado")
            }
        }
    }

    private func setupBridges() {
        eventTapBridge.onModifierFlagsChanged = { [weak self] modState, timestamp in
            Task { @MainActor in
                self?.processHardwareInput(.modifierChanged(modState, timestamp: timestamp))
            }
        }

        eventTapBridge.onFailOpenReset = { [weak self] reason in
            Task { @MainActor in
                self?.emergencyFailOpenReset(reason: reason)
            }
        }

        let gate = touchDispatchGate
        multitouchBridge.onTouchFrame = { [weak self] frame in
            if gate.shouldDispatchImmediately() {
                Task { @MainActor in
                    self?.processHardwareInput(.touchFrame(frame))
                }
            } else if gate.shouldPingIdleDiagnostics() {
                Task { @MainActor in
                    self?.syncDiagnosticsSnapshots()
                }
            }
        }
    }

    public func refreshSystemStatusAndStartIfPermitted(reason: String = "Verificação manual") {
        let now = Date()
        lastPermissionCheckAt = now
        lastHardwareRefreshAt = now
        accessibilityGranted = QuartzEventTapBridge.isAccessibilityTrusted(prompt: false)

        guard isEngineEnabled else {
            stopPermissionRetryTimer()
            stopBridges()
            syncDiagnosticsSnapshots()
            return
        }

        if hardwareInteractionState != .idle {
            emergencyFailOpenReset(reason: "Reiniciando a captura de hardware")
        }
        eventTapStatus = eventTapBridge.start()
        if eventTapStatus == .running {
            stopPermissionRetryTimer()
            multitouchStatus = multitouchBridge.start()
        } else {
            multitouchBridge.stop()
            multitouchStatus = .stopped
            if !accessibilityGranted {
                startPermissionRetryTimer()
            } else {
                stopPermissionRetryTimer()
            }
        }

        syncDiagnosticsSnapshots()
        appendHardwareLog(
            "[Sistema] \(reason) — Acessibilidade: \(accessibilityGranted ? "OK" : "Pendente"), Event Tap: \(eventTapStatus.descriptionPTBR), Trackpad: \(multitouchStatus.descriptionPTBR)",
            isWarning: eventTapStatus != .running || isMultitouchUnavailable
        )
    }

    private var isMultitouchUnavailable: Bool {
        if case .unavailable = multitouchStatus { return true }
        return false
    }

    public func requestAccessibilityPermission() {
        lastPermissionCheckAt = Date()
        accessibilityGranted = QuartzEventTapBridge.isAccessibilityTrusted(prompt: true)
        if !accessibilityGranted,
           let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
        refreshSystemStatusAndStartIfPermitted(reason: "Solicitação de Acessibilidade")
    }

    private func recheckAccessibilityIfNeeded(trigger: String) {
        guard isEngineEnabled else { return }
        lastPermissionCheckAt = Date()
        let trustedNow = QuartzEventTapBridge.isAccessibilityTrusted(prompt: false)
        let changed = trustedNow != accessibilityGranted
        accessibilityGranted = trustedNow

        if trustedNow && eventTapStatus != .running {
            refreshSystemStatusAndStartIfPermitted(reason: "\(trigger): Acessibilidade aprovada")
        } else if changed {
            refreshSystemStatusAndStartIfPermitted(reason: trigger)
        } else {
            syncDiagnosticsSnapshots()
        }
    }

    private func startPermissionRetryTimer() {
        guard permissionRetryTimer == nil else { return }
        isWatchingAccessibilityRetry = true
        permissionRetryTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                guard self.isEngineEnabled else {
                    self.stopPermissionRetryTimer()
                    return
                }
                self.lastPermissionCheckAt = Date()
                let trusted = QuartzEventTapBridge.isAccessibilityTrusted(prompt: false)
                if trusted {
                    self.accessibilityGranted = true
                    self.stopPermissionRetryTimer()
                    self.refreshSystemStatusAndStartIfPermitted(reason: "Permissão de Acessibilidade detectada automaticamente")
                } else {
                    self.accessibilityGranted = false
                }
            }
        }
    }

    private func stopPermissionRetryTimer() {
        permissionRetryTimer?.invalidate()
        permissionRetryTimer = nil
        isWatchingAccessibilityRetry = false
    }

    public func setEngineEnabled(_ enabled: Bool) {
        isEngineEnabled = enabled
        pipeline.isEngineEnabled = enabled
        if enabled {
            refreshSystemStatusAndStartIfPermitted(reason: "Motor reativado")
        } else {
            stopPermissionRetryTimer()
            emergencyFailOpenReset(reason: "Motor pausado pelo usuário")
            stopBridges()
        }
        updateTouchDispatchGate()
        syncDiagnosticsSnapshots()
    }

    private func stopBridges() {
        eventTapBridge.stop()
        multitouchBridge.stop()
        eventTapStatus = .stopped
        multitouchStatus = .stopped
        overlayController.hide()
        syncDiagnosticsSnapshots()
    }

    /// Reset fail-open da camada real de hardware. Não interfere na pré-visualização do Simulador.
    public func emergencyFailOpenReset(reason: String) {
        eventTapBridge.setSuppressPointerAndClicks(false)
        let result = pipeline.resetHardware(reason: reason)
        hardwareInteractionState = pipeline.hardwareState
        hardwareModifierState = pipeline.hardwareModifierState
        applyHardwareEffects(result.effects, suppressSystemActions: true)
        overlayController.hide()
        updateTouchDispatchGate()
        syncDiagnosticsSnapshots()
        appendHardwareLog("[Hardware] Reset fail-open: \(reason)", isWarning: true)
    }

    /// Reseta somente o estado isolado do Simulador, sem afetar o hardware real.
    public func resetSimulatorState(reason: String = "Reset manual no Simulador") {
        let result = pipeline.resetSimulator(reason: reason)
        simulatorInteractionState = pipeline.simulatorState
        simulatorModifierState = pipeline.simulatorModifierState
        simulatorStrokePreview = []
        applySimulatorEffects(result.effects, dryRun: true)
        syncDiagnosticsSnapshots()
        appendSimulatorLog("[Simulação] \(reason)")
    }

    // MARK: - Teste ao Vivo Passo a Passo (Somente Leitura)

    public func setLiveDiagnosticTestActive(_ active: Bool) {
        guard isLiveDiagnosticTestActive != active else { return }
        if hardwareInteractionState != .idle {
            emergencyFailOpenReset(reason: "Modo de teste alterado")
        }
        isLiveDiagnosticTestActive = active
        pipeline.isLiveDiagnosticTestActive = active
        if active {
            // Garante que o teste ao vivo nunca suprima o ponteiro nem dispare ações do sistema.
            eventTapBridge.setSuppressPointerAndClicks(false)
            appendHardwareLog("[Teste ao Vivo] Modo somente leitura ativado (ações do sistema e supressão desabilitadas).")
        } else {
            appendHardwareLog("[Teste ao Vivo] Modo somente leitura encerrado.")
        }
        updateTouchDispatchGate()
        syncDiagnosticsSnapshots()
    }

    public func resetLiveDiagnosticChecklist() {
        pipeline.resetLiveTestChecklist()
        syncDiagnosticsSnapshots()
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
        pipeline.hardwareLayout = resolved
        pipeline.settings = settings
        overlayController.update(
            layout: resolved,
            state: hardwareInteractionState,
            settings: settings,
            feedback: latestHardwareFeedback
        )
    }

    /// Seleciona um layout para pré-visualização SOMENTE no Simulador, sem alterar o layout real de hardware.
    public func selectLayoutForSimulatorPreview(_ layout: TrackpadLayout) {
        simulatorLayout = layout
        pipeline.simulatorLayout = layout
    }

    // MARK: - Processamento Isolado: Hardware Real

    public func processHardwareInput(_ input: StateMachineInput) {
        let result = pipeline.handleHardware(input)

        if hardwareInteractionState != pipeline.hardwareState {
            hardwareInteractionState = pipeline.hardwareState
        }
        if hardwareModifierState != pipeline.hardwareModifierState {
            hardwareModifierState = pipeline.hardwareModifierState
        }

        // Atualiza a supressão de ponteiro a cada quadro de hardware (renova o lease de 0,25s fail-open).
        eventTapBridge.setSuppressPointerAndClicks(result.shouldSuppressHardwarePointer)
        updateTouchDispatchGate()
        if case .modifierChanged = input {
            syncDiagnosticsSnapshots()
        } else {
            syncInputDiagnosticsIfDue()
        }

        guard result.stateChanged || !result.effects.isEmpty else { return }

        applyHardwareEffects(result.effects, suppressSystemActions: result.suppressSystemActions)
        overlayController.update(
            layout: activeLayout,
            state: hardwareInteractionState,
            settings: settings,
            feedback: latestHardwareFeedback
        )
    }

    // MARK: - Processamento Isolado: Simulador Interativo

    public func processSimulatorInput(_ input: StateMachineInput) {
        let result = pipeline.handleSimulator(input)

        if simulatorInteractionState != pipeline.simulatorState {
            simulatorInteractionState = pipeline.simulatorState
        }
        if simulatorModifierState != pipeline.simulatorModifierState {
            simulatorModifierState = pipeline.simulatorModifierState
        }

        if case .drawingStroke(_, _, let pts) = pipeline.simulatorState {
            simulatorStrokePreview = pts
        } else if !simulatorStrokePreview.isEmpty {
            simulatorStrokePreview = []
        }

        syncInputDiagnosticsIfDue()

        guard result.stateChanged || !result.effects.isEmpty else { return }
        applySimulatorEffects(result.effects, dryRun: result.suppressSystemActions)
    }

    private func applyHardwareEffects(_ effects: [StateMachineEffect], suppressSystemActions: Bool) {
        for effect in effects {
            switch effect {
            case .setOverlayVisible(let visible):
                if visible && settings.overlayMode != .off {
                    overlayController.show(
                        layout: activeLayout,
                        state: hardwareInteractionState,
                        settings: settings,
                        feedback: latestHardwareFeedback
                    )
                } else {
                    overlayController.hide()
                }

            case .triggerAction(let action, let source):
                if suppressSystemActions {
                    appendHardwareLog("[Teste ao Vivo] Ação reconhecida (não disparada): '\(action.title)' via \(describe(source))")
                } else {
                    let report = actionExecutor.execute(action)
                    appendHardwareLog(
                        "[Hardware/\(report.succeeded ? "OK" : "Aviso")] \(action.title) — \(report.detail)",
                        isWarning: !report.succeeded
                    )
                }

            case .triggerScroll(let edge, let delta, let horizontal):
                if suppressSystemActions {
                    appendHardwareLog(String(format: "[Teste ao Vivo] Rolagem reconhecida em %@ (Δ=%.3f, não disparada)", edge.displayName, delta))
                } else {
                    actionExecutor.postScroll(horizontal: horizontal, normalizedDelta: delta)
                }

            case .haptic(let style):
                if settings.hapticsEnabled && !suppressSystemActions {
                    actionExecutor.performHaptic(style)
                }

            case .feedback(let fb):
                latestHardwareFeedback = formatFeedback(fb)
                if case .gestureAmbiguous(let candidates) = fb {
                    appendHardwareLog("[Hardware] Traço rejeitado por ambiguidade entre: \(candidates.joined(separator: ", "))", isWarning: true)
                }
            }
        }
    }

    private func applySimulatorEffects(_ effects: [StateMachineEffect], dryRun: Bool) {
        for effect in effects {
            switch effect {
            case .setOverlayVisible:
                // O Simulador nunca controla o overlay global do hardware.
                break

            case .triggerAction(let action, let source):
                if dryRun {
                    appendSimulatorLog("[Simulação] Ação '\(action.title)' via \(describe(source))")
                } else {
                    let report = actionExecutor.execute(action)
                    appendSimulatorLog(
                        "[Simulação/\(report.succeeded ? "OK" : "Aviso")] \(action.title) — \(report.detail)",
                        isWarning: !report.succeeded
                    )
                }

            case .triggerScroll(let edge, let delta, let horizontal):
                if dryRun {
                    appendSimulatorLog(String(format: "[Simulação] Rolagem %@ (Δ=%.3f)", edge.displayName, delta))
                } else {
                    actionExecutor.postScroll(horizontal: horizontal, normalizedDelta: delta)
                }

            case .haptic(let style):
                if settings.hapticsEnabled && !dryRun {
                    actionExecutor.performHaptic(style)
                }

            case .feedback(let fb):
                latestSimulatorFeedback = formatFeedback(fb)
                if case .gestureAmbiguous(let candidates) = fb {
                    appendSimulatorLog("[Simulação] Traço rejeitado por ambiguidade entre: \(candidates.joined(separator: ", "))", isWarning: true)
                }
            }
        }
    }

    private func formatFeedback(_ fb: GestureFeedback) -> String {
        switch fb {
        case .buttonTriggered(let label):
            return "Botão: \(label)"
        case .sliderStepped(_, let title, let dir):
            return "\(title) \(dir > 0 ? "+" : "−")"
        case .gestureMatched(let name, let score):
            return String(format: "Forma '%@' (%.0f%%)", name, score * 100)
        case .gestureAmbiguous(let candidates):
            return "Forma ambígua: \(candidates.joined(separator: " / "))"
        case .gestureUnrecognized:
            return "Forma não reconhecida"
        case .passedThroughMultiTouch:
            return "Multitoque nativo (2+ dedos)"
        case .resetFailOpen(let reason):
            return "Resetado: \(reason)"
        }
    }

    private func describe(_ source: ActionTriggerSource) -> String {
        switch source {
        case .topButton(_, let label): return "Botão '\(label)'"
        case .slider(let edge): return edge.displayName
        case .drawnGesture(let name, let score): return String(format: "Forma '%@' (%.0f%%)", name, score * 100)
        }
    }

    private func updateTouchDispatchGate() {
        let immediate = isEngineEnabled && (hardwareInteractionState != .idle || isLiveDiagnosticTestActive)
        touchDispatchGate.setNeedsImmediateDelivery(immediate)
    }

    public func syncDiagnosticsSnapshots() {
        lastDiagnosticsUpdate = ProcessInfo.processInfo.systemUptime
        let counters = pipeline.counters
        let touchStatus = multitouchBridge.diagnosticsSnapshot()
        let tapStatus = eventTapBridge.diagnosticsSnapshot()
        if liveCounters != counters { liveCounters = counters }
        if multitouchDiagnostics != touchStatus { multitouchDiagnostics = touchStatus }
        if eventTapDiagnostics != tapStatus { eventTapDiagnostics = tapStatus }
    }

    private func syncInputDiagnosticsIfDue() {
        guard ProcessInfo.processInfo.systemUptime - lastDiagnosticsUpdate >= 0.1 else { return }
        syncDiagnosticsSnapshots()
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
            pipeline.hardwareLayout = updated
        }
        if simulatorLayout.id == updated.id {
            simulatorLayout = updated
            pipeline.simulatorLayout = updated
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
        if simulatorLayout.id == id {
            simulatorLayout = activeLayout
            pipeline.simulatorLayout = activeLayout
        }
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
                pipeline.hardwareLayout = activeLayout
            }
            if simulatorLayout.id == layoutID {
                simulatorLayout = layouts[idx]
                pipeline.simulatorLayout = simulatorLayout
            }
            saveConfiguration()
            appendHardwareLog("[Configuração] Nova forma '\(template.name)' treinada com \(template.examples.count) exemplos.")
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
                pipeline.hardwareLayout = activeLayout
            }
            if simulatorLayout.id == layoutID {
                simulatorLayout = layouts[lIdx]
                pipeline.simulatorLayout = simulatorLayout
            }
            saveConfiguration()
            appendHardwareLog("[Configuração] Exemplo extra adicionado à forma '\(updated.name)' (total: \(updated.examples.count)).")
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
            appendHardwareLog("[Sistema] Erro ao salvar configuração: \(error.localizedDescription)", isWarning: true)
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
        simulatorLayout = activeLayout
        pipeline.simulatorLayout = activeLayout
        appendHardwareLog("[Configuração] JSON importado com sucesso (\(layouts.count) layouts).")
    }

    public func appendHardwareLog(_ message: String, isWarning: Bool = false) {
        hardwareEventLog.insert(TrilhaLogEntry(message: message, isWarning: isWarning), at: 0)
        if hardwareEventLog.count > 80 {
            hardwareEventLog.removeLast(hardwareEventLog.count - 80)
        }
    }

    public func appendSimulatorLog(_ message: String, isWarning: Bool = false) {
        simulatorEventLog.insert(TrilhaLogEntry(message: message, isWarning: isWarning), at: 0)
        if simulatorEventLog.count > 80 {
            simulatorEventLog.removeLast(simulatorEventLog.count - 80)
        }
    }
}
