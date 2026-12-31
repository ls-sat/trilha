# Catálogo de Ações e Limitações Honestas

Todas as ações abaixo estão modeladas em `TrilhaCore` (`ActionCatalog.swift`) e conectadas ao `ActionExecutor.swift` no macOS 13+.

## Ações Instantâneas (`TrilhaAction`)

| Categoria | Ações | Mecanismo Real no macOS | Limitações Conhecidas |
| :--- | :--- | :--- | :--- |
| **Mídia** | Reproduzir/Pausar, Próxima, Anterior, Avançar, Retroceder | Evento `NSEvent.systemDefined` (subtipo 8, `NX_KEYTYPE_*`) via `CGEvent.post` | Avançar/retroceder fino depende de o reprodutor em foco aceitar `NX_KEYTYPE_FAST/REWIND`. |
| **Áudio** | Volume +, Volume −, Silenciar | `NX_KEYTYPE_SOUND_UP/DOWN/MUTE` | Interfaces de áudio USB sem controle de ganho pelo macOS podem ignorar volume do sistema. |
| **Brilho e Teclado** | Brilho +, Brilho −, Luz do Teclado +, Luz do Teclado − | `NX_KEYTYPE_BRIGHTNESS_*` e `NX_KEYTYPE_ILLUMINATION_*` | **Monitores externos sem DDC/CI Apple** podem não responder ao brilho; **luz do teclado** só existe em MacBooks/teclados compatíveis. |
| **Sistema e Tela** | Apagar Tela, Bloquear Tela, Captura Cheia / Seleção / Janela | `/usr/bin/pmset displaysleepnow`, `⌃⌘Q`, `⇧⌘3`, `⇧⌘4`, `/usr/sbin/screencapture -i -W -c` | Bloqueio e capturas via atalho exigem permissão de Acessibilidade e atalhos padrão ativos. |
| **Janelas e Espaços** | Mission Control, Janelas do App, Mostrar Mesa, Spotlight | `⌃↑`, `⌃↓`, `F11`, `⌘Espaço` | Depende de os atalhos padrão do macOS não terem sido desativados nos Ajustes do Sistema. |
| **Edição** | Recortar, Copiar, Colar, Colar sem Formatação, Desfazer, Refazer, Selecionar Tudo, Buscar | `⌘X`, `⌘C`, `⌘V`, `⌥⇧⌘V`, `⌘Z`, `⇧⌘Z`, `⌘A`, `⌘F` | Alguns apps usam atalhos próprios para "Colar sem formatação". |
| **Abas, Janelas e Navegação** | Nova/Fechar/Reabrir/Próxima/Anterior Aba, Nova/Fechar/Minimizar/Tela Cheia Janela, Voltar/Avançar/Recarregar | Atalhos padrão AppKit/macOS (`⌘T`, `⌘W`, `⇧⌘T`, `⌃Tab`, `⌃⇧Tab`, `⌘N`, `⇧⌘W`, `⌘M`, `⌃⌘F`, `⌘[`, `⌘]`, `⌘R`) | Apps Electron ou jogos podem não implementar todos os atalhos padrão de aba/navegação. |
| **Apps, Arquivos e Links** | Alternar App, Último App, Abrir App, Abrir Arquivo, Abrir Pasta, Abrir Link | `NSRunningApplication.activate`, `NSWorkspace.shared.open` / `openApplication`, `⌘Tab` | Requer que o app/caminho/URL exista no Mac local. |
| **Teclado e Automação** | Combinação Configurável (`KeyCombo`), Digitar Texto Unicode, Executar Atalho Apple | `CGEvent` virtualKey + flags, `keyboardSetUnicodeString`, `/usr/bin/shortcuts run <nome>` | Requer Acessibilidade para digitação/atalhos; o Atalho Apple precisa existir no app Atalhos do usuário. |

## Deslizadores Contínuos (`SliderAction`)

- **Volume**, **Brilho da tela**, **Luz do teclado**: passos discretos via eventos de sistema.
- **Rolagem vertical / horizontal**: eventos `CGEvent(scrollWheelEvent2Source:)` proporcionais ao deslocamento.
- **Zoom (+ / −)**: `⌘+` / `⌘−`.
- **Alternar aplicativos**: `⌘Tab` / `⇧⌘Tab`.
- **Alternar abas**: `⌃Tab` / `⌃⇧Tab`.
- **Alternar Spaces**: `⌃→` / `⌃←` (depende dos atalhos de Spaces habilitados).
- **Desfazer / Refazer**: `⌘Z` / `⇧⌘Z`.
- **Avançar / Retroceder mídia**: `NX_KEYTYPE_FAST` / `NX_KEYTYPE_REWIND`.
- **Par personalizado (`customPair`)**: qualquer par de ações instantâneas configuradas pelo usuário para direção negativa/positiva.
- **Desativado**: libera a borda para a área central.
