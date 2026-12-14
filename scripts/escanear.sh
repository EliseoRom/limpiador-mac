#!/bin/bash
# limpiador-mac · ESCANEO (solo lee y mide; no borra nada).
#
# Uso:  escanear.sh [todo | modulo ...] [duplicados] [--semanal]
# Módulos: salud recursos sistema navegadores instaladores desarrollo restos grandes mapa
#          rendimiento proteccion actualizaciones
# "duplicados" llama a duplicados.sh antes del resumen (así basta un solo comando).
# memoria.sh y desinstalar.sh van aparte porque tardan más o piden un dato.
#
# Guarda todo en ~/LimpiadorMac/escaneos/AAAA-MM-DD_HHMMSS.tsv y al final imprime el resumen.

source "$(dirname "$0")/comun.sh"

SEMANAL=0; SINRES=0
MODS=""
for a in "$@"; do
  case "$a" in
    --semanal) SEMANAL=1;;
    --sin-resumen) SINRES=1;;
    -h|--help) sed -n '2,10p' "$0"; exit 0;;
    *) MODS="$MODS $a";;
  esac
done
TODOS="salud recursos sistema navegadores instaladores desarrollo restos grandes mapa rendimiento proteccion actualizaciones"
[ $SEMANAL = 1 ] && { MODS="salud recursos sistema navegadores instaladores desarrollo mapa actualizaciones"; LM_SILENCIO=1; }
CONDUP=0
case " $MODS " in *" duplicados "*) CONDUP=1; MODS=$(echo " $MODS " | sed 's/ duplicados / /g');; esac
case " $MODS " in *" todo "*|"  "|" ") [ "$CONDUP" = 1 ] && [ -z "$(echo $MODS)" ] && MODS="" || MODS="$TODOS";; esac

LM_ESCANEO="${LM_SALIDA:-$LM_DIR/escaneos/$(sello).tsv}"
: > "$LM_ESCANEO"
INICIO=$SECONDS
linea "D	escaneo	fecha	$(ahora)"
linea "D	escaneo	modulos	$(echo $MODS)"
linea "D	escaneo	disco_total_kb	$(total_kb)"
linea "D	escaneo	disco_libre_kb	$(libre_kb)"
if tiene_fda; then linea "D	escaneo	acceso_total_disco	si"; else linea "D	escaneo	acceso_total_disco	no"; fi

# ---------------------------------------------------------------- apps instaladas
# $LM_TMP/apps.tsv: nombre<TAB>id_paquete(minúsculas)<TAB>ruta
preparar_apps() {
  [ -s "$LM_TMP/apps.tsv" ] && return 0
  : > "$LM_TMP/apps.tsv"
  find /Applications "$H/Applications" /System/Applications -maxdepth 3 -type d -name '*.app' -prune -print 2>/dev/null |
  while IFS= read -r a; do
    n=${a##*/}; n=${n%.app}
    b=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$a/Contents/Info.plist" 2>/dev/null)
    printf '%s\t%s\t%s\n' "$n" "$(minus "$b")" "$a"
  done >> "$LM_TMP/apps.tsv"
}

# Normaliza nombres para comparar "GoogleChrome-arm64.dmg" con "Google Chrome.app".
AWK_NORM='
function norm(s,  t,n,i,w,out){
  s=tolower(s); sub(/\.(dmg|pkg|mpkg|zip|xip|app)$/,"",s); gsub(/[^a-z0-9]+/," ",s)
  n=split(s,t," "); out=""
  for(i=1;i<=n;i++){ w=t[i]
    if (w ~ /^(arm64|aarch64|x86|x64|amd64|universal|intel|apple|silicon|macos|mac|osx|darwin|installer|install|setup|latest|release|stable|beta|full|signed|update|dmg|v?[0-9].*)$/) continue
    out=out w }
  gsub(/[0-9]/,"",out); return out }
function coincide(f,a){ if (length(a)<4) return 0; if (index(f,a)==1) return 1; if (length(f)>=4 && index(a,f)==1) return 1; return 0 }'

# ---------------------------------------------------------------- 13. salud
mod_salud() {
  local M=salud v
  dato $M macos "$(sw_vers -productVersion 2>/dev/null) ($(uname -m))"
  dato $M modelo "$(sysctl -n hw.model 2>/dev/null)"
  dato $M ram_gb "$(sysctl -n hw.memsize 2>/dev/null | awk '{printf "%.0f", $1/1073741824}')"
  dato $M encendido_desde "$(uptime | sed -E 's/.*up ([^,]*(, [0-9]+:[0-9]+)?),.*/\1/')"
  dato $M disco_libre "$(humano "$(libre_kb)") de $(humano "$(total_kb)")"
  v=$(diskutil info disk0 2>/dev/null | awk -F: '/SMART Status/{gsub(/^ +/,"",$2); print $2}')
  dato $M disco_smart "${v:-no disponible}"
  [ -n "$v" ] && [ "$v" != "Verified" ] && [ "$v" != "Not Supported" ] && alerta $M ALTA "El disco reporta estado SMART '$v': haz un respaldo cuanto antes" "disk0"
  con_limite 30 system_profiler SPPowerDataType > "$LM_TMP/power.txt" 2>/dev/null
  if grep -q "Cycle Count" "$LM_TMP/power.txt"; then
    dato $M bateria_ciclos "$(awk -F: '/Cycle Count/{gsub(/ /,"",$2); print $2; exit}' "$LM_TMP/power.txt")"
    dato $M bateria_estado "$(awk -F: '/Condition/{sub(/^ +/,"",$2); print $2; exit}' "$LM_TMP/power.txt")"
    dato $M bateria_capacidad "$(awk -F: '/Maximum Capacity/{gsub(/ /,"",$2); print $2; exit}' "$LM_TMP/power.txt")"
  else
    dato $M bateria "sin batería (Mac de escritorio) o no disponible"
  fi
  v=$(pmset -g therm 2>/dev/null)
  case "$v" in
    *"No thermal warning"*) dato $M temperatura "sin avisos de temperatura ni de rendimiento";;
    *CPU_Speed_Limit*|*"warning level"*) dato $M temperatura "$(echo "$v" | grep -i -e CPU_Speed_Limit -e "warning level" | head -2 | tr '\n' ' ')"
                     alerta $M MEDIA "macOS registró avisos de temperatura (la Mac se calienta y baja su velocidad)" "";;
    *) dato $M temperatura "sin datos";;
  esac
  # Time Machine: decide si recomendar respaldo antes de limpiar
  if tmutil destinationinfo 2>/dev/null | grep -q "Name"; then
    v=$(con_limite 15 tmutil latestbackup 2>/dev/null | tail -1)
    dato $M time_machine "configurado; último respaldo: ${v:-no se pudo leer (permiso)}"
  else
    dato $M time_machine "NO configurado"
    alerta $M MEDIA "Time Machine no está configurado: no hay respaldo automático de la Mac" ""
  fi
  v=$(tmutil listlocalsnapshots / 2>/dev/null | grep -c "com.apple")
  dato $M instantaneas_locales "${v:-0}"
}

# ---------------------------------------------------------------- 1. basura del sistema
cache_de_otro_modulo() {
  case "$1" in
    Homebrew|Yarn|pip|CocoaPods|go-build|ms-playwright|JetBrains|pnpm|BraveSoftware|Firefox|"Microsoft Edge"|com.apple.Safari|Arc|company.thebrowser.Browser|com.operasoftware.Opera|Vivaldi) return 0;;
  esac
  return 1
}

clasificar_cache() { # nombre → "CLASE<TAB>motivo"
  case "$1" in
    com.apple.*|CloudKit|GeoServices|FamilyCircle|familycircled|com.apple) printf 'REVISAR\tCaché de macOS (%s): se regenera sola; mejor con las apps cerradas' "$1";;
    *) printf 'SEGURO\tCaché de la app %s: la app la vuelve a crear' "$1";;
  esac
}

mod_sistema() {
  local M=sistema kb p n c r t
  hijos_kb "$H/Library/Caches" 120 $M > "$LM_TMP/caches.txt"
  while IFS=$'\t' read -r kb p; do
    n=${p##*/}
    cache_de_otro_modulo "$n" && continue
    if [ "$n" = "Google" ]; then  # Chrome va en navegadores; el resto de Google aquí
      hijos_kb "$p" 60 | while IFS=$'\t' read -r kb p; do
        [ "${p##*/}" = "Chrome" ] && continue
        [ "$kb" -ge 64 ] && item $M SEGURO "$kb" "$p" "Caché de Google (${p##*/}): se regenera"
      done
      continue
    fi
    [ "$kb" -lt 64 ] && continue
    es_protegida "$p" && continue
    r=$(clasificar_cache "$n")
    item $M "${r%%	*}" "$kb" "$p" "${r#*	}"
  done < "$LM_TMP/caches.txt"

  hijos_kb /Library/Caches 60 | while IFS=$'\t' read -r kb p; do
    [ "$kb" -lt 1024 ] && continue
    n=${p##*/}
    case "$n" in com.apple.*) c=REVISAR;; *) c=SEGURO;; esac
    item $M $c "$kb" "$p" "Caché compartida del sistema ($n); necesita administrador para borrarla"
  done

  hijos_kb "$H/Library/Logs" 60 $M | while IFS=$'\t' read -r kb p; do
    [ "${p##*/}" = "DiagnosticReports" ] && continue
    [ "$kb" -lt 64 ] && continue
    item $M SEGURO "$kb" "$p" "Registro de actividad (log) de ${p##*/}: solo sirve para diagnosticar fallos viejos"
  done
  for p in "$H/Library/Logs/DiagnosticReports" /Library/Logs/DiagnosticReports; do
    kb=$(tamano_kb "$p" 30)
    [ "$kb" -gt 0 ] && item $M SEGURO "$kb" "$p" "Informes de fallos de apps ($(ls -1 "$p" 2>/dev/null | wc -l | tr -d ' ') archivos): ya no se usan"
  done
  hijos_kb /Library/Logs 60 | while IFS=$'\t' read -r kb p; do
    [ "${p##*/}" = "DiagnosticReports" ] && continue
    [ "$kb" -lt 1024 ] && continue
    item $M SEGURO "$kb" "$p" "Registro del sistema (${p##*/}); necesita administrador"
  done

  # Papelera
  kb=$(tamano_kb "$H/.Trash" 60); r=$?
  if [ $r -eq 2 ]; then
    no_revisado $M "$H/.Trash" "macOS protege la Papelera; ábrela en el Finder para ver cuánto ocupa (o da Acceso total al disco a la terminal)"
  elif [ "$kb" -gt 0 ]; then
    item $M REVISAR "$kb" "ACCION:vaciar-papelera" "Papelera con $(ls -A "$H/.Trash" 2>/dev/null | wc -l | tr -d ' ') elementos: vaciarla es definitivo"
  fi

  # Temporales de más de 7 días
  if [ -d "$LM_TEMPDIR" ]; then
    con_limite 60 bash -c 'find "$1" -mindepth 1 -maxdepth 1 -mtime +7 ! -name "limpiadormac.*" -print0 2>/dev/null | xargs -0 du -skx 2>/dev/null' _ "$LM_TEMPDIR" |
    while IFS=$'\t' read -r kb p; do
      [ "$kb" -ge 256 ] && item $M SEGURO "$kb" "$p" "Archivo temporal de hace más de 7 días"
    done
  fi
  # Estados guardados de ventanas de apps que ya no existen se revisan en "restos".
}

# ---------------------------------------------------------------- 2. navegadores
nav_item() { # navegador proceso ruta clase motivo
  local kb nota=""
  [ -e "$3" ] || return 0
  es_protegida "$3" && return 0
  kb=$(tamano_kb "$3" 60)
  [ "$kb" -lt 64 ] && return 0
  pgrep -x "$2" >/dev/null 2>&1 && nota=" (cierra $1 antes de limpiar)"
  item navegadores "$4" "$kb" "$3" "$5 de $1$nota"
}

chromium() { # navegador proceso carpeta_caches carpeta_perfiles
  local nav="$1" proc="$2" cc="$3" base="$4" prof s
  nav_item "$nav" "$proc" "$cc" SEGURO "Caché de páginas"
  [ -d "$base" ] || return 0
  for s in GrShaderCache ShaderCache GraphiteDawnCache component_crx_cache; do
    nav_item "$nav" "$proc" "$base/$s" SEGURO "Caché de gráficos"
  done
  for prof in "$base"/*/; do
    prof=${prof%/}
    [ -f "$prof/Preferences" ] || continue      # solo carpetas de perfil
    for s in "Code Cache" GPUCache Cache DawnCache DawnGraphiteCache DawnWebGPUCache; do
      nav_item "$nav" "$proc" "$prof/$s" SEGURO "Caché del perfil ${prof##*/}"
    done
    nav_item "$nav" "$proc" "$prof/Service Worker/CacheStorage" REVISAR "Datos sin conexión de sitios web (perfil ${prof##*/}); algunos sitios tardarán más la próxima vez"
    nav_item "$nav" "$proc" "$prof/Service Worker/ScriptCache" SEGURO "Caché de scripts (perfil ${prof##*/})"
  done
}

mod_navegadores() {
  local AS="$H/Library/Application Support" C="$H/Library/Caches"
  nav_item Safari Safari "$C/com.apple.Safari" SEGURO "Caché de páginas"
  if tiene_fda; then
    nav_item Safari Safari "$H/Library/Containers/com.apple.Safari/Data/Library/Caches" SEGURO "Caché de páginas"
  else
    no_revisado navegadores "Safari" "la caché interna de Safari está protegida por macOS (se necesita Acceso total al disco)"
  fi
  chromium Chrome "Google Chrome" "$C/Google/Chrome" "$AS/Google/Chrome"
  chromium Brave "Brave Browser" "$C/BraveSoftware/Brave-Browser" "$AS/BraveSoftware/Brave-Browser"
  chromium Edge "Microsoft Edge" "$C/Microsoft Edge" "$AS/Microsoft Edge"
  chromium Arc Arc "$C/Arc" "$AS/Arc/User Data"
  nav_item Arc Arc "$C/company.thebrowser.Browser" SEGURO "Caché de páginas"
  chromium Opera Opera "$C/com.operasoftware.Opera" "$AS/com.operasoftware.Opera"
  chromium Vivaldi Vivaldi "$C/Vivaldi" "$AS/Vivaldi"
  nav_item Firefox firefox "$C/Firefox" SEGURO "Caché de páginas"
  dato navegadores nota "Historial y cookies NO se incluyen: borrarlos cierra tus sesiones. Solo si el usuario lo pide, y mejor desde el propio navegador."
}

# ---------------------------------------------------------------- 3. instaladores
mod_instaladores() {
  local M=instaladores
  [ -d "$H/Downloads" ] || return 0
  preparar_apps
  con_limite 60 find "$H/Downloads" -maxdepth 3 -type f \( -iname '*.dmg' -o -iname '*.pkg' -o -iname '*.mpkg' -o -iname '*.xip' -o -iname '*.zip' \) > "$LM_TMP/inst.txt" 2>"$LM_TMP/inst.err"
  if grep -q "Operation not permitted" "$LM_TMP/inst.err"; then
    no_revisado $M "$H/Downloads" "macOS no dio permiso para leer Descargas (acepta el aviso o da Acceso total al disco)"
    return 0
  fi
  cut -f1 "$LM_TMP/apps.tsv" > "$LM_TMP/appnames.txt"
  awk -v F="$LM_TMP/appnames.txt" "$AWK_NORM"'
    BEGIN{ while((getline a < F)>0){ na[++k]=norm(a); nm[k]=a } }
    { f=$0; n=f; sub(/.*\//,"",n); ext=tolower(n); sub(/.*\./,"",ext); nf=norm(n); app=""
      for(i=1;i<=k;i++) if (coincide(nf,na[i])) { app=nm[i]; break }
      if (app=="") app="-"; print ext "\t" app "\t" f }' "$LM_TMP/inst.txt" |
  while IFS=$'\t' read -r ext app f; do
    [ "$app" = "-" ] && app=""
    kb=$(du -sk "$f" 2>/dev/null | awk '{print $1}')
    if [ "$ext" = zip ]; then
      [ -n "$app" ] && item $M REVISAR "$kb" "$f" "ZIP que parece el instalador de $app (ya instalada); revisa que no sea un archivo de trabajo"
    elif [ -n "$app" ]; then
      item $M SEGURO "$kb" "$f" "Instalador de $app, que ya está en Aplicaciones"
    else
      item $M REVISAR "$kb" "$f" "Instalador ($ext) de una app que no encuentro instalada"
    fi
  done
  dato $M nota "Los .zip que no son instaladores no se tocan nunca (pueden ser trabajo)."
}

# ---------------------------------------------------------------- 4. desarrollo
dev() { # clase ruta motivo
  local kb
  [ -e "$2" ] || return 0
  es_protegida "$2" && return 0
  kb=$(tamano_kb "$2" 90)
  [ "$kb" -lt 1024 ] && return 0
  item desarrollo "$1" "$kb" "$2" "$3"
}

mod_desarrollo() {
  local M=desarrollo AS="$H/Library/Application Support" C="$H/Library/Caches" v kb p
  dev SEGURO "$H/.npm/_cacache" "Caché de npm: se vuelve a descargar al instalar paquetes"
  dev SEGURO "$C/Yarn" "Caché de Yarn"
  dev SEGURO "$H/.yarn/berry/cache" "Caché de Yarn 2+"
  dev SEGURO "$C/pip" "Caché de pip (Python)"
  dev SEGURO "$H/.cache/pip" "Caché de pip (Python)"
  dev SEGURO "$H/.cache/uv" "Caché de uv (Python)"
  dev SEGURO "$C/CocoaPods" "Caché de CocoaPods"
  dev SEGURO "$C/go-build" "Caché de compilación de Go"
  dev SEGURO "$H/.gradle/caches" "Caché de Gradle"
  dev SEGURO "$H/.bun/install/cache" "Caché de Bun"
  dev SEGURO "$C/JetBrains" "Cachés de los editores JetBrains"
  dev SEGURO "$H/Library/Developer/Xcode/DerivedData" "Compilaciones intermedias de Xcode: se regeneran al compilar"
  dev SEGURO "$H/Library/Developer/CoreSimulator/Caches" "Caché de los simuladores de iOS"
  dev REVISAR "$H/Library/Developer/Xcode/iOS DeviceSupport" "Símbolos de versiones de iOS; Xcode los vuelve a crear al conectar un iPhone"
  dev REVISAR "$H/Library/Developer/Xcode/watchOS DeviceSupport" "Símbolos de versiones de watchOS"
  dev MANTENER "$H/Library/Developer/Xcode/Archives" "Versiones archivadas de tus apps (necesarias para leer informes de fallos)"
  dev MANTENER "$H/Library/Developer/CoreSimulator/Devices" "Simuladores de iOS con sus datos de prueba"
  dev REVISAR "$H/.cargo/registry" "Paquetes de Rust descargados: se vuelven a bajar"
  dev REVISAR "$H/.m2/repository" "Paquetes de Maven (Java) descargados"
  for p in "$H/miniconda3/pkgs" "$H/anaconda3/pkgs" "$H/opt/anaconda3/pkgs" "$H/opt/miniconda3/pkgs"; do
    dev REVISAR "$p" "Paquetes descargados de conda"
  done
  dev REVISAR "$H/.cache/huggingface" "Modelos y datos de IA de Hugging Face: se vuelven a descargar si se usan (puede tardar)"
  dev REVISAR "$H/.cache/torch" "Modelos descargados de PyTorch"
  dev REVISAR "$C/ms-playwright" "Navegadores de prueba de Playwright"
  dev REVISAR "$H/.cache/puppeteer" "Navegador de prueba de Puppeteer"
  for v in Code Cursor Windsurf "Code - Insiders"; do
    for p in Cache CachedData CachedExtensionVSIXs "Code Cache" GPUCache; do
      dev SEGURO "$AS/$v/$p" "Caché del editor $v"
    done
  done
  dev MANTENER "$H/.ollama/models" "Modelos de Ollama (protegidos: nunca se borran)"
  dev MANTENER "$H/.lmstudio/models" "Modelos de LM Studio (protegidos)"

  # Homebrew: mejor con su propio comando, que también quita versiones viejas
  if command -v brew >/dev/null 2>&1; then
    v=$(con_limite 90 brew cleanup -n --prune=all 2>/dev/null | sed -n 's/.*free approximately \([0-9.]*\)\([KMG]B\).*/\1 \2/p' | tail -1)
    if [ -n "$v" ]; then
      kb=$(echo "$v" | awk '{m=($2=="GB")?1048576:($2=="MB")?1024:1; printf "%d", $1*m}')
      item $M SEGURO "$kb" "ACCION:brew-cleanup" "Homebrew: descargas viejas y versiones anteriores de programas (brew cleanup)"
    fi
  else
    dev SEGURO "$C/Homebrew" "Descargas de Homebrew"
  fi
  # pnpm: solo con su comando (el almacén lo comparten los proyectos)
  p="$H/Library/pnpm/store"
  if [ -d "$p" ]; then
    kb=$(tamano_kb "$p" 60)
    if command -v pnpm >/dev/null 2>&1; then
      item $M REVISAR "$kb" "ACCION:pnpm-prune" "Almacén de pnpm: libera HASTA $(humano "$kb") ('pnpm store prune' quita solo lo que ningún proyecto usa)"
    else
      item $M MANTENER "$kb" "$p" "Almacén de pnpm (pnpm no está en el PATH para limpiarlo con seguridad)"
    fi
  fi
  # Simuladores no disponibles (solo si hay herramientas de Xcode; evita el aviso de instalación)
  if [ -d "$H/Library/Developer/CoreSimulator/Devices" ] && xcode-select -p >/dev/null 2>&1; then
    v=$(con_limite 30 xcrun simctl list devices unavailable 2>/dev/null | grep -c "(unavailable")
    [ "${v:-0}" -gt 0 ] && item $M SEGURO 0 "ACCION:simuladores" "$v simuladores de iOS de versiones que ya no están instaladas (xcrun simctl delete unavailable)"
  fi
  # Docker: solo informa; Docker.raw no se toca
  if command -v docker >/dev/null 2>&1; then
    if con_limite 10 docker info >/dev/null 2>&1; then
      con_limite 60 docker system df --format '{{.Type}}	{{.Size}}	{{.Reclaimable}}' > "$LM_TMP/docker.txt" 2>/dev/null
      while IFS=$'\t' read -r t s r; do dato $M "docker_$t" "ocupa $s, recuperable $r"; done < "$LM_TMP/docker.txt"
      kb=$(awk -F'\t' '$1 ~ /Containers|Build Cache/ { v=$3; sub(/ .*/,"",v); n=v+0; u=v; gsub(/[0-9.]/,"",u);
             m=(u=="GB")?1048576:(u=="MB")?1024:(u=="kB"||u=="KB")?1:(u=="TB")?1073741824:0; t+=n*m } END{printf "%d", t}' "$LM_TMP/docker.txt")
      item $M REVISAR "${kb:-0}" "ACCION:docker-prune" "Docker: contenedores detenidos, imágenes sin nombre y caché de compilación (docker system prune, sin volúmenes)"
    else
      dato $M docker "Docker instalado pero apagado: no se revisó. El disco de Docker (Docker.raw) nunca se toca."
    fi
  fi
}

# ---------------------------------------------------------------- 5. restos de apps desinstaladas
# Imprime 1 si NOMBRE corresponde a una app instalada, a un comando, o se usó hace poco.
AWK_INST="$AWK_NORM"'
  BEGIN{ while((getline l < F)>0){ split(l,c,"\t"); k++; na[k]=norm(c[1]); id[k]=c[2]; nv=split(c[2],p,"."); ven[k]=(nv>=2)?p[2]:"" } }
  { n=$0; ln=tolower(n); sub(/\.(plist|savedstate)$/,"",ln); nn=norm(ln); hit=0
    for(i=1;i<=k;i++){
      if (id[i]!="" && (ln==id[i] || index(id[i], ln ".")==1 || index(ln, id[i] ".")==1)) { hit=1; break }
      if (coincide(nn,na[i])) { hit=1; break }
      if (ven[i]!="" && length(ven[i])>=4 && (ln==ven[i] || index(ln, "com." ven[i] ".")==1 || index(ln, "org." ven[i] ".")==1 || index(ln, "io." ven[i] ".")==1)) { hit=1; break }
    }
    print hit "\t" n }'

SISTEMA_RE='^(com\.apple|apple|group\.com\.apple|addressbook|callhistory|clouddocs|crashreporter|dock|fileprovider|icdd|knowledge|mobilesync|networkserviceproxy|syncservices|ubiquity|accounts|animoji|askpermission|calendar|contacts|coreparsec|dmd|familysettings|homeenergy|locationaccess|photos|quicklook|screentime|siri|spotlight|videoconference|icloud|identityservices|com\.microsoft\.autoupdate|google$|microsoft$|\.|loginitems|backgroundtaskmanagement|stocks|weather|maps|news|music|tv|podcasts|books|freeform|journal|passwords|games|metal|cloudkit|keyboardservices|fontregistry|default)'

mod_restos() {
  local M=restos AS="$H/Library/Application Support" n p kb hit prog
  preparar_apps
  cut -f1,2 "$LM_TMP/apps.tsv" > "$LM_TMP/apps2.tsv"
  # Programas en uso: procesos abiertos y servicios en segundo plano (para no marcar sus datos como restos)
  { ps -Aco comm= 2>/dev/null
    for p in "$H/Library/LaunchAgents"/*.plist /Library/LaunchAgents/*.plist /Library/LaunchDaemons/*.plist; do
      [ -f "$p" ] && { plutil -extract Program raw -o - "$p" 2>/dev/null; plutil -extract ProgramArguments.0 raw -o - "$p" 2>/dev/null; }
    done; } | tr 'A-Z' 'a-z' > "$LM_TMP/enuso.txt"
  # Application Support, Preferences y Saved Application State
  { ls -1 "$AS" 2>/dev/null | sed 's/^/AS	/'
    ls -1 "$H/Library/Preferences" 2>/dev/null | grep '\.plist$' | sed 's/^/PR	/'
    ls -1 "$H/Library/Saved Application State" 2>/dev/null | sed 's/^/SS	/'
  } > "$LM_TMP/restos_cand.txt"
  cut -f2 "$LM_TMP/restos_cand.txt" | awk -v F="$LM_TMP/apps2.tsv" "$AWK_INST" > "$LM_TMP/restos_hit.txt"
  paste "$LM_TMP/restos_cand.txt" "$LM_TMP/restos_hit.txt" | while IFS=$'\t' read -r tipo n hit n2; do
    [ "$hit" = 1 ] && continue
    printf '%s' "$(minus "$n")" | grep -Eq "$SISTEMA_RE" && continue
    case "$tipo" in PR) case "${n%.plist}" in *.*.*) ;; *) continue;; esac;; esac      # preferencias: solo nombres tipo com.empresa.app
    case "$n" in Code|Cursor|Windsurf|"Code - Insiders"|Caches|Cache|Logs|CEF|Temp|tmp|Data) continue;; esac
    grep -qiF "$(minus "${n%.plist}")" "$LM_TMP/enuso.txt" 2>/dev/null && continue
    case "$tipo" in AS) p="$AS/$n";; PR) p="$H/Library/Preferences/$n";; SS) p="$H/Library/Saved Application State/$n";; esac
    es_protegida "$p" && continue
    command -v "$(minus "${n%%.*}")" >/dev/null 2>&1 && continue          # carpeta de un comando de terminal
    [ -n "$(find "$p" -maxdepth 2 -mtime -90 -print -quit 2>/dev/null)" ] && continue   # se usó hace poco
    kb=$(tamano_kb "$p" 30)
    case "$tipo" in
      AS) [ "$kb" -ge 100 ] && item $M REVISAR "$kb" "$p" "Datos de '$n': no encuentro esa app instalada y nadie los usa hace más de 90 días";;
      PR) item $M REVISAR "$kb" "$p" "Preferencias de '${n%.plist}': app no instalada, sin uso hace más de 90 días";;
      SS) item $M SEGURO "$kb" "$p" "Ventanas guardadas de '${n%.savedState}', app que ya no está";;
    esac
  done
  # Containers (en macOS reciente tienen nombre aleatorio; el id real está en un archivo interno)
  if tiene_fda; then
    for p in "$H/Library/Containers"/*; do
      [ -d "$p" ] || continue
      n=$(/usr/libexec/PlistBuddy -c 'Print :MCMMetadataIdentifier' "$p/.com.apple.containermanagerd.metadata.plist" 2>/dev/null)
      [ -z "$n" ] && n=${p##*/}
      echo "$n	$p"
    done > "$LM_TMP/cont.txt"
    cut -f1 "$LM_TMP/cont.txt" | awk -v F="$LM_TMP/apps2.tsv" "$AWK_INST" | paste - "$LM_TMP/cont.txt" |
    while IFS=$'\t' read -r hit n1 n p; do
      [ "$hit" = 1 ] && continue
      printf '%s' "$(minus "$n")" | grep -Eq "$SISTEMA_RE" && continue
      es_protegida "$p" && continue
      [ -n "$(find "$p" -maxdepth 3 -mtime -90 -print -quit 2>/dev/null)" ] && continue
      kb=$(tamano_kb "$p" 30)
      [ "$kb" -ge 1024 ] && item $M REVISAR "$kb" "$p" "Contenedor de '$n' (app no instalada, sin uso hace +90 días). Puede tener datos internos de la app"
    done
  else
    no_revisado $M "$H/Library/Containers" "los contenedores de apps están protegidos por macOS (se necesita Acceso total al disco)"
  fi
  # LaunchAgents rotos: su programa ya no existe
  for p in "$H/Library/LaunchAgents"/*.plist /Library/LaunchAgents/*.plist /Library/LaunchDaemons/*.plist; do
    [ -f "$p" ] || continue
    case "${p##*/}" in com.apple.*) continue;; esac
    prog=$(plutil -extract Program raw -o - "$p" 2>/dev/null)
    [ -z "$prog" ] && prog=$(plutil -extract ProgramArguments.0 raw -o - "$p" 2>/dev/null)
    case "$prog" in /*) [ -e "$prog" ] && continue;; *) continue;; esac
    item $M REVISAR "$(du -sk "$p" | awk '{print $1}')" "$p" "Servicio en segundo plano roto: su programa ($prog) ya no existe"
  done
}

# ---------------------------------------------------------------- 8. archivos grandes y viejos
clase_personal() { # ruta → MANTENER si es material de trabajo
  case "$(minus "$1")" in
    *.mov|*.mp4|*.m4v|*.avi|*.mkv|*.mxf|*.braw|*.r3d|*.mts|*.insv|*.insp|*.lrv|*.360|*.wav|*.aif|*.aiff) echo MANTENER;;
    *.cr2|*.cr3|*.nef|*.arw|*.dng|*.raf|*.orf|*.rw2|*.psd|*.psb|*.tif|*.tiff|*.heic|*.jpg|*.jpeg|*.png) echo MANTENER;;
    *.fcpbundle*|*.prproj|*.aep|*.drp|*.lrcat|*.logicx*|*.band|*.sketch|*.fig|*.blend|*.c4d) echo MANTENER;;
    *.vmdk|*.qcow2|*.vdi|*.img|*.iso|*.sparseimage|*.sparsebundle*) echo MANTENER;;
    *) echo REVISAR;;
  esac
}

mod_grandes() {
  local M=grandes f kb u c corte n=0
  if mdutil -s / 2>/dev/null | grep -q "enabled"; then
    con_limite 60 mdfind -onlyin "$H" 'kMDItemFSSize > 524288000' > "$LM_TMP/grandes.txt" 2>/dev/null
    con_limite 60 mdfind -onlyin "$H" 'kMDItemFSSize > 104857600 && kMDItemFSContentChangeDate < $time.today(-365)' > "$LM_TMP/viejos.txt" 2>/dev/null
  else
    no_revisado $M "Spotlight" "Spotlight está apagado; se buscó solo en Descargas, Escritorio, Documentos y Películas (más lento)"
    con_limite 120 find "$H/Downloads" "$H/Desktop" "$H/Documents" "$H/Movies" -type f -size +500M > "$LM_TMP/grandes.txt" 2>/dev/null
    con_limite 120 find "$H/Downloads" "$H/Desktop" "$H/Documents" "$H/Movies" -type f -size +100M -mtime +365 > "$LM_TMP/viejos.txt" 2>/dev/null
  fi
  corte=$(date -u -v-365d "+%Y-%m-%d %H:%M:%S +0000")
  { sed 's/^/G	/' "$LM_TMP/grandes.txt"; sed 's/^/V	/' "$LM_TMP/viejos.txt"; } | sort -t$'\t' -k2,2 -u |
  while IFS=$'\t' read -r tipo f; do
    [ -f "$f" ] || continue
    case "$f" in "$H/Library/"*|*/node_modules/*|*/.git/*|"$H/.Trash/"*) continue;; esac
    es_protegida "$f" && continue
    u=$(mdls -raw -name kMDItemLastUsedDate "$f" 2>/dev/null)
    if [ "$tipo" = V ] && [ "$u" != "(null)" ] && [ -n "$u" ] && [[ "$u" > "$corte" ]]; then continue; fi
    kb=$(du -sk "$f" 2>/dev/null | awk '{print $1}')
    c=$(clase_personal "$f")
    [ "$u" = "(null)" ] || [ -z "$u" ] && u="nunca registrado" || u=${u%% *}
    if [ "$c" = MANTENER ]; then
      item $M MANTENER "$kb" "$f" "Material de trabajo (foto/video/proyecto): solo informativo. Último uso: $u"
    else
      if [ "$tipo" = G ]; then mot="Archivo grande (más de 500 MB)"; else mot="Sin modificar hace más de un año"; fi
      case "$(minus "$f")" in *.zip|*.rar|*.7z|*.tar|*.gz) mot="$mot; es un comprimido: puede ser trabajo, ábrelo antes de decidir";; esac
      item $M REVISAR "$kb" "$f" "$mot. Último uso: $u. Solo tú decides (iría a la Papelera)"
    fi
  done
}

# ---------------------------------------------------------------- 9. mapa del disco
mod_mapa() {
  local p kb r
  for p in "$H"/* "$H"/.[!.]*; do
    [ -e "$p" ] || continue
    case "${p##*/}" in .Trash|.DS_Store|.CFUserTextEncoding|.localized) continue;; esac
    [ "${p##*/}" = Library ] && continue
    kb=$(tamano_kb "$p" 60); r=$?
    [ "$kb" -lt 10240 ] && [ $r -eq 0 ] && continue
    linea "M	$kb	$p"
    [ $r -eq 3 ] && no_revisado mapa "$p" "carpeta muy grande: se midió solo durante 60 s (el tamaño real es mayor)"
    [ $r -eq 2 ] && no_revisado mapa "$p" "macOS no dejó leer parte de esta carpeta (el tamaño es parcial)"
  done
  hijos_kb "$H/Library" 120 mapa | while IFS=$'\t' read -r kb p; do
    [ "$kb" -ge 102400 ] && linea "M	$kb	$p"
  done
  kb=$(tamano_kb /Applications 60); linea "M	$kb	/Applications"
  linea "M	$(sysctl -n vm.swapusage 2>/dev/null | awk '{v=$6; sub(/M/,"",v); printf "%d", v*1024}')	[swap: memoria de intercambio]"
}

# ---------------------------------------------------------------- servicios en segundo plano
firma_de() { # ruta → "Equipo / autoridad" o "SIN FIRMA"
  local out
  [ -e "$1" ] || { echo "no existe"; return; }
  out=$(codesign -dv --verbose=2 "$1" 2>&1)
  if echo "$out" | grep -q "not signed"; then echo "SIN FIRMA"; return; fi
  echo "$out" | awk -F= '/^Authority=/{ if(!a) a=$2 } /^TeamIdentifier=/{t=$2} END{ if(a=="") a="firma ad-hoc"; print a (t!="" && t!="not set" ? " ["t"]" : "") }'
}

listar_servicios() {
  [ -f "$LM_TMP/servicios.hecho" ] && return 0
  touch "$LM_TMP/servicios.hecho"
  launchctl list 2>/dev/null | awk 'NR>1{print $3}' > "$LM_TMP/cargados.txt"
  local d p et prog f est ub
  for d in "$H/Library/LaunchAgents" /Library/LaunchAgents /Library/LaunchDaemons; do
    case "$d" in "$H"*) ub="usuario";; */LaunchAgents) ub="todos los usuarios";; *) ub="sistema (root)";; esac
    for p in "$d"/*.plist; do
      [ -f "$p" ] || continue
      et=$(plutil -extract Label raw -o - "$p" 2>/dev/null); [ -z "$et" ] && et=${p##*/}
      case "$et" in com.apple.*|com.limpiadormac.*) continue;; esac
      prog=$(plutil -extract Program raw -o - "$p" 2>/dev/null)
      [ -z "$prog" ] && prog=$(plutil -extract ProgramArguments.0 raw -o - "$p" 2>/dev/null)
      if [ -z "$prog" ]; then prog="(no indicado)"; f="—"; else f=$(firma_de "$prog"); fi
      if grep -qx "$et" "$LM_TMP/cargados.txt"; then est="activo"; else est="no cargado"; fi
      [ "$ub" = "sistema (root)" ] && est="—"
      linea "S	$ub	$et	$prog	$f	$est"
      [ "$f" = "SIN FIRMA" ] && alerta proteccion MEDIA "Servicio en segundo plano sin firma: $et" "$prog"
    done
  done
  # Ítems de inicio de sesión (pide permiso para controlar "System Events" la primera vez)
  con_limite 15 osascript -e 'tell application "System Events" to get the name of every login item' > "$LM_TMP/login.txt" 2>"$LM_TMP/login.err"
  if [ -s "$LM_TMP/login.txt" ]; then
    tr ',' '\n' < "$LM_TMP/login.txt" | sed 's/^ *//' | while IFS= read -r n; do [ -n "$n" ] && linea "S	inicio de sesión	$n	—	—	abre al iniciar"; done
  elif [ -s "$LM_TMP/login.err" ]; then
    no_revisado rendimiento "Ítems de inicio" "sin permiso para leerlos (Ajustes > General > Ítems de inicio los muestra)"
  fi
}

# ---------------------------------------------------------------- 10. rendimiento (foto instantánea)
mod_rendimiento() {
  local M=rendimiento
  listar_servicios
  dato $M carga "$(sysctl -n vm.loadavg 2>/dev/null | tr -d '{}') (núcleos: $(sysctl -n hw.ncpu))"
  dato $M memoria_libre "$(memory_pressure 2>/dev/null | awk -F: '/free percentage/{gsub(/ /,"",$2); print $2}')"
  dato $M swap "$(sysctl -n vm.swapusage 2>/dev/null)"
  dato $M comprimida_mb "$(vm_stat 2>/dev/null | awk '/occupied by compressor/{gsub(/\./,"",$5); printf "%d", $5*16384/1048576}')"
  ps -Aceo pid=,pcpu=,rss=,comm= 2>/dev/null | sort -k2 -nr | head -8 | while read -r pid cpu rss cmd; do
    dato $M top_cpu "$cmd · ${cpu}% CPU · $((rss/1024)) MB"
  done
  ps -Aceo pid=,pcpu=,rss=,comm= 2>/dev/null | sort -k3 -nr | head -8 | while read -r pid cpu rss cmd; do
    dato $M top_ram "$cmd · $((rss/1024)) MB · ${cpu}% CPU"
  done
  dato $M nota "Para detectar fugas de memoria usa memoria.sh (mide la RAM varios minutos)."
}

# ---------------------------------------------------------------- 15. recursos (CPU, RAM, energía, temperaturas, batería)
# Líneas Q: Q<TAB>grupo<TAB>clave<TAB>valor_numérico<TAB>texto      (estadísticas)
# Líneas P: P<TAB>app<TAB>ram_mb<TAB>cpu_pct<TAB>procesos<TAB>energía  (consumo por app, sumando sus procesos auxiliares)
q() { linea "Q	$1	$2	$3	$4"; }
AWK_APP='function app(c,  n){ if (match(c,/[^\/]*\.app\//)) { n=substr(c,RSTART,RLENGTH-5) } else { n=c; sub(/.*\//,"",n) } return n }'
mod_recursos() {
  local v ncpu pp ep tot pg
  # --- CPU
  ncpu=$(sysctl -n hw.ncpu 2>/dev/null); pp=$(sysctl -n hw.perflevel0.physicalcpu 2>/dev/null); ep=$(sysctl -n hw.perflevel1.physicalcpu 2>/dev/null)
  q cpu modelo 0 "$(sysctl -n machdep.cpu.brand_string 2>/dev/null)"
  q cpu nucleos "$ncpu" "$ncpu núcleos${pp:+ ($pp de rendimiento + ${ep:-0} de eficiencia)}"
  # Una sola muestra de top de 2 s: uso total de CPU + impacto energético por proceso
  con_limite 20 top -l 2 -s 2 -o power -n 15 -stats pid,power > "$LM_TMP/top.txt" 2>/dev/null
  awk '/^CPU usage/{l=$0} END{ gsub(/%/,"",l); split(l,a," "); printf "%.0f\t%s\t%s\n", 100-a[7], a[3], a[5] }' "$LM_TMP/top.txt" | {
    IFS=$'\t' read -r v u s; q cpu uso_pct "${v:-0}" "${v:-0}% en uso ahora (apps ${u:-?}% · sistema ${s:-?}%)"; }
  v=$(sysctl -n vm.loadavg 2>/dev/null | awk '{print $2}')
  q cpu carga_1m "${v:-0}" "carga media 1 min: ${v:-?} sobre $ncpu núcleos"
  # --- RAM (como el Monitor de Actividad)
  tot=$(sysctl -n hw.memsize 2>/dev/null)
  vm_stat 2>/dev/null | awk -v T="$tot" '
    /page size of/{ps=$8} 
    { v=$NF; gsub(/\./,"",v) }
    /^Pages free/{fr=v} /^Pages speculative/{sp=v} /^Pages wired/{wi=v} /^Pages purgeable/{pu=v}
    /^File-backed pages/{fb=v} /^Anonymous pages/{an=v} /occupied by compressor/{co=v}
    /^Swapouts/{so=v}
    END{ g=1073741824; if(!ps) ps=16384
      ap=(an-pu)*ps; if(ap<0)ap=0; ca=(fb+pu)*ps; wi*=ps; co*=ps; li=(fr+sp)*ps
      printf "Q\tram\ttotal_gb\t%.1f\t%.0f GB de memoria\n", T/g, T/g
      printf "Q\tram\tapps_gb\t%.1f\tApps: %.1f GB\n", ap/g, ap/g
      printf "Q\tram\tcableada_gb\t%.1f\tDel sistema (no se libera): %.1f GB\n", wi/g, wi/g
      printf "Q\tram\tcomprimida_gb\t%.1f\tComprimida: %.1f GB\n", co/g, co/g
      printf "Q\tram\tcache_gb\t%.1f\tCaché de archivos (se libera sola): %.1f GB\n", ca/g, ca/g
      printf "Q\tram\tlibre_gb\t%.1f\tLibre: %.1f GB\n", li/g, li/g
    }' >> "$LM_ESCANEO"
  v=$(memory_pressure 2>/dev/null | awk -F: '/free percentage/{gsub(/[ %]/,"",$2); print $2}')
  q ram libre_pct "${v:-0}" "memoria disponible según macOS: ${v:-?}%"
  v=$(sysctl -n kern.memorystatus_vm_pressure_level 2>/dev/null)
  case "$v" in 1) q ram presion 1 "normal (verde)";; 2) q ram presion 2 "alta (amarillo): la Mac comprime y usa el disco";; 4) q ram presion 4 "crítica (rojo): falta memoria";; *) q ram presion 0 "sin dato";; esac
  sysctl -n vm.swapusage 2>/dev/null | awk '{ for(i=1;i<=NF;i++) if($i=="used") { u=$(i+2); sub(/M/,"",u) } } END{ printf "Q\tram\tswap_gb\t%.1f\tSwap en uso (memoria pasada al disco): %.1f GB\n", u/1024, u/1024 }' >> "$LM_ESCANEO"
  # --- consumo por app (suma de todos sus procesos: Chrome + sus "Helper", etc.)
  awk 'NR>1 && $1 ~ /^[0-9]+$/ && $2 ~ /^[0-9.]+$/ {print $1 "\t" $2}' "$LM_TMP/top.txt" | sort -u -k1,1 > "$LM_TMP/energia.txt"
  ps -Ao pid=,rss=,pcpu=,comm= 2>/dev/null | awk -v E="$LM_TMP/energia.txt" "$AWK_APP"'
    BEGIN{ while ((getline l < E) > 0) { split(l,f,"\t"); en[f[1]]=f[2] } }
    { pid=$1; rss=$2; cpu=$3; $1=$2=$3=""; c=substr($0,4); n=app(c); r[n]+=rss; p[n]+=cpu; k[n]++; w[n]+=en[pid]
      # tipo: proceso interno de macOS (no se "cierra") o app/programa del usuario
      if (!(n in t)) t[n] = (c ~ /\.app\// && c !~ /^\/System\//) ? "app" : (c ~ /^\/(System|usr|sbin|bin)\// || c !~ /\//) ? "sistema" : "app" }
    END{ for (n in r) if (r[n]>=51200 || p[n]>=5 || w[n]>=5) printf "P\t%s\t%d\t%.1f\t%d\t%.1f\t%s\n", n, r[n]/1024, p[n], k[n], w[n], t[n] }' |
    sort -t$'\t' -k3,3nr | head -25 >> "$LM_ESCANEO"
  q sistema procesos "$(ps -A 2>/dev/null | wc -l | tr -d ' ')" "procesos en marcha"
  v=$(ps -Ao comm= 2>/dev/null | grep -E '^/Applications/[^/]+\.app/Contents/MacOS/' | sed -E 's|^/Applications/([^/]+)\.app/.*|\1|' | sort -u | wc -l | tr -d ' ')
  q sistema apps_abiertas "${v:-0}" "apps abiertas"
  # --- tiempo encendida (reinicio recomendado ~1 vez por semana)
  v=$(sysctl -n kern.boottime 2>/dev/null | awk -F'[ ,]+' '{print $4}')
  [ -n "$v" ] && q sistema dias_encendida "$(( ($(date +%s) - v) / 86400 ))" "días sin reiniciar"
  case "$(pmset -g 2>/dev/null | awk '/lowpowermode|powermode/{print $2; exit}')" in 1) q sistema bajo_consumo 1 "modo de bajo consumo activado";; *) q sistema bajo_consumo 0 "modo de bajo consumo desactivado";; esac
  mdutil -s / 2>/dev/null | grep -q "enabled" && q sistema spotlight 1 "Spotlight indexando el disco: activado" || q sistema spotlight 0 "Spotlight: indexado desactivado"
  # --- temperaturas (sensores del chip, SSD y batería; sin administrador)
  pg=$(notifyutil -g com.apple.system.thermalpressurelevel 2>/dev/null | awk '{print $2}')
  case "$pg" in 0) q temp presion_termica 0 "normal: la Mac no está frenando por calor";; 1) q temp presion_termica 1 "moderada: empieza a calentarse";;
    2|3|4) q temp presion_termica "$pg" "alta: la Mac baja su velocidad para enfriarse";; esac   # la recomendación sale en el resumen (Temperatura)
  leer_temperaturas > "$LM_TMP/temps.txt" 2>/dev/null
  if [ -s "$LM_TMP/temps.txt" ]; then
    awk -F'\t' '{ c[$1]++; s[$1]+=$2; if ($2>m[$1]) m[$1]=$2 }
      END{ nom["chip"]="Chip (CPU)"; nom["gpu"]="Gráficos (GPU)"; nom["ssd"]="Disco SSD"; nom["bateria"]="Batería"; nom["otro"]="Otros sensores"
        for (g in c) printf "Q\ttemp\t%s\t%.0f\t%s: %.0f °C de media, máximo %.0f °C (%d sensores)\nQ\ttemp\t%s_max\t%.0f\t%s máximo\n", g, s[g]/c[g], nom[g], s[g]/c[g], m[g], c[g], g, m[g], nom[g] }' "$LM_TMP/temps.txt" >> "$LM_ESCANEO"
    v=$(awk -F'\t' '$1=="chip" && $2>m{m=$2} END{printf "%d", m}' "$LM_TMP/temps.txt")
    [ "${v:-0}" -ge 100 ] && alerta salud MEDIA "El chip llegó a ${v} °C: revisa qué app usa tanta CPU y que la Mac ventile bien" ""
  else
    no_revisado salud "Sensores de temperatura" "hacen falta las herramientas de línea de comandos de Apple (xcode-select --install); la presión térmica sí se midió"
  fi
  # --- batería en detalle
  ioreg -rn AppleSmartBattery 2>/dev/null | awk '
    function num(k,  r){ if (match($0, "\"" k "\" *= *[0-9]+")) { r=substr($0,RSTART,RLENGTH); sub(/.*= */,"",r); return r } return "" }
    { v=num("CycleCount"); if (v!="" && cy=="") cy=v; v=num("AppleRawMaxCapacity"); if (v!="" && mx=="") mx=v
      v=num("DesignCapacity"); if (v!="" && de=="") de=v; v=num("CurrentCapacity"); if (v!="" && cu=="") cu=v }
    /"ExternalConnected" = /{ac=$NF} /"IsCharging" = /{ch=$NF}
    END{ if (de=="" || mx=="") exit
      printf "Q\tbateria\tsalud_pct\t%.0f\tSalud: %.0f%% de la capacidad original (%s de %s mAh)\n", mx*100/de, mx*100/de, mx, de
      printf "Q\tbateria\tciclos\t%d\tCiclos de carga: %d (Apple la considera en buen estado hasta 1000)\n", cy, cy
      printf "Q\tbateria\tcarga_pct\t%d\tCarga actual: %d%%%s\n", cu, cu, (ac=="Yes" ? (ch=="Yes" ? " · cargando" : " · enchufada sin cargar (macOS cuida la batería)") : " · usando la batería")
      printf "Q\tbateria\tenchufada\t%d\t%s\n", (ac=="Yes"), (ac=="Yes" ? "conectada al cargador" : "desconectada") }' >> "$LM_ESCANEO"
}

# ---------------------------------------------------------------- 11. protección
ext_chromium() { # navegador carpeta_perfiles
  local m id n v k loc
  for m in "$2"/*/Extensions/*/*/manifest.json; do
    [ -f "$m" ] || continue
    id=$(echo "$m" | awk -F/ '{print $(NF-2)}')
    n=$(plutil -extract name raw -o - "$m" 2>/dev/null)
    v=$(plutil -extract version raw -o - "$m" 2>/dev/null)
    case "$n" in __MSG_*__)
      k=${n#__MSG_}; k=${k%__}
      for loc in es es_419 en en_US; do
        [ -f "${m%/*}/_locales/$loc/messages.json" ] || continue
        n2=$(plutil -extract "$k.message" raw -o - "${m%/*}/_locales/$loc/messages.json" 2>/dev/null)
        [ -z "$n2" ] && n2=$(plutil -extract "$(minus "$k").message" raw -o - "${m%/*}/_locales/$loc/messages.json" 2>/dev/null)
        [ -n "$n2" ] && { n=$n2; break; }
      done;;
    esac
    echo "E	$1	$id	$n	$v"
  done | sort -u | while IFS= read -r l; do linea "$l"; done
}

mod_proteccion() {
  local M=proteccion v a out est team db
  listar_servicios
  # Estado de las defensas de macOS
  v=$(csrutil status 2>/dev/null | sed 's/.*: //'); dato $M sip "${v:-?}"
  case "$v" in *disabled*) alerta $M ALTA "La Protección de integridad del sistema (SIP) está DESACTIVADA" "";; esac
  v=$(spctl --status 2>/dev/null); dato $M gatekeeper "${v:-?}"
  case "$v" in *disabled*) alerta $M ALTA "Gatekeeper está desactivado: la Mac abre apps sin verificar" "";; esac
  v=$(fdesetup status 2>/dev/null | head -1); dato $M filevault "${v:-?}"
  case "$v" in *Off*) alerta $M MEDIA "FileVault (cifrado del disco) está apagado" "";; esac
  v=$(/usr/libexec/ApplicationFirewall/socketfilterfw --getglobalstate 2>/dev/null); dato $M firewall "${v:-?}"
  case "$v" in *disabled*) alerta $M INFO "El firewall de macOS está apagado (normal en casa; recomendable en redes públicas)" "";; esac
  v=$(defaults read /Library/Apple/System/Library/CoreServices/XProtect.bundle/Contents/Info.plist CFBundleShortVersionString 2>/dev/null)
  dato $M xprotect "${v:-?}"
  # Apps sin firma o rechazadas por Gatekeeper
  find /Applications "$H/Applications" -maxdepth 2 -type d -name '*.app' -prune -print 2>/dev/null > "$LM_TMP/apps_firma.txt"
  local t0=$SECONDS
  while IFS= read -r a; do
    [ $((SECONDS - t0)) -gt 150 ] && { no_revisado $M "/Applications" "se agotó el tiempo revisando firmas; quedaron apps sin revisar"; break; }
    out=$(con_limite 20 spctl -a -t exec -vv "$a" 2>&1)
    est=$(echo "$out" | head -1 | sed 's/.*: //')
    v=$(echo "$out" | awk -F= '/^source=/{print $2}')
    team=$(echo "$out" | awk -F= '/^origin=/{print $2}')
    linea "D	proteccion	app	${a##*/} · $est · ${v:-?} · ${team:-sin origen}"
    case "$a" in *" Apps.localized/"*) continue;; esac   # accesos directos de web apps creados por Chrome/Brave/Edge
    case "$est" in
      *rejected*) if echo "$out" | grep -q "no usable signature"; then
                    alerta $M MEDIA "App SIN FIRMA: ${a##*/} (verifica de dónde la bajaste)" "$a"
                  else
                    alerta $M MEDIA "Gatekeeper rechaza ${a##*/} (${v:-firma no válida})" "$a"
                  fi;;
    esac
  done < "$LM_TMP/apps_firma.txt"
  # Perfiles de configuración y gestión remota (MDM)
  v=$(profiles list 2>/dev/null | grep -c "profileIdentifier")
  dato $M perfiles "$v"
  if [ "${v:-0}" -gt 0 ]; then
    profiles list 2>/dev/null | awk -F': ' '/profileIdentifier/{print $NF}' | while IFS= read -r a; do
      case "$a" in
        com.apple.ManagedSettings.*) alerta $M INFO "Perfil de Tiempo de uso / controles parentales de Apple: $a" "";;
        *) alerta $M MEDIA "Perfil de configuración instalado: $a (puede cambiar proxy, certificados o restricciones; confirma que lo reconoces)" "";;
      esac
    done
  fi
  v=$(profiles status -type enrollment 2>/dev/null | tr '\n' ' '); dato $M mdm "${v:-?}"
  case "$v" in *"MDM enrollment: Yes"*) alerta $M INFO "Esta Mac está administrada (MDM). Normal si es del trabajo." "";; esac
  # Extensiones de navegador
  ext_chromium Chrome "$H/Library/Application Support/Google/Chrome"
  ext_chromium Brave "$H/Library/Application Support/BraveSoftware/Brave-Browser"
  ext_chromium Edge "$H/Library/Application Support/Microsoft Edge"
  ext_chromium Arc "$H/Library/Application Support/Arc/User Data"
  for a in "$H/Library/Application Support/Firefox/Profiles"/*/extensions.json; do
    [ -f "$a" ] || continue
    v=$(plutil -extract addons raw -o - "$a" 2>/dev/null); local i=0
    while [ "$i" -lt "${v:-0}" ]; do
      if [ "$(plutil -extract "addons.$i.type" raw -o - "$a" 2>/dev/null)" = extension ]; then
        case "$(plutil -extract "addons.$i.location" raw -o - "$a" 2>/dev/null)" in
          app-builtin|app-system-defaults) ;;
          *) linea "E	Firefox	$(plutil -extract "addons.$i.id" raw -o - "$a" 2>/dev/null)	$(plutil -extract "addons.$i.defaultLocale.name" raw -o - "$a" 2>/dev/null)	$(plutil -extract "addons.$i.version" raw -o - "$a" 2>/dev/null)";;
        esac
      fi
      i=$((i+1))
    done
  done
  pluginkit -mA -p com.apple.Safari.web-extension 2>/dev/null | sed 's/^[ +!-]*//' | while IFS= read -r v; do
    [ -n "$v" ] && linea "E	Safari	${v%%(*}	—	$(echo "$v" | sed -n 's/.*(\(.*\))/\1/p')"
  done
  # Permisos sensibles: teclado, pantalla, accesibilidad, micrófono, cámara
  db="/Library/Application Support/com.apple.TCC/TCC.db"
  if sqlite3 -readonly "$db" 'select 1' >/dev/null 2>&1; then
    sqlite3 -readonly -separator '	' "$db" "select service, client, auth_value from access where service in ('kTCCServiceAccessibility','kTCCServiceScreenCapture','kTCCServiceListenEvent','kTCCServicePostEvent','kTCCServiceSystemPolicyAllFiles')" 2>/dev/null |
    while IFS=$'\t' read -r s c v; do
      case "$s" in kTCCServiceAccessibility) s="Accesibilidad (controla la Mac)";; kTCCServiceScreenCapture) s="Grabación de pantalla";;
        kTCCServiceListenEvent) s="Monitorización de entrada (lee el teclado)";; kTCCServicePostEvent) s="Simula teclado/ratón";; kTCCServiceSystemPolicyAllFiles) s="Acceso total al disco";; esac
      [ "$v" = 2 ] && linea "T	$s	$c	permitido"
    done
  else
    no_revisado $M "Permisos de privacidad" "la lista de apps con permiso de teclado, pantalla y accesibilidad está protegida. Revísala en Ajustes > Privacidad y seguridad (Accesibilidad, Grabación de pantalla, Monitorización de entrada)"
  fi
  db="$H/Library/Application Support/com.apple.TCC/TCC.db"
  if sqlite3 -readonly "$db" 'select 1' >/dev/null 2>&1; then
    sqlite3 -readonly -separator '	' "$db" "select service, client, auth_value from access where service in ('kTCCServiceMicrophone','kTCCServiceCamera','kTCCServiceScreenCapture','kTCCServiceListenEvent')" 2>/dev/null |
    while IFS=$'\t' read -r s c v; do
      case "$s" in kTCCServiceMicrophone) s="Micrófono";; kTCCServiceCamera) s="Cámara";; kTCCServiceScreenCapture) s="Grabación de pantalla";; kTCCServiceListenEvent) s="Monitorización de entrada (lee el teclado)";; esac
      [ "$v" = 2 ] && linea "T	$s	$c	permitido"
    done
  fi
  # Red: qué procesos escuchan conexiones y cuántas conexiones abiertas tiene cada uno
  con_limite 30 lsof -nP -i +c 0 2>/dev/null | awk 'NR>1{
      p=$1; gsub(/\\x20/," ",p); if ($NF=="(LISTEN)") { split($(NF-1),a,":"); l[p]=l[p] " " a[length(a)] } else if ($NF=="(ESTABLISHED)") e[p]++; ps[p]=1 }
    END{ for (p in ps) printf "R\t%s\t%s\t%d\n", p, (l[p]==""?"—":l[p]), e[p] }' | sort -t$'\t' -k4,4nr | head -25 |
    while IFS= read -r l; do linea "$l"; done
  netstat -anv -p tcp 2>/dev/null | awk '$6=="LISTEN"{n=split($4,a,"."); print a[n]}' | sort -un | tr '\n' ' ' > "$LM_TMP/puertos.txt"
  dato $M puertos_escuchando "$(cat "$LM_TMP/puertos.txt")"
  grep -qw 22 "$LM_TMP/puertos.txt" && alerta $M INFO "Inicio de sesión remoto (SSH, puerto 22) está activado" ""
  grep -qw 5900 "$LM_TMP/puertos.txt" && alerta $M INFO "Compartir pantalla (puerto 5900) está activado" ""
}

# ---------------------------------------------------------------- 12. actualizaciones
mod_actualizaciones() {
  local M=actualizaciones os cc a b v bv n f i u r
  # U<TAB>fuente<TAB>nombre<TAB>versión_actual<TAB>versión_nueva<TAB>id<TAB>clase<TAB>nota
  # clase: RECOMENDADA (seguridad o versión menor) · REVISAR (salto de versión mayor o algo que puede romper proyectos)
  os=$(sw_vers -productVersion 2>/dev/null)
  # --- macOS y apps de Apple (no se instala aquí: se abre Ajustes > Actualización de software)
  con_limite 120 softwareupdate -l > "$LM_TMP/su.txt" 2>&1
  if [ $? -eq 124 ]; then no_revisado $M "softwareupdate" "Apple tardó demasiado en responder"
  else
    awk -v OS="$os" '
      /^\* Label:/{ sub(/^\* Label: */,""); lab=$0; next }
      /Title:/ && lab!="" { t=$0; sub(/.*Title: */,"",t); ti=t; sub(/, Version:.*/,"",ti)
        ve=t; sub(/.*Version: */,"",ve); sub(/,.*/,"",ve)
        re=(t ~ /Action: restart/) ? "necesita reiniciar" : ""
        split(OS,a,"."); split(ve,b,".")
        cl=(ti ~ /macOS/ && b[1]+0 > a[1]+0) ? "REVISAR" : "RECOMENDADA"
        no=(cl=="REVISAR") ? "versión nueva de macOS: haz un respaldo antes y revisa que tus apps la soporten" : "actualización de seguridad y correcciones"
        if (re!="") no=no " · " re
        printf "U\tmacOS\t%s\t%s\t%s\tmacos:%s\t%s\t%s\n", ti, (ti ~ /macOS/ ? OS : "—"), ve, lab, cl, no; lab="" }' "$LM_TMP/su.txt" >> "$LM_ESCANEO"
    grep -q "No new software" "$LM_TMP/su.txt" && dato $M macos "al día ($os)"
  fi
  # --- Homebrew (programas de terminal y apps instaladas con brew)
  if command -v brew >/dev/null 2>&1; then
    con_limite 90 brew update --quiet >/dev/null 2>&1   # refresca la lista de versiones de Homebrew (no instala nada)
    brew leaves 2>/dev/null > "$LM_TMP/leaves.txt"
    con_limite 90 env HOMEBREW_NO_AUTO_UPDATE=1 brew outdated --formula --verbose 2>/dev/null | awk -v L="$LM_TMP/leaves.txt" "$AWK_VCMP"'
      BEGIN{ while ((getline l < L) > 0) hoja[l]=1
        split("node python ruby go rust php perl openjdk java llvm gcc postgresql mysql mariadb redis mongodb elasticsearch icu4c boost qt", r, " "); for (i in r) rt[r[i]]=1 }
      / < / && !/pinned/ { n=$1; nueva=$NF; ac=$0; sub(/^[^(]*\(/,"",ac); sub(/\).*/,"",ac); n2=split(ac,v,", "); ac=v[n2]
        if (vcmp(nueva,ac)<=0) next   # nunca ofrecer una versión anterior
        base=n; sub(/@.*/,"",base); split(ac,x,"."); split(nueva,y,".")
        cl="RECOMENDADA"; no=(n in hoja) ? "programa que instalaste" : "dependencia de otro programa"
        if ((base in rt) && x[1]!=y[1]) { cl="REVISAR"; no=no " · cambio de versión mayor: puede afectar proyectos que lo usan" }
        printf "U\tHomebrew\t%s\t%s\t%s\tbrew:%s\t%s\t%s\n", n, ac, nueva, n, cl, no }' >> "$LM_ESCANEO"
    con_limite 60 env HOMEBREW_NO_AUTO_UPDATE=1 brew outdated --cask --verbose 2>/dev/null | awk '
      / != / { n=$1; ac=$2; gsub(/[()]/,"",ac); printf "U\tHomebrew (app)\t%s\t%s\t%s\tcask:%s\tRECOMENDADA\tla app se cierra y se reemplaza por la versión nueva\n", n, ac, $NF, n }' >> "$LM_ESCANEO"
    brew list --cask 2>/dev/null | tr -cd 'a-z0-9\n' > "$LM_TMP/casks.txt"
  fi
  : > "$LM_TMP/casks.txt.ok"; [ -f "$LM_TMP/casks.txt" ] || : > "$LM_TMP/casks.txt"
  # --- App Store y apps con actualizador propio (Sparkle). Solo consulta versiones; no descarga nada.
  cc=$(defaults read NSGlobalDomain AppleLocale 2>/dev/null | sed -E 's/^[a-z]+_([A-Z]{2}).*/\1/' | tr 'A-Z' 'a-z'); case "$cc" in [a-z][a-z]) ;; *) cc=us;; esac
  mkdir -p "$LM_TMP/upd"; i=0; : > "$LM_TMP/upd/lista.tsv"
  local ntot
  for a in /Applications/*.app /Applications/*/*.app "$H/Applications/"*.app; do
    [ -f "$a/Contents/Info.plist" ] || continue
    case "$a" in *"/Utilities/"*) continue;; esac
    n=${a##*/}; n=${n%.app}
    grep -qx "$(printf '%s' "$n" | tr 'A-Z' 'a-z' | tr -cd 'a-z0-9')" "$LM_TMP/casks.txt" && continue   # la maneja Homebrew
    b=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$a/Contents/Info.plist" 2>/dev/null)
    case "$b" in com.apple.*|"") continue;; esac
    v=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$a/Contents/Info.plist" 2>/dev/null)
    bv=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$a/Contents/Info.plist" 2>/dev/null)
    i=$((i+1))
    case "$b" in *[!A-Za-z0-9.-]*) continue;; esac   # id raro: no se consulta
    if [ -d "$a/Contents/_MASReceipt" ]; then
      printf 'mas\t%s\t%s\t%s\t%s\t%s\n' "$i" "$n" "$v" "$b" "$a" >> "$LM_TMP/upd/lista.tsv"
      curl -fsS -m 8 --proto '=https' "https://itunes.apple.com/lookup?bundleId=$b&country=$cc" -o "$LM_TMP/upd/$i.json" 2>/dev/null &
    else
      u=$(/usr/libexec/PlistBuddy -c 'Print :SUFeedURL' "$a/Contents/Info.plist" 2>/dev/null)
      case "$u" in
        https://*) printf 'sparkle\t%s\t%s\t%s\t%s\t%s\n' "$i" "$n" "$v" "$bv" "$a" >> "$LM_TMP/upd/lista.tsv"
                   curl -fsSL -m 8 --max-filesize 5000000 --proto '=https' --proto-redir '=https' "$u" -o "$LM_TMP/upd/$i.xml" 2>/dev/null &;;
        *) if [ -n "$(/usr/libexec/PlistBuddy -c 'Print :KSProductID' "$a/Contents/Info.plist" 2>/dev/null)" ] || [ -e "$a/Contents/Frameworks/Squirrel.framework" ] || [ -f "$a/Contents/Resources/app-update.yml" ] || [ -d "/Library/Application Support/Microsoft/MAU2.0" -a "${b#com.microsoft.}" != "$b" ]; then
             printf 'sola\t%s\t%s\t%s\t%s\t%s\n' "$i" "$n" "$v" "$b" "$a" >> "$LM_TMP/upd/lista.tsv"
           fi;;
      esac
    fi
    [ $((i % 8)) -eq 0 ] && wait
  done
  wait; ntot=$i
  while IFS=$'\t' read -r tipo i n v b a; do
    case "$tipo" in
      mas)
        [ -s "$LM_TMP/upd/$i.json" ] || continue
        r=$(plutil -extract results.0.version raw -o - "$LM_TMP/upd/$i.json" 2>/dev/null) || continue
        u=$(plutil -extract results.0.trackId raw -o - "$LM_TMP/upd/$i.json" 2>/dev/null)
        f=$(plutil -extract results.0.minimumOsVersion raw -o - "$LM_TMP/upd/$i.json" 2>/dev/null)
        printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$n" "$v" "$r" "$u" "$f" "$os" | awk -F'\t' "$AWK_VCMP"'
          { if (vcmp($3,$2)>0 && vcmp($5,$6)<=0 && $4 ~ /^[0-9]+$/) { split($2,x,"."); split($3,y,".")
              if (x[1]+0 != y[1]+0) printf "U\tApp Store\t%s\t%s\t%s\tmas:%s\tREVISAR\tversión mayor nueva: puede cambiar cómo funciona o ser de pago; se actualiza desde la App Store\n", $1, $2, $3, $4
              else printf "U\tApp Store\t%s\t%s\t%s\tmas:%s\tRECOMENDADA\tse actualiza desde la App Store\n", $1, $2, $3, $4 } }' >> "$LM_ESCANEO";;
      sparkle)
        [ -s "$LM_TMP/upd/$i.xml" ] || continue
        tr '\n\r' '  ' < "$LM_TMP/upd/$i.xml" | awk -v N="$n" -v V="$v" -v B="$b" -v P="$a" -v OS="$os" "$AWK_VCMP"'
          function campo(s,k,  r){ if (match(s, "sparkle:" k "=\"[^\"]*\"")) { r=substr(s,RSTART,RLENGTH); sub(/^[^"]*"/,"",r); sub(/"$/,"",r); return r }
                                   if (match(s, "<sparkle:" k ">[^<]*<")) { r=substr(s,RSTART,RLENGTH); sub(/^[^>]*>/,"",r); sub(/<$/,"",r); gsub(/^ +| +$/,"",r); return r } return "" }
          { n=split($0, it, /<item[ >]/)
            for (j=2;j<=n;j++){ s=it[j]; sub(/<\/item>.*/,"",s)
              if (s ~ /<sparkle:channel>/) continue
              mi=campo(s,"minimumSystemVersion"); if (mi!="" && vcmp(mi,OS)>0) continue
              bv=campo(s,"version"); sv=campo(s,"shortVersionString"); if (sv=="") sv=bv
              if (bv=="" && sv=="") continue
              k=(bv!="") ? bv : sv
              if (mejor=="" || vcmp(k,mejor)>0) { mejor=k; mejorsv=sv } } }
          END{ if (mejor=="") exit
            nuevo=(B!="" && mejor ~ /^[0-9.]+$/ && B ~ /^[0-9.]+$/) ? vcmp(mejor,B)>0 : vcmp(mejorsv,V)>0
            split(V,x,"."); split(mejorsv,y,"."); cl=(x[1]+0 != y[1]+0) ? "REVISAR" : "RECOMENDADA"
            no=(cl=="REVISAR") ? "versión mayor nueva: puede cambiar cómo funciona o pedir pago · " : ""
            if (nuevo && mejorsv!=V) printf "U\tApp (actualizador propio)\t%s\t%s\t%s\tapp:%s\t%s\t%sse actualiza desde la propia app: menú de la app > Buscar actualizaciones\n", N, V, mejorsv, P, cl, no }' >> "$LM_ESCANEO";;
      sola) linea "D	$M	se_actualiza_sola	$n $v";;
    esac
  done < "$LM_TMP/upd/lista.tsv"
  dato $M apps_revisadas "$ntot apps de terceros (App Store, Homebrew y apps con actualizador propio)"
  command -v brew >/dev/null 2>&1 || dato $M homebrew "no instalado"
}

# ---------------------------------------------------------------- ejecutar
for m in $MODS; do
  t=$SECONDS
  progreso "$m…"
  case "$m" in
    salud|recursos|sistema|navegadores|instaladores|desarrollo|restos|grandes|mapa|rendimiento|proteccion|actualizaciones) "mod_$m";;
    *) progreso "  módulo desconocido: $m";;
  esac
  linea "D	escaneo	tiempo_$m	$((SECONDS - t)) s"
done
if [ "$CONDUP" = 1 ]; then
  progreso "duplicados…"
  LM_ESCANEO="$LM_ESCANEO" bash "$LM_SCRIPTS/duplicados.sh" --en "$LM_ESCANEO" >/dev/null
fi
linea "D	escaneo	duracion_s	$((SECONDS - INICIO))"
progreso "listo en $((SECONDS - INICIO)) s"
echo "ESCANEO=$LM_ESCANEO" >&3

if [ $SINRES = 1 ]; then
  :
elif [ $SEMANAL = 1 ]; then
  bash "$LM_SCRIPTS/resumen.sh" --notificar "$LM_ESCANEO" > "$LM_DIR/informes/semanal-$(date +%Y-%m-%d).md" 2>/dev/null
else
  echo >&3
  bash "$LM_SCRIPTS/resumen.sh" "$LM_ESCANEO"
fi
