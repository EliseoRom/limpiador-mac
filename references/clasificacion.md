# Qué revisa cada módulo y cómo se clasifica

Úsalo cuando el usuario pregunte "¿qué es esto?" o "¿por qué esto es seguro?". Las reglas reales están en el código (`scripts/escanear.sh` para clasificar, `scripts/comun.sh` para proteger y decidir qué se borra); esto las resume.

## Clases
- **SEGURO**: se borra sin riesgo; la app o macOS lo vuelve a crear, o se vuelve a descargar solo.
- **REVISAR**: probablemente se puede quitar, pero depende del usuario (puede tardar en regenerarse, puede ser de una app que vuelva a instalar, o es un archivo personal).
- **MANTENER**: datos importantes o material de trabajo. Solo se informa; `plan.sh` nunca lo incluye.

## Módulos

| Módulo | Qué mira | Clase | Qué pasa al limpiar |
|---|---|---|---|
| salud | Versión de macOS, RAM, batería, SMART del disco, temperatura, Time Machine, instantáneas locales | — | Solo informa |
| sistema | `~/Library/Caches` (sin los de navegadores y desarrollo) | SEGURO; las de macOS (`com.apple.*`) REVISAR | Se vacían las carpetas |
| sistema | `/Library/Caches`, `/Library/Logs` | SEGURO o REVISAR | Necesitan administrador |
| sistema | `~/Library/Logs`, informes de fallos (DiagnosticReports) | SEGURO | Se borran |
| sistema | Temporales de más de 7 días (`/var/folders/…/T`) | SEGURO | Se borran |
| sistema | Papelera | REVISAR | Vaciarla es definitivo |
| navegadores | Caché de páginas, de código y de gráficos de Safari, Chrome, Brave, Edge, Arc, Opera, Vivaldi y Firefox | SEGURO | Se vacían; nunca con el navegador abierto |
| navegadores | Datos sin conexión de sitios (Service Worker CacheStorage) | REVISAR | Algunos sitios cargan más lento la próxima vez |
| navegadores | Historial, cookies, contraseñas | — | Nunca; solo desde el navegador si el usuario lo pide |
| instaladores | `.dmg`, `.pkg`, `.xip` en Descargas de una app ya instalada | SEGURO | Se borran |
| instaladores | Instaladores de apps que no están instaladas | REVISAR | Se borran si el usuario quiere |
| instaladores | `.zip` cuyo nombre coincide con una app instalada | REVISAR | Van a la Papelera. Los demás `.zip` no se listan nunca |
| desarrollo | Cachés de npm, Yarn, pip, uv, CocoaPods, Go, Gradle, Bun, JetBrains, VS Code, Cursor, Windsurf; Xcode DerivedData; caché de simuladores | SEGURO | Se vacían; se regeneran al compilar o instalar |
| desarrollo | Homebrew (`brew cleanup --prune=all`) | SEGURO | Se ejecuta el comando de Homebrew |
| desarrollo | pnpm (`pnpm store prune`), Docker (`docker system prune -f`, sin volúmenes), Rust, Maven, conda, Hugging Face, PyTorch, Playwright, Puppeteer, DeviceSupport de iOS | REVISAR | Se vuelven a descargar si se usan |
| desarrollo | Archivos de Xcode (Archives), simuladores, modelos de Ollama y LM Studio, Docker.raw | MANTENER | Nunca |
| restos | Carpetas de Application Support, preferencias y contenedores de apps que ya no están, sin uso hace más de 90 días; servicios en segundo plano cuyo programa ya no existe | REVISAR (ventanas guardadas: SEGURO) | Van a la Papelera |
| duplicados | Archivos iguales por tamaño y huella SHA-256 en Descargas, Escritorio y Documentos (sin proyectos de código, node_modules ni bibliotecas) | REVISAR | Las copias van a la Papelera; se conserva el original (sin "(1)" ni "copia", el nombre más corto) |
| grandes | Archivos de más de 500 MB, o de más de 100 MB sin tocar en un año | Fotos, videos, proyectos, discos virtuales: MANTENER. Lo demás: REVISAR, y solo lo decide el usuario | Van a la Papelera |
| mapa | Carpetas que más ocupan en la carpeta personal, `~/Library`, Aplicaciones y swap | — | Solo informa |
| rendimiento | Carga, presión de memoria, swap, memoria comprimida, procesos con más CPU y RAM, ítems de inicio, servicios en segundo plano | — | Solo informa |
| recursos | CPU (uso, núcleos, carga), RAM por tipo (apps, sistema, comprimida, caché, libre), presión de memoria, swap, apps que más consumen (RAM, CPU, energía), temperaturas del chip, SSD y batería, presión térmica, salud y ciclos de batería, días sin reiniciar, apps abiertas | — | Solo informa |
| proteccion | SIP, Gatekeeper, FileVault, firewall, XProtect, firma de cada app, perfiles de configuración, MDM, extensiones de navegador, permisos sensibles, procesos con red, puertos abiertos | — | Solo informa |
| actualizaciones | macOS (softwareupdate), Homebrew (programas y apps), App Store (consulta de versión a Apple) y apps con actualizador propio (Sparkle) | — | Solo informa; actualizar.sh instala solo lo que el usuario elige |

## Nunca, aunque lo pida un plan
iCloud Drive, Llaveros, Mail, Mensajes, fototeca, Lightroom, Capture One, Final Cut, Premiere, DaVinci, Logic, `~/.ssh`, `~/.gnupg`, modelos de Ollama y LM Studio, Docker.raw, máquinas virtuales (Parallels, VMware, UTM, VirtualBox), respaldos de iPhone (MobileSync), gestores de contraseñas, Calendario, Contactos, Notas, el sistema (`/System`, `/usr`, `/bin`), `/opt`, discos externos (`/Volumes`), otras cuentas del Mac y las carpetas principales en sí (Documentos, Escritorio, Descargas, Películas, Imágenes, Música).

Los respaldos de iPhone y la fototeca pueden ocupar muchísimo. Si el usuario quiere reducirlos, explícale cómo hacerlo desde el Finder (dispositivo → Gestionar respaldos) o desde Fotos, nunca borrando archivos.
