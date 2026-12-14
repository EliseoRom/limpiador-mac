#!/bin/bash
# limpiador-mac · DUPLICADOS (solo lee).
# Compara por tamaño y después por huella SHA-256 (nunca por nombre).
# Ignora node_modules, .git, carpetas de proyectos de código, bibliotecas de Fotos/Lightroom/Final Cut.
#
# Uso:  duplicados.sh [--min MB] [--limite SEGUNDOS] [--en ARCHIVO_ESCANEO] [CARPETA ...]
#       Por defecto: Descargas, Escritorio y Documentos; archivos de 1 MB o más; 300 s como máximo.
# Agrega los resultados al escaneo más reciente (o al indicado con --en).

source "$(dirname "$0")/comun.sh"

MIN_MB=1; LIMITE=300; DIRS=""
while [ $# -gt 0 ]; do
  case "$1" in
    --min) MIN_MB="$2"; shift;;
    --limite) LIMITE="$2"; shift;;
    --en) LM_ESCANEO="$2"; shift;;
    -h|--help) sed -n '2,9p' "$0"; exit 0;;
    *) DIRS="$DIRS
$1";;
  esac
  shift
done
[ -z "$DIRS" ] && DIRS="$H/Downloads
$H/Desktop
$H/Documents"
if [ "$LM_ESCANEO" = /dev/null ]; then
  LM_ESCANEO=$(ultimo_escaneo)
  [ -z "$LM_ESCANEO" ] && LM_ESCANEO="$LM_DIR/escaneos/$(sello).tsv"
fi
# Quita resultados de duplicados anteriores en este escaneo (para poder repetir)
if [ -f "$LM_ESCANEO" ]; then
  grep -v -e '^I	duplicados	' -e '^G	' "$LM_ESCANEO" > "$LM_TMP/esc.tsv"; cat "$LM_TMP/esc.tsv" > "$LM_ESCANEO"
fi

T0=$SECONDS
LISTA="$LM_TMP/archivos.tsv"; : > "$LISTA"
RAICES="$LM_TMP/raices.txt"; : > "$RAICES"
MIN_KB=$((MIN_MB * 1024))

echo "$DIRS" | while IFS= read -r d; do
  [ -d "$d" ] || continue
  # Carpetas de proyectos de código: no se tocan
  con_limite 60 find "$d" -maxdepth 6 \( -name node_modules -o -name .git -o -name '*.photoslibrary' -o -name '*.lrlibrary' -o -name '*.fcpbundle' -o -name Library \) -prune -o \
    \( -name package.json -o -name Cargo.toml -o -name pyproject.toml -o -name go.mod -o -name '*.xcodeproj' -o -name Gemfile -o -name pom.xml -o -name build.gradle \) -print 2>/dev/null |
    while IFS= read -r f; do dirname "$f"; done >> "$RAICES"
  con_limite 60 find "$d" -maxdepth 6 -name .git -prune -print 2>/dev/null | while IFS= read -r f; do dirname "$f"; done >> "$RAICES"
  con_limite 120 find "$d" \( -name node_modules -o -name .git -o -name '*.photoslibrary' -o -name '*.photolibrary' -o -name '*.lrlibrary' -o -name '*.lrdata' -o -name '*.fcpbundle' -o -name '*.app' -o -name '.Trash' -o -name Library \) -prune \
    -o -type f -size +$((MIN_KB * 2))  -print0 2>"$LM_TMP/find.err" |
    xargs -0 stat -f '%z	%N' 2>/dev/null >> "$LISTA"
  grep -q "Operation not permitted" "$LM_TMP/find.err" && no_revisado duplicados "$d" "macOS no dio permiso para leer esta carpeta (acepta el aviso o da Acceso total al disco)"
done
sort -u "$RAICES" -o "$RAICES"

# Quitar archivos dentro de proyectos, archivos protegidos y archivos de sistema
awk -F'\t' -v R="$RAICES" 'BEGIN{ while((getline r < R)>0) raiz[++n]=r "/" }
  { for(i=1;i<=n;i++) if (index($2, raiz[i])==1) next
    b=$2; sub(/.*\//,"",b); if (b ~ /^(\.DS_Store|Icon\r?)$/ || b ~ /^\._/) next
    print }' "$LISTA" > "$LM_TMP/filtrados.tsv"
while IFS=$'\t' read -r s f; do es_protegida "$f" || printf '%s\t%s\n' "$s" "$f"; done < "$LM_TMP/filtrados.tsv" > "$LM_TMP/ok.tsv"

# Solo los tamaños repetidos son candidatos
sort -t$'\t' -k1,1n "$LM_TMP/ok.tsv" | awk -F'\t' '{ c[$1]++; l[NR]=$0; s[NR]=$1 } END{ for(i=1;i<=NR;i++) if (c[s[i]]>1) print l[i] }' > "$LM_TMP/cand.tsv"
NCAND=$(wc -l < "$LM_TMP/cand.tsv" | tr -d ' ')

# Huella: primero los primeros 64 KB (rápido), después el archivo completo solo si coincide
: > "$LM_TMP/h1.tsv"
AGOTADO=0
while IFS=$'\t' read -r s f; do
  [ $((SECONDS - T0)) -gt "$LIMITE" ] && { AGOTADO=1; break; }
  h=$(head -c 65536 "$f" 2>/dev/null | shasum -a 256 | cut -c1-16)
  printf '%s-%s\t%s\t%s\n' "$s" "$h" "$s" "$f"
done < "$LM_TMP/cand.tsv" > "$LM_TMP/h1.tsv"
awk -F'\t' '{ c[$1]++; l[NR]=$0; k[NR]=$1 } END{ for(i=1;i<=NR;i++) if (c[k[i]]>1) print l[i] }' "$LM_TMP/h1.tsv" |
while IFS=$'\t' read -r k s f; do
  [ $((SECONDS - T0)) -gt "$LIMITE" ] && { touch "$LM_TMP/agotado"; break; }
  h=$(shasum -a 256 "$f" 2>/dev/null | cut -c1-64)
  [ -n "$h" ] && printf '%s\t%s\t%s\n' "$h" "$s" "$f"
done > "$LM_TMP/h2.tsv"
[ -f "$LM_TMP/agotado" ] && AGOTADO=1

# Agrupar y elegir cuál conservar: sin " (1)", " copia", " copy", "-1"; luego el nombre más corto; luego el más antiguo.
sort -t$'\t' -k1,1 -k3,3 "$LM_TMP/h2.tsv" | awk -F'\t' -v H="$H" '
  function puntaje(p,  b){ b=p; sub(/.*\//,"",b); s=0
    if (b ~ / \([0-9]+\)\.[^.]*$/ || b ~ / \([0-9]+\)$/) s+=100
    if (tolower(b) ~ /(copia|copy)/) s+=100
    if (b ~ /[-_ ][0-9]\.[^.]*$/) s+=20
    if (p ~ /\/Downloads\//) s+=5
    return s*1000 + length(b) }
  { if ($1!=prev && cnt>0) volcar(); prev=$1; cnt++; P[cnt]=$3; S=$2 }
  END{ if (cnt>0) volcar() }
  function volcar(  i,b,bp){ if (cnt>1) { g++; b=1; bp=puntaje(P[1]); for(i=2;i<=cnt;i++) if (puntaje(P[i])<bp){bp=puntaje(P[i]); b=i}
      printf "G\t%d\t%d\t%d\t%s\n", g, int(S/1024), cnt, P[b]
      for(i=1;i<=cnt;i++) if (i!=b) printf "I\tduplicados\tREVISAR\t%d\t%s\tCopia idéntica (misma huella SHA-256) de: %s\n", int(S/1024), P[i], (index(P[b],H)==1 ? "~" substr(P[b],length(H)+1) : P[b]) }
    cnt=0; delete P }' >> "$LM_ESCANEO"

G=$(grep -c '^G	' "$LM_ESCANEO"); I=$(grep -c '^I	duplicados	' "$LM_ESCANEO")
KB=$(awk -F'\t' '$1=="I" && $2=="duplicados"{t+=$4} END{print t+0}' "$LM_ESCANEO")
linea "D	duplicados	resultado	$G grupos, $I copias, $(humano "$KB") recuperables (revisados $NCAND candidatos en $((SECONDS - T0)) s)"
[ $AGOTADO = 1 ] && no_revisado duplicados "huellas" "se llegó al límite de $LIMITE s; hay candidatos sin comparar (repite con --limite 900)"
echo "Duplicados: $G grupos · $I copias · $(humano "$KB") que se pueden recuperar (en $((SECONDS - T0)) s)" >&3
echo "ESCANEO=$LM_ESCANEO" >&3
