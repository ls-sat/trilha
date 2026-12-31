import Foundation

/// Erro de validação ao treinar uma forma de traço único ou adicionar exemplos extras.
public enum StrokeTrainingError: Error, Equatable, LocalizedError, Sendable {
    case insufficientExamples(required: Int, provided: Int)
    case strokeTooShort(exampleIndex: Int)
    case inconsistentExamples(minPairScore: Double, requiredScore: Double)
    case tooSimilarToExisting(existingName: String, score: Double)
    case extraExampleInconsistent(score: Double, requiredScore: Double)

    public var errorDescription: String? {
        switch self {
        case .insufficientExamples(let required, let provided):
            return "São necessários pelo menos \(required) exemplos para treinar a forma (fornecidos: \(provided))."
        case .strokeTooShort(let index):
            return "O exemplo \(index + 1) é muito curto ou possui poucos pontos. Desenhe um traço mais amplo."
        case .inconsistentExamples(let minScore, let required):
            return String(
                format: "Os exemplos desenhados estão muito diferentes entre si (consistência %.0f%%; mínimo %.0f%%). Tente repetir o mesmo traço.",
                minScore * 100, required * 100
            )
        case .tooSimilarToExisting(let existingName, let score):
            return String(
                format: "Esta forma é muito parecida com \"%@\" (similaridade %.0f%%) e causaria ambiguidade.",
                existingName, score * 100
            )
        case .extraExampleInconsistent(let score, let required):
            return String(
                format: "O exemplo extra difere muito desta forma (compatibilidade %.0f%%; mínimo %.0f%%).",
                score * 100, required * 100
            )
        }
    }
}

/// Resultado do reconhecimento de um traço único desenhado na área central.
public enum StrokeRecognitionResult: Equatable, Sendable {
    case matched(template: DrawnGestureTemplate, score: Double)
    case ambiguous(candidates: [String], bestScore: Double)
    case noMatch(bestScore: Double)
    case tooShort
}

/// Reconhecedor determinístico de formas de traço único (inspirado no algoritmo $1 Unistroke,
/// com normalização preservando proporção para linhas retas e rejeição de ambiguidade).
public struct StrokeRecognizer: Sendable {
    public static let minimumTrainingExamples = 3
    public static let resampleCount = 48
    public static let minimumPathLength = 0.08
    public static let minimumPointCount = 5
    public static let trainingConsistencyThreshold = 0.72
    public static let conflictSimilarityThreshold = 0.85
    public static let ambiguityMargin = 0.055

    public init() {}

    /// Valida 3 ou mais exemplos e cria um novo `DrawnGestureTemplate`, rejeitando
    /// exemplos curtos, inconsistentes entre si ou ambíguos frente a formas já existentes.
    public func buildValidatedTemplate(
        id: String = UUID().uuidString,
        name: String,
        action: TrilhaAction,
        rawExamples: [[TrackpadPoint]],
        existingTemplates: [DrawnGestureTemplate]
    ) -> Result<DrawnGestureTemplate, StrokeTrainingError> {
        guard rawExamples.count >= Self.minimumTrainingExamples else {
            return .failure(.insufficientExamples(required: Self.minimumTrainingExamples, provided: rawExamples.count))
        }

        var normalizedExamples: [[TrackpadPoint]] = []
        for (idx, raw) in rawExamples.enumerated() {
            guard raw.count >= Self.minimumPointCount, pathLength(raw) >= Self.minimumPathLength else {
                return .failure(.strokeTooShort(exampleIndex: idx))
            }
            normalizedExamples.append(normalize(raw))
        }

        // 1. Verificar consistência interna entre os exemplos fornecidos.
        var minPairScore = 1.0
        for i in 0..<normalizedExamples.count {
            for j in (i + 1)..<normalizedExamples.count {
                let s = similarity(normalizedExamples[i], normalizedExamples[j])
                if s < minPairScore { minPairScore = s }
            }
        }
        if minPairScore < Self.trainingConsistencyThreshold {
            return .failure(.inconsistentExamples(
                minPairScore: minPairScore,
                requiredScore: Self.trainingConsistencyThreshold
            ))
        }

        // 2. Rejeitar se o novo conjunto for muito parecido com um template existente habilitado.
        for existing in existingTemplates where existing.isEnabled && existing.id != id {
            let existingNorms = existing.examples.map { normalize($0.points) }
            guard !existingNorms.isEmpty else { continue }
            var highestCrossScore = 0.0
            for candidate in normalizedExamples {
                for other in existingNorms {
                    let s = similarity(candidate, other)
                    if s > highestCrossScore { highestCrossScore = s }
                }
            }
            if highestCrossScore >= Self.conflictSimilarityThreshold {
                return .failure(.tooSimilarToExisting(existingName: existing.name, score: highestCrossScore))
            }
        }

        let storedExamples = normalizedExamples.map { StrokeExample(points: $0) }
        let template = DrawnGestureTemplate(
            id: id,
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            action: action,
            examples: storedExamples,
            isEnabled: true
        )
        return .success(template)
    }

    /// Valida e adiciona um exemplo extra a uma forma existente para melhorar robustez.
    public func appendValidatedExample(
        rawPoints: [TrackpadPoint],
        to template: DrawnGestureTemplate,
        existingTemplates: [DrawnGestureTemplate]
    ) -> Result<DrawnGestureTemplate, StrokeTrainingError> {
        guard rawPoints.count >= Self.minimumPointCount, pathLength(rawPoints) >= Self.minimumPathLength else {
            return .failure(.strokeTooShort(exampleIndex: template.examples.count))
        }

        let normalized = normalize(rawPoints)
        let ownNorms = template.examples.map { normalize($0.points) }
        let bestOwnScore = ownNorms.map { similarity(normalized, $0) }.max() ?? 0.0
        if bestOwnScore < Self.trainingConsistencyThreshold {
            return .failure(.extraExampleInconsistent(
                score: bestOwnScore,
                requiredScore: Self.trainingConsistencyThreshold
            ))
        }

        // Garante que o exemplo extra não colida com outra forma existente.
        for other in existingTemplates where other.isEnabled && other.id != template.id {
            let otherBest = other.examples.map { similarity(normalized, normalize($0.points)) }.max() ?? 0.0
            if otherBest >= Self.conflictSimilarityThreshold && otherBest >= bestOwnScore - Self.ambiguityMargin {
                return .failure(.tooSimilarToExisting(existingName: other.name, score: otherBest))
            }
        }

        var updated = template
        updated.examples.append(StrokeExample(points: normalized))
        return .success(updated)
    }

    /// Reconhece um traço desenhado comparando com os templates habilitados do layout.
    public func recognize(
        rawPoints: [TrackpadPoint],
        templates: [DrawnGestureTemplate],
        threshold: Double = 0.78
    ) -> StrokeRecognitionResult {
        guard rawPoints.count >= Self.minimumPointCount, pathLength(rawPoints) >= Self.minimumPathLength else {
            return .tooShort
        }

        let enabled = templates.filter { $0.isEnabled && !$0.examples.isEmpty }
        guard !enabled.isEmpty else {
            return .noMatch(bestScore: 0.0)
        }

        let candidate = normalize(rawPoints)
        var scored: [(template: DrawnGestureTemplate, score: Double)] = []
        scored.reserveCapacity(enabled.count)

        for template in enabled {
            let bestForTemplate = template.examples
                .map { similarity(candidate, normalize($0.points)) }
                .max() ?? 0.0
            scored.append((template: template, score: bestForTemplate))
        }

        scored.sort { $0.score > $1.score }
        guard let top = scored.first else {
            return .noMatch(bestScore: 0.0)
        }

        guard top.score >= threshold else {
            return .noMatch(bestScore: top.score)
        }

        if scored.count >= 2 {
            let runnerUp = scored[1]
            if runnerUp.score >= threshold && (top.score - runnerUp.score) < Self.ambiguityMargin {
                return .ambiguous(
                    candidates: [top.template.name, runnerUp.template.name],
                    bestScore: top.score
                )
            }
        }

        return .matched(template: top.template, score: top.score)
    }

    // MARK: - Normalização e Similaridade

    /// Normaliza um traço: reamostra em `N` pontos equidistantes, centraliza na origem e escala
    /// uniformemente mantendo proporção para preservar distinção entre retas horizontais/verticais e formas 2D.
    public func normalize(_ points: [TrackpadPoint]) -> [TrackpadPoint] {
        let resampled = resample(points, count: Self.resampleCount)
        let centered = translateToOrigin(resampled)
        return scaleUniformly(centered)
    }

    /// Calcula similaridade normalizada no intervalo `[0.0, 1.0]` entre dois traços já normalizados.
    public func similarity(_ a: [TrackpadPoint], _ b: [TrackpadPoint]) -> Double {
        guard a.count == b.count, !a.isEmpty else { return 0.0 }
        var totalDistance = 0.0
        for i in 0..<a.count {
            totalDistance += a[i].distance(to: b[i])
        }
        let meanDistance = totalDistance / Double(a.count)
        // Diagonal máxima aproximada de um quadrado unitário centrado em [-0.5, 0.5] é sqrt(2) ~= 1.4142
        let normalized = 1.0 - (meanDistance / 0.85)
        return max(0.0, min(1.0, normalized))
    }

    public func pathLength(_ points: [TrackpadPoint]) -> Double {
        guard points.count >= 2 else { return 0.0 }
        var total = 0.0
        for i in 1..<points.count {
            total += points[i - 1].distance(to: points[i])
        }
        return total
    }

    private func resample(_ points: [TrackpadPoint], count: Int) -> [TrackpadPoint] {
        guard points.count >= 2, count >= 2 else { return points }
        let totalLength = pathLength(points)
        guard totalLength > 1e-6 else {
            return Array(repeating: points[0], count: count)
        }

        let interval = totalLength / Double(count - 1)
        var working = points
        var result: [TrackpadPoint] = [working[0]]
        var accumulated = 0.0
        var i = 1

        while i < working.count {
            let prev = working[i - 1]
            let curr = working[i]
            let d = prev.distance(to: curr)
            if (accumulated + d) >= interval && d > 1e-9 {
                let t = (interval - accumulated) / d
                let qx = prev.x + t * (curr.x - prev.x)
                let qy = prev.y + t * (curr.y - prev.y)
                let q = TrackpadPoint(x: qx, y: qy)
                result.append(q)
                working.insert(q, at: i)
                accumulated = 0.0
                i += 1
            } else {
                accumulated += d
                i += 1
            }
        }

        while result.count < count {
            result.append(working.last ?? points[0])
        }
        if result.count > count {
            result = Array(result.prefix(count))
        }
        return result
    }

    private func translateToOrigin(_ points: [TrackpadPoint]) -> [TrackpadPoint] {
        guard !points.isEmpty else { return [] }
        let count = Double(points.count)
        let cx = points.reduce(0.0) { $0 + $1.x } / count
        let cy = points.reduce(0.0) { $0 + $1.y } / count
        return points.map { TrackpadPoint(x: $0.x - cx, y: $0.y - cy) }
    }

    private func scaleUniformly(_ points: [TrackpadPoint]) -> [TrackpadPoint] {
        guard !points.isEmpty else { return [] }
        var minX = Double.greatestFiniteMagnitude
        var maxX = -Double.greatestFiniteMagnitude
        var minY = Double.greatestFiniteMagnitude
        var maxY = -Double.greatestFiniteMagnitude

        for p in points {
            if p.x < minX { minX = p.x }
            if p.x > maxX { maxX = p.x }
            if p.y < minY { minY = p.y }
            if p.y > maxY { maxY = p.y }
        }

        let span = max(maxX - minX, maxY - minY)
        guard span > 1e-6 else { return points }
        return points.map { TrackpadPoint(x: $0.x / span, y: $0.y / span) }
    }
}
