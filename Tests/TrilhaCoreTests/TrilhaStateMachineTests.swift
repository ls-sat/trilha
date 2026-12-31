import XCTest
@testable import TrilhaCore

final class TrilhaStateMachineTests: XCTestCase {
    func testDefaultRightCommandArmsAndReleaseResetsFailOpen() {
        let sm = TrilhaStateMachine(settings: .default, activeLayout: PresetCatalog.defaultGlobalLayout)
        XCTAssertEqual(sm.state, .idle)
        XCTAssertFalse(sm.state.shouldSuppressPointerAndClicks)

        // Left Command NÃO deve armar com o padrão (Command Direito).
        let leftEffects = sm.handle(.modifierChanged(ModifierState(leftCommand: true), timestamp: 1.0))
        XCTAssertEqual(sm.state, .idle)
        XCTAssertTrue(leftEffects.isEmpty)

        // Right Command arma e mostra o overlay.
        let rightEffects = sm.handle(.modifierChanged(ModifierState(rightCommand: true), timestamp: 1.1))
        XCTAssertEqual(sm.state, .armed)
        XCTAssertEqual(rightEffects, [.setOverlayVisible(true)])
        XCTAssertFalse(sm.state.shouldSuppressPointerAndClicks)

        // Soltar modificador reseta imediatamente para idle (fail-open).
        let releaseEffects = sm.handle(.modifierChanged(.none, timestamp: 1.2))
        XCTAssertEqual(sm.state, .idle)
        XCTAssertEqual(releaseEffects, [.setOverlayVisible(false)])
        XCTAssertFalse(sm.state.shouldSuppressPointerAndClicks)
    }

    func testMultipleModifiersAnyAndAllModes() {
        let anyConfig = ModifierTriggerConfig(
            triggers: [.rightCommand, .leftOption, .fnKey],
            matchMode: .anyConfigured
        )
        XCTAssertTrue(anyConfig.isActive(for: ModifierState(leftOption: true)))
        XCTAssertTrue(anyConfig.isActive(for: ModifierState(fn: true)))
        XCTAssertFalse(anyConfig.isActive(for: ModifierState(rightOption: true)))

        let allConfig = ModifierTriggerConfig(
            triggers: [.leftControl, .leftShift],
            matchMode: .allConfigured
        )
        XCTAssertFalse(allConfig.isActive(for: ModifierState(leftControl: true)))
        XCTAssertTrue(allConfig.isActive(for: ModifierState(leftControl: true, leftShift: true)))
    }

    func testCenterStationaryClickPreservesNativeBehavior() {
        let sm = TrilhaStateMachine(settings: .default, activeLayout: PresetCatalog.defaultGlobalLayout)
        _ = sm.handle(.modifierChanged(ModifierState(rightCommand: true), timestamp: 1.0))

        // Toque estacionário no centro
        _ = sm.handle(.touchFrame(TouchFrame(
            deviceID: "builtin",
            timestamp: 1.1,
            touches: [TouchSample(id: 1, point: TrackpadPoint(x: 0.50, y: 0.50))]
        )))
        if case .centerPending = sm.state {
            XCTAssertFalse(sm.state.shouldSuppressPointerAndClicks, "Clique estacionário no centro nunca deve ser suprimido")
        } else {
            XCTFail("Esperado estado .centerPending, obtido \(sm.state)")
        }

        // Pequeno tremor abaixo do limiar mantém clique nativo
        _ = sm.handle(.touchFrame(TouchFrame(
            deviceID: "builtin",
            timestamp: 1.12,
            touches: [TouchSample(id: 1, point: TrackpadPoint(x: 0.51, y: 0.51))]
        )))
        XCTAssertFalse(sm.state.shouldSuppressPointerAndClicks)

        // Levantar dedo retorna para armed sem disparar ação indevida
        let liftEffects = sm.handle(.touchFrame(TouchFrame(deviceID: "builtin", timestamp: 1.15, touches: [])))
        XCTAssertEqual(sm.state, .armed)
        XCTAssertTrue(liftEffects.isEmpty)
    }

    func testTwoFingerGestureTriggersImmediateFailOpenPassthrough() {
        let sm = TrilhaStateMachine(settings: .default, activeLayout: PresetCatalog.defaultGlobalLayout)
        _ = sm.handle(.modifierChanged(ModifierState(rightCommand: true), timestamp: 1.0))

        // Inicia deslizador na borda direita (suprimindo ponteiro)
        _ = sm.handle(.touchFrame(TouchFrame(
            deviceID: "magic",
            timestamp: 1.1,
            touches: [TouchSample(id: 1, point: TrackpadPoint(x: 0.95, y: 0.40))]
        )))
        XCTAssertTrue(sm.state.shouldSuppressPointerAndClicks)

        // Segundo dedo toca: fail-open imediato
        let effects = sm.handle(.touchFrame(TouchFrame(
            deviceID: "magic",
            timestamp: 1.15,
            touches: [
                TouchSample(id: 1, point: TrackpadPoint(x: 0.95, y: 0.40)),
                TouchSample(id: 2, point: TrackpadPoint(x: 0.50, y: 0.40))
            ]
        )))
        XCTAssertEqual(sm.state, .passthroughMultiTouch)
        XCTAssertFalse(sm.state.shouldSuppressPointerAndClicks)
        XCTAssertTrue(effects.contains(.setOverlayVisible(false)))
        XCTAssertTrue(effects.contains(.feedback(.passedThroughMultiTouch)))
    }

    func testLeftBrightnessAndRightVolumeSlidersEmitSteps() {
        let sm = TrilhaStateMachine(settings: .default, activeLayout: PresetCatalog.defaultGlobalLayout)
        _ = sm.handle(.modifierChanged(ModifierState(rightCommand: true), timestamp: 1.0))

        // Borda esquerda -> Brilho
        _ = sm.handle(.touchFrame(TouchFrame(
            deviceID: "builtin",
            timestamp: 1.1,
            touches: [TouchSample(id: 1, point: TrackpadPoint(x: 0.05, y: 0.30))]
        )))
        let upEffects = sm.handle(.touchFrame(TouchFrame(
            deviceID: "builtin",
            timestamp: 1.2,
            touches: [TouchSample(id: 1, point: TrackpadPoint(x: 0.05, y: 0.45))]
        )))
        XCTAssertTrue(upEffects.contains(.triggerAction(.brightnessUp, source: .slider(edge: .left))))

        // Solta dedo e testa borda direita -> Volume
        _ = sm.handle(.touchFrame(TouchFrame(deviceID: "builtin", timestamp: 1.25, touches: [])))
        _ = sm.handle(.touchFrame(TouchFrame(
            deviceID: "magic",
            timestamp: 1.3,
            touches: [TouchSample(id: 2, point: TrackpadPoint(x: 0.95, y: 0.60))]
        )))
        let downEffects = sm.handle(.touchFrame(TouchFrame(
            deviceID: "magic",
            timestamp: 1.4,
            touches: [TouchSample(id: 2, point: TrackpadPoint(x: 0.95, y: 0.45))]
        )))
        XCTAssertTrue(downEffects.contains(.triggerAction(.volumeDown, source: .slider(edge: .right))))
    }

    func testTopRowDynamicWidthsForThreeOrFewerButtons() {
        let one = ZoneGeometry.topButtonSlots(count: 1)
        XCTAssertEqual(one.count, 1)
        XCTAssertGreaterThan(one[0].minX, 0.0)
        XCTAssertLessThan(one[0].maxX, 1.0)

        let three = ZoneGeometry.topButtonSlots(count: 3)
        XCTAssertEqual(three.count, 3)
        // Botão central é mais largo quando há 3 botões (0.40 vs 0.30)
        XCTAssertGreaterThan(three[1].width, three[0].width)
        XCTAssertGreaterThan(three[1].width, three[2].width)

        let eight = ZoneGeometry.topButtonSlots(count: 8)
        XCTAssertEqual(eight.count, 8)
        XCTAssertEqual(eight[0].width, 0.125, accuracy: 0.0001)
    }

    func testTopRowButtonFiresOnLiftAndCancelsOnModifierRelease() {
        let sm = TrilhaStateMachine(settings: .default, activeLayout: PresetCatalog.defaultGlobalLayout)
        _ = sm.handle(.modifierChanged(ModifierState(rightCommand: true), timestamp: 1.0))

        // Toca no botão central (Reproduzir/Pausar)
        _ = sm.handle(.touchFrame(TouchFrame(
            deviceID: "builtin",
            timestamp: 1.1,
            touches: [TouchSample(id: 1, point: TrackpadPoint(x: 0.50, y: 0.92))]
        )))
        XCTAssertTrue(sm.state.shouldSuppressPointerAndClicks)

        let liftEffects = sm.handle(.touchFrame(TouchFrame(deviceID: "builtin", timestamp: 1.2, touches: [])))
        XCTAssertTrue(liftEffects.contains(.triggerAction(.mediaPlayPause, source: .topButton(index: 1, label: "Reproduzir"))))

        // Agora toca no botão e solta o modificador antes de levantar o dedo: deve cancelar sem disparar!
        _ = sm.handle(.touchFrame(TouchFrame(
            deviceID: "builtin",
            timestamp: 2.0,
            touches: [TouchSample(id: 2, point: TrackpadPoint(x: 0.90, y: 0.92))]
        )))
        let cancelEffects = sm.handle(.modifierChanged(.none, timestamp: 2.1))
        XCTAssertEqual(sm.state, .idle)
        XCTAssertFalse(cancelEffects.contains(where: {
            if case .triggerAction = $0 { return true }
            return false
        }))
    }

    func testTopRowCustomRelativeWidthsAndDisabledTopRow() {
        var layout = PresetCatalog.defaultGlobalLayout
        layout.topButtons = [
            TopRowButton(id: "b1", label: "Esq", action: .mediaPrevious, relativeWidth: 0.20),
            TopRowButton(id: "b2", label: "Dir", action: .mediaNext, relativeWidth: 0.80)
        ]

        let slots = ZoneGeometry.topButtonSlots(for: layout.topButtons)
        XCTAssertEqual(slots.count, 2)
        XCTAssertEqual(slots[0].width, 0.20, accuracy: 0.001)
        XCTAssertEqual(slots[1].width, 0.80, accuracy: 0.001)
        XCTAssertEqual(ZoneGeometry.topButtonIndex(atX: 0.35, buttons: layout.topButtons), 1)

        // Desativar a fileira superior libera o topo para os deslizadores/centro
        layout.topRowEnabled = false
        let sm = TrilhaStateMachine(settings: .default, activeLayout: layout)
        _ = sm.handle(.modifierChanged(ModifierState(rightCommand: true), timestamp: 1.0))
        _ = sm.handle(.touchFrame(TouchFrame(
            deviceID: "builtin",
            timestamp: 1.1,
            touches: [TouchSample(id: 1, point: TrackpadPoint(x: 0.50, y: 0.95))]
        )))
        if case .centerPending = sm.state {
            XCTAssertFalse(sm.state.shouldSuppressPointerAndClicks)
        } else {
            XCTFail("Com fileira superior desativada, toque no topo central deve ir para .centerPending, obtido \(sm.state)")
        }
    }

    func testDisabledCenterGesturesKeepsCenterNativeOnDrag() {
        var layout = PresetCatalog.defaultGlobalLayout
        layout.centerGesturesEnabled = false
        let sm = TrilhaStateMachine(settings: .default, activeLayout: layout)
        _ = sm.handle(.modifierChanged(ModifierState(rightCommand: true), timestamp: 1.0))

        _ = sm.handle(.touchFrame(TouchFrame(
            deviceID: "builtin",
            timestamp: 1.1,
            touches: [TouchSample(id: 1, point: TrackpadPoint(x: 0.40, y: 0.50))]
        )))
        _ = sm.handle(.touchFrame(TouchFrame(
            deviceID: "builtin",
            timestamp: 1.2,
            touches: [TouchSample(id: 1, point: TrackpadPoint(x: 0.65, y: 0.50))]
        )))
        if case .centerPending = sm.state {
            XCTAssertFalse(sm.state.shouldSuppressPointerAndClicks)
        } else {
            XCTFail("Com gestos no centro desativados, arrasto no centro deve permanecer .centerPending, obtido \(sm.state)")
        }
    }
}
