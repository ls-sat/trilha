import AppKit
import SwiftUI
import TrilhaCore
import UniformTypeIdentifiers

/// Botão compacto que exibe a ação atual e abre o `ActionEditorView` em um popover.
@MainActor
public struct ActionEditorPopoverButton: View {
    public let label: String?
    @Binding public var action: TrilhaAction
    @State private var isPresented: Bool = false

    public init(label: String? = nil, action: Binding<TrilhaAction>) {
        self.label = label
        self._action = action
    }

    public var body: some View {
        Button {
            isPresented.toggle()
        } label: {
            HStack(spacing: 6) {
                Image(systemName: action.systemSymbolName)
                    .foregroundStyle(.mint)
                if let label, !label.isEmpty {
                    Text("\(label):")
                        .foregroundStyle(.secondary)
                }
                Text(action.title)
                    .lineLimit(1)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
        .popover(isPresented: $isPresented, arrowEdge: .bottom) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Configurar Ação")
                        .font(.headline)
                    Spacer()
                    Button("Concluir") {
                        isPresented = false
                    }
                    .controlSize(.small)
                }
                Divider()
                ActionEditorView(action: $action)
            }
            .padding(14)
            .frame(width: 380)
        }
    }
}

/// Editor reutilizável de `TrilhaAction` suportando todas as ações básicas e parametrizadas.
@MainActor
public struct ActionEditorView: View {
    @Binding public var action: TrilhaAction

    @State private var isCapturingKey: Bool = false
    @State private var keyMonitor: Any?

    public init(action: Binding<TrilhaAction>) {
        self._action = action
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker("Tipo de ação:", selection: Binding(
                get: { ActionKind.from(action) },
                set: { newKind in
                    stopKeyCapture()
                    action = newKind.defaultAction(preserving: action)
                }
            )) {
                ForEach(ActionKind.allCases) { kind in
                    Text(kind.displayName).tag(kind)
                }
            }
            .pickerStyle(.menu)

            parameterEditor

            if let note = action.limitationNote {
                Text(note)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .onDisappear {
            stopKeyCapture()
        }
    }

    @ViewBuilder
    private var parameterEditor: some View {
        switch action {
        case .openApp(let bundleID, let displayName):
            appFields(
                bundleID: bundleID,
                displayName: displayName,
                onChange: { action = .openApp(bundleIdentifier: $0, displayName: $1) }
            )

        case .switchApp(let bundleID, let displayName):
            appFields(
                bundleID: bundleID,
                displayName: displayName,
                onChange: { action = .switchApp(bundleIdentifier: $0, displayName: $1) }
            )

        case .openFile(let path):
            pathField(
                title: "Caminho do arquivo:",
                placeholder: "/Users/.../documento.pdf",
                path: path,
                chooseDirectories: false,
                onChange: { action = .openFile(path: $0) }
            )

        case .openFolder(let path):
            pathField(
                title: "Caminho da pasta:",
                placeholder: "/Users/.../Projetos",
                path: path,
                chooseDirectories: true,
                onChange: { action = .openFolder(path: $0) }
            )

        case .openURL(let urlString):
            VStack(alignment: .leading, spacing: 4) {
                Text("Endereço (URL):")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextField("https://exemplo.com", text: Binding(
                    get: { urlString },
                    set: { action = .openURL(urlString: $0) }
                ))
                .textFieldStyle(.roundedBorder)
            }

        case .keyCombo(let combo):
            keyComboEditor(combo)

        case .typeUnicode(let text):
            VStack(alignment: .leading, spacing: 4) {
                Text("Texto a digitar (Unicode):")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextField("Ex.: Olá, tudo bem?", text: Binding(
                    get: { text },
                    set: { action = .typeUnicode(text: $0) }
                ))
                .textFieldStyle(.roundedBorder)
            }

        case .runShortcut(let name):
            VStack(alignment: .leading, spacing: 4) {
                Text("Nome exato no app Atalhos (Apple Shortcuts):")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextField("Ex.: Modo Foco", text: Binding(
                    get: { name },
                    set: { action = .runShortcut(name: $0) }
                ))
                .textFieldStyle(.roundedBorder)
            }

        default:
            basicActionPicker
        }
    }

    private var basicActionPicker: some View {
        Picker("Ação:", selection: $action) {
            ForEach(Self.basicActionGroups, id: \.title) { group in
                Section(group.title) {
                    ForEach(group.actions, id: \.self) { item in
                        Text(item.title).tag(item)
                    }
                }
            }
        }
        .pickerStyle(.menu)
    }

    private func appFields(
        bundleID: String,
        displayName: String,
        onChange: @escaping (String, String) -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Nome:")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(width: 64, alignment: .leading)
                TextField("Ex.: Safari", text: Binding(
                    get: { displayName },
                    set: { onChange(bundleID, $0) }
                ))
                .textFieldStyle(.roundedBorder)
            }
            HStack {
                Text("Bundle ID:")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(width: 64, alignment: .leading)
                TextField("Ex.: com.apple.Safari", text: Binding(
                    get: { bundleID },
                    set: { onChange($0, displayName) }
                ))
                .textFieldStyle(.roundedBorder)
            }
            Button("Escolher aplicativo...") {
                chooseApp(onSelect: onChange)
            }
            .controlSize(.small)
        }
    }

    private func pathField(
        title: String,
        placeholder: String,
        path: String,
        chooseDirectories: Bool,
        onChange: @escaping (String) -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack {
                TextField(placeholder, text: Binding(
                    get: { path },
                    set: { onChange($0) }
                ))
                .textFieldStyle(.roundedBorder)

                Button("Escolher...") {
                    choosePath(directories: chooseDirectories, onSelect: onChange)
                }
                .controlSize(.small)
            }
        }
    }

    private func keyComboEditor(_ combo: KeyCombo) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Atalho atual:")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(combo.displayString)
                    .font(.system(.subheadline, design: .monospaced).bold())
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(RoundedRectangle(cornerRadius: 6).fill(Color.mint.opacity(0.18)))
                Spacer()
                Button(isCapturingKey ? "Pressione uma tecla..." : "Capturar tecla") {
                    if isCapturingKey {
                        stopKeyCapture()
                    } else {
                        startKeyCapture()
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(isCapturingKey ? .orange : .mint)
                .controlSize(.small)
            }

            HStack(spacing: 8) {
                modifierToggle("⌘", flag: .command, combo: combo)
                modifierToggle("⌥", flag: .option, combo: combo)
                modifierToggle("⌃", flag: .control, combo: combo)
                modifierToggle("⇧", flag: .shift, combo: combo)
                modifierToggle("🌐", flag: .fn, combo: combo)
            }

            Picker("Tecla:", selection: Binding(
                get: { combo.keyCode },
                set: { newCode in
                    let label = Self.selectableKeys.first(where: { $0.code == newCode })?.label ?? combo.keyLabel
                    action = .keyCombo(KeyCombo(keyCode: newCode, modifiers: combo.modifiers, keyLabel: label))
                }
            )) {
                ForEach(Self.selectableKeys, id: \.code) { item in
                    Text(item.label).tag(item.code)
                }
            }
            .pickerStyle(.menu)
        }
    }

    private func modifierToggle(_ symbol: String, flag: KeyComboModifiers, combo: KeyCombo) -> some View {
        Toggle(symbol, isOn: Binding(
            get: { combo.modifiers.contains(flag) },
            set: { enabled in
                var mods = combo.modifiers
                if enabled {
                    mods.insert(flag)
                } else {
                    mods.remove(flag)
                }
                action = .keyCombo(KeyCombo(keyCode: combo.keyCode, modifiers: mods, keyLabel: combo.keyLabel))
            }
        ))
        .toggleStyle(.button)
        .controlSize(.small)
    }

    private func startKeyCapture() {
        stopKeyCapture()
        isCapturingKey = true
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            let mods = Self.keyComboModifiers(from: event.modifierFlags)
            let code = UInt16(event.keyCode)
            let label = Self.labelForKey(code: code, characters: event.charactersIgnoringModifiers)
            action = .keyCombo(KeyCombo(keyCode: code, modifiers: mods, keyLabel: label))
            stopKeyCapture()
            return nil
        }
    }

    private func stopKeyCapture() {
        if let monitor = keyMonitor {
            NSEvent.removeMonitor(monitor)
            keyMonitor = nil
        }
        isCapturingKey = false
    }

    private func chooseApp(onSelect: @escaping (String, String) -> Void) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        if panel.runModal() == .OK, let url = panel.url {
            let bundle = Bundle(url: url)
            let id = bundle?.bundleIdentifier ?? ""
            let name = (bundle?.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
                ?? (bundle?.object(forInfoDictionaryKey: "CFBundleName") as? String)
                ?? url.deletingPathExtension().lastPathComponent
            onSelect(id, name)
        }
    }

    private func choosePath(directories: Bool, onSelect: @escaping (String) -> Void) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = !directories
        panel.canChooseDirectories = directories
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url {
            onSelect(url.path)
        }
    }

    private static func keyComboModifiers(from flags: NSEvent.ModifierFlags) -> KeyComboModifiers {
        var mods: KeyComboModifiers = []
        if flags.contains(.command) { mods.insert(.command) }
        if flags.contains(.option) { mods.insert(.option) }
        if flags.contains(.control) { mods.insert(.control) }
        if flags.contains(.shift) { mods.insert(.shift) }
        if flags.contains(.function) { mods.insert(.fn) }
        return mods
    }

    private static func labelForKey(code: UInt16, characters: String?) -> String {
        if let preset = selectableKeys.first(where: { $0.code == code }) {
            return preset.label
        }
        if let chars = characters?.trimmingCharacters(in: .whitespacesAndNewlines), !chars.isEmpty {
            return chars.uppercased()
        }
        return "Tecla \(code)"
    }

    // MARK: - Catálogo interno

    private enum ActionKind: String, CaseIterable, Identifiable {
        case basic
        case openApp
        case switchApp
        case openFile
        case openFolder
        case openURL
        case keyCombo
        case typeUnicode
        case runShortcut

        var id: String { rawValue }

        var displayName: String {
            switch self {
            case .basic: return "Ação padrão do catálogo"
            case .openApp: return "Abrir aplicativo"
            case .switchApp: return "Alternar para aplicativo"
            case .openFile: return "Abrir arquivo"
            case .openFolder: return "Abrir pasta"
            case .openURL: return "Abrir link (URL)"
            case .keyCombo: return "Atalho de teclado personalizado"
            case .typeUnicode: return "Digitar texto Unicode"
            case .runShortcut: return "Executar Atalho Apple"
            }
        }

        static func from(_ action: TrilhaAction) -> ActionKind {
            switch action {
            case .openApp: return .openApp
            case .switchApp: return .switchApp
            case .openFile: return .openFile
            case .openFolder: return .openFolder
            case .openURL: return .openURL
            case .keyCombo: return .keyCombo
            case .typeUnicode: return .typeUnicode
            case .runShortcut: return .runShortcut
            default: return .basic
            }
        }

        func defaultAction(preserving current: TrilhaAction) -> TrilhaAction {
            if ActionKind.from(current) == self { return current }
            switch self {
            case .basic: return .spotlight
            case .openApp: return .openApp(bundleIdentifier: "com.apple.Safari", displayName: "Safari")
            case .switchApp: return .switchApp(bundleIdentifier: "com.apple.finder", displayName: "Finder")
            case .openFile: return .openFile(path: "")
            case .openFolder: return .openFolder(path: "")
            case .openURL: return .openURL(urlString: "https://")
            case .keyCombo: return .keyCombo(KeyCombo(keyCode: MacKeyCode.k, modifiers: [.command], keyLabel: "K"))
            case .typeUnicode: return .typeUnicode(text: "")
            case .runShortcut: return .runShortcut(name: "")
            }
        }
    }

    private struct ActionGroup {
        let title: String
        let actions: [TrilhaAction]
    }

    private static let basicActionGroups: [ActionGroup] = [
        ActionGroup(title: "Mídia", actions: [
            .mediaPlayPause, .mediaNext, .mediaPrevious, .mediaFastForward, .mediaRewind
        ]),
        ActionGroup(title: "Áudio e Brilho", actions: [
            .volumeUp, .volumeDown, .volumeMute,
            .brightnessUp, .brightnessDown,
            .keyboardBrightnessUp, .keyboardBrightnessDown
        ]),
        ActionGroup(title: "Sistema e Tela", actions: [
            .screenSleep, .lockScreen, .screenshotFull, .screenshotSelection, .screenshotWindow
        ]),
        ActionGroup(title: "Espaços e Janelas", actions: [
            .missionControl, .appWindows, .showDesktop, .spotlight, .switchLastApp
        ]),
        ActionGroup(title: "Edição", actions: [
            .editCut, .editCopy, .editPaste, .editPasteAndMatchStyle,
            .editUndo, .editRedo, .editSelectAll, .editFind
        ]),
        ActionGroup(title: "Abas, Janelas e Navegação", actions: [
            .tabNew, .tabClose, .tabReopenClosed, .tabNext, .tabPrevious,
            .windowNew, .windowClose, .windowMinimize, .windowToggleFullscreen,
            .navigateBack, .navigateForward, .navigateReload
        ]),
        ActionGroup(title: "Outro", actions: [
            .none
        ])
    ]

    private static let selectableKeys: [(code: UInt16, label: String)] = [
        (MacKeyCode.a, "A"), (MacKeyCode.b, "B"), (MacKeyCode.c, "C"), (MacKeyCode.d, "D"),
        (MacKeyCode.e, "E"), (MacKeyCode.f, "F"), (MacKeyCode.g, "G"), (MacKeyCode.h, "H"),
        (MacKeyCode.i, "I"), (MacKeyCode.j, "J"), (MacKeyCode.k, "K"), (MacKeyCode.l, "L"),
        (MacKeyCode.m, "M"), (MacKeyCode.n, "N"), (MacKeyCode.o, "O"), (MacKeyCode.p, "P"),
        (MacKeyCode.q, "Q"), (MacKeyCode.r, "R"), (MacKeyCode.s, "S"), (MacKeyCode.t, "T"),
        (MacKeyCode.u, "U"), (MacKeyCode.v, "V"), (MacKeyCode.w, "W"), (MacKeyCode.x, "X"),
        (MacKeyCode.y, "Y"), (MacKeyCode.z, "Z"),
        (MacKeyCode.zero, "0"), (MacKeyCode.one, "1"), (MacKeyCode.two, "2"),
        (MacKeyCode.three, "3"), (MacKeyCode.four, "4"), (MacKeyCode.five, "5"),
        (MacKeyCode.space, "Espaço"), (MacKeyCode.returnKey, "Return"), (MacKeyCode.tab, "Tab"),
        (MacKeyCode.escape, "Esc"), (MacKeyCode.delete, "Delete"), (MacKeyCode.f11, "F11"),
        (MacKeyCode.leftArrow, "←"), (MacKeyCode.rightArrow, "→"),
        (MacKeyCode.upArrow, "↑"), (MacKeyCode.downArrow, "↓"),
        (MacKeyCode.leftBracket, "["), (MacKeyCode.rightBracket, "]"),
        (MacKeyCode.minus, "-"), (MacKeyCode.equal, "="),
        (MacKeyCode.comma, ","), (MacKeyCode.period, "."),
        (MacKeyCode.slash, "/"), (MacKeyCode.backslash, "\\"), (MacKeyCode.grave, "`")
    ]
}
