import XCTest
@testable import TrilhaCore

final class StrokeRecognizerTests: XCTestCase {
    private let recognizer = StrokeRecognizer()

    private func makeLineStroke(from start: TrackpadPoint, to end: TrackpadPoint, steps: Int = 20, jitter: Double = 0.0) -> [TrackpadPoint] {
        (0...steps).map { i in
            let t = Double(i) / Double(steps)
            let offset = (i % 2 == 0 ? jitter : -jitter)
            return TrackpadPoint(
                x: start.x + (end.x - start.x) * t + offset,
                y: start.y + (end.y - start.y) * t
            )
        }
    }

    private func makeVShape(offsetX: Double = 0.0) -> [TrackpadPoint] {
        let leftLeg = makeLineStroke(
            from: TrackpadPoint(x: 0.25 + offsetX, y: 0.75),
            to: TrackpadPoint(x: 0.50 + offsetX, y: 0.25),
            steps: 12
        )
        let rightLeg = makeLineStroke(
            from: TrackpadPoint(x: 0.50 + offsetX, y: 0.25),
            to: TrackpadPoint(x: 0.75 + offsetX, y: 0.75),
            steps: 12
        )
        return leftLeg + rightLeg.dropFirst()
    }

    private func makeCircleStroke(radius: Double = 0.22) -> [TrackpadPoint] {
        (0...32).map { i in
            let angle = (Double(i) / 32.0) * 2.0 * Double.pi
            return TrackpadPoint(x: 0.5 + cos(angle) * radius, y: 0.5 + sin(angle) * radius)
        }
    }

    func testRequiresThreeExamples() {
        let s1 = makeVShape()
        let s2 = makeVShape(offsetX: 0.01)
        let result = recognizer.buildValidatedTemplate(
            name: "V",
            action: .editPaste,
            rawExamples: [s1, s2],
            existingTemplates: []
        )
        if case .failure(.insufficientExamples(let required, let provided)) = result {
            XCTAssertEqual(required, 3)
            XCTAssertEqual(provided, 2)
        } else {
            XCTFail("Deveria rejeitar menos de 3 exemplos")
        }
    }

    func testRejectsInconsistentTrainingExamples() {
        let result = recognizer.buildValidatedTemplate(
            name: "Bagunçado",
            action: .spotlight,
            rawExamples: [
                makeVShape(),
                makeCircleStroke(),
                makeLineStroke(from: TrackpadPoint(x: 0.2, y: 0.5), to: TrackpadPoint(x: 0.8, y: 0.5))
            ],
            existingTemplates: []
        )
        if case .failure(.inconsistentExamples) = result {
            // OK
        } else {
            XCTFail("Deveria rejeitar exemplos inconsistentes entre si")
        }
    }

    func testRejectsTooSimilarTemplateAndSupportsExtraExamples() throws {
        let vExamples = [makeVShape(offsetX: 0.0), makeVShape(offsetX: 0.01), makeVShape(offsetX: -0.01)]
        let firstResult = recognizer.buildValidatedTemplate(
            name: "Letra V",
            action: .editPaste,
            rawExamples: vExamples,
            existingTemplates: []
        )
        let vTemplate = try firstResult.get()
        XCTAssertEqual(vTemplate.examples.count, 3)

        // Tentar cadastrar outro "V" quase idêntico deve ser rejeitado por similaridade
        let duplicateResult = recognizer.buildValidatedTemplate(
            name: "Outro V",
            action: .editCopy,
            rawExamples: [makeVShape(offsetX: 0.005), makeVShape(offsetX: -0.005), makeVShape(offsetX: 0.0)],
            existingTemplates: [vTemplate]
        )
        if case .failure(.tooSimilarToExisting(let existingName, _)) = duplicateResult {
            XCTAssertEqual(existingName, "Letra V")
        } else {
            XCTFail("Deveria rejeitar forma muito semelhante a 'Letra V'")
        }

        // Adicionar 4o exemplo extra válido deve ser aceito
        let reinforced = try recognizer.appendValidatedExample(
            rawPoints: makeVShape(offsetX: 0.02),
            to: vTemplate,
            existingTemplates: [vTemplate]
        ).get()
        XCTAssertEqual(reinforced.examples.count, 4)

        // Forma distinta (Círculo) deve ser aceita e reconhecida corretamente
        let circleTemplate = try recognizer.buildValidatedTemplate(
            name: "Círculo",
            action: .navigateReload,
            rawExamples: [makeCircleStroke(radius: 0.20), makeCircleStroke(radius: 0.22), makeCircleStroke(radius: 0.24)],
            existingTemplates: [reinforced]
        ).get()

        let matchV = recognizer.recognize(rawPoints: makeVShape(), templates: [reinforced, circleTemplate])
        if case .matched(let matched, let score) = matchV {
            XCTAssertEqual(matched.name, "Letra V")
            XCTAssertGreaterThan(score, 0.85)
        } else {
            XCTFail("Deveria reconhecer 'Letra V', obtido \(matchV)")
        }
    }
}
