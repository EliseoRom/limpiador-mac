#!/bin/bash
# limpiador-mac · LIMPIEZA. Ejecuta un plan que el usuario ya aprobó.
#
# Uso:  limpiar.sh --simular PLAN.tsv      → muestra qué haría, sin tocar nada
#       limpiar.sh PLAN.tsv                → lo hace y guarda el historial
#       sudo bash limpiar.sh --admin PLAN  → solo para los elementos que piden administrador
#
# Reglas que aplica este script aunque el plan diga otra cosa:
#   - Nunca toca rutas protegidas (iCloud, Llaveros, Mail, Mensajes, Fotos, ~/.ssh, Ollama, Docker.raw,
#     máquinas virtuales, Lightroom, Final Cut, Premiere…).
#   - Solo BORRA cachés, registros, temporales e instaladores; todo lo demás va a la Papelera.
#   - No toca la caché de un navegador abierto.
#   - Anota cada cosa (ruta, tamaño, fecha, destino) en ~/LimpiadorMac/historial/ para revisar o deshacer.

source "$(dirname "$0")/comun.sh"

SIMULAR=0; ADMIN=0; PLAN=""
for a in "$@"; do
  case "$a" in
    --simular) SIMULAR=1;; --admin) ADMIN=1;;
    -h|--help) sed -n '2,15p' "$0"; exit 0;;
    *) PLAN="$a";;
  esac
done
[ -f "$PLAN" ] || { echo "Falta el archivo del plan (lo crea plan.sh o desinstalar.sh --plan)." >&2; exit 1; }
if [ "$(id -u)" = 0 ] && [ $ADMIN = 0 ]; then echo "No ejecutes la limpieza normal con sudo. Para lo de administrador usa --admin." >&2; exit 1; fi

HIST="$LM_DIR/historial/$(sello)$([ $ADMIN = 1 ] && echo -admin).tsv"
ADMPLAN="$LM_DIR/planes/admin-$(sello).tsv"
ANTES=$(libre_kb)
TB=0; TP=0; NOK=0; NOM=0; NER=0; NADM=0

[ $SIMULAR = 0 ] && printf 'fecha\taccion\tkb\truta\tdestino\tnota\n' > "$HIST"
registra() { [ $SIMULAR = 0 ] && printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$(ahora)" "$1" "$2" "$3" "$4" "$5" >> "$HIST"; return 0; }
omite() { NOM=$((NOM+1)); printf '  ⏭  %s — %s\n' "$(corta "$1")" "$2"; registra OMITIDO 0 "$1" "" "$2"; }

a_papelera() { # ruta → imprime destino
  local p="$1" b dest
  b=${p##*/}
  if [ "$(stat -f %d "$p" 2>/dev/null)" = "$(stat -f %d "$H" 2>/dev/null)" ]; then
    dest="$H/.Trash/$b"
    if [ -e "$dest" ] || [ -L "$dest" ]; then dest="$H/.Trash/$b $(date +%H.%M.%S)-$RANDOM"; fi
    if mv "$p" "$dest" 2>/dev/null; then echo "$dest"; return 0; fi
  fi
  if [ -x /usr/bin/trash ] && /usr/bin/trash "$p" >/dev/null 2>&1 && [ ! -e "$p" ]; then echo "PAPELERA (usa Devolver en el Finder)"; return 0; fi
  if osascript -e 'on run argv' -e 'tell application "Finder" to delete (POSIX file (item 1 of argv))' -e 'end run' "$p" >/dev/null 2>&1 && [ ! -e "$p" ]; then
    echo "PAPELERA (usa Devolver en el Finder)"; return 0
  fi
  return 1
}

procesar() { # modo ruta
  local modo="$1" p="${2%/}" fp d kb nota="" nav dest
  case "$p" in /*) ;; *) omite "$p" "ruta no válida"; return;; esac
  case "$p" in *"/../"*|*"/./"*|*/..|*/.) omite "$p" "ruta con .. no permitida"; return;; esac
  if [ ! -e "$p" ] && [ ! -L "$p" ]; then omite "$p" "ya no existe"; return; fi
  d=$(cd "$(dirname "$p")" 2>/dev/null && pwd -P) || { omite "$p" "no se pudo resolver la carpeta"; return; }
  fp="$d/${p##*/}"
  if es_protegida "$p" || es_protegida "$fp"; then omite "$p" "protegida por las reglas de seguridad"; return; fi
  local why
  if ! why=$(permite_material "$p" "$3" "$4"); then omite "$p" "$why"; return; fi
  if ! why=$(permite_material "$fp" "$3" "$4"); then omite "$p" "$why"; return; fi
  if es_material "$p" || es_material "$fp"; then modo=PAPELERA; fi   # el material de trabajo nunca se borra directo
  if [ "$modo" = BORRAR ]; then
    if ! es_borrable "$p" || ! es_borrable "$fp"; then modo=PAPELERA; nota="va a la Papelera (solo cachés, registros e instaladores se borran directo)"; fi
  fi
  nav=$(navegador_abierto "$p")
  [ -n "$nav" ] && { omite "$p" "$nav está abierto: ciérralo y repite"; return; }
  if [ ! -w "$d" ] && [ "$(id -u)" != 0 ]; then
    NADM=$((NADM+1)); [ $SIMULAR = 0 ] && printf '%s\t%s\n' "$modo" "$p" >> "$ADMPLAN"
    omite "$p" "necesita permisos de administrador (ver al final)"; return
  fi
  kb=$(tamano_kb "$p" 120)
  # Servicio en segundo plano: se detiene antes de quitar su archivo
  if [ $SIMULAR = 0 ]; then
    case "$p" in
      */LaunchAgents/*.plist|*/LaunchDaemons/*.plist)
        local et; et=$(plutil -extract Label raw -o - "$p" 2>/dev/null)
        if [ -n "$et" ]; then
          case "$p" in */LaunchDaemons/*) [ "$(id -u)" = 0 ] && launchctl bootout "system/$et" 2>/dev/null;;
            /Library/LaunchAgents/*) launchctl bootout "gui/$(id -u ${SUDO_USER:-})/$et" 2>/dev/null;;
            *) launchctl bootout "gui/$(id -u)/$et" 2>/dev/null;; esac
        fi;;
    esac
  fi
  if [ $SIMULAR = 1 ]; then
    [ "$modo" = BORRAR ] && { TB=$((TB+kb)); printf '  🗑  borraría      %9s  %s\n' "$(humano "$kb")" "$(corta "$p")"; }
    [ "$modo" = PAPELERA ] && { TP=$((TP+kb)); printf '  ♻️  a la Papelera %9s  %s %s\n' "$(humano "$kb")" "$(corta "$p")" "${nota:+($nota)}"; }
    NOK=$((NOK+1)); return
  fi
  if [ "$modo" = BORRAR ]; then
    if [ -d "$p" ] && [ ! -L "$p" ]; then
      # Se vacía la carpeta pero se conserva: así la app (o macOS) no pierde la carpeta ni sus permisos
      find "$p" -mindepth 1 -maxdepth 1 -exec rm -rf {} + 2>"$LM_TMP/rm.err"
      [ -n "$(ls -A "$p" 2>/dev/null)" ] && q_resto=1 || q_resto=0
    else
      rm -f "$p" 2>"$LM_TMP/rm.err"; [ -e "$p" ] && q_resto=1 || q_resto=0
    fi
    if [ $q_resto = 1 ]; then
      local q; q=$(tamano_kb "$p" 30); kb=$((kb-q)); [ $kb -lt 0 ] && kb=0
      NER=$((NER+1)); registra BORRADO_PARCIAL "$kb" "$p" "" "algunos archivos estaban en uso o protegidos"
      printf '  ⚠️  borrado parcial %9s  %s (archivos en uso)\n' "$(humano "$kb")" "$(corta "$p")"
    else
      registra BORRADO "$kb" "$p" "" "$nota"; printf '  🗑  borrado       %9s  %s\n' "$(humano "$kb")" "$(corta "$p")"
    fi
    TB=$((TB+kb)); NOK=$((NOK+1))
  else
    if dest=$(a_papelera "$p"); then
      registra PAPELERA "$kb" "$p" "$dest" "$nota"; TP=$((TP+kb)); NOK=$((NOK+1))
      printf '  ♻️  a la Papelera %9s  %s\n' "$(humano "$kb")" "$(corta "$p")"
    else
      NER=$((NER+1)); registra ERROR 0 "$p" "" "no se pudo mover a la Papelera"; printf '  ❌ no se pudo mover a la Papelera: %s\n' "$(corta "$p")"
    fi
  fi
}

accion() { # id
  local id="${1#ACCION:}" a d cmd
  case "$id" in
    brew-cleanup)       cmd="brew cleanup --prune=all";        command -v brew >/dev/null || { omite "$1" "Homebrew no está instalado"; return; };;
    npm-cache)          cmd="npm cache clean --force";          command -v npm  >/dev/null || { omite "$1" "npm no está instalado"; return; };;
    pnpm-prune)         cmd="pnpm store prune";                 command -v pnpm >/dev/null || { omite "$1" "pnpm no está instalado"; return; };;
    simuladores)        cmd="xcrun simctl delete unavailable";  xcode-select -p >/dev/null 2>&1 || { omite "$1" "no hay herramientas de Xcode"; return; };;
    docker-prune)       cmd="docker system prune -f";           con_limite 10 docker info >/dev/null 2>&1 || { omite "$1" "Docker está apagado"; return; };;
    vaciar-papelera)    cmd="osascript -e 'tell application \"Finder\" to empty trash'";;
    *) omite "$1" "acción desconocida (solo se permiten las acciones de la lista)"; return;;
  esac
  if [ $SIMULAR = 1 ]; then printf '  ▶️  ejecutaría: %s\n' "$cmd"; NOK=$((NOK+1)); return; fi
  a=$(libre_kb)
  case "$id" in
    vaciar-papelera) osascript -e 'tell application "Finder" to empty trash' >/dev/null 2>"$LM_TMP/acc.err" </dev/null;;
    *) $cmd >"$LM_TMP/acc.out" 2>"$LM_TMP/acc.err" </dev/null;;
  esac
  local rc=$?
  d=$(( $(libre_kb) - a )); [ $d -lt 0 ] && d=0
  if [ $rc = 0 ]; then
    registra ACCION "$d" "$1" "" "$cmd"; TB=$((TB+d)); NOK=$((NOK+1)); printf '  ▶️  %s → liberó %s\n' "$cmd" "$(humano "$d")"
  else
    NER=$((NER+1)); registra ERROR 0 "$1" "" "$cmd falló: $(head -c 200 "$LM_TMP/acc.err" | tr '\n\t' '  ')"
    printf '  ❌ %s falló: %s\n' "$cmd" "$(head -c 200 "$LM_TMP/acc.err")"
  fi
}

[ $SIMULAR = 1 ] && echo "SIMULACIÓN: no se toca nada." || echo "Limpiando según $(corta "$PLAN")…"
while IFS=$'\t' read -r -u 4 modo ruta _kb _clase modulo motivo; do
  case "$modo" in ""|\#*) continue;; esac
  case "$modo" in
    ACCION) accion "$ruta";;
    BORRAR|PAPELERA) procesar "$modo" "$ruta" "$modulo" "$motivo";;
    *) omite "$ruta" "modo desconocido: $modo";;
  esac
done 4< "$PLAN"

DESPUES=$(libre_kb)
echo
if [ $SIMULAR = 1 ]; then
  echo "Se borrarían $(humano $TB) y irían a la Papelera $(humano $TP) · $NOK elementos · $NOM omitidos."
else
  echo "## Resultado"
  echo "- Borrado: $(humano $TB) · A la Papelera: $(humano $TP) · Hechos: $NOK · Omitidos: $NOM · Errores: $NER"
  echo "- Espacio libre: antes $(humano "$ANTES") → ahora $(humano "$DESPUES") (**$( [ $DESPUES -ge $ANTES ] && echo +)$(humano $((DESPUES-ANTES)))**)"
  [ $TP -gt 0 ] && echo "- Lo enviado a la Papelera ($(humano $TP)) se libera cuando la vacíes; hasta entonces se puede devolver (deshacer.sh)."
  if tmutil listlocalsnapshots / 2>/dev/null | grep -q com.apple; then
    echo "- macOS guarda instantáneas locales de Time Machine: parte del espacio aparece libre recién cuando caducan (horas) o al pedir espacio."
  fi
  echo "- Historial: $(corta "$HIST")"
  # Datos para el panel final (gráficos de antes/después y lo liberado por módulo)
  FJ="${HIST%.tsv}.json"
  awk -F'\t' -v PLAN="$PLAN" -v A="$ANTES" -v DS="$DESPUES" -v T="$(total_kb)" -v TB="$TB" -v TP="$TP" -v NOK="$NOK" -v NOM="$NOM" -v NER="$NER" -v F="$(ahora)" '
    function gb(k){ return sprintf("%.2f", k/1048576) }
    BEGIN{ while ((getline l < PLAN) > 0) { if (l ~ /^#/) continue; split(l,f,"\t"); mo[f[2]]=f[5] }
      NOMB["sistema"]="Basura del sistema"; NOMB["navegadores"]="Navegadores"; NOMB["instaladores"]="Instaladores"; NOMB["desarrollo"]="Desarrollo"
      NOMB["restos"]="Restos de apps"; NOMB["duplicados"]="Duplicados"; NOMB["grandes"]="Grandes y viejos"; NOMB["desinstalar"]="Desinstalación" }
    NR>1 && ($2 ~ /^(BORRADO|PAPELERA|ACCION)/) { m=($4 in mo) ? mo[$4] : "otros"; k[m]+=$3; if (!(m in vis)) { vis[m]=1; ord[++n]=m } }
    END{ printf "{\"fecha\":\"%s\",\"disco_total_gb\":%s,\"libre_antes_gb\":%s,\"libre_despues_gb\":%s,\"borrado_gb\":%s,\"papelera_gb\":%s,\"hechos\":%d,\"omitidos\":%d,\"errores\":%d,\"por_modulo\":[", F, gb(T), gb(A), gb(DS), gb(TB), gb(TP), NOK, NOM, NER
      for (i=1;i<=n;i++) printf "%s{\"id\":\"%s\",\"nombre\":\"%s\",\"gb\":%s}", (i>1?",":""), ord[i], (ord[i] in NOMB ? NOMB[ord[i]] : ord[i]), gb(k[ord[i]])
      print "]}" }' "$HIST" > "$FJ"
  echo "FINAL_JSON=$FJ"
  [ "$(id -u)" = 0 ] && [ -n "$SUDO_USER" ] && chown "$SUDO_USER" "$HIST" "$FJ" 2>/dev/null
fi
if [ $NADM -gt 0 ] && [ $SIMULAR = 1 ]; then
  echo "$NADM elemento(s) necesitarán permisos de administrador (se explican al limpiar)."
elif [ $NADM -gt 0 ]; then
  echo
  echo "$NADM elemento(s) necesitan permisos de administrador. Si el usuario quiere, que ejecute él mismo en la app Terminal:"
  echo "    sudo bash \"$LM_SCRIPTS/limpiar.sh\" --admin \"$ADMPLAN\""
fi
