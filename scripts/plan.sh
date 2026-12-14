#!/bin/bash
# limpiador-mac · PLAN de limpieza (no borra nada: arma la lista exacta para que el usuario la apruebe).
#
# Uso:  plan.sh [opciones] [ARCHIVO_ESCANEO]
#   --clase SEGURO|REVISAR   clases a incluir (repetible). Por defecto: SEGURO
#   --modulo NOMBRE          solo estos módulos (repetible). Por defecto: todos
#   --ruta RUTA              agregar un elemento concreto del escaneo (repetible; puede ser REVISAR)
#   --sin RUTA               quitar un elemento (repetible)
# Imprime la lista completa (tamaño, motivo y qué le pasará) y PLAN=<archivo> para limpiar.sh.
# Lo marcado MANTENER no entra nunca en un plan.

source "$(dirname "$0")/comun.sh"

CLASES=""; MODS=""; RUTAS=""; SIN=""; ARCH=""
while [ $# -gt 0 ]; do
  case "$1" in
    --clase) CLASES="$CLASES $2"; shift;;
    --modulo) MODS="$MODS $2"; shift;;
    --ruta) RUTAS="$RUTAS
$2"; shift;;
    --sin) SIN="$SIN
$2"; shift;;
    -h|--help) sed -n '2,11p' "$0"; exit 0;;
    *) ARCH="$1";;
  esac
  shift
done
[ -z "$CLASES" ] && [ -z "$RUTAS" ] && CLASES=" SEGURO"
[ -z "$ARCH" ] && ARCH=$(ultimo_escaneo)
[ -f "$ARCH" ] || { echo "No hay escaneo. Ejecuta escanear.sh primero." >&2; exit 1; }
# Normaliza ~ en las rutas pedidas
RUTAS=$(printf '%s\n' "$RUTAS" | sed "s|^~|$H|"); SIN=$(printf '%s\n' "$SIN" | sed "s|^~|$H|")
printf '%s\n' "$RUTAS" | sed '/^$/d' > "$LM_TMP/rutas.txt"
printf '%s\n' "$SIN" | sed '/^$/d' > "$LM_TMP/sin.txt"

P="$LM_DIR/planes/plan-$(sello).tsv"
{
  echo "# Plan de limpieza · $(ahora) · escaneo: $ARCH"
  echo "# MODO<TAB>RUTA<TAB>KB<TAB>CLASE<TAB>MODULO<TAB>MOTIVO   (MODO: BORRAR, PAPELERA o ACCION)"
} > "$P"

awk -F'\t' -v C="$CLASES" -v M="$MODS" -v R="$LM_TMP/rutas.txt" -v S="$LM_TMP/sin.txt" '
  BEGIN{ n=split(C,a," "); for(i=1;i<=n;i++) cl[a[i]]=1; n=split(M,a," "); for(i=1;i<=n;i++) mo[a[i]]=1; nm=n
         while((getline l < R)>0) ru[l]=1; while((getline l < S)>0) si[l]=1 }
  $1=="I" && $3!="MANTENER" && !($5 in si) {
    if (($5 in ru) || (($3 in cl) && (nm==0 || ($2 in mo)))) { if (!vis[$5]++) print $2 "\t" $3 "\t" $4 "\t" $5 "\t" $6 } }' "$ARCH" > "$LM_TMP/sel.tsv"

# Rutas pedidas que no están en el escaneo (o están como MANTENER): no se agregan
while IFS= read -r r; do
  awk -F'\t' -v r="$r" '$1=="I" && $5==r && $3!="MANTENER"{f=1} END{exit !f}' "$ARCH" || echo "AVISO: no se agregó \"$(corta "$r")\": no está en el escaneo o está marcado MANTENER." >&2
done < "$LM_TMP/rutas.txt"

while IFS=$'\t' read -r m c kb r mot; do
  case "$r" in
    ACCION:*) modo=ACCION;;
    *) es_protegida "$r" && continue
       if ! why=$(permite_material "$r" "$m" "$mot"); then echo "AVISO: no se incluye \"$(corta "$r")\": $why." >&2; continue; fi
       if es_borrable "$r"; then modo=BORRAR; else modo=PAPELERA; fi;;
  esac
  printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$modo" "$r" "$kb" "$c" "$m" "$mot"
done < "$LM_TMP/sel.tsv" | sort -t$'\t' -k5,5 -k3,3nr >> "$P"

grep -v '^#' "$P" | awk -F'\t' -v H="$H" '
  function c(p){ if (index(p,H)==1) return "~" substr(p,length(H)+1); if (p ~ /^ACCION:/) return "acción: " substr(p,8); return p }
  function hum(k){ if(k>=1048576) return sprintf("%.1f GB",k/1048576); if(k>=1024) return sprintf("%.0f MB",k/1024); return k " KB" }
  BEGIN{ print "| # | Tamaño | Clase | Qué pasa | Elemento | Motivo |"; print "|---:|---:|---|---|---|---|" }
  { q=($1=="BORRAR")?"se borra":($1=="PAPELERA")?"a la Papelera":"se ejecuta"; m=$6; gsub(/\|/,"/",m)
    printf "| %d | %s | %s | %s | `%s` | %s |\n", NR, hum($3), $4, q, c($2), m
    t+=$3; tm[$5]+=$3; if ($1=="PAPELERA") tp+=$3; if ($1=="BORRAR") tb+=$3 }
  END{ print ""; printf "**%d elementos · %s en total** (%s se borran · %s van a la Papelera)\n", NR, hum(t+0), hum(tb+0), hum(tp+0)
       for (m in tm) printf "- %s: %s\n", m, hum(tm[m]) }'
echo
echo "PLAN=$P"
