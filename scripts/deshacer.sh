#!/bin/bash
# limpiador-mac · HISTORIAL y DESHACER.
#
# Uso:  deshacer.sh --lista                      → limpiezas anteriores (fecha, cuánto, cuántos)
#       deshacer.sh [HISTORIAL]                  → qué se puede devolver de esa limpieza (por defecto, la última)
#       deshacer.sh --aplicar [HISTORIAL] [RUTA ...]  → devuelve todo, o solo esas rutas, a su lugar
# Lo que fue a la Papelera se puede devolver mientras no se vacíe la Papelera.
# Lo borrado (cachés, registros, instaladores) no se puede devolver: las apps lo regeneran o se vuelve a descargar.

source "$(dirname "$0")/comun.sh"

APLICAR=0; HIST=""; RUTAS=""
while [ $# -gt 0 ]; do
  case "$1" in
    --lista)
      echo "| Limpieza | Borrado | A la Papelera | Elementos |"; echo "|---|---:|---:|---:|"
      ls -1t "$LM_DIR/historial/"*.tsv 2>/dev/null | while IFS= read -r f; do
        awk -F'\t' -v n="${f##*/}" 'NR>1{ if($2 ~ /^BORRADO|ACCION/) b+=$3; if($2=="PAPELERA") p+=$3; if($2!="OMITIDO" && $2!="RESTAURADO") c++ }
          function hum(k){ if(k>=1048576) return sprintf("%.1f GB",k/1048576); if(k>=1024) return sprintf("%.0f MB",k/1024); return k " KB" }
          END{ printf "| %s | %s | %s | %d |\n", n, hum(b+0), hum(p+0), c }' "$f"
      done
      exit 0;;
    --aplicar) APLICAR=1;;
    -h|--help) sed -n '2,9p' "$0"; exit 0;;
    *) if [ -z "$HIST" ] && [ -f "$1" ]; then HIST="$1"; else RUTAS="$RUTAS
$(printf '%s' "$1" | sed "s|^~|$H|")"; fi;;
  esac
  shift
done
[ -z "$HIST" ] && HIST=$(ls -1t "$LM_DIR/historial/"*.tsv 2>/dev/null | head -1)
[ -f "$HIST" ] || { echo "Todavía no hay limpiezas registradas."; exit 0; }

echo "Limpieza: $(corta "$HIST")"
NR=0; NNO=0
tail -n +2 "$HIST" > "$LM_TMP/h.tsv"
while IFS=$'\t' read -r -u 4 fecha acc kb ruta dest nota; do
  [ "$acc" = PAPELERA ] || continue
  if [ -n "$RUTAS" ] && ! printf '%s\n' "$RUTAS" | grep -qxF "$ruta"; then continue; fi
  case "$dest" in
    /*)
      if [ ! -e "$dest" ] && [ ! -L "$dest" ]; then
        echo "  ✗ $(corta "$ruta") — ya no está en la Papelera (¿se vació?)"; NNO=$((NNO+1)); continue; fi
      if [ -e "$ruta" ]; then
        echo "  ✗ $(corta "$ruta") — ya existe algo con ese nombre en el lugar original"; NNO=$((NNO+1)); continue; fi
      if [ $APLICAR = 1 ]; then
        mkdir -p "$(dirname "$ruta")" && mv "$dest" "$ruta" && {
          printf '%s\tRESTAURADO\t%s\t%s\t%s\t%s\n' "$(ahora)" "$kb" "$ruta" "$dest" "deshacer.sh" >> "$HIST"
          echo "  ✓ devuelto: $(corta "$ruta")"; NR=$((NR+1)); }
      else
        echo "  ↩︎ se puede devolver: $(corta "$ruta") ($(humano "$kb"))"; NR=$((NR+1))
      fi;;
    *) echo "  ↩︎ $(corta "$ruta"): está en la Papelera; ábrela en el Finder, clic derecho > Devolver"; NNO=$((NNO+1));;
  esac
done 4< "$LM_TMP/h.tsv"
NB=$(awk -F'\t' '$2 ~ /^BORRADO/' "$LM_TMP/h.tsv" | wc -l | tr -d ' ')
echo
if [ $APLICAR = 1 ]; then echo "Devueltos: $NR · No se pudieron devolver: $NNO"
else echo "Se pueden devolver: $NR · Requieren el Finder o no se pueden: $NNO · Borrados definitivamente (cachés/registros): $NB"; fi
