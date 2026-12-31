# Trilha

Segure **Command direito** e deslize um dedo na borda esquerda para ajustar o brilho ou na direita para ajustar o volume. Toque na faixa superior para controlar a reprodução ou ensine uma forma na área central. O Trilha é um app nativo em SwiftUI e AppKit para macOS 13 ou posterior, com interface em português do Brasil.

Ao segurar uma ou mais teclas modificadoras configuráveis (padrão: **Command Direito**), o Trilha ativa uma camada temporária de **um único dedo** no trackpad, mantendo intactos cliques estacionários no centro e gestos nativos com dois ou mais dedos, sempre com comportamento **fail-open**.

---

## Principais Recursos

- **Modificadores flexíveis**: Command, Option, Control, Shift (esquerdo, direito ou qualquer lado) e `Fn`, com suporte a múltiplos modificadores (modo *qualquer um* ou *todos juntos*). Padrão: **Command Direito**.
- **Segurança fail-open**:
  - Soltar o modificador cancela imediatamente qualquer captura e oculta o overlay.
  - Toques com **2 ou mais dedos** liberam a camada no instante em que ocorrem, preservando rolagem, pinça, Mission Control e gestos nativos do macOS.
  - **Cliques estacionários no centro** passam nativamente ao macOS enquanto o dedo não ultrapassar o limiar de arrasto.
  - Eventos sintéticos disparados pelo próprio Trilha são marcados com `TrilhaSyntheticEventTag.magic` (`0x54524C48`) e ignorados pelo Event Tap.
- **Trackpad integrado + Magic Trackpad simultâneos**: ponte nativa autoral que carrega dinamicamente `MultitouchSupport.framework` via `dlopen`/`dlsym`, enumerando todos os dispositivos conectados sem desativar SIP ou proteções do sistema.
- **Zonas configuráveis**:
  - **Borda esquerda**: Brilho por padrão (configurável ou desativável).
  - **Borda direita**: Volume por padrão (configurável ou desativável).
  - **Borda inferior (opcional)**: desativada por padrão, configurável para qualquer ação de deslizador.
  - **Fileira superior (1 a 8 botões)**: personalize os rótulos, atribua ações e ajuste as larguras quando houver até três botões. O perfil inicial tem Anterior, Reproduzir/Pausar e Próxima.
  - **Área central**: treine uma forma de traço único com três amostras. O Trilha rejeita traços ambíguos ou semelhantes às formas salvas e aceita exemplos adicionais.
  - **Ações personalizadas**: atribua atalhos de teclado, arquivos, pastas, links, apps e atalhos do app Atalhos. Um deslizador pode executar uma ação em cada direção.
- **42 presets originais** prontos para uso (globais e por aplicativo), resolução automática por `bundleIdentifier` do app em foco com fallback global, persistência local e **importação/exportação JSON com validação estrita**.
- **Overlay HUD** nos modos **Compacto**, **Completo** ou **Desativado**, posicionado **próximo ao ponteiro** ou na **base da tela**, além de retorno háptico sutil opcional.
- **Simulador interativo isolado**: pré-visualização segura acionada pelo ponteiro, executada em uma máquina de estados separada (nunca suprime o ponteiro real nem bloqueia o trackpad físico).
- **Diagnóstico ao vivo**: contadores locais para Acessibilidade, Quartz Event Tap, dispositivos registrados vs quadros multitouch entregues, modificadores físicos e um **Teste ao Vivo passo a passo** sem disparar ações do sistema.

---

## Compilar no Mac

[Versões para baixar](https://github.com/ls-sat/trilha/releases)

Com o Xcode ou as Command Line Tools instalados, abra o Terminal na pasta do projeto. O script roda os testes, compila e empacota o aplicativo com assinatura local ad hoc.

```bash
bash scripts/build_app.sh
open dist/Trilha.app
```

Para ativar os gestos globais, use o painel de diagnóstico do Trilha para abrir a área de Acessibilidade dos Ajustes do Sistema. Depois retorne ao painel e atualize o diagnóstico.

## Primeiro teste com um trackpad no macOS 13 Ventura (fora do Simulador)

A compilação e os testes Swift passam no macOS do GitHub Actions. A validação em um trackpad físico real segue pendente até ser confirmada no hardware.

> **Importante:** o **Simulador** é apenas uma pré-visualização isolada pelo ponteiro e não gera gestos de hardware. Para testar seu trackpad físico com segurança, use a aba **Diagnóstico** ou um app comum (como Finder ou Safari).

1. Abra **Diagnóstico** e autorize **Acessibilidade** em *Ajustes do Sistema > Privacidade e Segurança > Acessibilidade* (o Trilha detecta a aprovação automaticamente ao retornar ao app).
2. Confirme em **Diagnóstico** que:
   - **Quartz Event Tap** está **Ativo**;
   - **Ponte MultitouchSupport** mostra pelo menos 1 dispositivo registrado;
   - ao tocar no trackpad físico, **Quadros entregues** sobe acima de `0`.
3. Ative **Teste ao Vivo (somente leitura)** na aba **Diagnóstico** para validar sem disparar brilho/volume/atalhos:
   - segure **Command direito** e confirme que o modificador físico e o estado **Armado** aparecem;
   - deslize 1 dedo em uma borda ou toque na faixa superior e confirme a etapa de reconhecimento;
   - solte **Command direito** ou encoste **2 dedos** para confirmar a liberação fail-open.
4. Desative o **Teste ao Vivo**, alterne para outro app (ex.: Finder ou Safari) e teste no uso real:
   - segure **Command direito** e deslize na borda esquerda (brilho) e na direita (volume);
   - toque na faixa superior (mídia) e solte Command no meio de um gesto para confirmar que o overlay some;
   - teste clique estacionário no centro e rolagem/pinça com 2 dedos mantendo o modificador pressionado.
5. Se houver um Magic Trackpad, repita os passos 2 a 4 com ele. Se o trackpad aparecer registrado mas **Quadros entregues** permanecer em `0`, registre os contadores da aba **Diagnóstico** para investigação.

---

## Documentação Adicional

- [Arquitetura e Segurança Fail-Open](docs/ARCHITECTURE.md)
- [Catálogo de Ações e Limitações Honestas](docs/ACTION_CATALOG.md)
- [Catálogo dos 42 Presets Originais](docs/PRESETS.md)
