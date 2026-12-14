#!/bin/bash
# Instalador de la skill limpiador-mac para Claude Code (macOS).
#
#   Desde la carpeta descargada:   bash instalar.sh
#   Desde internet, en un comando: curl -fsSL https://raw.githubusercontent.com/EliseoRom/limpiador-mac/main/instalar.sh | bash
#
# Copia la skill en ~/.claude/skills/limpiador-mac y crea ~/LimpiadorMac/. No borra ni limpia nada.

set -e
REPO="${LIMPIADOR_REPO:-EliseoRom/limpiador-mac}"
RAMA="${LIMPIADOR_RAMA:-main}"
DEST="${CLAUDE_SKILLS_DIR:-$HOME/.claude/skills}/limpiador-mac"

if [ "$(uname)" != "Darwin" ]; then echo "limpiador-mac funciona solo en macOS."; exit 1; fi

ORIGEN=""
AQUI="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" 2>/dev/null && pwd)"
if [ -n "$AQUI" ] && [ -f "$AQUI/SKILL.md" ] && [ -d "$AQUI/scripts" ]; then
  ORIGEN="$AQUI"
else
  TMP=$(mktemp -d)
  trap 'rm -rf "$TMP"' EXIT
  echo "Descargando limpiador-mac desde github.com/$REPO…"
  curl -fsSL "https://github.com/$REPO/archive/refs/heads/$RAMA.tar.gz" | tar -xz -C "$TMP"
  ORIGEN=$(find "$TMP" -maxdepth 2 -name SKILL.md -exec dirname {} \; | head -1)
  [ -n "$ORIGEN" ] || { echo "No se pudo descargar la skill."; exit 1; }
fi

if [ -d "$DEST" ]; then
  # El respaldo va FUERA de la carpeta de skills (si no, Claude vería dos skills con el mismo nombre)
  mkdir -p "$HOME/LimpiadorMac/respaldos-skill"
  RESP="$HOME/LimpiadorMac/respaldos-skill/limpiador-mac-$(date +%Y%m%d%H%M%S)"
  mv "$DEST" "$RESP"
  echo "Había una versión instalada: quedó guardada en $RESP"
fi
mkdir -p "$DEST"
cp -R "$ORIGEN/SKILL.md" "$ORIGEN/scripts" "$ORIGEN/references" "$ORIGEN/assets" "$DEST/"
[ -f "$ORIGEN/README.md" ] && cp "$ORIGEN/README.md" "$DEST/"
chmod +x "$DEST/scripts/"*.sh
xattr -dr com.apple.quarantine "$DEST" 2>/dev/null || true
mkdir -p "$HOME/LimpiadorMac/escaneos" "$HOME/LimpiadorMac/informes" "$HOME/LimpiadorMac/planes" "$HOME/LimpiadorMac/historial"

echo
echo "✓ limpiador-mac instalado en $DEST"
echo
echo "Cómo usarlo: abre Claude Code (en la terminal o en la app de Claude, pestaña Code) y escribe:"
echo "    limpia mi Mac"
echo "Primero escanea sin borrar nada; solo limpia lo que tú apruebes."
if ! command -v claude >/dev/null 2>&1 && [ ! -d "/Applications/Claude.app" ]; then
  echo
  echo "Ojo: no encontré Claude Code en esta Mac. Instálalo primero (https://claude.com/claude-code)"
  echo "o usa la app de Claude para Mac (pestaña Code). La skill ya quedó lista para cuando lo tengas."
fi
