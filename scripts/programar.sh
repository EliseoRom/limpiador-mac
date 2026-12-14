#!/bin/bash
# limpiador-mac · MODO PROGRAMADO (escaneo semanal que SOLO avisa; nunca borra).
#
# Uso:  programar.sh activar [DIA 1-7, 1=lunes] [HORA 0-23]   (por defecto: lunes 10:00)
#       programar.sh desactivar
#       programar.sh estado
# Crea ~/Library/LaunchAgents/com.limpiadormac.semanal.plist. El escaneo deja un informe en
# ~/LimpiadorMac/informes/semanal-AAAA-MM-DD.md y muestra un aviso con lo que se puede liberar.

source "$(dirname "$0")/comun.sh"

ET="com.limpiadormac.semanal"
PL="$H/Library/LaunchAgents/$ET.plist"
DOM="gui/$(id -u)"

case "$1" in
  activar)
    DIA="${2:-1}"; HORA="${3:-10}"
    case "$DIA$HORA" in *[!0-9]*) echo "Día y hora deben ser números." >&2; exit 1;; esac
    mkdir -p "$H/Library/LaunchAgents"
    cat > "$PL" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>$ET</string>
  <key>ProgramArguments</key>
  <array><string>/bin/bash</string><string>$LM_SCRIPTS/escanear.sh</string><string>--semanal</string></array>
  <key>StartCalendarInterval</key>
  <dict><key>Weekday</key><integer>$DIA</integer><key>Hour</key><integer>$HORA</integer><key>Minute</key><integer>0</integer></dict>
  <key>LowPriorityIO</key><true/>
  <key>Nice</key><integer>10</integer>
  <key>StandardOutPath</key><string>$LM_DIR/semanal.log</string>
  <key>StandardErrorPath</key><string>$LM_DIR/semanal.log</string>
</dict>
</plist>
EOF
    plutil -lint "$PL" >/dev/null || { echo "El archivo de programación quedó mal formado." >&2; exit 1; }
    launchctl bootout "$DOM/$ET" 2>/dev/null
    launchctl bootstrap "$DOM" "$PL" && echo "Activado: escaneo cada semana (día $DIA, $HORA:00). Solo avisa; no borra nada." ;;
  desactivar)
    launchctl bootout "$DOM/$ET" 2>/dev/null
    rm -f "$PL" && echo "Desactivado: ya no habrá escaneo semanal." ;;
  estado|"")
    if [ -f "$PL" ]; then
      echo "Programado: $(plutil -extract StartCalendarInterval.Weekday raw -o - "$PL") (día) a las $(plutil -extract StartCalendarInterval.Hour raw -o - "$PL"):00"
      launchctl print "$DOM/$ET" >/dev/null 2>&1 && echo "Estado: cargado" || echo "Estado: archivo presente pero no cargado"
      ls -1t "$LM_DIR/informes/"semanal-*.md 2>/dev/null | head -1 | sed 's/^/Último informe semanal: /'
    else
      echo "No hay escaneo semanal programado."
    fi ;;
  *) sed -n '2,9p' "$0"; exit 1;;
esac
