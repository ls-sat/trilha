import CoreFoundation
import Darwin
import Foundation
import TrilhaCore

/// Estado operacional da ponte dinâmica para `MultitouchSupport.framework`.
public enum MultitouchBridgeStatus: Equatable, Sendable {
    case stopped
    case active(deviceCount: Int)
    case unavailable(reason: String)

    public var descriptionPTBR: String {
        switch self {
        case .stopped:
            return "Parado"
        case .active(let count):
            return count == 1 ? "Ativo (1 trackpad detectado)" : "Ativo (\(count) trackpads simultâneos)"
        case .unavailable(let reason):
            return "Indisponível: \(reason)"
        }
    }
}

// MARK: - Estruturas C conhecidas do framework privado MultitouchSupport (somente leitura via dlopen)
// NOTA DE TRANSPARÊNCIA:
// MultitouchSupport.framework é um framework privado do macOS sem garantia de ABI entre versões.
// Esta ponte carrega símbolos dinamicamente via `dlopen`/`dlsym`, nunca modifica proteções do SO
// (SIP/sandbox) e degrada com segurança (fail-open) se algum símbolo não existir.

private struct MTPoint {
    var x: Float
    var y: Float
}

private struct MTVector {
    var position: MTPoint
    var velocity: MTPoint
}

private struct MTTouch {
    var frame: Int32
    var timestamp: Double
    var identifier: Int32
    var state: Int32
    var fingerID: Int32
    var handID: Int32
    var normalizedVector: MTVector
    var size: Float
    var zero1: Int32
    var angle: Float
    var majorAxis: Float
    var minorAxis: Float
    var mmVector: MTVector
    var zero2: (Int32, Int32)
    var density: Float
}

private typealias MTDeviceRef = UnsafeMutableRawPointer
private typealias MTContactCallbackFunction = @convention(c) (
    MTDeviceRef?,
    UnsafeRawPointer?,
    Int32,
    Double,
    Int32
) -> Int32

private typealias MTDeviceCreateListFn = @convention(c) () -> Unmanaged<CFArray>?
private typealias MTRegisterContactFrameCallbackFn = @convention(c) (MTDeviceRef, MTContactCallbackFunction) -> Void
private typealias MTUnregisterContactFrameCallbackFn = @convention(c) (MTDeviceRef, MTContactCallbackFunction) -> Void
private typealias MTDeviceStartFn = @convention(c) (MTDeviceRef, Int32) -> Void
private typealias MTDeviceStopFn = @convention(c) (MTDeviceRef) -> Void

private let multitouchCallbackLock = NSLock()
private weak var activeMultitouchBridgeInstance: MultitouchBridge?

private let globalMTContactCallback: MTContactCallbackFunction = { device, touchesPtr, touchCount, timestamp, _ in
    let deviceID = device.map { String(format: "mt-%p", Int(bitPattern: $0)) } ?? "mt-unknown"

    var samples: [TouchSample] = []
    if let touchesPtr, (1...32).contains(touchCount) {
        let ptr = touchesPtr.assumingMemoryBound(to: MTTouch.self)
        let count = Int(touchCount)
        samples.reserveCapacity(count)
        for i in 0..<count {
            let t = ptr[i]
            // Estados conhecidos do MultitouchSupport: 3 = tocando/início, 4 = contato contínuo.
            let isTouching = (t.state == 3 || t.state == 4)
            let rawX = Double(t.normalizedVector.position.x)
            let rawY = Double(t.normalizedVector.position.y)
            guard rawX.isFinite, rawY.isFinite else { continue }
            let x = max(0.0, min(1.0, rawX))
            let y = max(0.0, min(1.0, rawY))
            samples.append(TouchSample(
                id: Int(t.identifier),
                point: TrackpadPoint(x: x, y: y),
                isTouching: isTouching
            ))
        }
    }

    let frame = TouchFrame(deviceID: deviceID, timestamp: timestamp, touches: samples)
    multitouchCallbackLock.lock()
    let bridge = activeMultitouchBridgeInstance
    multitouchCallbackLock.unlock()

    bridge?.forwardFrame(frame)
    return 0
}

/// Ponte nativa autoral para capturar toques simultâneos do trackpad integrado e Magic Trackpad
/// via carregamento dinâmico (`dlopen`/`dlsym`) de `MultitouchSupport.framework`.
public final class MultitouchBridge {
    private static let frameworkPath = "/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport"

    private var handle: UnsafeMutableRawPointer?
    private var deviceList: CFArray?
    private var activeDevices: [MTDeviceRef] = []
    private var fnCreateList: MTDeviceCreateListFn?
    private var fnRegister: MTRegisterContactFrameCallbackFn?
    private var fnUnregister: MTUnregisterContactFrameCallbackFn?
    private var fnStart: MTDeviceStartFn?
    private var fnStop: MTDeviceStopFn?

    public private(set) var status: MultitouchBridgeStatus = .stopped
    public var onTouchFrame: ((TouchFrame) -> Void)?

    public init() {}

    deinit {
        stop()
    }

    /// Inicia a escuta em todos os dispositivos multitouch disponíveis simultaneamente.
    @discardableResult
    public func start() -> MultitouchBridgeStatus {
        stop()

        guard let dlHandle = dlopen(Self.frameworkPath, RTLD_LAZY) else {
            status = .unavailable(reason: "Framework MultitouchSupport não encontrado neste macOS.")
            return status
        }
        handle = dlHandle

        guard let symCreateList = dlsym(dlHandle, "MTDeviceCreateList"),
              let symRegister = dlsym(dlHandle, "MTRegisterContactFrameCallback"),
              let symUnregister = dlsym(dlHandle, "MTUnregisterContactFrameCallback"),
              let symStart = dlsym(dlHandle, "MTDeviceStart"),
              let symStop = dlsym(dlHandle, "MTDeviceStop") else {
            dlclose(dlHandle)
            handle = nil
            status = .unavailable(reason: "Símbolos esperados do MultitouchSupport ausentes (API privada pode ter mudado).")
            return status
        }

        fnCreateList = unsafeBitCast(symCreateList, to: MTDeviceCreateListFn.self)
        fnRegister = unsafeBitCast(symRegister, to: MTRegisterContactFrameCallbackFn.self)
        fnUnregister = unsafeBitCast(symUnregister, to: MTUnregisterContactFrameCallbackFn.self)
        fnStart = unsafeBitCast(symStart, to: MTDeviceStartFn.self)
        fnStop = unsafeBitCast(symStop, to: MTDeviceStopFn.self)

        guard let cfDevices = fnCreateList?()?.takeRetainedValue() else {
            status = .unavailable(reason: "Nenhum trackpad compatível reportado pelo sistema.")
            return status
        }

        let count = CFArrayGetCount(cfDevices)
        guard count > 0 else {
            status = .unavailable(reason: "Nenhum trackpad integrado ou Magic Trackpad conectado.")
            return status
        }

        deviceList = cfDevices
        multitouchCallbackLock.lock()
        activeMultitouchBridgeInstance = self
        multitouchCallbackLock.unlock()

        var startedDevices: [MTDeviceRef] = []
        for idx in 0..<count {
            if let rawPtr = CFArrayGetValueAtIndex(cfDevices, idx) {
                let deviceRef = UnsafeMutableRawPointer(mutating: rawPtr)
                fnRegister?(deviceRef, globalMTContactCallback)
                fnStart?(deviceRef, 0)
                startedDevices.append(deviceRef)
            }
        }

        activeDevices = startedDevices
        if startedDevices.isEmpty {
            status = .unavailable(reason: "Falha ao registrar callback nos dispositivos detectados.")
        } else {
            status = .active(deviceCount: startedDevices.count)
        }
        return status
    }

    /// Para a escuta com segurança e libera os callbacks registrados.
    public func stop() {
        for device in activeDevices {
            fnUnregister?(device, globalMTContactCallback)
            fnStop?(device)
        }
        activeDevices.removeAll()
        deviceList = nil

        multitouchCallbackLock.lock()
        if activeMultitouchBridgeInstance === self {
            activeMultitouchBridgeInstance = nil
        }
        multitouchCallbackLock.unlock()

        if let h = handle {
            dlclose(h)
            handle = nil
        }

        fnCreateList = nil
        fnRegister = nil
        fnUnregister = nil
        fnStart = nil
        fnStop = nil
        status = .stopped
    }

    fileprivate func forwardFrame(_ frame: TouchFrame) {
        onTouchFrame?(frame)
    }
}
