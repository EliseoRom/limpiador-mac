# limpiador-mac

Una skill de Claude Code que limpia, optimiza y revisa una Mac, como CCleaner o CleanMyMac, pero gratis y transparente: **primero escanea sin tocar nada, te muestra una puntuación de salud, gráficos y la lista exacta de lo que se puede borrar o actualizar, y solo hace lo que tú apruebes**. Es solo para macOS.

## Instalar

En la Mac, abre la app Terminal y pega:

```bash
curl -fsSL https://raw.githubusercontent.com/EliseoRom/limpiador-mac/main/instalar.sh | bash
```

O, si tienes la carpeta descargada:

```bash
bash instalar.sh
```

Necesitas [Claude Code](https://claude.com/claude-code) (en la terminal o en la pestaña Code de la app de Claude). Después escribe **"limpia mi Mac"**.

## Qué hace

- **Basura**: cachés, registros, informes de fallos, temporales, Papelera.
- **Navegadores**: caché de Safari, Chrome, Brave, Firefox, Edge, Arc, Opera y Vivaldi (historial y cookies, solo si lo pides).
- **Instaladores** viejos de apps que ya tienes instaladas.
- **Desarrollo**: npm, Yarn, pnpm, pip, Homebrew, Xcode, simuladores, Docker, cachés de IA.
- **Restos** de apps desinstaladas y **desinstalador completo**.
- **Duplicados** por huella SHA-256 (no por nombre), **archivos grandes y viejos**, **mapa del disco**.
- **Recursos**: CPU, RAM por tipo (como el Monitor de Actividad), presión de memoria, swap, **apps que más consumen** (sumando sus procesos), energía, **temperaturas del chip, SSD y batería**, salud y ciclos de batería, días sin reiniciar.
- **Rendimiento**: ítems de inicio, servicios en segundo plano, **fugas de memoria medidas en el tiempo**.
- **Puntuación de salud (0–100)** y **recomendaciones ordenadas por impacto**: qué cerrar, cuándo reiniciar, cuándo apagar, carga de la batería, espacio libre.
- **Actualizaciones de apps**: macOS, Homebrew, App Store y apps con actualizador propio; **tú eliges cuáles instalar** con casillas.
- **Gráficos en el chat**: panel del escaneo, panel de actualizaciones y panel final con el antes y el después.
- **Protección**: apps sin firma, perfiles de configuración, extensiones, permisos de teclado y pantalla, puertos abiertos, SIP, Gatekeeper, FileVault.
- **Salud**: disco (SMART), Time Machine, instantáneas locales.

## Probarlo sin riesgo

```bash
bash tests/pruebas.sh
```

Corre más de 30 pruebas en una carpeta personal falsa (con cachés, duplicados, fotos, iCloud, llaves SSH y Llaveros de mentira): escanea, limpia, intenta borrar rutas peligrosas a propósito (y comprueba que las rechaza), deshace y revisa las actualizaciones y los paneles. No toca tus archivos.

## Por qué es más seguro

- Nunca borra sin mostrar antes cada archivo, su tamaño y el motivo.
- Nunca toca fotos, videos, proyectos, iCloud, Llaveros, Mail, Mensajes, Fotos, Lightroom, Final Cut, Premiere, `~/.ssh`, modelos de Ollama, Docker ni máquinas virtuales. Estas reglas están en el código, no solo en las instrucciones.
- Tus archivos personales van a la Papelera; solo cachés, registros e instaladores se borran directo.
- Guarda un historial de cada limpieza en `~/LimpiadorMac/historial/` y permite deshacer.
- Mide el espacio libre antes y después y te dice la diferencia real.
- El modo semanal solo escanea y avisa; nunca borra solo.
- Actualiza solo lo que marcas y solo con fuentes que verifican lo que instalan (Homebrew, App Store, Ajustes de macOS o la propia app). Nunca descarga instaladores por su cuenta ni usa `sudo`.
- No "libera RAM" a la fuerza ni promete milagros: explica qué consume y qué hacer.

## Desinstalar la skill

```bash
rm -rf ~/.claude/skills/limpiador-mac
```

Tus informes e historial quedan en `~/LimpiadorMac/` (bórralo si ya no los quieres). Si activaste el modo semanal, desactívalo antes con `bash ~/.claude/skills/limpiador-mac/scripts/programar.sh desactivar`.
