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
- **Simulador interativo integrado**: teste seguro acionado pelo ponteiro, conectado à mesma máquina de estados real.

---

## Compilar no Mac

[Versões para baixar](https://github.com/ls-sat/trilha/releases)

Com o Xcode ou as Command Line Tools instalados, abra o Terminal na pasta do projeto. O script roda os testes, compila e empacota o aplicativo com assinatura local ad hoc.

```bash
bash scripts/build_app.sh
open dist/Trilha.app
```

Para ativar os gestos globais, use o painel de diagnóstico do Trilha para abrir a área de Acessibilidade dos Ajustes do Sistema. Depois retorne ao painel e atualize o diagnóstico.

## Primeiro teste com um trackpad

A compilação e os 16 testes Swift passaram no macOS do GitHub Actions. A validação com um trackpad físico segue pendente.

1. Segure Command direito antes de tocar o trackpad. Deslize em cada lateral e confira o brilho e o volume.
2. Toque na faixa superior e confira a reprodução. Solte Command no meio de um gesto e confira que o indicador some.
3. Confira um clique no centro e teste rolagem e pinça com dois dedos mantendo o modificador pressionado.
4. Treine três traços de uma mesma forma no painel e teste o reconhecimento em outro app.
5. Vincule um perfil ao Safari, alterne para outro aplicativo e confira os controles de cada perfil. Se houver um Magic Trackpad, repita os testes com ele.

---

## Documentação Adicional

- [Arquitetura e Segurança Fail-Open](docs/ARCHITECTURE.md)
- [Catálogo de Ações e Limitações Honestas](docs/ACTION_CATALOG.md)
- [Catálogo dos 42 Presets Originais](docs/PRESETS.md)
