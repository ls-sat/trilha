import ApplicationServices
import CoreGraphics
import Foundation
import TrilhaCore

/// Identificador gravado em `CGEventField.eventSourceUserData` em todo evento sintético
/// gerado pelo Trilha, garantindo bypass imediato no Quartz Event Tap (evita loops).
public enum TrilhaSyntheticEventTag {
    public static let magic: Int64 = 0x5452_4C48 // "TRLH"
}

/// Estado operacional do Quartz Event Tap.
public enum EventTapStatus: Equatable, Sendable {
    case stopped
    case needsAccessibilityPermission
    case running
    case failed(reason: String)

    public var descriptionPTBR: String {
        switch self {
        case .stopped: return "Parado"
        case .needsAccessibilityPermission: return "Aguardando permissão de Acessibilidade"
        case .running: return "Ativo (supressão seletiva e fail-open)"
        case .failed(let reason): return "Falha: \(reason)"
        }
    }
}

/// Instantâneo estruturado de diagnóstico do Quartz Event Tap (somente contadores locais).
public struct EventTapDiagnostics: Equatable, Sendable {
    public var flagsChangedCount: UInt64
    public var suppressedPointerEvents: UInt64
    public var timeoutResets: UInt64
    public var startAttempts: UInt64
    public var lastFlagsChangedAt: Date?
    public var lastObservedModifiers: ModifierState
    public var isPointerSuppressionActive: Bool

    public init(
        flagsChangedCount: UInt64 = 0,
        suppressedPointerEvents: UInt64 = 0,
        timeoutResets: UInt64 = 0,
        startAttempts: UInt64 = 0,
        lastFlagsChangedAt: Date? = nil,
        lastObservedModifiers: ModifierState = .none,
        isPointerSuppressionActive: Bool = false
    ) {
        self.flagsChangedCount = flagsChangedCount
        self.suppressedPointerEvents = suppressedPointerEvents
        self.timeoutResets = timeoutResets
        self.startAttempts = startAttempts
        self.lastFlagsChangedAt = lastFlagsChangedAt
        self.lastObservedModifiers = lastObservedModifiers
        self.isPointerSuppressionActive = isPointerSuppressionActive
    }
}

/// Ponte segura para Quartz Event Tap (`CGEvent.tapCreate`):
/// - Requer aprovação explícita de Acessibilidade pelo usuário.
/// - Ignora eventos sintéticos emitidos pelo próprio Trilha.
/// - Suprime movimento de ponteiro/cliques SOMENTE durante gestos de hardware ativamente capturados.
/// - Nunca escuta `.keyDown` nem `.keyUp` (apenas `.flagsChanged` para teclas modificadoras).
/// - Reativa automaticamente em caso de timeout do sistema e força reset fail-open.
public final class QuartzEventTapBridge {
    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private let suppressionLock = NSLock()
    private var suppressUntil: TimeInterval = 0
    private var suppressedLeftClick = false

    private let diagnosticsLock = NSLock()
    private var _diagnostics = EventTapDiagnostics()

    public private(set) var status: EventTapStatus = .stopped
    public var onModifierFlagsChanged: ((ModifierState, TimeInterval) -> Void)?
    public var onFailOpenReset: ((String) -> Void)?

    public init() {}

    deinit {
        stop()
    }

    public static func isAccessibilityTrusted(prompt: Bool = false) -> Bool {
        if prompt {
            let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
            let options = [key: true] as CFDictionary
            return AXIsProcessTrustedWithOptions(options)
        }
        return AXIsProcessTrusted()
    }

    public func diagnosticsSnapshot() -> EventTapDiagnostics {
        let suppressActive = shouldSuppressPointerAndClicks()
        diagnosticsLock.lock()
        var copy = _diagnostics
        diagnosticsLock.unlock()
        copy.isPointerSuppressionActive = suppressActive
        return copy
    }

    /// Atualiza de forma thread-safe se o tap deve suprimir movimento de ponteiro e cliques.
    public func setSuppressPointerAndClicks(_ suppress: Bool) {
        suppressionLock.lock()
        // A desconexão de um trackpad pode interromper os quadros antes do fim do gesto.
        suppressUntil = suppress ? ProcessInfo.processInfo.systemUptime + 0.25 : 0
        suppressionLock.unlock()
    }

    fileprivate func shouldSuppressPointerAndClicks() -> Bool {
        suppressionLock.lock()
        let val = ProcessInfo.processInfo.systemUptime < suppressUntil
        suppressionLock.unlock()
        return val
    }

    @discardableResult
    public func start() -> EventTapStatus {
        stop()

        diagnosticsLock.lock()
        _diagnostics.startAttempts += 1
        diagnosticsLock.unlock()

        guard Self.isAccessibilityTrusted(prompt: false) else {
            status = .needsAccessibilityPermission
            return status
        }

        let mask: CGEventMask =
            (1 << CGEventType.flagsChanged.rawValue) |
            (1 << CGEventType.mouseMoved.rawValue) |
            (1 << CGEventType.leftMouseDown.rawValue) |
            (1 << CGEventType.leftMouseUp.rawValue) |
            (1 << CGEventType.leftMouseDragged.rawValue)

        let refcon = Unmanaged.passUnretained(self).toOpaque()
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: quartzEventTapCallback,
            userInfo: refcon
        ) else {
            status = .failed(reason: "CGEvent.tapCreate retornou nulo. Verifique Acessibilidade nos Ajustes do Sistema.")
            return status
        }

        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)

        eventTap = tap
        runLoopSource = source
        status = .running
        return status
    }

    public func stop() {
        setSuppressPointerAndClicks(false)
        suppressedLeftClick = false
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
            runLoopSource = nil
        }
        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
            eventTap = nil
        }
        status = .stopped
    }

    fileprivate func handleTapEvent(
        proxy: CGEventTapProxy,
        type: CGEventType,
        event: CGEvent
    ) -> Unmanaged<CGEvent>? {
        // 1. Fail-open se o macOS desativar o tap por timeout ou proteção de entrada.
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            setSuppressPointerAndClicks(false)
            suppressedLeftClick = false
            diagnosticsLock.lock()
            _diagnostics.timeoutResets += 1
            diagnosticsLock.unlock()
            if let tap = eventTap {
                CGEvent.tapEnable(tap: tap, enable: true)
            }
            onFailOpenReset?("Event Tap temporariamente desativado pelo macOS; camada resetada (fail-open).")
            return Unmanaged.passUnretained(event)
        }

        // 2. Bypass obrigatório para qualquer evento sintético emitido pelo próprio Trilha.
        if event.getIntegerValueField(.eventSourceUserData) == TrilhaSyntheticEventTag.magic {
            return Unmanaged.passUnretained(event)
        }

        // 3. Atualização de modificadores: nunca suprime `.flagsChanged`.
        if type == .flagsChanged {
            let modState = ModifierState.fromQuartzRawFlags(event.flags.rawValue)
            diagnosticsLock.lock()
            _diagnostics.flagsChangedCount += 1
            _diagnostics.lastFlagsChangedAt = Date()
            _diagnostics.lastObservedModifiers = modState
            diagnosticsLock.unlock()
            onModifierFlagsChanged?(modState, Date().timeIntervalSinceReferenceDate)
            return Unmanaged.passUnretained(event)
        }

        // Mantenha down/up pareados mesmo quando o dedo ou a tecla já foi solto.
        switch type {
        case .mouseMoved where shouldSuppressPointerAndClicks():
            recordSuppressedPointerEvent()
            return nil
        case .leftMouseDown:
            suppressedLeftClick = shouldSuppressPointerAndClicks()
            if suppressedLeftClick {
                recordSuppressedPointerEvent()
                return nil
            }
        case .leftMouseDragged where suppressedLeftClick:
            recordSuppressedPointerEvent()
            return nil
        case .leftMouseUp where suppressedLeftClick:
            suppressedLeftClick = false
            recordSuppressedPointerEvent()
            return nil
        default:
            break
        }

        return Unmanaged.passUnretained(event)
    }

    private func recordSuppressedPointerEvent() {
        diagnosticsLock.lock()
        _diagnostics.suppressedPointerEvents += 1
        diagnosticsLock.unlock()
    }
}

private let quartzEventTapCallback: CGEventTapCallBack = { proxy, type, event, userInfo in
    guard let userInfo else {
        return Unmanaged.passUnretained(event)
    }
    let bridge = Unmanaged<QuartzEventTapBridge>.fromOpaque(userInfo).takeUnretainedValue()
    return bridge.handleTapEvent(proxy: proxy, type: type, event: event)
}
