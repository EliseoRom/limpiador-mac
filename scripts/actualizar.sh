#!/bin/bash
# limpiador-mac · ACTUALIZACIONES de apps (elige el usuario cuáles).
#
# Uso:  actualizar.sh --lista            → tabla de actualizaciones pendientes (del último escaneo)
#       actualizar.sh --json             → lo mismo en JSON, para el panel con casillas
#       actualizar.sh --buscar           → vuelve a buscar ahora (macOS, Homebrew, App Store, apps con actualizador)
#       actualizar.sh [--simular] ID…    → actualiza SOLO los elegidos
#       actualizar.sh [--simular] --recomendadas  → todas las marcadas RECOMENDADA
# IDs (salen en la lista): brew:NOMBRE  cask:NOMBRE  mas:NÚMERO  app:/Applications/X.app  macos:ETIQUETA
#
# Seguridad: solo actualiza lo que está en la lista detectada; nunca descarga instaladores por su cuenta.
# Homebrew verifica las descargas; la App Store, macOS y las apps con actualizador propio se actualizan
# desde Apple o desde la propia app (aquí solo se abren). Nunca usa sudo.

source "$(dirname "$0")/comun.sh"

MODO=""; SIM=0; IDS=""
while [ $# -gt 0 ]; do
  case "$1" in
    --lista) MODO=lista;; --json) MODO=json;; --buscar) MODO=buscar;;
    --simular) SIM=1;; --recomendadas) MODO=recomendadas;;
    -h|--help) sed -n '2,13p' "$0"; exit 0;;
    *) IDS="$IDS
$1"; [ -z "$MODO" ] && MODO=aplicar;;
  esac
  shift
done
[ -z "$MODO" ] && MODO=lista

# Archivo con la búsqueda de actualizaciones más reciente (escaneo completo o búsqueda suelta)
fuente() {
  ls -1t "$LM_DIR/escaneos/"*.tsv 2>/dev/null | while IFS= read -r f; do
    grep -q "tiempo_actualizaciones" "$f" 2>/dev/null && { echo "$f"; break; }
  done
}

if [ "$MODO" = buscar ]; then
  LM_SALIDA="$LM_DIR/escaneos/actualizaciones-$(sello).tsv" bash "$LM_SCRIPTS/escanear.sh" actualizaciones --sin-resumen >/dev/null
  MODO=lista
fi

LISTA=$(fuente)
[ -n "$LISTA" ] || { echo "Todavía no se buscaron actualizaciones. Ejecuta: actualizar.sh --buscar" >&2; exit 1; }
FECHA=$(awk -F'\t' '$1=="D" && $3=="fecha"{print $4; exit}' "$LISTA")
[ -z "$FECHA" ] && FECHA=$(date -r "$LISTA" '+%Y-%m-%d %H:%M')

if [ "$MODO" = lista ]; then
  awk -F'\t' -v F="$FECHA" '
    function celda(s){ gsub(/\|/,"/",s); return s }
    $1=="U"{ n++; print "| " n " | " celda($3) " | " $2 " | " $4 " → **" $5 "** | " $7 " | `" $6 "` | " celda($8) " |" > "/dev/stderr" }
    $1=="D" && $3=="se_actualiza_sola"{ s=s (s==""?"":", ") $4 }
    END{ }' "$LISTA" 2>"$LM_TMP/filas.txt"
  n=$(wc -l < "$LM_TMP/filas.txt" | tr -d ' ')
  echo "## Actualizaciones disponibles · buscadas el $FECHA"
  echo
  if [ "$n" -gt 0 ]; then
    echo "| # | App | Origen | Versión | Clase | ID | Nota |"
    echo "|---:|---|---|---|---|---|---|"
    cat "$LM_TMP/filas.txt"
    echo
    awk -F'\t' '$1=="U"{c[$7]++} END{ printf "**%d pendientes** · %d recomendadas · %d para revisar antes\n", c["RECOMENDADA"]+c["REVISAR"], c["RECOMENDADA"], c["REVISAR"] }' "$LISTA"
  else
    echo "Todo al día: no hay actualizaciones pendientes."
  fi
  s=$(awk -F'\t' '$1=="D" && $3=="se_actualiza_sola"{ s=s (s==""?"":", ") $4 } END{print s}' "$LISTA")
  [ -n "$s" ] && { echo; echo "_Se actualizan solas (ábrelas de vez en cuando para que lo hagan): ${s}._"; }
  echo
  echo "Para actualizar: actualizar.sh ID [ID…]  (o --recomendadas)"
  exit 0
fi

if [ "$MODO" = json ]; then
  awk -F'\t' -v F="$FECHA" '
    function esc(s){ gsub(/\\/,"\\\\",s); gsub(/"/,"\\\"",s); gsub(/</,"\\u003c",s); gsub(/>/,"\\u003e",s); return s }
    BEGIN{ printf "{\"fecha\":\"%s\",\"actualizaciones\":[", esc(F) }
    $1=="U"{ printf "%s{\"fuente\":\"%s\",\"nombre\":\"%s\",\"actual\":\"%s\",\"nueva\":\"%s\",\"id\":\"%s\",\"clase\":\"%s\",\"nota\":\"%s\"}", (n++?",":""), esc($2), esc($3), esc($4), esc($5), esc($6), $7, esc($8) }
    $1=="D" && $3=="se_actualiza_sola"{ so[++ns]=$4 }
    END{ printf "],\"solas\":["; for (i=1;i<=ns;i++) printf "%s\"%s\"", (i>1?",":""), esc(so[i]); printf "]}\n" }' "$LISTA"
  exit 0
fi

# ------------------------------------------------------------ aplicar
if [ "$MODO" = recomendadas ]; then
  IDS=$(awk -F'\t' '$1=="U" && $7=="RECOMENDADA"{print $6}' "$LISTA")
fi
IDS=$(printf '%s\n' "$IDS" | sed '/^$/d' | awk '!v[$0]++')
[ -n "$IDS" ] || { echo "No hay nada que actualizar."; exit 0; }

HIST="$LM_DIR/historial/actualizaciones-$(sello).tsv"
[ $SIM = 1 ] || printf 'fecha\tid\tnombre\tde\ta\tresultado\n' > "$HIST"
: > "$LM_TMP/res.tsv"
res() { # id nombre de a resultado detalle
  printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$1" "$2" "$3" "$4" "$5" "$6" >> "$LM_TMP/res.tsv"
  [ $SIM = 1 ] || printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$(ahora)" "$1" "$2" "$3" "$4" "$5" >> "$HIST"
}

printf '%s\n' "$IDS" | while IFS= read -r id; do
  fila=$(awk -F'\t' -v id="$id" '$1=="U" && $6==id{print; exit}' "$LISTA")
  if [ -z "$fila" ]; then res "$id" "$id" "" "" "RECHAZADO" "no está en la lista de actualizaciones detectadas"; continue; fi
  IFS=$'\t' read -r _ fu nom de a _ cl nota <<EOF2
$fila
EOF2
  tipo=${id%%:*}; val=${id#*:}
  case "$tipo" in
    brew|cask)
      case "$val" in *[!A-Za-z0-9@._+-]*|"") res "$id" "$nom" "$de" "$a" "RECHAZADO" "nombre no válido"; continue;; esac
      command -v brew >/dev/null 2>&1 || { res "$id" "$nom" "$de" "$a" "FALLÓ" "Homebrew no está instalado"; continue; }
      if [ $SIM = 1 ]; then res "$id" "$nom" "$de" "$a" "SIMULADO" "brew upgrade --${tipo/brew/formula} $val"; continue; fi
      progreso "actualizando $nom…"
      if [ "$tipo" = brew ]; then
        con_limite 900 env HOMEBREW_NO_AUTO_UPDATE=1 brew upgrade --formula "$val" < /dev/null > "$LM_TMP/brew.log" 2>&1
      else
        con_limite 900 env HOMEBREW_NO_AUTO_UPDATE=1 brew upgrade --cask "$val" < /dev/null > "$LM_TMP/brew.log" 2>&1
      fi
      rc=$?
      if [ $rc -eq 0 ]; then res "$id" "$nom" "$de" "$a" "ACTUALIZADO" ""
      elif grep -qi -e sudo -e password -e contraseña "$LM_TMP/brew.log"; then
        res "$id" "$nom" "$de" "$a" "PIDE CONTRASEÑA" "ejecútalo tú en la Terminal: brew upgrade --${tipo/brew/formula} $val"
      elif [ $rc -eq 124 ]; then res "$id" "$nom" "$de" "$a" "FALLÓ" "tardó más de 15 min"
      else res "$id" "$nom" "$de" "$a" "FALLÓ" "$(tail -2 "$LM_TMP/brew.log" | tr '\n\t' '  ' | cut -c1-160)"
      fi;;
    mas)
      case "$val" in *[!0-9]*|"") res "$id" "$nom" "$de" "$a" "RECHAZADO" "id no válido"; continue;; esac
      if [ $SIM = 1 ]; then res "$id" "$nom" "$de" "$a" "SIMULADO" "App Store"; continue; fi
      if command -v mas >/dev/null 2>&1 && con_limite 900 mas upgrade "$val" > "$LM_TMP/mas.log" 2>&1; then
        res "$id" "$nom" "$de" "$a" "ACTUALIZADO" "con mas"
      else
        open "macappstore://apps.apple.com/app/id$val" 2>/dev/null
        res "$id" "$nom" "$de" "$a" "ABIERTO" "se abrió su página en la App Store: toca Actualizar"
      fi;;
    app)
      case "$val" in /Applications/*.app|"$H"/Applications/*.app) ;; *) res "$id" "$nom" "$de" "$a" "RECHAZADO" "ruta no válida"; continue;; esac
      case "$val" in *..*) res "$id" "$nom" "$de" "$a" "RECHAZADO" "ruta no válida"; continue;; esac
      [ -d "$val" ] || { res "$id" "$nom" "$de" "$a" "FALLÓ" "la app ya no está"; continue; }
      if [ $SIM = 1 ]; then res "$id" "$nom" "$de" "$a" "SIMULADO" "abrir la app"; continue; fi
      open "$val" 2>/dev/null
      res "$id" "$nom" "$de" "$a" "ABIERTO" "se abrió la app: menú $nom > Buscar actualizaciones";;
    macos)
      if [ $SIM = 1 ]; then res "$id" "$nom" "$de" "$a" "SIMULADO" "abrir Ajustes"; continue; fi
      [ -f "$LM_TMP/ajustes" ] || { open "x-apple.systempreferences:com.apple.Software-Update-Settings.extension" 2>/dev/null; touch "$LM_TMP/ajustes"; }
      res "$id" "$nom" "$de" "$a" "ABIERTO" "se abrió Ajustes > Actualización de software (instálala ahí; puede reiniciar la Mac)";;
    *) res "$id" "$nom" "$de" "$a" "RECHAZADO" "tipo desconocido";;
  esac
done

# ------------------------------------------------------------ informe + JSON para el panel final
echo "## Resultado de las actualizaciones$([ $SIM = 1 ] && echo ' (SIMULACIÓN: no se cambió nada)')"
echo
echo "| App | Versión | Resultado | Detalle |"
echo "|---|---|---|---|"
awk -F'\t' '{ gsub(/\|/,"/"); printf "| %s | %s → %s | %s | %s |\n", $2, $3, $4, $5, $6 }' "$LM_TMP/res.tsv"
echo
awk -F'\t' '{c[$5]++} END{ for (k in c) printf "%s: %d · ", k, c[k]; print "" }' "$LM_TMP/res.tsv"
if [ $SIM = 0 ]; then
  J="$LM_DIR/historial/actualizaciones-$(sello).json"
  awk -F'\t' -v F="$(ahora)" 'function esc(s){ gsub(/\\/,"\\\\",s); gsub(/"/,"\\\"",s); gsub(/</,"\\u003c",s); gsub(/>/,"\\u003e",s); return s }
    BEGIN{ printf "{\"fecha\":\"%s\",\"resultados\":[", F }
    { printf "%s{\"id\":\"%s\",\"nombre\":\"%s\",\"de\":\"%s\",\"a\":\"%s\",\"resultado\":\"%s\",\"detalle\":\"%s\"}", (NR>1?",":""), esc($1), esc($2), esc($3), esc($4), esc($5), esc($6) }
    END{ print "]}" }' "$LM_TMP/res.tsv" > "$J"
  echo "Historial: $(corta "$HIST")"
  echo "ACT_JSON=$J"
fi
