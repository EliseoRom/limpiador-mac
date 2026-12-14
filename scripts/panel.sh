#!/bin/bash
# limpiador-mac · PANELES gráficos listos para mostrar en el chat (solo lee).
#
# Uso:  panel.sh escaneo [ARCHIVO_ESCANEO]       → panel del escaneo (salud, disco, RAM, temperaturas, limpieza)
#       panel.sh actualizaciones                  → panel con casillas para elegir qué actualizar
#       panel.sh final [--limpieza JSON] [--actualizaciones JSON] [--salud ANTES DESPUES]
#                                                  → panel de resultado al terminar (gráficos de antes/después)
# Imprime el HTML completo (con los datos ya puestos) para pasarlo tal cual a la herramienta de visualización.

source "$(dirname "$0")/comun.sh"
A="$LM_SCRIPTS/../assets"

# reemplaza un marcador __X__ de la plantilla por el contenido de un archivo (JSON de una línea)
poner() { # plantilla marcador archivo
  awk -v M="$2" -v F="$3" 'BEGIN{ while ((getline l < F) > 0) j=j l; if (j=="") j="null" }
    { i=index($0,M); if (i) $0=substr($0,1,i-1) j substr($0,i+length(M)) ; print }' "$1"
}

case "$1" in
  escaneo)
    shift; bash "$LM_SCRIPTS/resumen.sh" --json "$@" > "$LM_TMP/d.json" || exit 1
    poner "$A/panel.html" __DATOS__ "$LM_TMP/d.json";;
  actualizaciones)
    bash "$LM_SCRIPTS/actualizar.sh" --json > "$LM_TMP/u.json" || exit 1
    poner "$A/panel-actualizaciones.html" __ACTUALIZACIONES__ "$LM_TMP/u.json";;
  final)
    shift; FJ=""; AJ=""; SA=""; SD=""
    while [ $# -gt 0 ]; do
      case "$1" in
        --limpieza) FJ="$2"; shift;; --actualizaciones) AJ="$2"; shift;;
        --salud) SA="$2"; SD="$3"; shift 2;;
      esac; shift
    done
    [ -z "$FJ" ] && FJ=$(ls -1t "$LM_DIR/historial/"20*.json 2>/dev/null | head -1)
    : > "$LM_TMP/f.json"; : > "$LM_TMP/a.json"; : > "$LM_TMP/s.json"
    [ -n "$FJ" ] && [ -f "$FJ" ] && cat "$FJ" > "$LM_TMP/f.json"
    [ -n "$AJ" ] && [ -f "$AJ" ] && cat "$AJ" > "$LM_TMP/a.json"
    case "$SA$SD" in *[!0-9]*) ;; ?*) printf '{"antes":%s,"despues":%s}' "${SA:-null}" "${SD:-null}" > "$LM_TMP/s.json";; esac
    poner "$A/panel-final.html" __FINAL__ "$LM_TMP/f.json" > "$LM_TMP/p1.html"
    poner "$LM_TMP/p1.html" __ACTUALIZACIONES_HECHAS__ "$LM_TMP/a.json" > "$LM_TMP/p2.html"
    poner "$LM_TMP/p2.html" __SALUD__ "$LM_TMP/s.json";;
  *) sed -n '2,9p' "$0"; exit 1;;
esac
