import Foundation

/// Catálogo com 42 layouts originais (presets locais) prontos para uso no macOS,
/// cobrindo perfis globais e aplicativos populares com atalhos úteis e consistentes.
public enum PresetCatalog {
    public static let defaultGlobalID = "preset-01-global-padrao"

    public static var defaultGlobalLayout: TrackpadLayout {
        allPresets[0]
    }

    /// Retorna exatamente 42 layouts originais com IDs estáveis e atalhos significativos.
    public static let allPresets: [TrackpadLayout] = [
        // MARK: - 1 a 5: Globais e Fluxos Gerais
        TrackpadLayout(
            id: defaultGlobalID,
            name: "Padrão Global",
            category: "Global",
            description: "Brilho à esquerda, volume à direita e controles de mídia na barra superior.",
            bundleIdentifier: nil,
            appDisplayName: "Global (Fallback)",
            leftSlider: .defaultLeft,
            rightSlider: .defaultRight,
            bottomSlider: .defaultBottom,
            topButtons: TopRowButton.defaultButtons,
            isBuiltInPreset: true
        ),
        TrackpadLayout(
            id: "preset-02-global-produtividade",
            name: "Produtividade Diária",
            category: "Global",
            description: "Foco em janelas, Spotlight, Mission Control e captura rápida de tela.",
            bundleIdentifier: nil,
            appDisplayName: "Global",
            leftSlider: SliderConfig(action: .brightness),
            rightSlider: SliderConfig(action: .volume),
            bottomSlider: SliderConfig(action: .switchSpaces),
            topButtons: [
                btn("p02-1", "Spotlight", .spotlight),
                btn("p02-2", "Mission Control", .missionControl),
                btn("p02-3", "Captura", .screenshotSelection),
                btn("p02-4", "Último App", .switchLastApp)
            ],
            isBuiltInPreset: true
        ),
        TrackpadLayout(
            id: "preset-03-global-foco-leitura",
            name: "Leitura e Foco",
            category: "Global",
            description: "Zoom e rolagem suave nas bordas com botões limpos para leitura sem distrações.",
            bundleIdentifier: nil,
            appDisplayName: "Global",
            leftSlider: SliderConfig(action: .brightness),
            rightSlider: SliderConfig(action: .scrollVertical),
            bottomSlider: SliderConfig(action: .zoom),
            topButtons: [
                btn("p03-1", "Tela Cheia", .windowToggleFullscreen),
                btn("p03-2", "Buscar", .editFind),
                btn("p03-3", "Silenciar", .volumeMute)
            ],
            isBuiltInPreset: true
        ),
        TrackpadLayout(
            id: "preset-04-global-apresentacao",
            name: "Modo Apresentação",
            category: "Global",
            description: "Controles amplos para avançar/voltar slides, silenciar áudio e apagar tela.",
            bundleIdentifier: nil,
            appDisplayName: "Global",
            leftSlider: SliderConfig(action: .brightness),
            rightSlider: SliderConfig(action: .volume),
            bottomSlider: SliderConfig(action: .customPair(
                negative: .keyCombo(KeyCombo(keyCode: MacKeyCode.leftArrow, keyLabel: "←")),
                positive: .keyCombo(KeyCombo(keyCode: MacKeyCode.rightArrow, keyLabel: "→")),
                label: "Slide Anterior / Próximo"
            )),
            topButtons: [
                btn("p04-1", "Anterior", .keyCombo(KeyCombo(keyCode: MacKeyCode.leftArrow, keyLabel: "←"))),
                btn("p04-2", "Próximo", .keyCombo(KeyCombo(keyCode: MacKeyCode.rightArrow, keyLabel: "→")))
            ],
            isBuiltInPreset: true
        ),
        TrackpadLayout(
            id: "preset-05-global-noturno",
            name: "Trabalho Noturno",
            category: "Global",
            description: "Controle rápido de brilho, iluminação do teclado e bloqueio imediato.",
            bundleIdentifier: nil,
            appDisplayName: "Global",
            leftSlider: SliderConfig(action: .brightness),
            rightSlider: SliderConfig(action: .keyboardIllumination),
            bottomSlider: SliderConfig(action: .volume),
            topButtons: [
                btn("p05-1", "Mudo", .volumeMute),
                btn("p05-2", "Reproduzir", .mediaPlayPause),
                btn("p05-3", "Bloquear", .lockScreen)
            ],
            isBuiltInPreset: true
        ),

        // MARK: - 6 a 10: Navegadores Web
        TrackpadLayout(
            id: "preset-06-safari",
            name: "Safari",
            category: "Navegadores",
            description: "Troca rápida de abas na borda inferior e navegação completa no topo.",
            bundleIdentifier: "com.apple.Safari",
            appDisplayName: "Safari",
            leftSlider: SliderConfig(action: .brightness),
            rightSlider: SliderConfig(action: .volume),
            bottomSlider: SliderConfig(action: .switchTabs),
            topButtons: [
                btn("p06-1", "Voltar", .navigateBack),
                btn("p06-2", "Avançar", .navigateForward),
                btn("p06-3", "Recarregar", .navigateReload),
                btn("p06-4", "Nova Aba", .tabNew),
                btn("p06-5", "Fechar Aba", .tabClose)
            ],
            isBuiltInPreset: true
        ),
        TrackpadLayout(
            id: "preset-07-chrome",
            name: "Google Chrome",
            category: "Navegadores",
            description: "Navegação ágil com reabertura de abas e barra de zoom.",
            bundleIdentifier: "com.google.Chrome",
            appDisplayName: "Google Chrome",
            leftSlider: SliderConfig(action: .zoom),
            rightSlider: SliderConfig(action: .volume),
            bottomSlider: SliderConfig(action: .switchTabs),
            topButtons: [
                btn("p07-1", "Voltar", .navigateBack),
                btn("p07-2", "Recarregar", .navigateReload),
                btn("p07-3", "Nova Aba", .tabNew),
                btn("p07-4", "Reabrir", .tabReopenClosed),
                btn("p07-5", "Fechar", .tabClose)
            ],
            isBuiltInPreset: true
        ),
        TrackpadLayout(
            id: "preset-08-arc",
            name: "Arc Browser",
            category: "Navegadores",
            description: "Atalhos para barra lateral, comando rápido e controle de abas.",
            bundleIdentifier: "company.thebrowser.Browser",
            appDisplayName: "Arc",
            leftSlider: SliderConfig(action: .brightness),
            rightSlider: SliderConfig(action: .volume),
            bottomSlider: SliderConfig(action: .switchTabs),
            topButtons: [
                btn("p08-1", "Barra Lateral", .keyCombo(KeyCombo(keyCode: MacKeyCode.s, modifiers: [.command], keyLabel: "S"))),
                btn("p08-2", "Nova Aba", .tabNew),
                btn("p08-3", "Copiar URL", .keyCombo(KeyCombo(keyCode: MacKeyCode.c, modifiers: [.command, .shift], keyLabel: "C"))),
                btn("p08-4", "Fechar", .tabClose)
            ],
            isBuiltInPreset: true
        ),
        TrackpadLayout(
            id: "preset-09-firefox",
            name: "Mozilla Firefox",
            category: "Navegadores",
            description: "Controle de abas, busca rápida e navegação web.",
            bundleIdentifier: "org.mozilla.firefox",
            appDisplayName: "Firefox",
            leftSlider: SliderConfig(action: .zoom),
            rightSlider: SliderConfig(action: .volume),
            bottomSlider: SliderConfig(action: .switchTabs),
            topButtons: [
                btn("p09-1", "Voltar", .navigateBack),
                btn("p09-2", "Avançar", .navigateForward),
                btn("p09-3", "Nova Aba", .tabNew),
                btn("p09-4", "Buscar", .editFind),
                btn("p09-5", "Fechar", .tabClose)
            ],
            isBuiltInPreset: true
        ),
        TrackpadLayout(
            id: "preset-10-brave",
            name: "Brave Browser",
            category: "Navegadores",
            description: "Navegação rápida com foco em privacidade e gestão de abas.",
            bundleIdentifier: "com.brave.Browser",
            appDisplayName: "Brave",
            leftSlider: SliderConfig(action: .brightness),
            rightSlider: SliderConfig(action: .volume),
            bottomSlider: SliderConfig(action: .switchTabs),
            topButtons: [
                btn("p10-1", "Voltar", .navigateBack),
                btn("p10-2", "Recarregar", .navigateReload),
                btn("p10-3", "Nova Aba", .tabNew),
                btn("p10-4", "Fechar", .tabClose)
            ],
            isBuiltInPreset: true
        ),

        // MARK: - 11 a 16: Desenvolvimento e Terminal
        TrackpadLayout(
            id: "preset-11-vscode",
            name: "Visual Studio Code",
            category: "Desenvolvimento",
            description: "Paleta de comandos, busca rápida de arquivos, terminal integrado e abas.",
            bundleIdentifier: "com.microsoft.VSCode",
            appDisplayName: "VS Code",
            leftSlider: SliderConfig(action: .undoRedo),
            rightSlider: SliderConfig(action: .volume),
            bottomSlider: SliderConfig(action: .switchTabs),
            topButtons: [
                btn("p11-1", "Abrir Arquivo", .keyCombo(KeyCombo(keyCode: MacKeyCode.p, modifiers: [.command], keyLabel: "P"))),
                btn("p11-2", "Paleta", .keyCombo(KeyCombo(keyCode: MacKeyCode.p, modifiers: [.command, .shift], keyLabel: "P"))),
                btn("p11-3", "Terminal", .keyCombo(KeyCombo(keyCode: MacKeyCode.grave, modifiers: [.control], keyLabel: "`"))),
                btn("p11-4", "Barra Lateral", .keyCombo(KeyCombo(keyCode: MacKeyCode.b, modifiers: [.command], keyLabel: "B"))),
                btn("p11-5", "Salvar", .keyCombo(KeyCombo(keyCode: MacKeyCode.s, modifiers: [.command], keyLabel: "S")))
            ],
            isBuiltInPreset: true
        ),
        TrackpadLayout(
            id: "preset-12-xcode",
            name: "Xcode",
            category: "Desenvolvimento",
            description: "Compilar, executar, testar e navegar entre arquivos rapidamente.",
            bundleIdentifier: "com.apple.dt.Xcode",
            appDisplayName: "Xcode",
            leftSlider: SliderConfig(action: .undoRedo),
            rightSlider: SliderConfig(action: .volume),
            bottomSlider: SliderConfig(action: .switchTabs),
            topButtons: [
                btn("p12-1", "Build", .keyCombo(KeyCombo(keyCode: MacKeyCode.b, modifiers: [.command], keyLabel: "B"))),
                btn("p12-2", "Executar", .keyCombo(KeyCombo(keyCode: MacKeyCode.r, modifiers: [.command], keyLabel: "R"))),
                btn("p12-3", "Testar", .keyCombo(KeyCombo(keyCode: MacKeyCode.u, modifiers: [.command], keyLabel: "U"))),
                btn("p12-4", "Parar", .keyCombo(KeyCombo(keyCode: MacKeyCode.period, modifiers: [.command], keyLabel: "."))),
                btn("p12-5", "Abrir Rápido", .keyCombo(KeyCombo(keyCode: MacKeyCode.o, modifiers: [.command, .shift], keyLabel: "O")))
            ],
            isBuiltInPreset: true
        ),
        TrackpadLayout(
            id: "preset-13-cursor",
            name: "Cursor",
            category: "Desenvolvimento",
            description: "Fluxo ágil de edição assistida, paleta, terminal e abas.",
            bundleIdentifier: "com.todesktop.230313mzl4w4u92",
            appDisplayName: "Cursor",
            leftSlider: SliderConfig(action: .undoRedo),
            rightSlider: SliderConfig(action: .volume),
            bottomSlider: SliderConfig(action: .switchTabs),
            topButtons: [
                btn("p13-1", "Arquivo", .keyCombo(KeyCombo(keyCode: MacKeyCode.p, modifiers: [.command], keyLabel: "P"))),
                btn("p13-2", "Chat IA", .keyCombo(KeyCombo(keyCode: MacKeyCode.l, modifiers: [.command], keyLabel: "L"))),
                btn("p13-3", "Inline IA", .keyCombo(KeyCombo(keyCode: MacKeyCode.k, modifiers: [.command], keyLabel: "K"))),
                btn("p13-4", "Terminal", .keyCombo(KeyCombo(keyCode: MacKeyCode.grave, modifiers: [.control], keyLabel: "`")))
            ],
            isBuiltInPreset: true
        ),
        TrackpadLayout(
            id: "preset-14-terminal",
            name: "Terminal do macOS",
            category: "Desenvolvimento",
            description: "Limpar tela, interromper processo, nova aba e ajuste de zoom.",
            bundleIdentifier: "com.apple.Terminal",
            appDisplayName: "Terminal",
            leftSlider: SliderConfig(action: .zoom),
            rightSlider: SliderConfig(action: .volume),
            bottomSlider: SliderConfig(action: .switchTabs),
            topButtons: [
                btn("p14-1", "Limpar", .keyCombo(KeyCombo(keyCode: MacKeyCode.k, modifiers: [.command], keyLabel: "K"))),
                btn("p14-2", "Nova Aba", .tabNew),
                btn("p14-3", "Ctrl+C", .keyCombo(KeyCombo(keyCode: MacKeyCode.c, modifiers: [.control], keyLabel: "C"))),
                btn("p14-4", "Fechar", .tabClose)
            ],
            isBuiltInPreset: true
        ),
        TrackpadLayout(
            id: "preset-15-iterm2",
            name: "iTerm2",
            category: "Desenvolvimento",
            description: "Divisão de painéis vertical/horizontal, limpeza e troca de abas.",
            bundleIdentifier: "com.googlecode.iterm2",
            appDisplayName: "iTerm2",
            leftSlider: SliderConfig(action: .zoom),
            rightSlider: SliderConfig(action: .volume),
            bottomSlider: SliderConfig(action: .switchTabs),
            topButtons: [
                btn("p15-1", "Split Vert.", .keyCombo(KeyCombo(keyCode: MacKeyCode.d, modifiers: [.command], keyLabel: "D"))),
                btn("p15-2", "Split Horiz.", .keyCombo(KeyCombo(keyCode: MacKeyCode.d, modifiers: [.command, .shift], keyLabel: "D"))),
                btn("p15-3", "Limpar", .keyCombo(KeyCombo(keyCode: MacKeyCode.k, modifiers: [.command], keyLabel: "K"))),
                btn("p15-4", "Nova Aba", .tabNew)
            ],
            isBuiltInPreset: true
        ),
        TrackpadLayout(
            id: "preset-16-github-desktop",
            name: "GitHub Desktop",
            category: "Desenvolvimento",
            description: "Sincronização de repositórios, fetch, histórico e alternância rápida.",
            bundleIdentifier: "com.github.GitHubClient",
            appDisplayName: "GitHub Desktop",
            leftSlider: SliderConfig(action: .brightness),
            rightSlider: SliderConfig(action: .scrollVertical),
            bottomSlider: SliderConfig(action: .disabled),
            topButtons: [
                btn("p16-1", "Fetch", .keyCombo(KeyCombo(keyCode: MacKeyCode.r, modifiers: [.command, .shift], keyLabel: "R"))),
                btn("p16-2", "Push", .keyCombo(KeyCombo(keyCode: MacKeyCode.p, modifiers: [.command], keyLabel: "P"))),
                btn("p16-3", "Repositórios", .keyCombo(KeyCombo(keyCode: MacKeyCode.t, modifiers: [.command], keyLabel: "T")))
            ],
            isBuiltInPreset: true
        ),

        // MARK: - 17 a 21: Sistema e Arquivos Apple
        TrackpadLayout(
            id: "preset-17-finder",
            name: "Finder",
            category: "Sistema",
            description: "Nova pasta, Visualização Rápida (Espaço), nova aba e navegação de diretórios.",
            bundleIdentifier: "com.apple.finder",
            appDisplayName: "Finder",
            leftSlider: SliderConfig(action: .brightness),
            rightSlider: SliderConfig(action: .volume),
            bottomSlider: SliderConfig(action: .switchTabs),
            topButtons: [
                btn("p17-1", "Voltar", .navigateBack),
                btn("p17-2", "Quick Look", .keyCombo(KeyCombo(keyCode: MacKeyCode.space, keyLabel: "Espaço"))),
                btn("p17-3", "Nova Pasta", .keyCombo(KeyCombo(keyCode: MacKeyCode.n, modifiers: [.command, .shift], keyLabel: "N"))),
                btn("p17-4", "Nova Aba", .tabNew),
                btn("p17-5", "Info", .keyCombo(KeyCombo(keyCode: MacKeyCode.i, modifiers: [.command], keyLabel: "I")))
            ],
            isBuiltInPreset: true
        ),
        TrackpadLayout(
            id: "preset-18-preview",
            name: "Pré-Visualização (Preview)",
            category: "Sistema",
            description: "Zoom contínuo em PDFs e imagens, rotação e busca no documento.",
            bundleIdentifier: "com.apple.Preview",
            appDisplayName: "Pré-Visualização",
            leftSlider: SliderConfig(action: .zoom),
            rightSlider: SliderConfig(action: .scrollVertical),
            bottomSlider: SliderConfig(action: .disabled),
            topButtons: [
                btn("p18-1", "Girar Esq.", .keyCombo(KeyCombo(keyCode: MacKeyCode.l, modifiers: [.command], keyLabel: "L"))),
                btn("p18-2", "Girar Dir.", .keyCombo(KeyCombo(keyCode: MacKeyCode.r, modifiers: [.command], keyLabel: "R"))),
                btn("p18-3", "Buscar", .editFind),
                btn("p18-4", "Tela Cheia", .windowToggleFullscreen)
            ],
            isBuiltInPreset: true
        ),
        TrackpadLayout(
            id: "preset-19-photos",
            name: "Fotos",
            category: "Sistema",
            description: "Curadoria de galeria com zoom, navegação entre fotos e edição rápida.",
            bundleIdentifier: "com.apple.Photos",
            appDisplayName: "Fotos",
            leftSlider: SliderConfig(action: .zoom),
            rightSlider: SliderConfig(action: .brightness),
            bottomSlider: SliderConfig(action: .customPair(
                negative: .keyCombo(KeyCombo(keyCode: MacKeyCode.leftArrow, keyLabel: "←")),
                positive: .keyCombo(KeyCombo(keyCode: MacKeyCode.rightArrow, keyLabel: "→")),
                label: "Foto Anterior / Próxima"
            )),
            topButtons: [
                btn("p19-1", "Favoritar", .keyCombo(KeyCombo(keyCode: MacKeyCode.period, keyLabel: "."))),
                btn("p19-2", "Editar", .keyCombo(KeyCombo(keyCode: MacKeyCode.returnKey, keyLabel: "↩"))),
                btn("p19-3", "Info", .keyCombo(KeyCombo(keyCode: MacKeyCode.i, modifiers: [.command], keyLabel: "I")))
            ],
            isBuiltInPreset: true
        ),
        TrackpadLayout(
            id: "preset-20-system-settings",
            name: "Ajustes do Sistema",
            category: "Sistema",
            description: "Busca rápida de ajustes e navegação entre painéis.",
            bundleIdentifier: "com.apple.systempreferences",
            appDisplayName: "Ajustes do Sistema",
            leftSlider: SliderConfig(action: .brightness),
            rightSlider: SliderConfig(action: .volume),
            bottomSlider: SliderConfig(action: .disabled),
            topButtons: [
                btn("p20-1", "Voltar", .navigateBack),
                btn("p20-2", "Buscar", .editFind),
                btn("p20-3", "Fechar", .windowClose)
            ],
            isBuiltInPreset: true
        ),
        TrackpadLayout(
            id: "preset-21-activity-monitor",
            name: "Monitor de Atividade",
            category: "Sistema",
            description: "Inspeção de processos, busca rápida e atualização.",
            bundleIdentifier: "com.apple.ActivityMonitor",
            appDisplayName: "Monitor de Atividade",
            leftSlider: SliderConfig(action: .brightness),
            rightSlider: SliderConfig(action: .scrollVertical),
            bottomSlider: SliderConfig(action: .disabled),
            topButtons: [
                btn("p21-1", "Buscar", .editFind),
                btn("p21-2", "Inspecionar", .keyCombo(KeyCombo(keyCode: MacKeyCode.i, modifiers: [.command], keyLabel: "I"))),
                btn("p21-3", "Fechar", .windowClose)
            ],
            isBuiltInPreset: true
        ),

        // MARK: - 22 a 27: Comunicação e Reuniões
        TrackpadLayout(
            id: "preset-22-mail",
            name: "Apple Mail",
            category: "Comunicação",
            description: "Responder, nova mensagem, arquivar e buscar e-mails.",
            bundleIdentifier: "com.apple.mail",
            appDisplayName: "Mail",
            leftSlider: SliderConfig(action: .brightness),
            rightSlider: SliderConfig(action: .scrollVertical),
            bottomSlider: SliderConfig(action: .disabled),
            topButtons: [
                btn("p22-1", "Novo E-mail", .keyCombo(KeyCombo(keyCode: MacKeyCode.n, modifiers: [.command], keyLabel: "N"))),
                btn("p22-2", "Responder", .keyCombo(KeyCombo(keyCode: MacKeyCode.r, modifiers: [.command], keyLabel: "R"))),
                btn("p22-3", "Arquivar", .keyCombo(KeyCombo(keyCode: MacKeyCode.a, modifiers: [.command, .control], keyLabel: "A"))),
                btn("p22-4", "Buscar", .editFind)
            ],
            isBuiltInPreset: true
        ),
        TrackpadLayout(
            id: "preset-23-slack",
            name: "Slack",
            category: "Comunicação",
            description: "Seletor rápido de canais, marcar como lido e controle de áudio.",
            bundleIdentifier: "com.tinyspeck.slackmacgap",
            appDisplayName: "Slack",
            leftSlider: SliderConfig(action: .brightness),
            rightSlider: SliderConfig(action: .volume),
            bottomSlider: SliderConfig(action: .scrollVertical),
            topButtons: [
                btn("p23-1", "Ir para Canal", .keyCombo(KeyCombo(keyCode: MacKeyCode.k, modifiers: [.command], keyLabel: "K"))),
                btn("p23-2", "Voltar", .navigateBack),
                btn("p23-3", "Buscar", .editFind),
                btn("p23-4", "Mudo", .volumeMute)
            ],
            isBuiltInPreset: true
        ),
        TrackpadLayout(
            id: "preset-24-discord",
            name: "Discord",
            category: "Comunicação",
            description: "Alternador rápido, silenciar microfone e controle de volume.",
            bundleIdentifier: "com.hnc.Discord",
            appDisplayName: "Discord",
            leftSlider: SliderConfig(action: .brightness),
            rightSlider: SliderConfig(action: .volume),
            bottomSlider: SliderConfig(action: .disabled),
            topButtons: [
                btn("p24-1", "Ir para...", .keyCombo(KeyCombo(keyCode: MacKeyCode.k, modifiers: [.command], keyLabel: "K"))),
                btn("p24-2", "Mudo Mic", .keyCombo(KeyCombo(keyCode: MacKeyCode.m, modifiers: [.command, .shift], keyLabel: "M"))),
                btn("p24-3", "Silenciar", .volumeMute)
            ],
            isBuiltInPreset: true
        ),
        TrackpadLayout(
            id: "preset-25-messages",
            name: "Mensagens",
            category: "Comunicação",
            description: "Nova conversa, busca rápida e resposta ágil.",
            bundleIdentifier: "com.apple.MobileSMS",
            appDisplayName: "Mensagens",
            leftSlider: SliderConfig(action: .brightness),
            rightSlider: SliderConfig(action: .volume),
            bottomSlider: SliderConfig(action: .disabled),
            topButtons: [
                btn("p25-1", "Nova Msg", .keyCombo(KeyCombo(keyCode: MacKeyCode.n, modifiers: [.command], keyLabel: "N"))),
                btn("p25-2", "Buscar", .editFind),
                btn("p25-3", "Colar", .editPaste)
            ],
            isBuiltInPreset: true
        ),
        TrackpadLayout(
            id: "preset-26-whatsapp",
            name: "WhatsApp",
            category: "Comunicação",
            description: "Busca de conversas, arquivar e controle de volume para áudios.",
            bundleIdentifier: "net.whatsapp.WhatsApp",
            appDisplayName: "WhatsApp",
            leftSlider: SliderConfig(action: .brightness),
            rightSlider: SliderConfig(action: .volume),
            bottomSlider: SliderConfig(action: .disabled),
            topButtons: [
                btn("p26-1", "Nova Conv.", .keyCombo(KeyCombo(keyCode: MacKeyCode.n, modifiers: [.command], keyLabel: "N"))),
                btn("p26-2", "Buscar", .editFind),
                btn("p26-3", "Mudo", .volumeMute)
            ],
            isBuiltInPreset: true
        ),
        TrackpadLayout(
            id: "preset-27-zoom",
            name: "Zoom Workplace",
            category: "Comunicação",
            description: "Atalhos de reunião: silenciar microfone, alternar vídeo e chat.",
            bundleIdentifier: "us.zoom.xos",
            appDisplayName: "Zoom",
            leftSlider: SliderConfig(action: .brightness),
            rightSlider: SliderConfig(action: .volume),
            bottomSlider: SliderConfig(action: .disabled),
            topButtons: [
                btn("p27-1", "Áudio", .keyCombo(KeyCombo(keyCode: MacKeyCode.a, modifiers: [.command, .shift], keyLabel: "A"))),
                btn("p27-2", "Vídeo", .keyCombo(KeyCombo(keyCode: MacKeyCode.v, modifiers: [.command, .shift], keyLabel: "V"))),
                btn("p27-3", "Chat", .keyCombo(KeyCombo(keyCode: MacKeyCode.h, modifiers: [.command, .shift], keyLabel: "H"))),
                btn("p27-4", "Compartilhar", .keyCombo(KeyCombo(keyCode: MacKeyCode.s, modifiers: [.command, .shift], keyLabel: "S")))
            ],
            isBuiltInPreset: true
        ),

        // MARK: - 28 a 32: Mídia, Música e Vídeo
        TrackpadLayout(
            id: "preset-28-spotify",
            name: "Spotify",
            category: "Mídia",
            description: "Transporte completo, volume à direita e busca de músicas.",
            bundleIdentifier: "com.spotify.client",
            appDisplayName: "Spotify",
            leftSlider: SliderConfig(action: .brightness),
            rightSlider: SliderConfig(action: .volume),
            bottomSlider: SliderConfig(action: .mediaSeek),
            topButtons: [
                btn("p28-1", "Anterior", .mediaPrevious),
                btn("p28-2", "Reproduzir", .mediaPlayPause),
                btn("p28-3", "Próxima", .mediaNext),
                btn("p28-4", "Mudo", .volumeMute)
            ],
            isBuiltInPreset: true
        ),
        TrackpadLayout(
            id: "preset-29-music",
            name: "Apple Music",
            category: "Mídia",
            description: "Controles amplos de faixa e volume contínuo.",
            bundleIdentifier: "com.apple.Music",
            appDisplayName: "Música",
            leftSlider: SliderConfig(action: .brightness),
            rightSlider: SliderConfig(action: .volume),
            bottomSlider: SliderConfig(action: .mediaSeek),
            topButtons: TopRowButton.defaultButtons,
            isBuiltInPreset: true
        ),
        TrackpadLayout(
            id: "preset-30-podcasts",
            name: "Apple Podcasts",
            category: "Mídia",
            description: "Avanço e retrocesso rápidos na barra inferior com controle de reprodução.",
            bundleIdentifier: "com.apple.podcasts",
            appDisplayName: "Podcasts",
            leftSlider: SliderConfig(action: .brightness),
            rightSlider: SliderConfig(action: .volume),
            bottomSlider: SliderConfig(action: .mediaSeek),
            topButtons: [
                btn("p30-1", "Voltar", .mediaRewind),
                btn("p30-2", "Reproduzir", .mediaPlayPause),
                btn("p30-3", "Avançar", .mediaFastForward)
            ],
            isBuiltInPreset: true
        ),
        TrackpadLayout(
            id: "preset-31-quicktime",
            name: "QuickTime Player",
            category: "Mídia",
            description: "Controle de reprodução, tela cheia e avanço contínuo.",
            bundleIdentifier: "com.apple.QuickTimePlayerX",
            appDisplayName: "QuickTime Player",
            leftSlider: SliderConfig(action: .brightness),
            rightSlider: SliderConfig(action: .volume),
            bottomSlider: SliderConfig(action: .mediaSeek),
            topButtons: [
                btn("p31-1", "Reproduzir", .mediaPlayPause),
                btn("p31-2", "Tela Cheia", .windowToggleFullscreen),
                btn("p31-3", "Mudo", .volumeMute)
            ],
            isBuiltInPreset: true
        ),
        TrackpadLayout(
            id: "preset-32-vlc",
            name: "VLC Media Player",
            category: "Mídia",
            description: "Volume, brilho, busca na linha do tempo e atalho de tela cheia.",
            bundleIdentifier: "org.videolan.vlc",
            appDisplayName: "VLC",
            leftSlider: SliderConfig(action: .brightness),
            rightSlider: SliderConfig(action: .volume),
            bottomSlider: SliderConfig(action: .mediaSeek),
            topButtons: [
                btn("p32-1", "Anterior", .mediaPrevious),
                btn("p32-2", "Reproduzir", .mediaPlayPause),
                btn("p32-3", "Próxima", .mediaNext),
                btn("p32-4", "Tela Cheia", .keyCombo(KeyCombo(keyCode: MacKeyCode.f, modifiers: [.command], keyLabel: "F")))
            ],
            isBuiltInPreset: true
        ),

        // MARK: - 33 a 36: Design, Criação e Edição
        TrackpadLayout(
            id: "preset-33-figma",
            name: "Figma",
            category: "Design e Criação",
            description: "Zoom à esquerda, desfazer/refazer embaixo e ferramentas essenciais no topo.",
            bundleIdentifier: "com.figma.Desktop",
            appDisplayName: "Figma",
            leftSlider: SliderConfig(action: .zoom),
            rightSlider: SliderConfig(action: .volume),
            bottomSlider: SliderConfig(action: .undoRedo),
            topButtons: [
                btn("p33-1", "Frame", .keyCombo(KeyCombo(keyCode: MacKeyCode.f, keyLabel: "F"))),
                btn("p33-2", "Texto", .keyCombo(KeyCombo(keyCode: MacKeyCode.t, keyLabel: "T"))),
                btn("p33-3", "Ações", .keyCombo(KeyCombo(keyCode: MacKeyCode.k, modifiers: [.command], keyLabel: "K"))),
                btn("p33-4", "Ocultar UI", .keyCombo(KeyCombo(keyCode: MacKeyCode.backslash, modifiers: [.command], keyLabel: "\\"))),
                btn("p33-5", "Ajustar", .keyCombo(KeyCombo(keyCode: MacKeyCode.one, modifiers: [.shift], keyLabel: "1")))
            ],
            isBuiltInPreset: true
        ),
        TrackpadLayout(
            id: "preset-34-sketch",
            name: "Sketch",
            category: "Design e Criação",
            description: "Zoom, histórico de desfazer/refazer e comandos de vetorização.",
            bundleIdentifier: "com.bohemiancoding.sketch3",
            appDisplayName: "Sketch",
            leftSlider: SliderConfig(action: .zoom),
            rightSlider: SliderConfig(action: .volume),
            bottomSlider: SliderConfig(action: .undoRedo),
            topButtons: [
                btn("p34-1", "Artboard", .keyCombo(KeyCombo(keyCode: MacKeyCode.a, keyLabel: "A"))),
                btn("p34-2", "Retângulo", .keyCombo(KeyCombo(keyCode: MacKeyCode.r, keyLabel: "R"))),
                btn("p34-3", "Texto", .keyCombo(KeyCombo(keyCode: MacKeyCode.t, keyLabel: "T"))),
                btn("p34-4", "Exportar", .keyCombo(KeyCombo(keyCode: MacKeyCode.e, modifiers: [.command, .shift], keyLabel: "E")))
            ],
            isBuiltInPreset: true
        ),
        TrackpadLayout(
            id: "preset-35-final-cut",
            name: "Edição de Vídeo (Final Cut)",
            category: "Design e Criação",
            description: "Navegação de timeline, corte rápido e controle de volume de monitoração.",
            bundleIdentifier: "com.apple.FinalCut",
            appDisplayName: "Final Cut Pro",
            leftSlider: SliderConfig(action: .zoom),
            rightSlider: SliderConfig(action: .volume),
            bottomSlider: SliderConfig(action: .undoRedo),
            topButtons: [
                btn("p35-1", "Voltar (J)", .keyCombo(KeyCombo(keyCode: MacKeyCode.j, keyLabel: "J"))),
                btn("p35-2", "Pausar (K)", .keyCombo(KeyCombo(keyCode: MacKeyCode.k, keyLabel: "K"))),
                btn("p35-3", "Avançar (L)", .keyCombo(KeyCombo(keyCode: MacKeyCode.l, keyLabel: "L"))),
                btn("p35-4", "Lâmina", .keyCombo(KeyCombo(keyCode: MacKeyCode.b, keyLabel: "B"))),
                btn("p35-5", "Seleção", .keyCombo(KeyCombo(keyCode: MacKeyCode.a, keyLabel: "A")))
            ],
            isBuiltInPreset: true
        ),
        TrackpadLayout(
            id: "preset-36-logic-pro",
            name: "Produção Musical (Logic Pro)",
            category: "Design e Criação",
            description: "Transporte de gravação, metrônomo, volume e histórico.",
            bundleIdentifier: "com.apple.logic10",
            appDisplayName: "Logic Pro",
            leftSlider: SliderConfig(action: .zoom),
            rightSlider: SliderConfig(action: .volume),
            bottomSlider: SliderConfig(action: .undoRedo),
            topButtons: [
                btn("p36-1", "Play/Stop", .keyCombo(KeyCombo(keyCode: MacKeyCode.space, keyLabel: "Espaço"))),
                btn("p36-2", "Gravar", .keyCombo(KeyCombo(keyCode: MacKeyCode.r, keyLabel: "R"))),
                btn("p36-3", "Ciclo", .keyCombo(KeyCombo(keyCode: MacKeyCode.c, keyLabel: "C"))),
                btn("p36-4", "Metrônomo", .keyCombo(KeyCombo(keyCode: MacKeyCode.k, keyLabel: "K")))
            ],
            isBuiltInPreset: true
        ),

        // MARK: - 37 a 42: Escritório, Notas e Organização
        TrackpadLayout(
            id: "preset-37-notes",
            name: "Notas (Apple Notes)",
            category: "Escritório e Notas",
            description: "Nova nota, checklist, colar sem formatação e desfazer/refazer.",
            bundleIdentifier: "com.apple.Notes",
            appDisplayName: "Notas",
            leftSlider: SliderConfig(action: .brightness),
            rightSlider: SliderConfig(action: .undoRedo),
            bottomSlider: SliderConfig(action: .disabled),
            topButtons: [
                btn("p37-1", "Nova Nota", .keyCombo(KeyCombo(keyCode: MacKeyCode.n, modifiers: [.command], keyLabel: "N"))),
                btn("p37-2", "Checklist", .keyCombo(KeyCombo(keyCode: MacKeyCode.l, modifiers: [.command, .shift], keyLabel: "L"))),
                btn("p37-3", "Colar Puro", .editPasteAndMatchStyle),
                btn("p37-4", "Buscar", .editFind)
            ],
            isBuiltInPreset: true
        ),
        TrackpadLayout(
            id: "preset-38-notion",
            name: "Notion",
            category: "Escritório e Notas",
            description: "Busca rápida, nova página, voltar e colar sem formatação.",
            bundleIdentifier: "notion.id",
            appDisplayName: "Notion",
            leftSlider: SliderConfig(action: .brightness),
            rightSlider: SliderConfig(action: .undoRedo),
            bottomSlider: SliderConfig(action: .switchTabs),
            topButtons: [
                btn("p38-1", "Ir para...", .keyCombo(KeyCombo(keyCode: MacKeyCode.p, modifiers: [.command], keyLabel: "P"))),
                btn("p38-2", "Voltar", .navigateBack),
                btn("p38-3", "Nova Pág.", .keyCombo(KeyCombo(keyCode: MacKeyCode.n, modifiers: [.command], keyLabel: "N"))),
                btn("p38-4", "Colar Puro", .editPasteAndMatchStyle)
            ],
            isBuiltInPreset: true
        ),
        TrackpadLayout(
            id: "preset-39-obsidian",
            name: "Obsidian",
            category: "Escritório e Notas",
            description: "Alternador rápido de notas, paleta de comandos e grafo.",
            bundleIdentifier: "md.obsidian",
            appDisplayName: "Obsidian",
            leftSlider: SliderConfig(action: .zoom),
            rightSlider: SliderConfig(action: .undoRedo),
            bottomSlider: SliderConfig(action: .switchTabs),
            topButtons: [
                btn("p39-1", "Abrir Nota", .keyCombo(KeyCombo(keyCode: MacKeyCode.o, modifiers: [.command], keyLabel: "O"))),
                btn("p39-2", "Paleta", .keyCombo(KeyCombo(keyCode: MacKeyCode.p, modifiers: [.command], keyLabel: "P"))),
                btn("p39-3", "Grafo", .keyCombo(KeyCombo(keyCode: MacKeyCode.g, modifiers: [.command], keyLabel: "G"))),
                btn("p39-4", "Nova Nota", .keyCombo(KeyCombo(keyCode: MacKeyCode.n, modifiers: [.command], keyLabel: "N")))
            ],
            isBuiltInPreset: true
        ),
        TrackpadLayout(
            id: "preset-40-keynote",
            name: "Keynote",
            category: "Escritório e Notas",
            description: "Iniciar apresentação, novo slide, zoom e desfazer/refazer.",
            bundleIdentifier: "com.apple.iWork.Keynote",
            appDisplayName: "Keynote",
            leftSlider: SliderConfig(action: .zoom),
            rightSlider: SliderConfig(action: .volume),
            bottomSlider: SliderConfig(action: .undoRedo),
            topButtons: [
                btn("p40-1", "Apresentar", .keyCombo(KeyCombo(keyCode: MacKeyCode.p, modifiers: [.command, .option], keyLabel: "P"))),
                btn("p40-2", "Novo Slide", .keyCombo(KeyCombo(keyCode: MacKeyCode.n, modifiers: [.command, .shift], keyLabel: "N"))),
                btn("p40-3", "Salvar", .keyCombo(KeyCombo(keyCode: MacKeyCode.s, modifiers: [.command], keyLabel: "S")))
            ],
            isBuiltInPreset: true
        ),
        TrackpadLayout(
            id: "preset-41-excel",
            name: "Microsoft Excel",
            category: "Escritório e Notas",
            description: "Rolagem horizontal/zoom para planilhas extensas e edição rápida.",
            bundleIdentifier: "com.microsoft.Excel",
            appDisplayName: "Excel",
            leftSlider: SliderConfig(action: .zoom),
            rightSlider: SliderConfig(action: .undoRedo),
            bottomSlider: SliderConfig(action: .scrollHorizontal),
            topButtons: [
                btn("p41-1", "Copiar", .editCopy),
                btn("p41-2", "Colar", .editPaste),
                btn("p41-3", "Buscar", .editFind),
                btn("p41-4", "Salvar", .keyCombo(KeyCombo(keyCode: MacKeyCode.s, modifiers: [.command], keyLabel: "S")))
            ],
            isBuiltInPreset: true
        ),
        TrackpadLayout(
            id: "preset-42-calendar",
            name: "Calendário",
            category: "Escritório e Notas",
            description: "Visões de Dia/Semana/Mês, ir para Hoje e criar novo evento.",
            bundleIdentifier: "com.apple.iCal",
            appDisplayName: "Calendário",
            leftSlider: SliderConfig(action: .brightness),
            rightSlider: SliderConfig(action: .volume),
            bottomSlider: SliderConfig(action: .customPair(
                negative: .keyCombo(KeyCombo(keyCode: MacKeyCode.leftArrow, modifiers: [.command], keyLabel: "←")),
                positive: .keyCombo(KeyCombo(keyCode: MacKeyCode.rightArrow, modifiers: [.command], keyLabel: "→")),
                label: "Período Anterior / Próximo"
            )),
            topButtons: [
                btn("p42-1", "Hoje", .keyCombo(KeyCombo(keyCode: MacKeyCode.t, modifiers: [.command], keyLabel: "T"))),
                btn("p42-2", "Semana", .keyCombo(KeyCombo(keyCode: MacKeyCode.two, modifiers: [.command], keyLabel: "2"))),
                btn("p42-3", "Mês", .keyCombo(KeyCombo(keyCode: MacKeyCode.three, modifiers: [.command], keyLabel: "3"))),
                btn("p42-4", "Novo Evento", .keyCombo(KeyCombo(keyCode: MacKeyCode.n, modifiers: [.command], keyLabel: "N")))
            ],
            isBuiltInPreset: true
        )
    ]

    private static func btn(_ id: String, _ label: String, _ action: TrilhaAction) -> TopRowButton {
        TopRowButton(id: id, label: label, action: action)
    }
}
