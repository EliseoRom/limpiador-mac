#!/bin/bash
# limpiador-mac · FUGAS DE MEMORIA (solo lee).
# Toma muestras de la RAM de cada proceso durante varios minutos y marca los que
# crecen sin parar: una sola foto no distingue una app pesada de una que pierde memoria.
#
# Uso:  memoria.sh [MINUTOS=5] [SEGUNDOS_ENTRE_MUESTRAS=20]
# Guarda ~/LimpiadorMac/escaneos/memoria-AAAA-MM-DD_HHMMSS.tsv e imprime el resultado.

source "$(dirname "$0")/comun.sh"

MIN="${1:-5}"; INT="${2:-20}"
case "$MIN$INT" in *[!0-9]*) echo "Uso: memoria.sh [MINUTOS] [SEGUNDOS]" >&2; exit 1;; esac
[ "$INT" -lt 5 ] && INT=5
N=$(( MIN * 60 / INT )); [ "$N" -lt 3 ] && N=3
OUT="$LM_DIR/escaneos/memoria-$(sello).tsv"
echo "Midiendo la RAM durante $MIN min ($N muestras cada $INT s). Puedes seguir usando la Mac con normalidad."

: > "$LM_TMP/muestras.tsv"
i=1
while [ $i -le $N ]; do
  ps -Aceo pid=,rss=,comm= 2>/dev/null | awk -v t=$i '{pid=$1; rss=$2; $1=""; $2=""; sub(/^ +/,""); print t "\t" pid "\t" rss "\t" $0}' >> "$LM_TMP/muestras.tsv"
  lib=$(memory_pressure 2>/dev/null | awk -F: '/free percentage/{gsub(/[ %]/,"",$2); print $2}')
  sw=$(sysctl -n vm.swapusage 2>/dev/null | awk '{v=$6; sub(/M/,"",v); print v+0}')
  printf 'P\t%d\t%s\t%s\n' "$i" "$lib" "$sw" >> "$LM_TMP/presion.tsv"
  [ $i -lt $N ] && sleep "$INT"
  i=$((i+1))
done

{
  printf 'D\tmemoria\tfecha\t%s\n' "$(ahora)"
  printf 'D\tmemoria\tduracion\t%s min, %s muestras\n' "$MIN" "$N"
  awk -F'\t' '{print "D\tmemoria\tmuestra_" $2 "\tlibre " $3 "% · swap " $4 " MB"}' "$LM_TMP/presion.tsv"
  awk -F'\t' -v N="$N" -v MIN="$MIN" '
    { k=$2 "|" $4; if (!(k in pri)) { pri[k]=$3; tpri[k]=$1; nom[k]=$4 } if ($1>tult[k]) { if (k in ult && $3>ult[k]) sube[k]++; if (k in ult) pasos[k]++; ult[k]=$3; tult[k]=$1 } }
    END{
      for (k in pri) {
        if (tpri[k]!=1 || tult[k]!=N) continue          # solo procesos vivos todo el tiempo
        d=(ult[k]-pri[k])/1024; if (d<20) continue      # crecieron al menos 20 MB
        p=(pri[k]>0)?(ult[k]-pri[k])*100/pri[k]:0
        r=(pasos[k]>0)?sube[k]/pasos[k]:0
        v="normal"; if (d>=100 && r>=0.7 && p>=20) v="POSIBLE FUGA"; else if (d>=50 && r>=0.6) v="vigilar"
        printf "L\t%s\t%.0f\t%.0f\t%.1f\t%.0f\t%.0f\t%s\n", nom[k], pri[k]/1024, ult[k]/1024, d/MIN, p, r*100, v
      } }' "$LM_TMP/muestras.tsv" | sort -t$'\t' -k5,5nr
} > "$OUT"

echo
echo "## Memoria en el tiempo ($MIN min)"
awk -F'\t' '$1=="D" && $3 ~ /^muestra_/ {n++; if (n==1) a=$4; z=$4} END{ print "- Presión: al inicio " a " → al final " z }' "$OUT"
if grep -q '^L	' "$OUT"; then
  echo
  echo "| Proceso | RAM inicio | RAM final | Crece MB/min | Crece % | Muestras subiendo | Veredicto |"
  echo "|---|---:|---:|---:|---:|---:|---|"
  awk -F'\t' '$1=="L"{ printf "| %s | %s MB | %s MB | %s | %s%% | %s%% | %s |\n", $2, $3, $4, $5, $6, $7, $8 }' "$OUT" | head -15
  echo
  echo "_POSIBLE FUGA = creció más de 100 MB, más de 20 % y en al menos 7 de cada 10 muestras. Reiniciar esa app suele devolver la memoria._"
else
  echo "- Ningún proceso creció más de 20 MB: no se ven fugas de memoria."
fi
echo "Archivo: $(corta "$OUT")"
