#!/bin/bash
# limpiador-mac · DESINSTALADOR COMPLETO (este script solo busca; quien quita es limpiar.sh).
#
# Uso:  desinstalar.sh "Nombre de la app"          → muestra la app y todos sus archivos
#       desinstalar.sh "Nombre de la app" --plan   → además deja un plan listo para limpiar.sh
# La app y sus datos van a la Papelera (se pueden devolver); cachés y registros se borran.

source "$(dirname "$0")/comun.sh"

Q=""; PLAN=0
for a in "$@"; do case "$a" in --plan) PLAN=1;; -h|--help) sed -n '2,7p' "$0"; exit 0;; *) Q="$a";; esac; done
[ -z "$Q" ] && { echo "Indica el nombre de la app. Ejemplo: desinstalar.sh \"Zoom\"" >&2; exit 1; }

find /Applications "$H/Applications" -maxdepth 3 -type d -iname "*$Q*.app" -prune -print 2>/dev/null > "$LM_TMP/enc.txt"
n=$(wc -l < "$LM_TMP/enc.txt" | tr -d ' ')
if [ "$n" = 0 ]; then echo "No encontré ninguna app que se llame \"$Q\" en Aplicaciones."; exit 1; fi
if [ "$n" -gt 1 ]; then
  exacta=$(awk -v q="$(minus "$Q")" '{b=tolower($0); sub(/.*\//,"",b); sub(/\.app$/,"",b); if (b==q) print}' "$LM_TMP/enc.txt" | head -1)
  if [ -z "$exacta" ]; then
    echo "Encontré varias apps; repite con el nombre exacto:"; sed 's/^/  - /' "$LM_TMP/enc.txt"; exit 1
  fi
  APP="$exacta"
else
  APP=$(cat "$LM_TMP/enc.txt")
fi

NOMBRE=${APP##*/}; NOMBRE=${NOMBRE%.app}
BID=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$APP/Contents/Info.plist" 2>/dev/null)
VER=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Contents/Info.plist" 2>/dev/null)
TEAM=$(codesign -dv --verbose=2 "$APP" 2>&1 | awk -F= '/^TeamIdentifier=/{print $2}')
case "$BID" in com.apple.*) echo "$NOMBRE es una app de Apple que forma parte de macOS: no se desinstala desde aquí."; exit 1;; esac
LBID=$(minus "$BID"); LNOM=$(minus "$NOMBRE"); LNOM2=$(echo "$LNOM" | tr -d ' ')

echo "# Desinstalar $NOMBRE ${VER:+($VER)}"
echo "- App: \`$(corta "$APP")\`"
echo "- Identificador: ${BID:-desconocido} · Equipo del desarrollador: ${TEAM:-—}"
pgrep -f "$APP/Contents/MacOS/" >/dev/null 2>&1 && echo "- ⚠️ La app está ABIERTA: ciérrala antes de desinstalar."
echo

coincide() { # nombre_de_archivo → 0 si es de esta app
  local b; b=$(minus "$1"); b=${b%.plist}; b=${b%.savedstate}; b=${b%.binarycookies}
  [ -n "$LBID" ] && { [ "$b" = "$LBID" ] || case "$b" in "$LBID".*|*."$LBID"|group."$LBID"*) true;; *) false;; esac; } && return 0
  [ "$b" = "$LNOM" ] || [ "$b" = "$LNOM2" ] && return 0
  return 1
}

: > "$LM_TMP/encontrado.tsv"
agrega() { # ruta motivo
  local kb modo adm=""
  es_protegida "$1" && { printf 'PROTEGIDA\t0\t%s\t%s (no se toca: regla de seguridad)\n' "$1" "$2" >> "$LM_TMP/encontrado.tsv"; return; }
  kb=$(tamano_kb "$1" 60)
  if es_borrable "$1"; then modo=BORRAR; else modo=PAPELERA; fi
  [ -w "$(dirname "$1")" ] || adm=" · necesita administrador"
  printf '%s\t%s\t%s\t%s%s\n' "$modo" "$kb" "$1" "$2" "$adm" >> "$LM_TMP/encontrado.tsv"
}

agrega "$APP" "La aplicación"
for d in "$H/Library/Application Support" "$H/Library/Caches" "$H/Library/Preferences" "$H/Library/Preferences/ByHost" \
         "$H/Library/Saved Application State" "$H/Library/HTTPStorages" "$H/Library/WebKit" "$H/Library/Logs" \
         "$H/Library/LaunchAgents" "$H/Library/Application Scripts" "$H/Library/Group Containers" \
         "/Library/Application Support" "/Library/Caches" "/Library/Preferences" "/Library/LaunchAgents" \
         "/Library/LaunchDaemons" "/Library/PrivilegedHelperTools" "/Library/Logs"; do
  [ -d "$d" ] || continue
  ls -1A "$d" 2>/dev/null | while IFS= read -r f; do
    coincide "$f" && agrega "$d/$f" "Archivos de $NOMBRE en $(corta "$d")"
  done
done
# Contenedores (macOS reciente les pone nombres aleatorios; el id real va dentro)
if tiene_fda; then
  for p in "$H/Library/Containers"/*; do
    id=$(/usr/libexec/PlistBuddy -c 'Print :MCMMetadataIdentifier' "$p/.com.apple.containermanagerd.metadata.plist" 2>/dev/null)
    [ -z "$id" ] && id=${p##*/}
    coincide "$id" && agrega "$p" "Contenedor de $NOMBRE ($id): incluye sus datos internos"
  done
else
  ls -1 "$H/Library/Containers" 2>/dev/null | while IFS= read -r f; do coincide "$f" && agrega "$H/Library/Containers/$f" "Contenedor de $NOMBRE: incluye sus datos internos"; done
  echo "_Sin Acceso total al disco puede quedar algún contenedor de la app sin encontrar._"
fi
# Servicios en segundo plano que apuntan a la app
for p in "$H/Library/LaunchAgents"/*.plist /Library/LaunchAgents/*.plist /Library/LaunchDaemons/*.plist; do
  [ -f "$p" ] || continue
  grep -qF "$p" "$LM_TMP/encontrado.tsv" && continue
  grep -aq "$APP" "$p" 2>/dev/null && agrega "$p" "Servicio en segundo plano de $NOMBRE"
done

sort -t$'\t' -k2,2nr "$LM_TMP/encontrado.tsv" | awk -F'\t' -v H="$H" '
  function c(p){ if (index(p,H)==1) return "~" substr(p,length(H)+1); return p }
  function hum(k){ if(k>=1048576) return sprintf("%.1f GB",k/1048576); if(k>=1024) return sprintf("%.0f MB",k/1024); return k " KB" }
  BEGIN{ print "| Tamaño | Qué pasa | Elemento | Motivo |"; print "|---:|---|---|---|" }
  { q=($1=="BORRAR")?"se borra (caché/registro)":($1=="PAPELERA")?"a la Papelera":"no se toca"; gsub(/\|/,"/",$4)
    print "| " hum($2) " | " q " | `" c($3) "` | " $4 " |"; t+=$2 }
  END{ print ""; print "**Total: " hum(t) "**" }'

if [ -n "$TEAM" ]; then
  G=$(ls -1 "$H/Library/Group Containers" 2>/dev/null | grep -i "^$TEAM\." | tr '\n' ' ')
  [ -n "$G" ] && echo "- Carpetas compartidas con otras apps del mismo desarrollador (NO se tocan): $G"
fi
PK=$(pkgutil --pkgs 2>/dev/null | grep -i -e "$LBID" -e "$LNOM2" | head -5 | tr '\n' ' ')
[ -n "$PK" ] && echo "- Recibos del instalador: $PK (se pueden olvidar con: sudo pkgutil --forget <id>)"

if [ $PLAN = 1 ]; then
  P="$LM_DIR/planes/desinstalar-$(echo "$LNOM2" | tr -cd 'a-z0-9')-$(sello).tsv"
  awk -F'\t' '$1!="PROTEGIDA"{print $1 "\t" $3}' "$LM_TMP/encontrado.tsv" > "$P"
  echo
  echo "PLAN=$P"
fi
