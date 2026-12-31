import SwiftUI
import TrilhaCore

/// Tela de treinamento de formas de traço único na área central:
/// exige 3 exemplos consistentes, rejeita formas ambíguas ou semelhantes a existentes
/// e permite adicionar exemplos extras para reforçar o reconhecimento.
@MainActor
public struct GestureTrainerView: View {
    @ObservedObject var controller: TrilhaAppController

    @State private var selectedLayoutID: String = PresetCatalog.defaultGlobalID
    @State private var newGestureName: String = ""
    @State private var selectedAction: TrilhaAction = .mediaPlayPause
    @State private var capturedExamples: [[TrackpadPoint]] = []
    @State private var currentStroke: [TrackpadPoint] = []
    @State private var statusMessage: String?
    @State private var isErrorMessage: Bool = false
    @State private var reinforcingGestureID: String?

    public init(controller: TrilhaAppController) {
        self.controller = controller
    }

    private var currentLayout: TrackpadLayout {
        controller.layouts.first(where: { $0.id == selectedLayoutID }) ?? controller.activeLayout
    }

    public var body: some View {
        HStack(alignment: .top, spacing: 20) {
            trainingColumn
                .frame(minWidth: 380)

            existingGesturesColumn
                .frame(minWidth: 280, maxWidth: 340)
        }
        .padding(20)
        .onAppear {
            selectedLayoutID = controller.activeLayout.id
        }
    }

    private var trainingColumn: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(reinforcingGestureID == nil ? "Treinar Nova Forma (3 exemplos)" : "Adicionar Exemplo Extra")
                .font(.title2.bold())

            Picker("Layout de destino:", selection: $selectedLayoutID) {
                ForEach(controller.layouts) { layout in
                    Text(layout.name).tag(layout.id)
                }
            }
            .pickerStyle(.menu)

            if reinforcingGestureID == nil {
                TextField("Nome da forma (ex.: Círculo, Seta Direita, Letra Z)", text: $newGestureName)
                    .textFieldStyle(.roundedBorder)

                ActionEditorPopoverButton(label: "Ação ao reconhecer", action: $selectedAction)
            } else {
                HStack {
                    Text("Desenhe 1 novo traço compatível para reforçar a forma selecionada.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Cancelar reforço") {
                        reinforcingGestureID = nil
                        currentStroke = []
                    }
                    .controlSize(.small)
                }
            }

            // Área de desenho interativa
            GeometryReader { geo in
                let size = geo.size
                ZStack {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Color(red: 0.10, green: 0.12, blue: 0.15))
                        .overlay(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .strokeBorder(Color.mint.opacity(0.55), lineWidth: 1.5)
                        )

                    if capturedExamples.isEmpty && currentStroke.isEmpty {
                        VStack(spacing: 6) {
                            Image(systemName: "scribble.variable")
                                .font(.largeTitle)
                                .foregroundStyle(.mint.opacity(0.7))
                            Text("Desenhe com um traço contínuo aqui")
                                .font(.subheadline)
                                .foregroundStyle(.white.opacity(0.75))
                        }
                    }

                    // Fantasma dos exemplos já capturados
                    ForEach(Array(capturedExamples.enumerated()), id: \.offset) { _, stroke in
                        strokePath(stroke, in: size)
                            .stroke(Color.white.opacity(0.22), style: StrokeStyle(lineWidth: 2, lineCap: .round))
                    }

                    // Traço atual
                    if currentStroke.count >= 2 {
                        strokePath(currentStroke, in: size)
                            .stroke(Color.mint, style: StrokeStyle(lineWidth: 3.5, lineCap: .round, lineJoin: .round))
                    }
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            let nx = max(0, min(1, Double(value.location.x / max(1, size.width))))
                            let ny = max(0, min(1, 1.0 - Double(value.location.y / max(1, size.height))))
                            currentStroke.append(TrackpadPoint(x: nx, y: ny))
                        }
                        .onEnded { _ in
                            finishStroke()
                        }
                )
            }
            .frame(height: 230)

            HStack {
                if reinforcingGestureID == nil {
                    Text("Exemplos capturados: \(capturedExamples.count)/\(StrokeRecognizer.minimumTrainingExamples)")
                        .font(.caption.bold())
                        .foregroundStyle(capturedExamples.count >= StrokeRecognizer.minimumTrainingExamples ? .green : .secondary)

                    Spacer()

                    Button("Limpar") {
                        capturedExamples = []
                        currentStroke = []
                        statusMessage = nil
                    }
                    .disabled(capturedExamples.isEmpty)

                    Button("Salvar Forma") {
                        saveNewGesture()
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(
                        capturedExamples.count < StrokeRecognizer.minimumTrainingExamples ||
                        newGestureName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    )
                }
            }

            if let msg = statusMessage {
                Text(msg)
                    .font(.caption)
                    .foregroundStyle(isErrorMessage ? .orange : .green)
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 8).fill((isErrorMessage ? Color.orange : Color.green).opacity(0.12)))
            }
        }
    }

    private var existingGesturesColumn: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Formas em \"\(currentLayout.name)\"")
                .font(.headline)

            if currentLayout.gestures.isEmpty {
                Text("Nenhuma forma treinada neste layout ainda.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.top, 8)
            } else {
                List {
                    ForEach(currentLayout.gestures) { gesture in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(gesture.name).font(.subheadline.bold())
                                Spacer()
                                Text("\(gesture.examples.count) ex.")
                                    .font(.caption2)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Capsule().fill(Color.mint.opacity(0.2)))
                            }
                            ActionEditorPopoverButton(action: Binding(
                                get: { gesture.action },
                                set: { newAction in
                                    updateGestureAction(id: gesture.id, action: newAction)
                                }
                            ))

                            HStack {
                                Button("+ Exemplo extra") {
                                    reinforcingGestureID = gesture.id
                                    statusMessage = "Desenhe um traço extra para '\(gesture.name)'."
                                    isErrorMessage = false
                                }
                                .controlSize(.small)

                                Spacer()

                                Button("Remover", role: .destructive) {
                                    removeGesture(id: gesture.id)
                                }
                                .controlSize(.small)
                            }
                            .padding(.top, 2)
                        }
                        .padding(.vertical, 4)
                    }
                }
                .listStyle(.inset)
            }
        }
    }

    private func strokePath(_ points: [TrackpadPoint], in size: CGSize) -> Path {
        Path { path in
            for (idx, pt) in points.enumerated() {
                let cg = CGPoint(x: CGFloat(pt.x) * size.width, y: CGFloat(1.0 - pt.y) * size.height)
                if idx == 0 { path.move(to: cg) } else { path.addLine(to: cg) }
            }
        }
    }

    private func finishStroke() {
        let stroke = currentStroke
        currentStroke = []
        guard stroke.count >= StrokeRecognizer.minimumPointCount else {
            statusMessage = "Traço muito curto. Desenhe um movimento mais amplo."
            isErrorMessage = true
            return
        }

        if let targetID = reinforcingGestureID {
            let result = controller.addExtraExampleToGesture(
                in: selectedLayoutID,
                gestureID: targetID,
                rawPoints: stroke
            )
            switch result {
            case .success(let updated):
                statusMessage = "Exemplo extra adicionado a '\(updated.name)' (total: \(updated.examples.count))."
                isErrorMessage = false
                reinforcingGestureID = nil
            case .failure(let err):
                statusMessage = err.localizedDescription
                isErrorMessage = true
            }
            return
        }

        capturedExamples.append(stroke)
        statusMessage = "Exemplo \(capturedExamples.count) capturado."
        isErrorMessage = false
    }

    private func saveNewGesture() {
        let result = controller.trainNewGesture(
            in: selectedLayoutID,
            name: newGestureName,
            action: selectedAction,
            rawExamples: capturedExamples
        )
        switch result {
        case .success(let created):
            statusMessage = "Forma '\(created.name)' salva e pronta para uso!"
            isErrorMessage = false
            newGestureName = ""
            capturedExamples = []
        case .failure(let err):
            statusMessage = err.localizedDescription
            isErrorMessage = true
        }
    }

    private func updateGestureAction(id: String, action: TrilhaAction) {
        var updated = currentLayout
        if let idx = updated.gestures.firstIndex(where: { $0.id == id }) {
            updated.gestures[idx].action = action
            controller.updateLayout(updated)
        }
    }

    private func removeGesture(id: String) {
        var updated = currentLayout
        updated.gestures.removeAll { $0.id == id }
        controller.updateLayout(updated)
    }
}
