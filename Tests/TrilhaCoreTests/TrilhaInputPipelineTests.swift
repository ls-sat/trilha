import XCTest
@testable import TrilhaCore

final class TrilhaInputPipelineTests: XCTestCase {
    func testSimulatorNeverBlocksOrResetsHardwareAndNeverSuppressesPointer() {
        let pipeline = TrilhaInputPipeline(
            settings: .default,
            hardwareLayout: PresetCatalog.defaultGlobalLayout
        )

        // 1. Simula a abertura da aba Simulador (modifierLocked = true + arraste na borda esquerda).
        let simArm = pipeline.handleSimulator(.modifierChanged(ModifierState(rightCommand: true), timestamp: 1.0))
        XCTAssertEqual(pipeline.simulatorState, .armed)
        XCTAssertFalse(simArm.shouldSuppressHardwarePointer)
        XCTAssertEqual(pipeline.hardwareState, .idle)

        let simTouchStart = pipeline.handleSimulator(.touchFrame(TouchFrame(
            deviceID: "simulator",
            timestamp: 1.1,
            touches: [TouchSample(id: 101, point: TrackpadPoint(x: 0.05, y: 0.30))]
        )))
        XCTAssertFalse(simTouchStart.shouldSuppressHardwarePointer, "O Simulador nunca pode ativar supressão de ponteiro real.")
        XCTAssertTrue(pipeline.simulatorState.shouldSuppressPointerAndClicks)

        let simDrag = pipeline.handleSimulator(.touchFrame(TouchFrame(
            deviceID: "simulator",
            timestamp: 1.2,
            touches: [TouchSample(id: 101, point: TrackpadPoint(x: 0.05, y: 0.50))]
        )))
        XCTAssertFalse(simDrag.shouldSuppressHardwarePointer)
        XCTAssertTrue(simDrag.suppressSystemActions, "Modo Seguro (dry-run) deve permanecer ativo por padrão no Simulador.")
        XCTAssertTrue(simDrag.effects.contains(.triggerAction(.brightnessUp, source: .slider(edge: .left))))

        // 2. Enquanto o Simulador ainda está ativo, eventos reais de hardware DEVEM funcionar normalmente.
        let hwArm = pipeline.handleHardware(.modifierChanged(ModifierState(rightCommand: true), timestamp: 2.0))
        XCTAssertEqual(pipeline.hardwareState, .armed)
        XCTAssertFalse(hwArm.shouldSuppressHardwarePointer)
        XCTAssertEqual(pipeline.counters.modifierArmedTransitions, 1)

        let hwStart = pipeline.handleHardware(.touchFrame(TouchFrame(
            deviceID: "mt-builtin",
            timestamp: 2.1,
            touches: [TouchSample(id: 1, point: TrackpadPoint(x: 0.05, y: 0.30))]
        )))
        XCTAssertTrue(hwStart.shouldSuppressHardwarePointer)

        let hwDrag = pipeline.handleHardware(.touchFrame(TouchFrame(
            deviceID: "mt-builtin",
            timestamp: 2.2,
            touches: [TouchSample(id: 1, point: TrackpadPoint(x: 0.05, y: 0.45))]
        )))
        XCTAssertTrue(hwDrag.shouldSuppressHardwarePointer)
        XCTAssertFalse(hwDrag.suppressSystemActions)
        XCTAssertTrue(hwDrag.effects.contains(.triggerAction(.brightnessUp, source: .slider(edge: .left))))

        // 3. O estado do Simulador permanece intacto e independente.
        if case .sliderActive(_, let simDev, _, _, _, _) = pipeline.simulatorState {
            XCTAssertEqual(simDev, "simulator")
        } else {
            XCTFail("Estado do Simulador foi alterado indevidamente pelo fluxo de hardware: \(pipeline.simulatorState)")
        }
    }

    func testLiveHardwareResumesCleanlyAfterSimulatedInteractionAndReset() {
        let pipeline = TrilhaInputPipeline(
            settings: .default,
            hardwareLayout: PresetCatalog.defaultGlobalLayout
        )

        _ = pipeline.handleSimulator(.modifierChanged(ModifierState(rightCommand: true), timestamp: 1.0))
        _ = pipeline.handleSimulator(.touchFrame(TouchFrame(
            deviceID: "simulator",
            timestamp: 1.1,
            touches: [TouchSample(id: 101, point: TrackpadPoint(x: 0.50, y: 0.92))]
        )))
        _ = pipeline.resetSimulator(reason: "Reset manual no Simulador")
        XCTAssertEqual(pipeline.simulatorState, .idle)

        // Entrada real imediatamente após interação e reset no Simulador.
        _ = pipeline.handleHardware(.modifierChanged(ModifierState(rightCommand: true), timestamp: 2.0))
        XCTAssertEqual(pipeline.hardwareState, .armed)
        _ = pipeline.handleHardware(.touchFrame(TouchFrame(
            deviceID: "mt-builtin",
            timestamp: 2.1,
            touches: [TouchSample(id: 7, point: TrackpadPoint(x: 0.50, y: 0.92))]
        )))
        let lift = pipeline.handleHardware(.touchFrame(TouchFrame(
            deviceID: "mt-builtin",
            timestamp: 2.2,
            touches: []
        )))
        XCTAssertTrue(lift.effects.contains(.triggerAction(.mediaPlayPause, source: .topButton(index: 1, label: "Reproduzir"))))
    }

    func testSimulatorPreviewLayoutDoesNotAlterHardwareLayout() {
        let globalLayout = PresetCatalog.defaultGlobalLayout
        var previewLayout = globalLayout
        previewLayout.id = "preview-custom"
        previewLayout.name = "Pré-visualização Customizada"
        previewLayout.leftSlider = SliderConfig(action: .volume, stepDistance: 0.065)

        let pipeline = TrilhaInputPipeline(
            settings: .default,
            hardwareLayout: globalLayout,
            simulatorLayout: previewLayout
        )

        _ = pipeline.handleSimulator(.modifierChanged(ModifierState(rightCommand: true), timestamp: 1.0))
        _ = pipeline.handleSimulator(.touchFrame(TouchFrame(
            deviceID: "simulator",
            timestamp: 1.1,
            touches: [TouchSample(id: 1, point: TrackpadPoint(x: 0.05, y: 0.30))]
        )))
        let simMove = pipeline.handleSimulator(.touchFrame(TouchFrame(
            deviceID: "simulator",
            timestamp: 1.2,
            touches: [TouchSample(id: 1, point: TrackpadPoint(x: 0.05, y: 0.45))]
        )))
        XCTAssertTrue(simMove.effects.contains(.triggerAction(.volumeUp, source: .slider(edge: .left))))

        // Hardware continua usando o layout global (Brilho na borda esquerda).
        _ = pipeline.handleHardware(.modifierChanged(ModifierState(rightCommand: true), timestamp: 2.0))
        _ = pipeline.handleHardware(.touchFrame(TouchFrame(
            deviceID: "mt-builtin",
            timestamp: 2.1,
            touches: [TouchSample(id: 2, point: TrackpadPoint(x: 0.05, y: 0.30))]
        )))
        let hwMove = pipeline.handleHardware(.touchFrame(TouchFrame(
            deviceID: "mt-builtin",
            timestamp: 2.2,
            touches: [TouchSample(id: 2, point: TrackpadPoint(x: 0.05, y: 0.45))]
        )))
        XCTAssertTrue(hwMove.effects.contains(.triggerAction(.brightnessUp, source: .slider(edge: .left))))
    }

    func testLiveDiagnosticTestModeTracksStepsWithoutSystemActionsOrPointerSuppression() {
        let pipeline = TrilhaInputPipeline(
            settings: .default,
            hardwareLayout: PresetCatalog.defaultGlobalLayout
        )
        pipeline.isLiveDiagnosticTestActive = true

        // Deixa o Simulador armado para provar que o Teste ao Vivo não altera a pré-visualização.
        _ = pipeline.handleSimulator(.modifierChanged(ModifierState(rightCommand: true), timestamp: 0.5))
        XCTAssertEqual(pipeline.simulatorState, .armed)

        let arm = pipeline.handleHardware(.modifierChanged(ModifierState(rightCommand: true), timestamp: 1.0))
        XCTAssertEqual(pipeline.hardwareState, .armed)
        XCTAssertTrue(pipeline.counters.sawHardwareModifierArmed)
        XCTAssertFalse(arm.shouldSuppressHardwarePointer)
        XCTAssertTrue(arm.suppressSystemActions)

        let down = pipeline.handleHardware(.touchFrame(TouchFrame(
            deviceID: "mt-builtin",
            timestamp: 1.1,
            touches: [TouchSample(id: 1, point: TrackpadPoint(x: 0.05, y: 0.30))]
        )))
        XCTAssertFalse(down.shouldSuppressHardwarePointer, "Teste ao Vivo nunca deve suprimir ponteiro.")
        XCTAssertTrue(down.suppressSystemActions)
        XCTAssertTrue(pipeline.counters.sawHardwareSingleTouchWhileArmed)
        XCTAssertTrue(pipeline.counters.sawHardwareZoneCapture)

        let drag = pipeline.handleHardware(.touchFrame(TouchFrame(
            deviceID: "mt-builtin",
            timestamp: 1.2,
            touches: [TouchSample(id: 1, point: TrackpadPoint(x: 0.05, y: 0.45))]
        )))
        XCTAssertFalse(drag.shouldSuppressHardwarePointer)
        XCTAssertTrue(drag.suppressSystemActions)
        XCTAssertTrue(drag.effects.contains(.triggerAction(.brightnessUp, source: .slider(edge: .left))))

        _ = pipeline.handleHardware(.modifierChanged(.none, timestamp: 1.3))
        XCTAssertEqual(pipeline.hardwareState, .idle)
        XCTAssertTrue(pipeline.counters.sawHardwareFailOpenRelease)
        XCTAssertEqual(pipeline.simulatorState, .armed, "Teste ao Vivo não deve alterar o estado do Simulador.")
    }

    func testExactSideModifierFlagsDecodingAndValidation() {
        // Decodificação exata dos bits de dispositivo do Quartz (IOLLEvent.h).
        let rightCmd = ModifierState.fromQuartzRawFlags(0x0010_0010)
        XCTAssertTrue(rightCmd.rightCommand)
        XCTAssertFalse(rightCmd.leftCommand)
        XCTAssertEqual(rightCmd.activeSummaryPTBR, "⌘ Dir.")

        let leftCmd = ModifierState.fromQuartzRawFlags(0x0010_0008)
        XCTAssertTrue(leftCmd.leftCommand)
        XCTAssertFalse(leftCmd.rightCommand)

        let rightCtrl = ModifierState.fromQuartzRawFlags(0x0004_2000)
        XCTAssertTrue(rightCtrl.rightControl)
        XCTAssertFalse(rightCtrl.leftControl)

        let exactRightCmd = ModifierTriggerConfig(
            triggers: [.rightCommand],
            matchMode: .anyConfigured,
            requireExactModifiers: true
        )
        XCTAssertTrue(exactRightCmd.isActive(for: ModifierState(rightCommand: true)))
        XCTAssertFalse(exactRightCmd.isActive(for: ModifierState(leftCommand: true)))
        XCTAssertFalse(exactRightCmd.isActive(for: ModifierState(leftCommand: true, rightCommand: true)))
        XCTAssertFalse(exactRightCmd.isActive(for: ModifierState(rightCommand: true, leftShift: true)))

        let exactEitherCmd = ModifierTriggerConfig(
            triggers: [ModifierKeySpec(kind: .command, side: .either)],
            matchMode: .anyConfigured,
            requireExactModifiers: true
        )
        XCTAssertTrue(exactEitherCmd.isActive(for: ModifierState(leftCommand: true)))
        XCTAssertTrue(exactEitherCmd.isActive(for: ModifierState(rightCommand: true)))
        XCTAssertFalse(exactEitherCmd.isActive(for: ModifierState(rightCommand: true, leftOption: true)))
    }

    func testActiveDeviceAndIdleFrameGateWithMultipleTrackpads() {
        let pipeline = TrilhaInputPipeline(
            settings: .default,
            hardwareLayout: PresetCatalog.defaultGlobalLayout
        )

        // Quadros recebidos enquanto inativo (.idle) devem ser contabilizados no diagnóstico sem armar.
        let idleFrame = pipeline.handleHardware(.touchFrame(TouchFrame(
            deviceID: "mt-builtin",
            timestamp: 0.5,
            touches: [TouchSample(id: 1, point: TrackpadPoint(x: 0.50, y: 0.50))]
        )))
        XCTAssertEqual(pipeline.hardwareState, .idle)
        XCTAssertFalse(idleFrame.shouldSuppressHardwarePointer)
        XCTAssertEqual(pipeline.counters.touchFramesReceived, 1)
        XCTAssertEqual(pipeline.counters.touchFramesWithActiveContacts, 1)
        XCTAssertEqual(pipeline.counters.touchFramesProcessedWhileArmed, 0)

        // Arma e inicia deslizador no trackpad integrado.
        _ = pipeline.handleHardware(.modifierChanged(ModifierState(rightCommand: true), timestamp: 1.0))
        _ = pipeline.handleHardware(.touchFrame(TouchFrame(
            deviceID: "mt-builtin",
            timestamp: 1.1,
            touches: [TouchSample(id: 1, point: TrackpadPoint(x: 0.05, y: 0.30))]
        )))
        XCTAssertTrue(pipeline.hardwareState.shouldSuppressPointerAndClicks)

        // Quadro vazio de um segundo trackpad (Magic Trackpad) NÃO deve encerrar o gesto do trackpad integrado.
        _ = pipeline.handleHardware(.touchFrame(TouchFrame(
            deviceID: "mt-magic",
            timestamp: 1.15,
            touches: []
        )))
        if case .sliderActive(_, let owner, _, _, _, _) = pipeline.hardwareState {
            XCTAssertEqual(owner, "mt-builtin")
        } else {
            XCTFail("Quadro vazio de outro dispositivo encerrou o deslizador ativo.")
        }

        // Dois dedos no Magic Trackpad entram em passthrough fail-open; quadro vazio do integrado não deve encerrar o passthrough.
        _ = pipeline.handleHardware(.touchFrame(TouchFrame(
            deviceID: "mt-magic",
            timestamp: 1.2,
            touches: [
                TouchSample(id: 10, point: TrackpadPoint(x: 0.40, y: 0.50)),
                TouchSample(id: 11, point: TrackpadPoint(x: 0.60, y: 0.50))
            ]
        )))
        XCTAssertEqual(pipeline.hardwareState, .passthroughMultiTouch)

        _ = pipeline.handleHardware(.touchFrame(TouchFrame(
            deviceID: "mt-builtin",
            timestamp: 1.25,
            touches: []
        )))
        XCTAssertEqual(pipeline.hardwareState, .passthroughMultiTouch)

        // Quando o Magic Trackpad levanta os dedos, volta para .armed.
        _ = pipeline.handleHardware(.touchFrame(TouchFrame(
            deviceID: "mt-magic",
            timestamp: 1.3,
            touches: []
        )))
        XCTAssertEqual(pipeline.hardwareState, .armed)
    }
}
