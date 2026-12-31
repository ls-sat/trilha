import AppKit
import SwiftUI
import TrilhaCore
import UniformTypeIdentifiers

public enum TrilhaSidebarSection: String, CaseIterable, Identifiable {
    case overview = "Visão Geral"
    case layouts = "Layouts & Presets"
    case gestures = "Gestos Desenhados"
    case simulator = "Simulador"
    case settings = "Configurações"
    case diagnostics = "Diagnóstico"

    public var id: String { rawValue }

    public var symbolName: String {
        switch self {
        case .overview: return "gauge.with.dots.needle.33percent"
        case .layouts: return "square.grid.2x2"
        case .gestures: return "scribble.variable"
        case .simulator: return "rectangle.and.hand.point.up.left"
        case .settings: return "slider.horizontal.3"
        case .diagnostics: return "stethoscope"
        }
    }
}

/// Janela principal nativa SwiftUI do Trilha (pt-BR).
@MainActor
public struct MainWindowView: View {
    @ObservedObject var controller: TrilhaAppController
    @State private var selection: TrilhaSidebarSection? = .overview
    @State private var layoutSearch: String = ""
    @State private var selectedCategory: String = "Todas"
    @State private var editingLayoutID: String? = PresetCatalog.defaultGlobalID
    @State private var importExportBanner: String?

    public init(controller: TrilhaAppController) {
        self.controller = controller
    }

    public var body: some View {
        NavigationSplitView {
            List(TrilhaSidebarSection.allCases, selection: $selection) { section in
                Label(section.rawValue, systemImage: section.symbolName)
                    .tag(section)
            }
            .navigationTitle("Trilha")
            .frame(minWidth: 190)
        } detail: {
            switch selection ?? .overview {
            case .overview:
                overviewView
            case .layouts:
                layoutsView
            case .gestures:
                GestureTrainerView(controller: controller)
            case .simulator:
                SimulatorView(controller: controller)
            case .settings:
                settingsView
            case .diagnostics:
                diagnosticsView
            }
        }
        .frame(minWidth: 880, minHeight: 580)
    }

    // MARK: - Visão Geral

    private var overviewView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Trilha para Trackpad")
                            .font(.largeTitle.bold())
                        Text("Camada de um dedo por modificador — fail-open, multitoque nativo preservado.")
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Toggle("Ativar Trilha", isOn: Binding(
                        get: { controller.isEngineEnabled },
                        set: { controller.setEngineEnabled($0) }
                    ))
                    .toggleStyle(.switch)
                }

                HStack(spacing: 14) {
                    statusTile(
                        title: "Acessibilidade",
                        value: controller.accessibilityGranted ? "Autorizada" : "Pendente",
                        symbol: "hand.raised.fill",
                        tint: controller.accessibilityGranted ? .green : .orange
                    )
                    statusTile(
                        title: "Trackpads",
                        value: controller.multitouchStatus.descriptionPTBR,
                        symbol: "rectangle.inset.filled",
                        tint: .mint
                    )
                    statusTile(
                        title: "Modificador",
                        value: controller.settings.modifierConfig.summaryText,
                        symbol: "command",
                        tint: .blue
                    )
                }

                GroupBox("Contexto Atual") {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Aplicativo em foco:").foregroundStyle(.secondary)
                            Text("\(controller.frontmostAppName) (\(controller.frontmostBundleID ?? "global"))").bold()
                        }
                        HStack {
                            Text("Layout resolvido:").foregroundStyle(.secondary)
                            Text(controller.activeLayout.name).bold().foregroundStyle(.mint)
                        }
                        HStack {
                            Text("Estado real (hardware):").foregroundStyle(.secondary)
                            Text(controller.hardwareInteractionState.statusLabelPTBR)
                        }
                        HStack {
                            Text("Modificadores físicos agora:").foregroundStyle(.secondary)
                            Text(controller.hardwareModifierState.activeSummaryPTBR)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(6)
                }

                if !controller.accessibilityGranted {
                    GroupBox("Permissão Necessária") {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text("O Quartz Event Tap exige permissão de Acessibilidade aprovada por você em Ajustes do Sistema > Privacidade e Segurança > Acessibilidade.")
                                    .font(.callout)
                                Spacer()
                                Button("Solicitar Permissão") {
                                    controller.requestAccessibilityPermission()
                                }
                                .buttonStyle(.borderedProminent)
                            }
                            if controller.isWatchingAccessibilityRetry {
                                Text("Verificação automática ativa: assim que você autorizar nos Ajustes do Sistema, o Trilha ativará os subsistemas nativos.")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(6)
                    }
                }

                HStack(spacing: 12) {
                    Button("Abrir Simulador Seguro") {
                        selection = .simulator
                    }
                    .buttonStyle(.borderedProminent)

                    Button("Reverificar Hardware") {
                        controller.refreshSystemStatusAndStartIfPermitted()
                    }
                    .buttonStyle(.bordered)

                    Button("Reset Fail-Open") {
                        controller.emergencyFailOpenReset(reason: "Acionado na Visão Geral")
                    }
                    .buttonStyle(.bordered)
                }
            }
            .padding(24)
        }
    }

    private func statusTile(title: String, value: String, symbol: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: symbol).foregroundStyle(tint)
                Text(title).font(.caption).foregroundStyle(.secondary)
            }
            Text(value).font(.headline).lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.secondary.opacity(0.09)))
    }

    // MARK: - Layouts & 42 Presets

    private var categories: [String] {
        let unique = Set(controller.layouts.map(\.category))
        return ["Todas"] + unique.sorted()
    }

    private var filteredLayouts: [TrackpadLayout] {
        controller.layouts.filter { layout in
            let catOK = selectedCategory == "Todas" || layout.category == selectedCategory
            let query = layoutSearch.trimmingCharacters(in: .whitespacesAndNewlines)
            if query.isEmpty { return catOK }
            return catOK && (
                layout.name.localizedCaseInsensitiveContains(query) ||
                (layout.bundleIdentifier?.localizedCaseInsensitiveContains(query) ?? false) ||
                layout.description.localizedCaseInsensitiveContains(query)
            )
        }
    }

    private var layoutsView: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                TextField("Buscar nos \(controller.layouts.count) layouts...", text: $layoutSearch)
                    .textFieldStyle(.roundedBorder)
                    .frame(maxWidth: 260)

                Picker("Categoria", selection: $selectedCategory) {
                    ForEach(categories, id: \.self) { cat in
                        Text(cat).tag(cat)
                    }
                }
                .frame(width: 170)

                Spacer()

                Button("Importar JSON") { importJSONFromPanel() }
                Button("Exportar JSON") { exportJSONToPanel() }
            }
            .padding(12)

            if let banner = importExportBanner {
                Text(banner)
                    .font(.caption)
                    .padding(.horizontal, 12)
                    .padding(.bottom, 6)
                    .foregroundStyle(.mint)
            }

            Divider()

            HSplitView {
                List(filteredLayouts, selection: $editingLayoutID) { layout in
                    VStack(alignment: .leading, spacing: 2) {
                        HStack {
                            Text(layout.name).font(.subheadline.bold())
                            Spacer()
                            if layout.id == controller.globalLayoutId {
                                Text("GLOBAL")
                                    .font(.caption2.bold())
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1)
                                    .background(Capsule().fill(Color.mint.opacity(0.25)))
                            }
                        }
                        Text(layout.bundleIdentifier ?? "Fallback global • \(layout.category)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .tag(layout.id)
                }
                .frame(minWidth: 240, maxWidth: 300)

                if let selectedID = editingLayoutID,
                   let layout = controller.layouts.first(where: { $0.id == selectedID }) {
                    layoutEditor(for: layout)
                } else {
                    Text("Selecione um layout para editar.")
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
    }

    private func layoutEditor(for layout: TrackpadLayout) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    VStack(alignment: .leading) {
                        Text(layout.name).font(.title2.bold())
                        Text(layout.description).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Testar no Simulador") {
                        controller.selectLayoutForSimulatorPreview(layout)
                        selection = .simulator
                    }
                    .buttonStyle(.borderedProminent)

                    Button("Duplicar") {
                        let copy = controller.duplicateLayout(layout)
                        editingLayoutID = copy.id
                    }
                }

                GroupBox("Vinculação de Aplicativo") {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Bundle ID:")
                            TextField("vazio = layout global", text: Binding(
                                get: { layout.bundleIdentifier ?? "" },
                                set: { newValue in
                                    var updated = layout
                                    let trimmed = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
                                    updated.bundleIdentifier = trimmed.isEmpty ? nil : trimmed
                                    controller.updateLayout(updated)
                                }
                            ))
                            .textFieldStyle(.roundedBorder)

                            if layout.id != controller.globalLayoutId {
                                Button("Definir como Global") {
                                    controller.globalLayoutId = layout.id
                                    controller.resolveActiveLayout()
                                    controller.saveConfiguration()
                                }
                            }
                        }
                    }
                    .padding(6)
                }

                GroupBox("Deslizadores de Borda") {
                    VStack(alignment: .leading, spacing: 10) {
                        sliderPickerRow(title: "Borda Esquerda:", current: layout.leftSlider.action) { newAction in
                            var updated = layout
                            updated.leftSlider.action = newAction
                            controller.updateLayout(updated)
                        }
                        sliderPickerRow(title: "Borda Direita:", current: layout.rightSlider.action) { newAction in
                            var updated = layout
                            updated.rightSlider.action = newAction
                            controller.updateLayout(updated)
                        }
                        sliderPickerRow(title: "Borda Inferior (opcional):", current: layout.bottomSlider.action) { newAction in
                            var updated = layout
                            updated.bottomSlider.action = newAction
                            controller.updateLayout(updated)
                        }
                    }
                    .padding(6)
                }

                GroupBox("Fileira Superior (\(layout.topButtons.count)/\(TrackpadLayout.maxTopButtons) botões)") {
                    VStack(alignment: .leading, spacing: 10) {
                        Toggle("Ativar fileira superior", isOn: Binding(
                            get: { layout.topRowEnabled },
                            set: { enabled in
                                var updated = layout
                                updated.topRowEnabled = enabled
                                controller.updateLayout(updated)
                            }
                        ))

                        if layout.topRowEnabled {
                            let slots = ZoneGeometry.topButtonSlots(for: layout.topButtons)
                            ForEach(Array(layout.topButtons.enumerated()), id: \.element.id) { idx, btn in
                                VStack(alignment: .leading, spacing: 6) {
                                    HStack(spacing: 8) {
                                        Image(systemName: btn.symbolName)
                                            .frame(width: 18)
                                            .foregroundStyle(.mint)

                                        TextField("Rótulo", text: Binding(
                                            get: { btn.label },
                                            set: { newLabel in
                                                var updated = layout
                                                guard idx < updated.topButtons.count else { return }
                                                updated.topButtons[idx].label = newLabel
                                                controller.updateLayout(updated)
                                            }
                                        ))
                                        .textFieldStyle(.roundedBorder)
                                        .frame(width: 130)

                                        ActionEditorPopoverButton(action: Binding(
                                            get: { btn.action },
                                            set: { newAction in
                                                var updated = layout
                                                guard idx < updated.topButtons.count else { return }
                                                updated.topButtons[idx].action = newAction
                                                updated.topButtons[idx].symbolName = newAction.systemSymbolName
                                                controller.updateLayout(updated)
                                            }
                                        ))

                                        if layout.topButtons.count > TrackpadLayout.minTopButtons {
                                            Button(role: .destructive) {
                                                var updated = layout
                                                guard idx < updated.topButtons.count else { return }
                                                updated.topButtons.remove(at: idx)
                                                controller.updateLayout(updated)
                                            } label: {
                                                Image(systemName: "trash")
                                            }
                                            .buttonStyle(.borderless)
                                        }
                                    }

                                    if layout.topButtons.count <= 3 {
                                        let slotWidthPct = idx < slots.count ? Int((slots[idx].width * 100).rounded()) : 0
                                        HStack(spacing: 8) {
                                            Text(layout.topButtons.count == 1 ? "Largura:" : "Largura relativa:")
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                                .frame(width: 105, alignment: .leading)

                                            Slider(
                                                value: Binding(
                                                    get: {
                                                        if layout.topButtons.count == 1 {
                                                            return btn.relativeWidth ?? (idx < slots.count ? slots[idx].width : 0.64)
                                                        }
                                                        return btn.relativeWidth ?? (idx < slots.count ? slots[idx].width : 1.0)
                                                    },
                                                    set: { newWidth in
                                                        var updated = layout
                                                        guard idx < updated.topButtons.count else { return }
                                                        updated.topButtons[idx].relativeWidth = newWidth
                                                        controller.updateLayout(updated)
                                                    }
                                                ),
                                                in: layout.topButtons.count == 1 ? 0.25...1.0 : 0.20...2.0
                                            )

                                            Text("\(slotWidthPct)%")
                                                .font(.caption.monospacedDigit())
                                                .foregroundStyle(.secondary)
                                                .frame(width: 36, alignment: .trailing)
                                        }
                                    }
                                }
                                .padding(.vertical, 2)
                            }

                            HStack(spacing: 10) {
                                if layout.topButtons.count < TrackpadLayout.maxTopButtons {
                                    Button("+ Adicionar botão") {
                                        var updated = layout
                                        updated.topButtons.append(TopRowButton(label: "Spotlight", action: .spotlight))
                                        controller.updateLayout(updated)
                                    }
                                    .controlSize(.small)
                                }

                                if layout.topButtons.count <= 3 && layout.topButtons.contains(where: { $0.relativeWidth != nil }) {
                                    Button("Restaurar larguras padrão") {
                                        var updated = layout
                                        for i in updated.topButtons.indices {
                                            updated.topButtons[i].relativeWidth = nil
                                        }
                                        controller.updateLayout(updated)
                                    }
                                    .controlSize(.small)
                                }
                            }
                        } else {
                            Text("Fileira superior desativada neste layout. O topo do trackpad fica livre.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(6)
                }

                GroupBox("Área Central") {
                    VStack(alignment: .leading, spacing: 6) {
                        Toggle("Ativar gestos desenhados no centro", isOn: Binding(
                            get: { layout.centerGesturesEnabled },
                            set: { enabled in
                                var updated = layout
                                updated.centerGesturesEnabled = enabled
                                controller.updateLayout(updated)
                            }
                        ))
                        Text("Quando desativado, o centro do trackpad funciona normalmente para cliques e arrastos nativos do macOS.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(6)
                }
            }
            .padding(18)
        }
    }

    private enum SliderKindOption: String, CaseIterable, Identifiable {
        case brightness
        case volume
        case keyboardIllumination
        case scrollVertical
        case scrollHorizontal
        case zoom
        case switchApps
        case switchTabs
        case switchSpaces
        case undoRedo
        case mediaSeek
        case customPair
        case disabled

        var id: String { rawValue }

        var displayName: String {
            switch self {
            case .brightness: return SliderAction.brightness.title
            case .volume: return SliderAction.volume.title
            case .keyboardIllumination: return SliderAction.keyboardIllumination.title
            case .scrollVertical: return SliderAction.scrollVertical.title
            case .scrollHorizontal: return SliderAction.scrollHorizontal.title
            case .zoom: return SliderAction.zoom.title
            case .switchApps: return SliderAction.switchApps.title
            case .switchTabs: return SliderAction.switchTabs.title
            case .switchSpaces: return SliderAction.switchSpaces.title
            case .undoRedo: return SliderAction.undoRedo.title
            case .mediaSeek: return SliderAction.mediaSeek.title
            case .customPair: return "Par personalizado (− / +)"
            case .disabled: return SliderAction.disabled.title
            }
        }

        static func from(_ action: SliderAction) -> SliderKindOption {
            switch action {
            case .brightness: return .brightness
            case .volume: return .volume
            case .keyboardIllumination: return .keyboardIllumination
            case .scrollVertical: return .scrollVertical
            case .scrollHorizontal: return .scrollHorizontal
            case .zoom: return .zoom
            case .switchApps: return .switchApps
            case .switchTabs: return .switchTabs
            case .switchSpaces: return .switchSpaces
            case .undoRedo: return .undoRedo
            case .mediaSeek: return .mediaSeek
            case .customPair: return .customPair
            case .disabled: return .disabled
            }
        }

        func toSliderAction(preserving current: SliderAction) -> SliderAction {
            switch self {
            case .brightness: return .brightness
            case .volume: return .volume
            case .keyboardIllumination: return .keyboardIllumination
            case .scrollVertical: return .scrollVertical
            case .scrollHorizontal: return .scrollHorizontal
            case .zoom: return .zoom
            case .switchApps: return .switchApps
            case .switchTabs: return .switchTabs
            case .switchSpaces: return .switchSpaces
            case .undoRedo: return .undoRedo
            case .mediaSeek: return .mediaSeek
            case .customPair:
                if case .customPair = current { return current }
                return .customPair(negative: .editUndo, positive: .editRedo, label: "Par personalizado")
            case .disabled: return .disabled
            }
        }
    }

    private func sliderPickerRow(
        title: String,
        current: SliderAction,
        onChange: @escaping (SliderAction) -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title).frame(width: 170, alignment: .leading)
                Picker("", selection: Binding(
                    get: { SliderKindOption.from(current) },
                    set: { onChange($0.toSliderAction(preserving: current)) }
                )) {
                    ForEach(SliderKindOption.allCases) { opt in
                        Text(opt.displayName).tag(opt)
                    }
                }
                .labelsHidden()
            }

            if case .customPair(let negative, let positive, let label) = current {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Rótulo:")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .frame(width: 72, alignment: .leading)
                        TextField("Par personalizado", text: Binding(
                            get: { label },
                            set: { onChange(.customPair(negative: negative, positive: positive, label: $0)) }
                        ))
                        .textFieldStyle(.roundedBorder)
                    }
                    HStack(spacing: 8) {
                        ActionEditorPopoverButton(label: "Negativo (−)", action: Binding(
                            get: { negative },
                            set: { onChange(.customPair(negative: $0, positive: positive, label: label)) }
                        ))
                        ActionEditorPopoverButton(label: "Positivo (+)", action: Binding(
                            get: { positive },
                            set: { onChange(.customPair(negative: negative, positive: $0, label: label)) }
                        ))
                    }
                }
                .padding(.leading, 18)
                .padding(.vertical, 4)
            }
        }
    }

    // MARK: - Configurações

    private var settingsView: some View {
        Form {
            Section("Modificadores de Ativação (padrão: Command Direito)") {
                Picker("Modo de combinação", selection: Binding(
                    get: { controller.settings.modifierConfig.matchMode },
                    set: {
                        controller.settings.modifierConfig.matchMode = $0
                        controller.saveConfiguration()
                    }
                )) {
                    ForEach(ModifierMatchMode.allCases, id: \.self) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }

                let presets: [ModifierKeySpec] = [
                    .rightCommand, .leftCommand, ModifierKeySpec(kind: .command, side: .either),
                    .rightOption, .leftOption, ModifierKeySpec(kind: .option, side: .either),
                    .rightControl, .leftControl, ModifierKeySpec(kind: .control, side: .either),
                    .rightShift, .leftShift, ModifierKeySpec(kind: .shift, side: .either),
                    .fnKey
                ]
                ForEach(presets) { spec in
                    let label = spec.effectiveSide == .either && spec.kind.supportsSideSelection
                        ? "\(spec.shortLabel) (Qualquer lado)"
                        : spec.shortLabel
                    Toggle(label, isOn: Binding(
                        get: { controller.settings.modifierConfig.triggers.contains(spec) },
                        set: { enabled in
                            var list = controller.settings.modifierConfig.triggers
                            if enabled {
                                if !list.contains(spec) { list.append(spec) }
                            } else if list.count > 1 {
                                list.removeAll { $0 == spec }
                            }
                            controller.settings.modifierConfig.triggers = list
                            controller.saveConfiguration()
                        }
                    ))
                }
            }

            Section("Overlay e Retorno Háptico") {
                Picker("Modo do Overlay", selection: Binding(
                    get: { controller.settings.overlayMode },
                    set: {
                        controller.settings.overlayMode = $0
                        controller.saveConfiguration()
                    }
                )) {
                    ForEach(OverlayMode.allCases, id: \.self) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }

                Picker("Posição do Overlay", selection: Binding(
                    get: { controller.settings.overlayPlacement },
                    set: {
                        controller.settings.overlayPlacement = $0
                        controller.saveConfiguration()
                    }
                )) {
                    ForEach(OverlayPlacement.allCases, id: \.self) { pos in
                        Text(pos.displayName).tag(pos)
                    }
                }

                Toggle("Retorno háptico sutil nos passos e botões", isOn: Binding(
                    get: { controller.settings.hapticsEnabled },
                    set: {
                        controller.settings.hapticsEnabled = $0
                        controller.saveConfiguration()
                    }
                ))
            }
        }
        .formStyle(.grouped)
        .padding(12)
    }

    // MARK: - Diagnóstico ao Vivo e Limitações Honestas

    private var diagnosticsView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Diagnóstico ao Vivo & Transparência")
                            .font(.title2.bold())
                        Text("Contadores locais estruturados da captura real — sem registrar toques brutos nem teclas digitadas.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Reverificar Hardware") {
                        controller.refreshSystemStatusAndStartIfPermitted(reason: "Reverificação no Diagnóstico")
                    }
                    .buttonStyle(.bordered)

                    Button("Reset Fail-Open") {
                        controller.emergencyFailOpenReset(reason: "Acionado no Diagnóstico")
                    }
                    .buttonStyle(.bordered)
                }

                GroupBox("Subsistemas Nativos e Permissão") {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("• Acessibilidade:")
                                .foregroundStyle(.secondary)
                            Text(controller.accessibilityGranted ? "Autorizada" : "Pendente")
                                .bold()
                                .foregroundStyle(controller.accessibilityGranted ? .green : .orange)
                            if controller.isWatchingAccessibilityRetry {
                                Text("(verificação automática ativa)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            if !controller.accessibilityGranted {
                                Button("Solicitar Permissão") {
                                    controller.requestAccessibilityPermission()
                                }
                                .buttonStyle(.borderedProminent)
                                .controlSize(.small)
                            }
                        }

                        Text("• Quartz Event Tap: \(controller.eventTapStatus.descriptionPTBR)")
                        Text("  ↳ Eventos de modificador (.flagsChanged): \(controller.eventTapDiagnostics.flagsChangedCount) • Supressões de ponteiro: \(controller.eventTapDiagnostics.suppressedPointerEvents) • Resets por timeout: \(controller.eventTapDiagnostics.timeoutResets) • Supressão ativa agora: \(controller.eventTapDiagnostics.isPointerSuppressionActive ? "SIM" : "NÃO")")
                            .font(.caption)
                            .foregroundStyle(.secondary)

                        Text("• Ponte MultitouchSupport (dlopen): \(controller.multitouchStatus.descriptionPTBR)")
                        Text("  ↳ Dispositivos registrados: \(controller.multitouchDiagnostics.registeredDeviceCount) • Quadros entregues: \(controller.multitouchDiagnostics.deliveredFrameCount) • Quadros com contato ativo: \(controller.multitouchDiagnostics.framesWithActiveTouches)")
                            .font(.caption)
                            .foregroundStyle(.secondary)

                        if controller.multitouchDiagnostics.registeredDeviceCount > 0 && controller.multitouchDiagnostics.deliveredFrameCount == 0 {
                            Text("  Aviso: trackpad registrado, mas nenhum quadro multitouch foi entregue ainda. Toque no trackpad físico para confirmar o fluxo.")
                                .font(.caption)
                                .foregroundStyle(.orange)
                        } else if controller.eventTapStatus != .running {
                            Text("  Nota: a ponte multitouch aguarda o Quartz Event Tap ativo (Acessibilidade autorizada) para iniciar.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        if let lastDev = controller.multitouchDiagnostics.lastDeviceID {
                            Text("  ↳ Último dispositivo ativo: \(lastDev) (contatos ativos no último quadro: \(controller.multitouchDiagnostics.lastActiveTouchCount))")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        Text("• Bypass de eventos sintéticos: Ativo (tag 0x54524C48)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(6)
                }

                GroupBox("Estado Real (Hardware) vs Simulador (Isolado)") {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("• Modificadores físicos detectados agora: \(controller.hardwareModifierState.activeSummaryPTBR)")
                        Text("• Gatilho configurado: \(controller.settings.modifierConfig.summaryText) (\(controller.liveCounters.lastHardwareBindingMatched ? "corresponde" : "inativo"))")
                        Text("• Estado da camada real (hardware): \(controller.hardwareInteractionState.statusLabelPTBR)")
                            .bold()
                        Text("• Layout real ativo: \(controller.activeLayout.name) • Transições para armado: \(controller.liveCounters.modifierArmedTransitions) • Quadros processados armado: \(controller.liveCounters.touchFramesProcessedWhileArmed)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Divider()
                        Text("• Simulador (pré-visualização isolada): \(controller.simulatorInteractionState.statusLabelPTBR) • Layout: \(controller.simulatorLayout.name) • Eventos simulados: \(controller.liveCounters.simulatorEventsProcessed)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(6)
                }

                GroupBox("Teste ao Vivo Passo a Passo (Hardware Real, Sem Disparar Ações)") {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Toggle("Ativar Teste ao Vivo (somente leitura)", isOn: Binding(
                                get: { controller.isLiveDiagnosticTestActive },
                                set: { controller.setLiveDiagnosticTestActive($0) }
                            ))
                            .toggleStyle(.switch)

                            Spacer()

                            Button("Reiniciar Checklist") {
                                controller.resetLiveDiagnosticChecklist()
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }

                        Text("Valida teclado e trackpad reais sem disparar brilho, volume ou atalhos, sem suprimir o ponteiro e sem alterar o Simulador.")
                            .font(.caption)
                            .foregroundStyle(.secondary)

                        diagnosticStepRow(
                            done: controller.accessibilityGranted && controller.eventTapStatus == .running,
                            title: "1. Acessibilidade autorizada e Quartz Event Tap ativo"
                        )
                        diagnosticStepRow(
                            done: controller.multitouchDiagnostics.registeredDeviceCount > 0 && controller.multitouchDiagnostics.deliveredFrameCount > 0,
                            title: "2. Trackpad registrado e entregando quadros multitouch reais"
                        )
                        diagnosticStepRow(
                            done: controller.liveCounters.sawHardwareModifierArmed,
                            title: "3. Modificador físico (\(controller.settings.modifierConfig.summaryText)) armou a camada real"
                        )
                        diagnosticStepRow(
                            done: controller.liveCounters.sawHardwareZoneCapture,
                            title: "4. Toque real com 1 dedo reconhecido em borda, topo ou centro"
                        )
                        diagnosticStepRow(
                            done: controller.liveCounters.sawHardwareFailOpenRelease,
                            title: "5. Liberação fail-open confirmada (soltar modificador ou 2+ dedos)"
                        )
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(6)
                }

                GroupBox("Registro de Eventos do Hardware e Sistema") {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("Somente eventos reais de sistema, hardware e teste ao vivo (separados do Simulador).")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Spacer()
                            Button("Limpar") {
                                controller.hardwareEventLog.removeAll()
                            }
                            .buttonStyle(.link)
                            .font(.caption)
                        }

                        if controller.hardwareEventLog.isEmpty {
                            Text("Nenhum evento de hardware ou sistema registrado ainda.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        } else {
                            VStack(alignment: .leading, spacing: 4) {
                                ForEach(controller.hardwareEventLog.prefix(20)) { entry in
                                    Text(entry.message)
                                        .font(.system(size: 11, design: .monospaced))
                                        .foregroundStyle(entry.isWarning ? .orange : .primary)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                }
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(6)
                }

                GroupBox("Limitações Conhecidas e Hipóteses de Hardware") {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("1. MultitouchSupport.framework é uma API privada do macOS carregada dinamicamente via dlopen/dlsym sem desativar SIP ou proteções do sistema. Se um trackpad aparecer como registrado mas permanecer com 0 quadros entregues no macOS 13 Ventura, verifique Acessibilidade, reconecte o hardware ou reporte o diagnóstico acima.")
                        Text("2. Brilho de monitores externos sem suporte nativo da Apple (DDC/CI) pode não responder às teclas de brilho do sistema.")
                        Text("3. Iluminação do teclado só funciona em MacBooks ou teclados retroiluminados suportados pelo macOS.")
                        Text("4. Atalhos de sistema (Mission Control, Exposé, Mostrar Mesa, Spotlight) dependem de estarem ativos nos Ajustes do Sistema.")
                    }
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(6)
                }
            }
            .padding(20)
        }
        .onAppear {
            controller.syncDiagnosticsSnapshots()
        }
    }

    private func diagnosticStepRow(done: Bool, title: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: done ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(done ? .green : .secondary)
            Text(title)
                .font(.callout)
                .foregroundStyle(done ? .primary : .secondary)
        }
    }

    // MARK: - Importação / Exportação JSON

    private func exportJSONToPanel() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "trilha-config.json"
        if panel.runModal() == .OK, let url = panel.url {
            do {
                let data = try controller.exportConfigurationData()
                try data.write(to: url, options: [.atomic])
                importExportBanner = "Configuração exportada para \(url.lastPathComponent)."
            } catch {
                importExportBanner = "Erro ao exportar: \(error.localizedDescription)"
            }
        }
    }

    private func importJSONFromPanel() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url {
            do {
                let data = try Data(contentsOf: url)
                try controller.importConfigurationData(data)
                importExportBanner = "Configuração importada com sucesso de \(url.lastPathComponent)."
            } catch {
                importExportBanner = "Falha na validação do JSON: \(error.localizedDescription)"
            }
        }
    }
}
