# Arquitetura do Trilha

## Separação de Módulos (`Package.swift`)

1. **`TrilhaCore` (Swift puro + Foundation)**
   - `Models/ModifierConfig.swift`: representação independente de lado físico (`left`/`right`/`either`) para Command, Option, Control, Shift e `fn`, com decodificação dos bits de dispositivo do Quartz (`NX_DEVICE*KEYMASK`).
   - `Models/ActionCatalog.swift`: catálogo completo de ações instantâneas (`TrilhaAction`) e contínuas (`SliderAction`), com metadados honestos de suporte (`ActionSupportLevel` e `limitationNote`).
   - `Models/LayoutModels.swift`: modelos codificáveis de layout, botões superiores, deslizadores, formas desenhadas, configurações e pacote versionado (`TrilhaConfigurationBundle`).
   - `Engine/ZoneGeometry.swift`: classificação determinística das zonas normalizadas `(0...1)` e larguras ergonômicas para `<= 3` botões superiores.
   - `Engine/StrokeRecognizer.swift`: normalização preservando proporção, validação de 3+ exemplos, rejeição de inconsistência interna, rejeição de conflito/ambiguidade com formas existentes e suporte a exemplos extras.
   - `Engine/TrilhaStateMachine.swift`: máquina de estados pura e testável que recebe `StateMachineInput` e retorna `[StateMachineEffect]`.
   - `Engine/TrilhaInputPipeline.swift`: coordenação determinística de duas máquinas de estados isoladas (Hardware Real vs Simulador), contadores locais estruturados e modo de Teste ao Vivo somente leitura.
   - `Presets/PresetCatalog.swift`: 42 layouts originais com IDs estáveis.
   - `Persistence/LayoutResolver.swift` e `ConfigurationCodec.swift`: resolução por `bundleIdentifier` + fallback global e validação estrita de JSON.

2. **`TrilhaApp` (macOS 13+ AppKit + SwiftUI)**
   - `System/MultitouchBridge.swift`: ponte autoral via `dlopen`/`dlsym` para `MultitouchSupport.framework`.
   - `System/QuartzEventTapBridge.swift`: `CGEvent.tapCreate` com permissão de Acessibilidade, supressão seletiva e bypass de eventos sintéticos.
   - `System/ActionExecutor.swift`: execução real de teclas de sistema, atalhos, texto Unicode, rolagem, `NSWorkspace`, `/usr/bin/shortcuts` e retorno háptico.
   - `System/AppPersistence.swift`: leitura/escrita em `~/Library/Application Support/Trilha/config.json`.
   - `State/TrilhaAppController.swift`: orquestrador `@MainActor` que liga os bridges, o observador de app em foco (`NSWorkspace.didActivateApplicationNotification`), a máquina de estados e o overlay.
   - `UI/`: `OverlayWindowController.swift` (`NSPanel` não-ativável), `SimulatorView.swift`, `GestureTrainerView.swift`, `MainWindowView.swift` e `TrilhaMain.swift`.

---

## Máquina de Estados e Garantia Fail-Open

```text
[idle] --(modificador ativo)--> [armed]
  ^                                |
  | (solta modificador)            +-- 2+ dedos ------------> [passthroughMultiTouch] (NÃO suprime)
  |                                +-- toque borda ativa ---> [sliderActive]          (suprime ponteiro/clique)
  |                                +-- toque barra topo ----> [topButtonActive]       (suprime ponteiro/clique)
  |                                +-- toque centro --------> [centerPending]         (NÃO suprime; clique nativo ok)
  |                                                                |
  |                                                    (arrasto >= limiar)
  |                                                                v
  +--(solta modificador / timeout / sleep / reset)---------- [drawingStroke]          (suprime ponteiro/clique)
```

### Garantias contra travamento de entrada
- `shouldSuppressPointerAndClicks` só é `true` em `.sliderActive`, `.topButtonActive` e `.drawingStroke`.
- Qualquer soltura do modificador, detecção de 2+ dedos, suspensão do Mac (`willSleepNotification`) ou `tapDisabledByTimeout` / `tapDisabledByUserInput` do Quartz força reset imediato para `.idle` e desliga a supressão.
- Todo evento sintético emitido pelo `ActionExecutor` grava `0x54524C48` (`"TRLH"`) em `CGEventField.eventSourceUserData`, sendo ignorado imediatamente no callback do Event Tap.

---

## Divulgação sobre `MultitouchSupport.framework`

O macOS não oferece uma API pública de baixo nível com coordenadas brutas globais para trackpad integrado e Magic Trackpad simultaneamente fora de uma `NSView` em foco. Por isso, `MultitouchBridge.swift` carrega dinamicamente `/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport` usando `dlopen`/`dlsym`:

- **Nunca** desativa SIP, sandbox de terceiros ou qualquer proteção do sistema.
- **Isolamento Hardware vs Simulador**: o Simulador utiliza uma máquina de estados separada (`TrilhaInputPipeline`), nunca ativa supressão de ponteiro real, nunca sobrescreve o layout ativo do hardware e nunca bloqueia eventos físicos.
- **Diagnóstico ao vivo (somente contadores locais)**: `MultitouchBridge` e `QuartzEventTapBridge` expõem instantâneos thread-safe que separam explicitamente dispositivos registrados de quadros multitouch efetivamente entregues, eventos `.flagsChanged` e estado real de armação, sem registrar toques brutos nem teclas digitadas.
- **Frágil por natureza e hipóteses documentadas para macOS 13 Ventura**: como se trata de um framework privado da Apple, nomes de símbolos ou o layout da struct `MTTouch` (96 bytes em 64-bit) podem variar entre versões. A entrega efetiva de callbacks para trackpad integrado/Magic Trackpad sob assinatura ad hoc no macOS 13 Ventura segue dependente de confirmação em hardware físico via aba **Diagnóstico**.
- **Degradação segura**: caso o framework ou qualquer símbolo esteja ausente, ou nenhum quadro seja entregue, o app relata o status honestamente na aba **Diagnóstico**, não trava e mantém o **Simulador** e o restante da interface operacionais.
