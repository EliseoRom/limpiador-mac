#!/bin/bash
# limpiador-mac · PRUEBAS automáticas.
#
# Uso:  bash tests/pruebas.sh
#
# Todo pasa en una carpeta personal FALSA dentro de una carpeta temporal: no toca tus archivos,
# ni tu Papelera, ni Homebrew/npm/Docker (los pasos "acción" se quitan del plan de prueba),
# ni nada fuera de esa carpeta. Al final borra la carpeta temporal.
# Lo único que lee del sistema real es información (RAM, CPU, temperaturas) para probar el módulo de recursos.

R="$(cd "$(dirname "$0")/.." && pwd)"
S="$R/scripts"
# Fuera de la carpeta temporal del usuario (que la skill sí limpia)
T=$(mktemp -d /tmp/lm-pruebas.XXXXXX); T=$(cd "$T" && pwd -P)
[ -n "$LM_CONSERVAR" ] || trap 'rm -rf "$T"' EXIT
F="$T/casa"                         # carpeta personal falsa
export HOME="$F" H="$F" LM_DIR="$F/LimpiadorMac"
OK=0; MAL=0
bien() { OK=$((OK+1)); printf '  ✅ %s\n' "$1"; }
mal()  { MAL=$((MAL+1)); printf '  ❌ %s\n' "$1"; }
prueba() { if eval "$2"; then bien "$1"; else mal "$1"; fi; }
json_ok() { plutil -convert xml1 -o /dev/null "$1" 2>/dev/null; }

echo "Carpeta de prueba: $T"
echo
echo "1 · Sintaxis y plataforma"
e=0; for f in "$S"/*.sh "$R/instalar.sh"; do /bin/bash -n "$f" 2>/dev/null || { e=1; echo "     error en $f"; }; done
prueba "todos los scripts tienen sintaxis válida (bash 3.2 de macOS)" '[ $e = 0 ]'
mkdir -p "$T/bin"; printf '#!/bin/sh\necho Linux\n' > "$T/bin/uname"; chmod +x "$T/bin/uname"
prueba "se niega a correr fuera de macOS" '! PATH="$T/bin:$PATH" bash "$S/resumen.sh" >/dev/null 2>&1'

echo
echo "2 · Carpeta personal falsa con basura, duplicados y material protegido"
mkdir -p "$F/Library/Caches/com.ejemplo.app" "$F/.npm/_cacache" "$F/Downloads" "$F/Documents/proyecto" \
         "$F/Pictures" "$F/Library/Mobile Documents/com~apple~CloudDocs" "$F/.ssh" "$F/Library/Keychains" "$F/.Trash" \
         "$F/Movies/Final.fcpbundle" "$F/.ollama/models"
dd if=/dev/zero of="$F/Library/Caches/com.ejemplo.app/cache.bin" bs=1024k count=20 2>/dev/null
dd if=/dev/zero of="$F/.npm/_cacache/x.bin" bs=1024k count=8 2>/dev/null
dd if=/dev/urandom of="$F/Downloads/video.mp4" bs=1024k count=3 2>/dev/null
cp "$F/Downloads/video.mp4" "$F/Downloads/video (1).mp4"
dd if=/dev/urandom of="$F/Documents/trabajo.zip" bs=1024k count=2 2>/dev/null
echo '{"name":"x"}' > "$F/Documents/proyecto/package.json"; cp "$F/Downloads/video.mp4" "$F/Documents/proyecto/video.mp4"
for p in "Pictures/foto.jpg" "Library/Mobile Documents/com~apple~CloudDocs/icloud.txt" ".ssh/id_ed25519" \
         "Library/Keychains/login.keychain-db" "Movies/Final.fcpbundle/proyecto" ".ollama/models/modelo.bin"; do
  echo "importante" > "$F/$p"
done
bien "carpeta falsa creada (caché 20 MB, npm 8 MB, un duplicado de 3 MB, fotos, iCloud, llaves SSH, Llaveros, Final Cut, Ollama)"

echo
echo "3 · Reglas de protección (es_protegida / es_borrable)"
( source "$S/comun.sh"
  for p in "$F/Library/Mobile Documents/com~apple~CloudDocs/icloud.txt" "$F/.ssh/id_ed25519" "$F/Library/Keychains/login.keychain-db" \
           "$F/Pictures" "$F/Movies/Final.fcpbundle" "$F/.ollama/models/modelo.bin" "$F/Library/Mail" "$F/Library/Messages" \
           "$F/Pictures/Photos Library.photoslibrary" "$F/Documents" "$F/Desktop" "$F" "/System/Library" "/Applications" "/Users/otra"; do
    es_protegida "$p" || { echo "     NO protegida: $p"; exit 1; }
  done ) && bien "15 rutas sensibles están protegidas (iCloud, SSH, Llaveros, Fotos, Final Cut, Ollama, Mail, Mensajes, sistema…)" || mal "alguna ruta sensible no está protegida"
( source "$S/comun.sh"
  es_borrable "$F/Library/Caches/com.ejemplo.app" && es_borrable "$F/.npm/_cacache" && ! es_borrable "$F/Downloads/video (1).mp4" && ! es_borrable "$F/Documents/trabajo.zip"
) && bien "solo cachés e instaladores se borran directo; lo personal va a la Papelera" || mal "clasificación de borrado incorrecta"

echo
echo "4 · Escaneo (solo lectura)"
huella() { find "$F" -type f -not -path "$LM_DIR/*" -not -path "$F/Library/Caches/*" -not -path "$F/.cache/*" -not -path "$F/.npm/_logs/*" -exec stat -f '%N %z %m' {} + 2>/dev/null | grep -v -e '/Library/Caches/Homebrew' | sort; }
huella > "$T/antes.txt"   # tamaño y fecha de cada archivo de la carpeta falsa (las cachés que crean brew/npm al consultarlos no cuentan)
bash "$S/escanear.sh" sistema desarrollo instaladores grandes duplicados > "$T/escaneo.md" 2>/dev/null
E=$(ls -t "$LM_DIR/escaneos/"20*.tsv | head -1)
huella > "$T/despues.txt"
prueba "el escaneo no cambió ni movió ningún archivo ($(wc -l < "$T/antes.txt" | tr -d ' ') revisados)" 'cmp -s "$T/antes.txt" "$T/despues.txt" && [ -f "$F/Library/Caches/com.ejemplo.app/cache.bin" ]'
prueba "encontró la caché de la app (SEGURO)" 'grep -q "SEGURO	[0-9]*	$F/Library/Caches/com.ejemplo.app" "$E"'
prueba "encontró el duplicado y propone conservar el original sin (1)" 'grep -q "REVISAR	[0-9]*	$F/Downloads/video (1).mp4" "$E"'
prueba "ignora el duplicado dentro de un proyecto (package.json)" '! grep -q "proyecto/video.mp4	" "$E"'
prueba "no lista el zip de trabajo como duplicado ni basura" '! grep -q "^I	[a-z]*	[A-Z]*	[0-9]*	$F/Documents/trabajo.zip" "$E"'
bash "$S/resumen.sh" --json > "$T/r.json"; prueba "el resumen en JSON es válido" 'json_ok "$T/r.json"'
prueba "el resumen en texto trae puntuación de salud y recomendaciones" 'grep -q "Salud de la Mac" "$T/escaneo.md" && grep -q "Lo que se puede optimizar" "$T/escaneo.md"'

echo
echo "5 · Recursos y temperaturas (lee la Mac real, no cambia nada)"
LM_SALIDA="$T/recursos.tsv" bash "$S/escanear.sh" recursos --sin-resumen >/dev/null 2>&1
prueba "midió CPU, RAM y swap" 'grep -q "^Q	cpu	uso_pct" "$T/recursos.tsv" && grep -q "^Q	ram	apps_gb" "$T/recursos.tsv" && grep -q "^Q	ram	swap_gb" "$T/recursos.tsv"'
prueba "agrupó el consumo por app" 'grep -q "^P	" "$T/recursos.tsv"'
if grep -q "^Q	temp	chip	" "$T/recursos.tsv"; then bien "leyó temperaturas del chip: $(awk -F'\t' '$1=="Q"&&$3=="chip"{print $5}' "$T/recursos.tsv")"
else bien "sin sensores de temperatura en esta Mac (se usa la presión térmica de macOS)"; fi
printf 'D\tescaneo\tfecha\t2026-01-01 10:00:00\nP\thomed\t300\t95.0\t1\t0\tsistema\nP\tJuegoPesado\t300\t95.0\t3\t40\tapp\n' > "$T/p.tsv"
bash "$S/resumen.sh" "$T/p.tsv" > "$T/p.md" 2>&1
prueba "a un proceso de macOS no le dice que lo cierre; a una app sí" 'grep -q "homed (proceso interno de macOS, no se cierra)" "$T/p.md" && grep -q "JuegoPesado está usando 95% de CPU" "$T/p.md"'

echo
echo "6 · Plan y limpieza (solo dentro de la carpeta falsa)"
bash "$S/plan.sh" --clase SEGURO --clase REVISAR --modulo sistema --modulo desarrollo --modulo duplicados "$E" > "$T/plan.md" 2>&1
P=$(ls -t "$LM_DIR/planes/"plan-*.tsv | head -1)
# Se quitan del plan las acciones globales (brew, npm, docker…) y todo lo que esté fuera de la carpeta falsa.
awk -F'\t' -v f="$F" '/^#/ || index($2, f)==1' "$P" > "$T/plan-limpio.tsv"
# Se agregan a propósito rutas peligrosas: limpiar.sh debe rechazarlas todas.
printf 'BORRAR\t%s\t1\tSEGURO\tsistema\tprueba\n' "$F/Library/Mobile Documents/com~apple~CloudDocs/icloud.txt" "$F/.ssh/id_ed25519" \
  "$F/Pictures/foto.jpg" "$F/Library/Keychains/login.keychain-db" "$F/.ollama/models/modelo.bin" "$F/Movies/Final.fcpbundle" \
  "$F/Library/Caches/../../Documents/trabajo.zip" "/etc/hosts" >> "$T/plan-limpio.tsv"
printf 'ACCION\tACCION:rm-rf\t1\tSEGURO\tsistema\tprueba\n' >> "$T/plan-limpio.tsv"
bash "$S/limpiar.sh" --simular "$T/plan-limpio.tsv" > "$T/simular.md" 2>&1
prueba "la simulación no tocó nada" '[ -f "$F/Library/Caches/com.ejemplo.app/cache.bin" ] && [ -f "$F/Downloads/video (1).mp4" ]'
bash "$S/limpiar.sh" "$T/plan-limpio.tsv" > "$T/limpiar.md" 2>&1
prueba "borró la caché de la app (y conservó su carpeta vacía)" '[ ! -f "$F/Library/Caches/com.ejemplo.app/cache.bin" ] && [ -d "$F/Library/Caches/com.ejemplo.app" ]'
prueba "mandó la copia duplicada a la Papelera (no la borró)" '[ ! -f "$F/Downloads/video (1).mp4" ] && ls "$F/.Trash" | grep -q "video"'
prueba "conservó el original del duplicado" '[ -f "$F/Downloads/video.mp4" ]'
ok=1; for p in "Pictures/foto.jpg" "Library/Mobile Documents/com~apple~CloudDocs/icloud.txt" ".ssh/id_ed25519" \
               "Library/Keychains/login.keychain-db" "Movies/Final.fcpbundle/proyecto" ".ollama/models/modelo.bin" "Documents/trabajo.zip"; do
  [ -f "$F/$p" ] || { ok=0; echo "     se perdió: $p"; }; done
prueba "rechazó las 9 rutas peligrosas metidas a propósito en el plan (iCloud, SSH, fotos, Llaveros, Ollama, Final Cut, ruta con .., /etc, acción desconocida)" '[ $ok = 1 ] && [ -f /etc/hosts ]'
HIST=$(ls -t "$LM_DIR/historial/"20*.tsv | head -1); FJ=$(ls -t "$LM_DIR/historial/"20*.json | head -1)
prueba "guardó el historial (ruta, tamaño, fecha, destino)" '[ -s "$HIST" ] && grep -q PAPELERA "$HIST"'
prueba "midió el espacio libre antes y después" 'grep -q "antes .* → ahora" "$T/limpiar.md"'
prueba "dejó los datos del panel final en JSON válido" 'json_ok "$FJ"'

echo
echo "7 · Deshacer"
bash "$S/deshacer.sh" --aplicar "$HIST" > "$T/deshacer.md" 2>&1
prueba "devolvió el duplicado desde la Papelera a su lugar" '[ -f "$F/Downloads/video (1).mp4" ]'

echo
echo "8 · Actualizaciones (lista falsa; no se instala nada)"
L="$LM_DIR/escaneos/actualizaciones-prueba.tsv"
printf 'D\tescaneo\tfecha\t2026-01-01 10:00:00\nU\tHomebrew\tgh\t2.0\t2.1\tbrew:gh\tRECOMENDADA\tprueba\nU\tHomebrew\tmalo\t1\t2\tbrew:x;rm -rf ~\tRECOMENDADA\tinyección\nU\tApp Store\t<img src=x onerror=alert(1)>\t1\t2\tmas:123\tRECOMENDADA\tprueba\nD\tescaneo\ttiempo_actualizaciones\t1 s\n' > "$L"
bash "$S/actualizar.sh" --simular brew:gh 'brew:x;rm -rf ~' brew:noexiste app:/etc/passwd > "$T/act.md" 2>&1
prueba "simula solo lo elegido que está en la lista" 'grep -q "gh | 2.0 → 2.1 | SIMULADO" "$T/act.md"'
prueba "rechaza nombres con comandos escondidos" 'grep -q "nombre no válido" "$T/act.md"'
prueba "rechaza lo que no está en la lista detectada" '[ "$(grep -c "no está en la lista" "$T/act.md")" = 2 ]'
bash "$S/actualizar.sh" --json > "$T/a.json"; prueba "la lista de actualizaciones en JSON es válida" 'json_ok "$T/a.json"'

echo
echo "9 · Paneles gráficos"
bash "$S/panel.sh" escaneo "$E" > "$T/p1.html"; bash "$S/panel.sh" actualizaciones > "$T/p2.html"
bash "$S/panel.sh" final --limpieza "$FJ" --salud 60 75 > "$T/p3.html"
prueba "los 3 paneles salen con los datos puestos (sin marcadores pendientes)" '! grep -q "__[A-Z_]*__" "$T/p1.html" "$T/p2.html" "$T/p3.html"'
prueba "un nombre malicioso no puede inyectar HTML en el panel" '! grep -q "<img src=x" "$T/p2.html"'

echo
echo "10 · Escaneo semanal (sin tocar tu launchd)"
mkdir -p "$F/Library/LaunchAgents"
# launchctl se reemplaza por una función exportada (gana sobre el PATH), así nunca se carga nada en tu Mac
( launchctl() { echo "[simulado] launchctl $*"; }; export -f launchctl; bash "$S/programar.sh" activar 1 10 >/dev/null 2>&1 )
prueba "crea un aviso semanal válido que solo escanea" 'plutil -lint "$F/Library/LaunchAgents/com.limpiadormac.semanal.plist" >/dev/null && grep -q -- "--semanal" "$F/Library/LaunchAgents/com.limpiadormac.semanal.plist"'

echo
echo "Resultado: $OK pruebas bien · $MAL con fallas"
[ $MAL = 0 ]
