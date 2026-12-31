#!/usr/bin/env bash
set -euo pipefail

# Script simples para compilar o Trilha em release e montar o bundle dist/Trilha.app no macOS 14+.
ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="Trilha"
DIST_DIR="$ROOT_DIR/dist"
APP_BUNDLE="$DIST_DIR/$APP_NAME.app"
CONTENTS_DIR="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"

if [[ "$(uname -s)" != "Darwin" ]]; then
  echo "Erro: este script precisa ser executado em um Mac com macOS 14+ e Xcode/Swift instalados." >&2
  exit 1
fi

if ! command -v swift >/dev/null 2>&1; then
  echo "Erro: toolchain Swift não encontrado. Instale o Xcode ou Command Line Tools (xcode-select --install)." >&2
  exit 1
fi

echo "==> Executando testes unitários do núcleo (TrilhaCoreTests)..."
swift test --package-path "$ROOT_DIR"

echo "==> Compilando $APP_NAME em modo release..."
swift build -c release --package-path "$ROOT_DIR"

BIN_PATH="$(swift build -c release --show-bin-path --package-path "$ROOT_DIR")/$APP_NAME"
if [[ ! -f "$BIN_PATH" ]]; then
  echo "Erro: binário não encontrado em $BIN_PATH" >&2
  exit 1
fi

echo "==> Montando bundle $APP_BUNDLE..."
rm -rf "$APP_BUNDLE"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"
cp "$BIN_PATH" "$MACOS_DIR/$APP_NAME"
cp "$ROOT_DIR/Resources/Info.plist" "$CONTENTS_DIR/Info.plist"
cp "$ROOT_DIR/Resources/Trilha.icns" "$RESOURCES_DIR/Trilha.icns"
chmod +x "$MACOS_DIR/$APP_NAME"

if command -v codesign >/dev/null 2>&1; then
  echo "==> Aplicando assinatura local ad-hoc (codesign --sign -)..."
  codesign --force --sign - "$APP_BUNDLE"
  codesign --verify --strict "$APP_BUNDLE"
fi

echo ""
echo "Concluído: $APP_BUNDLE"
echo "Próximos passos no macOS:"
echo "  1. Abra o app: open \"$APP_BUNDLE\""
echo "  2. Conceda permissão em Ajustes do Sistema > Privacidade e Segurança > Acessibilidade."
echo "  3. Segure Command Direito (padrão) e deslize 1 dedo nas bordas ou barra superior."
