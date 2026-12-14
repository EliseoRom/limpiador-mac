#!/bin/bash
# limpiador-mac · funciones comunes.
# Compatible con bash 3.2 (el que trae macOS): sin arrays asociativos ni ${var,,}.
# Se carga con:  source "$(dirname "$0")/comun.sh"

export LC_ALL=C
if [ "$(uname -s)" != "Darwin" ]; then echo "limpiador-mac funciona solo en macOS." >&2; exit 1; fi
export PATH="/usr/bin:/bin:/usr/sbin:/sbin:/usr/libexec:$PATH:/opt/homebrew/bin:/usr/local/bin"

# Carpeta personal real, también si el usuario ejecuta un script con sudo.
if [ -z "$H" ]; then
  if [ -n "$SUDO_USER" ] && [ "$(id -u)" = "0" ]; then
    H=$(dscl . -read "/Users/$SUDO_USER" NFSHomeDirectory 2>/dev/null | awk '{print $2}')
  fi
  H="${H:-$HOME}"
fi
H="${H%/}"

LM_DIR="${LM_DIR:-$H/LimpiadorMac}"
LM_SCRIPTS="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
mkdir -p "$LM_DIR/informes" "$LM_DIR/historial" "$LM_DIR/escaneos" "$LM_DIR/planes" 2>/dev/null

LM_TMP=$(mktemp -d "${TMPDIR:-/tmp}/limpiadormac.XXXXXX")
trap 'rm -rf "$LM_TMP"' EXIT

# Carpeta temporal del usuario (/var/folders/.../T), en su forma lógica y física.
LM_TEMPDIR=$(getconf DARWIN_USER_TEMP_DIR 2>/dev/null); LM_TEMPDIR="${LM_TEMPDIR%/}"

# fd 3 = salida visible para Claude. Los elementos (I) solo van al archivo.
exec 3>&1
LM_ESCANEO="${LM_ESCANEO:-/dev/null}"
LM_SILENCIO="${LM_SILENCIO:-0}"

ahora() { date "+%Y-%m-%d %H:%M:%S"; }
sello() { date "+%Y-%m-%d_%H%M%S"; }
minus() { printf '%s' "$1" | tr 'A-Z' 'a-z'; }
corta() { case "$1" in "$H"/*) printf '~%s' "${1#$H}";; *) printf '%s' "$1";; esac; }

# Espacio libre del volumen de datos, en KB.
libre_kb() { df -k "$H" 2>/dev/null | awk 'NR==2{print $4}'; }
total_kb() { df -k "$H" 2>/dev/null | awk 'NR==2{print $2}'; }

humano() {
  awk -v k="${1:-0}" 'BEGIN{
    if (k<0) { s="-"; k=-k } else s="";
    if (k>=1048576) printf "%s%.1f GB", s, k/1048576;
    else if (k>=1024) printf "%s%.0f MB", s, k/1024;
    else printf "%s%d KB", s, k }'
}

# ---------- límite de tiempo (macOS no trae `timeout`) ----------
matar_arbol() {
  local p=$1 c
  for c in $(pgrep -P "$p" 2>/dev/null); do matar_arbol "$c"; done
  kill -TERM "$p" 2>/dev/null
}

# con_limite SEGUNDOS comando args...   → devuelve 124 si se agotó el tiempo
con_limite() {
  local s=$1; shift
  "$@" &
  local pid=$!
  ( sleep "$s" && touch "$LM_TMP/agotado.$pid" && matar_arbol "$pid" ) >/dev/null 2>&1 &
  local w=$!
  wait "$pid" 2>/dev/null
  local rc=$?
  pkill -P "$w" 2>/dev/null; kill "$w" 2>/dev/null; wait "$w" 2>/dev/null
  if [ -f "$LM_TMP/agotado.$pid" ]; then rm -f "$LM_TMP/agotado.$pid"; return 124; fi
  return $rc
}

# ---------- tamaños ----------
# tamano_kb RUTA [SEGUNDOS] → imprime KB. rc: 0 ok · 1 no existe · 2 sin permiso (parcial) · 3 tiempo agotado (parcial)
tamano_kb() {
  local r="$1" s="${2:-60}" out rc
  if [ ! -e "$r" ] && [ ! -L "$r" ]; then echo 0; return 1; fi
  out=$(con_limite "$s" du -skx "$r" 2>"$LM_TMP/du.err")
  rc=$?
  out=$(printf '%s\n' "$out" | awk 'NR==1{print $1+0}')
  echo "${out:-0}"
  [ $rc -eq 124 ] && return 3
  grep -q "Operation not permitted" "$LM_TMP/du.err" 2>/dev/null && return 2
  return 0
}

# hijos_kb CARPETA [SEGUNDOS] [MODULO] → líneas "kb<TAB>ruta" de cada elemento de primer nivel.
# Si se da MODULO, anota lo que macOS no dejó leer y si se agotó el tiempo.
hijos_kb() {
  local d="$1" s="${2:-90}" m="$3" rc n
  [ -d "$d" ] || return 1
  con_limite "$s" bash -c 'find "$1" -mindepth 1 -maxdepth 1 -print0 2>/dev/null | xargs -0 du -skx 2>"$2"' _ "$d" "$LM_TMP/hijos.err" > "$LM_TMP/hijos.out"
  rc=$?
  cat "$LM_TMP/hijos.out"
  if [ -n "$m" ]; then
    n=$(grep -c "Operation not permitted" "$LM_TMP/hijos.err" 2>/dev/null)
    if [ "${n:-0}" -gt 0 ]; then
      no_revisado "$m" "$d" "macOS bloqueó $n elemento(s) por privacidad (se necesita Acceso total al disco); los tamaños de esta carpeta son parciales"
    fi
    [ $rc -eq 124 ] && no_revisado "$m" "$d" "se agotó el tiempo ($s s); la medición es parcial"
  fi
  return 0
}

# ---------- salida ----------
# Formato (separado por tabuladores), guardado en $LM_ESCANEO:
#   I  modulo  clase  kb  ruta  motivo        elemento con tamaño (SEGURO / REVISAR / MANTENER)
#   X  modulo  ruta   motivo                  no se pudo revisar
#   A  modulo  nivel  texto  ruta             alerta de seguridad (ALTA / MEDIA / INFO)
#   D  modulo  clave  valor                   dato
#   M  kb  ruta                               mapa del disco
#   S  ubicacion  etiqueta  programa  firma  estado     servicio en segundo plano
#   T  permiso  app  estado                   permiso sensible (Accesibilidad, Grabación de pantalla…)
#   E  navegador  id  nombre  version         extensión de navegador
#   R  proceso  escucha  conexiones           actividad de red
#   U  fuente  nombre                         actualización pendiente
#   G  grupo  kb  copias  conservar           grupo de duplicados
linea() {
  printf '%s\n' "$1" >> "$LM_ESCANEO"
  [ "$2" = "ver" ] && [ "$LM_SILENCIO" != 1 ] && printf '%s\n' "$1" >&3
  return 0
}
item()        { linea "I	$1	$2	${3:-0}	$4	$5"; }
no_revisado() { linea "X	$1	$2	$3" ver; }
alerta()      { linea "A	$1	$2	$3	$4" ver; }
dato()        { linea "D	$1	$2	$3"; }
progreso()    { [ "$LM_SILENCIO" != 1 ] && printf '· %s\n' "$1" >&3; return 0; }

# ---------- reglas de seguridad (también las aplica limpiar.sh) ----------

# PROTEGIDA: nunca se borra ni se manda a la Papelera desde esta skill.
es_protegida() {
  local p="${1%/}"
  case "$p" in
    "") return 0;;
    /System|/System/*|/usr|/usr/*|/bin|/bin/*|/sbin|/sbin/*|/private/etc*|/etc*|/private/var/db*|/var/db*) return 0;;
    /opt|/opt/*|/Volumes|/Volumes/*|/Library/Apple*|/Library/Keychains*|/Library/Application\ Support/com.apple.TCC*) return 0;;
    /Users|/Applications|/Library|/Library/Caches|/Library/Logs|/Library/LaunchAgents|/Library/LaunchDaemons) return 0;;
    "$H"|"$H/Documents"|"$H/Desktop"|"$H/Downloads"|"$H/Movies"|"$H/Pictures"|"$H/Music"|"$H/Public"|"$H/Applications") return 0;;
    "$H/Library"|"$H/Library/Caches"|"$H/Library/Logs"|"$H/Library/Application Support"|"$H/Library/Containers"|"$H/Library/Group Containers"|"$H/Library/Preferences"|"$H/Library/LaunchAgents") return 0;;
    "$H/.Trash"|"$LM_DIR"|"$LM_DIR"/*|"$H/.claude"|"$H/.claude/"*) return 0;;
    */Library/Mobile\ Documents|*/Library/Mobile\ Documents/*|*/Library/CloudStorage|*/Library/CloudStorage/*) return 0;;
    */Keychains|*/Keychains/*|*/Library/Mail|*/Library/Mail/*|*/Library/Messages|*/Library/Messages/*) return 0;;
    *.photoslibrary|*.photoslibrary/*|*.photolibrary|*.photolibrary/*|*"Photos Library"*|*/Library/Photos*) return 0;;
    */.ssh|*/.ssh/*|*/.gnupg|*/.gnupg/*|*/.ollama|*/.ollama/*|*/.lmstudio/models*) return 0;;
    *Docker.raw*|*/com.docker.docker/Data*|*/Group\ Containers/group.com.docker*) return 0;;
    *.vmwarevm|*.vmwarevm/*|*.pvm|*.pvm/*|*.utm|*.utm/*|*/Parallels|*/Parallels/*|*/VirtualBox\ VMs*|*/com.utmapp.UTM*|*.vmdk|*.qcow2|*.vdi) return 0;;
    *Lightroom*|*"Capture One"*|*captureone*|*.cocatalog*|*.cosessiondb*|*.lrcat*|*.lrdata*|*.lrlibrary*|*.fcpbundle*|*.fcpproj*|*.logicx*|*"Final Cut"*|*.prproj*|*Premiere*|*.aep|*.drp|*DaVinci*) return 0;;
    */Application\ Support/MobileSync*|*/1Password*|*/com.agilebits*|*/Bitwarden*|*/com.bitwarden*|*/KeePass*|*/Library/Accounts*) return 0;;
    */Library/Calendars*|*/Application\ Support/AddressBook*|*/group.com.apple.notes*|*/Library/Safari|*/Library/Safari/*|*/Library/Cookies*) return 0;;
  esac
  # Otras cuentas del Mac
  case "$p" in /Users/*) case "$p" in "$H"/*) ;; *) return 0;; esac;; esac
  return 1
}

# BORRABLE: cachés, registros, temporales e instaladores. Solo esto se borra directamente;
# todo lo demás va a la Papelera aunque el plan diga BORRAR.
es_borrable() {
  local p="${1%/}" lc
  case "$p" in
    "$H/Library/Caches/"?*|"$H/Library/Logs/"?*|/Library/Caches/?*|/Library/Logs/?*|*/DiagnosticReports/?*|*/DiagnosticReports) return 0;;
    "$H/Library/Containers/"*/Data/Library/Caches/?*|"$H/Library/Containers/"*/Data/Library/Caches) return 0;;
    "$H/Library/Saved Application State/"?*) return 0;;
    "$H/.npm/_cacache"|"$H/.npm/_cacache/"*|"$H/.cache/"?*|"$H/.gradle/caches"*|"$H/.bun/install/cache"*|"$H/.yarn/berry/cache"*) return 0;;
    "$H/.cargo/registry"*|"$H/.m2/repository"*|"$H/miniconda3/pkgs/"?*|"$H/anaconda3/pkgs/"?*|"$H/opt/anaconda3/pkgs/"?*|"$H/opt/miniconda3/pkgs/"?*) return 0;;
    "$H/Library/Developer/Xcode/DerivedData"|"$H/Library/Developer/Xcode/DerivedData/"*|"$H/Library/Developer/CoreSimulator/Caches"*) return 0;;
    "$H/Library/Developer/Xcode/iOS DeviceSupport/"?*|"$H/Library/Developer/Xcode/watchOS DeviceSupport/"?*) return 0;;
    "$H/Library/Application Support/"*/Code\ Cache|"$H/Library/Application Support/"*/GPUCache|"$H/Library/Application Support/"*/Cache) return 0;;
    "$H/Library/Application Support/"*/CachedData|"$H/Library/Application Support/"*/CachedExtensionVSIXs|"$H/Library/Application Support/"*/GrShaderCache) return 0;;
    "$H/Library/Application Support/"*/ShaderCache|"$H/Library/Application Support/"*/GraphiteDawnCache|"$H/Library/Application Support/"*/DawnCache) return 0;;
    "$H/Library/Application Support/"*/DawnGraphiteCache|"$H/Library/Application Support/"*/DawnWebGPUCache|"$H/Library/Application Support/"*/component_crx_cache) return 0;;
    "$H/Library/Application Support/"*"/Service Worker/CacheStorage"|"$H/Library/Application Support/"*"/Service Worker/ScriptCache") return 0;;
  esac
  if [ -n "$LM_TEMPDIR" ]; then
    case "$p" in "$LM_TEMPDIR/"?*|"/private$LM_TEMPDIR/"?*) return 0;; esac
  fi
  # Instaladores en Descargas (.dmg .pkg .mpkg .xip). Los .zip nunca: pueden ser trabajo.
  case "$p" in
    "$H/Downloads/"*)
      lc=$(minus "$p")
      case "$lc" in *.dmg|*.pkg|*.mpkg|*.xip) return 0;; esac;;
  esac
  return 1
}

# Si la ruta es caché de un navegador que está abierto, imprime su nombre.
navegador_abierto() {
  local p="$1" proc="" nombre=""
  case "$p" in
    *Google/Chrome*) proc="Google Chrome"; nombre="Chrome";;
    *BraveSoftware*) proc="Brave Browser"; nombre="Brave";;
    *"Microsoft Edge"*) proc="Microsoft Edge"; nombre="Edge";;
    *company.thebrowser*|*/Caches/Arc*|*/Application\ Support/Arc/*) proc="Arc"; nombre="Arc";;
    *com.apple.Safari*) proc="Safari"; nombre="Safari";;
    *Firefox*) proc="firefox"; nombre="Firefox";;
    *com.operasoftware.Opera*) proc="Opera"; nombre="Opera";;
    *Vivaldi*) proc="Vivaldi"; nombre="Vivaldi";;
  esac
  [ -n "$proc" ] && pgrep -x "$proc" >/dev/null 2>&1 && echo "$nombre"
  return 0
}

# ¿Tiene esta terminal Acceso total al disco?
tiene_fda() { head -c 16 "$H/Library/Application Support/com.apple.TCC/TCC.db" >/dev/null 2>&1; }

# Archivo de escaneo más reciente (no de memoria ni duplicados sueltos).
ultimo_escaneo() { ls -1t "$LM_DIR/escaneos/"20*.tsv 2>/dev/null | grep -v -e memoria -e duplicados | head -1; }

# ---------- temperaturas ----------
# leer_temperaturas → líneas "grupo<TAB>grados" (grupo: chip, ssd, bateria, otro).
# Compila temperaturas.swift una sola vez en ~/LimpiadorMac/bin si hay Command Line Tools.
# Si no las hay, no llama a swiftc (eso abriría el aviso de instalación de Xcode) y no imprime nada.
leer_temperaturas() {
  local bin="$LM_DIR/bin/temperaturas" src="$LM_SCRIPTS/temperaturas.swift"
  if [ ! -x "$bin" ] || [ "$src" -nt "$bin" ]; then
    xcode-select -p >/dev/null 2>&1 || return 1
    [ -x /usr/bin/swiftc ] || return 1
    mkdir -p "$LM_DIR/bin" && chmod 700 "$LM_DIR/bin"
    con_limite 120 /usr/bin/swiftc -O -o "$bin" "$src" >/dev/null 2>&1 || return 1
  fi
  con_limite 10 "$bin" 2>/dev/null | awk -F'\t' '{
    n=tolower($1); g="otro"
    if (n ~ /tcal/) next
    if (n ~ /tdie|tdev|soc|cpu|pacc|eacc|pmu t/) g="chip"; else if (n ~ /gpu/) g="gpu"; else if (n ~ /nand|ssd/) g="ssd"; else if (n ~ /batt|gas gauge/) g="bateria"
    print g "\t" $2 }'
}

# Compara versiones "1.10.2" con "1.9" (por números, no por texto): vcmp(a,b) → 1, 0 o -1
AWK_VCMP='function vcmp(a,b,  x,y,n,m,i,p,q){ n=split(a,x,/[^0-9]+/); m=split(b,y,/[^0-9]+/)
  for (i=1;i<=(n>m?n:m);i++){ p=x[i]+0; q=y[i]+0; if (p>q) return 1; if (p<q) return -1 } return 0 }'

# ---------- material de trabajo ----------
# Fotos, videos, audio, documentos, proyectos y comprimidos, y todo lo que está dentro de
# Imágenes, Películas, Música, Documentos y Escritorio. Solo puede ir a la Papelera si es:
#   - un DUPLICADO revisado cuyo original sigue en su lugar con el mismo tamaño, o
#   - un archivo GRANDE que el usuario eligió uno por uno.
# Nunca se borra directo. Lo aplican plan.sh y limpiar.sh.
es_material() {
  local p="${1%/}" lc
  case "$p" in "$H/Pictures/"*|"$H/Movies/"*|"$H/Music/"*|"$H/Documents/"*|"$H/Desktop/"*) return 0;; esac
  lc=$(minus "${p##*/}")
  case "$lc" in
    *.jpg|*.jpeg|*.png|*.heic|*.heif|*.gif|*.tif|*.tiff|*.bmp|*.webp|*.raw|*.dng|*.cr2|*.cr3|*.nef|*.arw|*.raf|*.orf|*.rw2|*.psd|*.psb|*.xmp) return 0;;
    *.mov|*.mp4|*.m4v|*.avi|*.mkv|*.mts|*.m2ts|*.mxf|*.braw|*.r3d|*.insv|*.insp|*.lrv|*.360|*.webm|*.wmv) return 0;;
    *.mp3|*.wav|*.aif|*.aiff|*.flac|*.m4a|*.aac|*.ogg) return 0;;
    *.pdf|*.doc|*.docx|*.xls|*.xlsx|*.ppt|*.pptx|*.key|*.pages|*.numbers|*.txt|*.rtf|*.csv|*.md|*.odt|*.ods) return 0;;
    *.zip|*.rar|*.7z|*.tar|*.gz|*.tgz|*.bz2|*.xz) return 0;;
    *.sketch|*.fig|*.ai|*.indd|*.afdesign|*.afphoto|*.blend|*.c4d|*.aep|*.prproj|*.drp|*.fcpbundle|*.logicx|*.band|*.als|*.flp) return 0;;
  esac
  return 1
}

# permite_material ruta modulo motivo → 0 si se puede mandar a la Papelera; si no, imprime el motivo y devuelve 1
permite_material() {
  local p="$1" m="$2" mot="$3" o
  es_material "$p" || return 0
  case "$m" in
    grandes) return 0;;
    duplicados)
      o=$(printf '%s' "$mot" | sed -n 's/.* de: //p' | sed "s|^~|$H|")
      [ -n "$o" ] && [ "$o" != "$p" ] && [ -f "$o" ] && [ "$(stat -f %z "$o" 2>/dev/null)" = "$(stat -f %z "$p" 2>/dev/null)" ] && return 0
      echo "el original de este duplicado ya no está (o cambió): no se toca la única copia"; return 1;;
  esac
  echo "material de trabajo (foto, video, documento, proyecto o comprimido): solo se mueve si es un duplicado o un archivo grande que elegiste"
  return 1
}
