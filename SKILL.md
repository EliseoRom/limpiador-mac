---
name: limpiador-mac
description: Limpiador, optimizador y revisor de seguridad para macOS, gratis y transparente (como CCleaner o CleanMyMac, pero mostrando qué borra y por qué). Escanea sin tocar nada (basura, cachés, instaladores, cachés de desarrollo, restos de apps, duplicados, archivos grandes, mapa del disco), mide RAM, CPU, swap, temperaturas, batería y fugas de memoria, revisa seguridad y actualizaciones, da una puntuación de salud con recomendaciones (como cada cuánto reiniciar) y gráficos en el chat. Limpia solo lo aprobado, con Papelera, historial y deshacer; actualiza solo las apps que el usuario elige. Úsala siempre que el usuario diga que su Mac está llena, lenta, caliente o sin espacio, quiera limpiarla u optimizarla, ver su RAM o temperatura, actualizar apps, desinstalar una app del todo, buscar duplicados, revisar si tiene virus o procesos raros, o mencione CCleaner, CleanMyMac o "limpia mi Mac".
---

# Limpiador Mac

Un limpiador y optimizador para macOS que el usuario puede auditar: **todo lo que se borra o se actualiza se ve antes, con su tamaño o versión y su motivo**. Es solo para Mac: funciona con los scripts de `scripts/` (bash y herramientas que trae macOS, sin instalar nada) y siempre en dos fases:

1. **ESCANEAR**: solo lee y mide. No borra, no mueve, no cambia ajustes.
2. **LIMPIAR / ACTUALIZAR**: solo lo que el usuario aprobó, después de ver la lista exacta.

Lo que diferencia esta skill de CCleaner o CleanMyMac, y lo que el usuario debe notar: nada de "2 GB de basura" sin detalle; el material de trabajo (fotos, videos, proyectos) nunca se trata como basura; lo personal va a la Papelera y se puede devolver; queda un historial de todo.

## Reglas de seguridad

Los scripts ya aplican varias por su cuenta (ver "Qué hacen los scripts por sí solos"), pero tú eres la primera barrera. Estas reglas existen porque una limpieza que pierde una foto o un proyecto es peor que no limpiar nada:

1. **Nada se borra sin un "sí" a la lista exacta**: ruta, tamaño y motivo de cada elemento. Un "sí" vale para esa lista, no para la siguiente ni para "lo mismo de la otra vez".
2. **El material de trabajo no se toca**: fotos, videos, proyectos, documentos, zips de trabajo, bibliotecas de Fotos, Lightroom, Capture One, Final Cut o Premiere, y las carpetas Películas, Imágenes, Documentos y Escritorio. Ahí solo se buscan duplicados, que el usuario revisa uno por uno.
3. **Zonas prohibidas**: iCloud (`~/Library/Mobile Documents`), Llaveros, Mail, Mensajes, la fototeca, contraseñas, `~/.ssh`, modelos de Ollama, `Docker.raw`, máquinas virtuales, y los datos internos de apps (chats, historial) salvo permiso explícito para esa app concreta.
4. **Lo personal va a la Papelera** (duplicados, archivos grandes, restos de apps, la app que se desinstala). Solo cachés, registros, temporales e instaladores se borran directamente.
5. **Respaldo antes de algo grande**: si el plan pasa de 20 GB, o es un cambio del sistema, recomienda un respaldo de Time Machine antes de seguir (el escaneo dice si Time Machine está configurado y cuándo fue el último respaldo).
6. **Sin sudo salvo que haga falta**: explica por qué hace falta. Tú no puedes escribir la contraseña: el usuario ejecuta él mismo el comando `sudo` en la app Terminal.
7. **Historial siempre**: `limpiar.sh` anota ruta, tamaño, fecha y destino en `~/LimpiadorMac/historial/`.
8. **Si macOS bloquea una carpeta por privacidad, se anota y no se insiste.** No intentes rodear el bloqueo con otros comandos.
9. **Espacio libre antes y después**: `limpiar.sh` lo mide y lo informa; repórtalo tal cual, incluida la nota sobre instantáneas de Time Machine si aparece.
10. **Actualizaciones, una por una**: solo se instala lo que el usuario marcó, y solo desde fuentes que verifican lo que instalan (Homebrew, App Store, Ajustes de macOS o el actualizador de la propia app). Nunca descargues un instalador de internet ni ejecutes un script de una web para actualizar algo.

## Preparación

La skill está en la carpeta de este archivo; llámala `S` (normalmente `~/.claude/skills/limpiador-mac`). Todos los comandos son `bash "$S/scripts/<script>.sh" …`.

Antes del primer escaneo, en un mensaje corto:
- Di que primero se escanea sin borrar nada, que tarda unos 3–5 minutos y que cada comando le pedirá aprobación.
- Avisa que macOS puede preguntar si la terminal puede acceder a Descargas, Documentos o Escritorio, o controlar "System Events" (para leer los ítems de inicio). Puede aceptar o no; lo que no se permita se anota como "no revisado".
- Si quiere un escaneo completo (cachés de Safari, contenedores de apps, permisos de privacidad), necesita darle a su terminal **Acceso total al disco** en Ajustes del Sistema → Privacidad y seguridad → Acceso total al disco. Es opcional.

Si no es una Mac (`uname` distinto de `Darwin`), di que esta skill es solo para macOS (los scripts también se niegan a correr).

Las temperaturas se leen con un lector chico (`scripts/temperaturas.swift`) que se compila una sola vez en `~/LimpiadorMac/bin/` si la Mac tiene las herramientas de línea de comandos de Apple. Si no las tiene, no se instalan: el informe da igual la presión térmica de macOS y anota que faltan los sensores.

## Paso 1 · Escanear (solo lectura)

Agrupa el trabajo en pocos comandos para pedir pocas aprobaciones:

| Comando | Qué hace | Tiempo |
|---|---|---|
| `bash "$S/scripts/memoria.sh" 5` | Mide la RAM de cada proceso durante 5 min para detectar fugas. Lánzalo **en segundo plano** primero y sigue con lo demás | 5 min |
| `bash "$S/scripts/escanear.sh" todo duplicados` | Los 12 módulos de escaneo + duplicados (por tamaño y SHA-256 en Descargas, Escritorio y Documentos); al final imprime el resumen con puntuación de salud, estadísticas, recomendaciones y la comparación con el escaneo anterior | 3–8 min |
| `bash "$S/scripts/panel.sh" escaneo` | El panel gráfico del escaneo, ya con los datos puestos (ver Paso 2) | segundos |
| `bash "$S/scripts/resumen.sh"` | Vuelve a imprimir el resumen del último escaneo | segundos |
| `bash "$S/scripts/resumen.sh" --json` | Los mismos datos en JSON para el panel gráfico | segundos |
| `bash "$S/scripts/resumen.sh" --detalle MODULO` | Todos los elementos de un módulo, no solo los 5 más grandes | segundos |

Ajusta el alcance a lo que pidió el usuario, en vez de correr todo siempre:
- "Libera espacio" → `escanear.sh salud sistema navegadores instaladores desarrollo restos grandes mapa duplicados`.
- "Va lenta" o "se calienta" → `memoria.sh 5` en segundo plano + `escanear.sh salud recursos rendimiento proteccion actualizaciones`.
- "¿Cómo está mi RAM / temperatura / batería?" → `escanear.sh salud recursos` (unos 10 segundos).
- "Actualiza mis apps" → `actualizar.sh --buscar` y sigue en "Actualizaciones de apps".
- "¿Tengo virus o algo raro?" → `escanear.sh proteccion rendimiento actualizaciones`.
- "Revisa todo" o un primer uso sin más detalle → todo.

Módulos de `escanear.sh`: `salud recursos sistema navegadores instaladores desarrollo restos grandes mapa rendimiento proteccion actualizaciones`. Agrega `duplicados` para buscar duplicados en el mismo comando (o `duplicados.sh` solo, con `--min MB` y `--limite SEGUNDOS`, o carpetas concretas como argumento). Las fugas de memoria y el desinstalador van en scripts aparte porque tardan más o necesitan un dato del usuario.

No escanees el disco entero ni otras carpetas por tu cuenta: los scripts ya limitan la búsqueda y el tiempo de cada paso.

## Paso 2 · Informe

El resumen de `resumen.sh` ya trae las cifras, las tablas y las barras. Tu trabajo es convertirlo en un informe en español sencillo, sin jerga, con esta estructura:

1. **Resumen**: puntuación de salud (0–100) y estado (bueno / regular / malo), espacio recuperable (SEGURO + REVISAR), amenazas encontradas y actualizaciones pendientes. Explica la puntuación en una línea: qué le resta puntos. El script la calcula; corrígela si tu lectura de las alertas lo justifica (por ejemplo, una app sin firma que el usuario no reconoce sube el riesgo).
2. **Gráficos**:
   - Si tienes una herramienta para mostrar visualizaciones en el chat (por ejemplo `show_widget` de visualize; lee primero su `read_me` si lo pide), ejecuta `panel.sh escaneo` y pasa su salida **tal cual** a la herramienta. Trae el anillo de salud, tarjetas con cifras, la barra del disco, la RAM por tipo, medidores de CPU, swap, temperaturas y batería con semáforo, las apps que más consumen, las recomendaciones principales, las barras por módulo con porcentajes y casillas para elegir qué limpiar.
   - Si no la tienes, copia en tu respuesta los bloques de barras de texto del resumen (salud, disco, RAM y módulos). Las salidas de los comandos no siempre se ven en el chat: lo que el usuario debe ver tiene que estar en tu mensaje.
3. **Estadísticas en listas** (sección "Estadísticas de la Mac" del resumen): procesador, memoria RAM (apps, sistema, comprimida, caché, libre, presión, swap), apps que más consumen sumando sus procesos auxiliares, temperaturas (chip, SSD, batería, presión térmica), batería (salud, ciclos, carga), sistema (días sin reiniciar, procesos, apps abiertas, ítems de inicio, servicios), disco y actualizaciones. Usa listas con el semáforo 🟢🟡🔴 del resumen y una frase de qué significa cada cosa; `references/interpretar.md` dice qué valores son normales.
4. **Lo que se puede optimizar**: la lista de recomendaciones del resumen, ordenada por impacto (alta, media, baja), como lista de tareas. Incluye siempre los hábitos: reiniciar una vez por semana, cuándo apagar del todo, mantener 15–20% del disco libre.
5. **Una sección por módulo**, con tamaños en GB, los 5 elementos más grandes con su clasificación y una frase de qué son. Para seguridad, rendimiento y salud, explica cada hallazgo; `references/interpretar.md` dice cómo leer servicios en segundo plano, permisos, puertos, memoria, batería y disco.
6. **Lo que no se pudo revisar y por qué** (las líneas "No se pudo revisar"), con lo que el usuario puede hacer si quiere.
7. **Comparación con el escaneo anterior** cuando la haya: qué creció y qué ocupa más que la vez pasada.

Clasificación (está en cada elemento):
- **SEGURO**: se borra sin riesgo; las apps lo regeneran.
- **REVISAR**: probablemente se puede quitar, pero depende del usuario.
- **MANTENER**: datos importantes; solo se informa y nunca entra en un plan.
Los archivos grandes o viejos aparecen como REVISAR, pero el resumen los separa del "recuperable": solo el usuario puede decidir sobre ellos.

Guarda el informe completo (tu texto, no solo la salida del script) en `~/LimpiadorMac/informes/AAAA-MM-DD.txt`; si ya existe uno de hoy, agrega `-2`, `-3`… Dile al usuario dónde quedó.

Termina preguntando qué quiere limpiar, con tres opciones: **"Solo lo SEGURO"**, **"SEGURO + algo de REVISAR"** o **"Nada por ahora"**. Si tienes una herramienta de preguntas con opciones, úsala; para "algo de REVISAR", ofrece los grupos de REVISAR (por módulo, con su tamaño) en selección múltiple. Si hay actualizaciones pendientes, di cuántas y que después de la limpieza (o en lugar de ella) puede elegir cuáles instalar.

## Paso 3 · Plan y aprobación

Arma la lista exacta con `plan.sh`; no escribas el plan a mano:

```bash
bash "$S/scripts/plan.sh"                                       # solo lo SEGURO
bash "$S/scripts/plan.sh" --clase SEGURO --clase REVISAR --modulo restos --modulo duplicados
bash "$S/scripts/plan.sh" --ruta "~/Downloads/Zoom.pkg" --sin "~/Library/Caches/com.spotify.client"
```

`plan.sh` imprime cada elemento (tamaño, clase, qué le pasará: se borra / a la Papelera / se ejecuta, y motivo) y la ruta del plan (`PLAN=…`). Muéstrale al usuario la lista completa. Si es muy larga (más de unos 40 elementos), agrupa los elementos chicos por módulo en una tabla compacta, sin ocultar ninguno, e indica la ruta del plan para la lista entera.

Antes de pedir el "sí":
- Si el total pasa de 20 GB o incluye una desinstalación, recomienda un respaldo de Time Machine (regla 5).
- Si hay cachés de un navegador abierto, pide que lo cierre: `limpiar.sh` las salta si está abierto.
- Si el plan incluye `acción: vaciar-papelera`, recuerda que es definitivo, incluido lo que ya estaba en la Papelera.
- Puedes correr `limpiar.sh --simular PLAN` para mostrar exactamente qué haría.

Si el usuario cambia algo ("eso no", "agrega esto"), regenera el plan con `--sin`/`--ruta` y vuelve a mostrarlo.

## Paso 4 · Limpiar

Con el "sí" a esa lista: `bash "$S/scripts/limpiar.sh" PLAN`.

Reporta lo que imprime: cuánto se borró, cuánto fue a la Papelera, lo omitido y por qué, y el espacio libre antes → después. Explica que lo enviado a la Papelera se libera al vaciarla y hasta entonces se puede devolver. Guarda la ruta `FINAL_JSON=` para el panel final.

Si `limpiar.sh` dice que hay elementos que necesitan administrador, no uses sudo tú: explica qué son y por qué lo necesitan, y, si el usuario quiere, que ejecute él mismo en la app Terminal el comando `sudo bash …/limpiar.sh --admin …` que imprimió el script.

## Paso 5 · Después

- **Panel final**: al terminar la limpieza y/o las actualizaciones, muestra los gráficos del resultado con `panel.sh final --limpieza FINAL_JSON --actualizaciones ACT_JSON` (pon solo los que haya): espacio recuperado en grande, espacio libre antes y después, lo liberado por módulo y el estado de cada actualización. Si volviste a escanear con los mismos módulos que al principio, agrega `--salud ANTES DESPUÉS` con las dos puntuaciones para mostrar cómo mejoró; si no, no lo pongas (una puntuación de un escaneo parcial no es comparable). Sin herramienta de visualización, resume lo mismo con barras de texto.
- **Recordatorio de hábitos**: cierra con 2–3 recomendaciones pendientes del informe que dependen del usuario (reiniciar, cerrar pestañas, Time Machine, carga optimizada…).
- **Deshacer**: `deshacer.sh` (lo que se puede devolver de la última limpieza), `deshacer.sh --aplicar` (devuelve todo) o `deshacer.sh --aplicar RUTA …` (solo eso), `deshacer.sh --lista` (historial). Lo borrado (cachés, registros, instaladores) no se puede devolver; las apps lo regeneran.
- **Modo semanal**: ofrécelo una vez, al final. `programar.sh activar [día 1-7] [hora]` crea un escaneo semanal que **solo escanea y avisa** cuánto se puede limpiar (notificación de macOS + `~/LimpiadorMac/informes/semanal-*.md`). Nunca borra solo. `programar.sh estado` / `desactivar`. Actívalo solo si el usuario dice que sí.

## Actualizaciones de apps (el usuario elige cuáles)

El escaneo ya buscó actualizaciones en macOS, Homebrew (programas y apps), la App Store y las apps con actualizador propio (Sparkle). Para buscar de nuevo: `actualizar.sh --buscar`.

1. Muestra la lista: con herramienta de visualización, `panel.sh actualizaciones` (casillas por app, agrupadas por origen, con versión actual → nueva); sin ella, `actualizar.sh --lista` (tabla con un ID por fila). Las RECOMENDADA vienen marcadas; las REVISAR (salto de versión mayor, o programas como Python, Node o PostgreSQL que pueden afectar proyectos) van sin marcar: explica por qué y deja que el usuario decida.
2. Pregunta cuáles instalar. Nunca actualices "todo" por tu cuenta.
3. Con su elección: `actualizar.sh ID [ID…]` (o `--recomendadas` si eligió esas). `--simular` muestra qué haría.
   - Homebrew se actualiza ahí mismo. Si una app de Homebrew está abierta, pide que la cierre antes.
   - App Store: si está `mas` se actualiza; si no, se abre la página de la app y el usuario toca Actualizar.
   - Apps con actualizador propio: se abre la app; el usuario va a su menú → Buscar actualizaciones.
   - macOS: se abre Ajustes → Actualización de software. Si es una versión nueva de macOS, recomienda antes un respaldo (regla 5) y revisar que sus apps de trabajo la soporten.
   - Si sale "PIDE CONTRASEÑA", el usuario ejecuta el comando que imprime en la app Terminal; tú no escribes contraseñas.
4. Reporta el resultado (actualizadas, abiertas para que termine él, fallidas y por qué) y guarda la ruta `ACT_JSON=` para el panel final.

Las apps que "se actualizan solas" (Chrome, Microsoft, apps Electron…) no se pueden revisar desde fuera: aconseja abrirlas de vez en cuando y reiniciarlas cuando lo pidan.

## Desinstalar una app por completo

1. `bash "$S/scripts/desinstalar.sh" "Nombre"` lista la app y sus archivos asociados (Application Support, cachés, preferencias, contenedores, servicios en segundo plano, ayudantes del sistema) con tamaño y qué pasará con cada uno.
2. Muéstrale la lista. Si la app está abierta, pide que la cierre. Las carpetas compartidas con otras apps del mismo desarrollador no se tocan (el script las nombra aparte).
3. Con su "sí": `desinstalar.sh "Nombre" --plan` y después `limpiar.sh PLAN`. La app y sus datos van a la Papelera; sus cachés se borran. Los archivos en `/Library` necesitan administrador (ver Paso 4).

## Navegadores: historial y cookies

No entran en ningún plan: borrarlos cierra las sesiones del usuario. Si lo pide, recomienda hacerlo desde el propio navegador (Chrome/Brave/Edge/Arc: Configuración → Privacidad → Borrar datos de navegación; Safari: Historial → Borrar historial; Firefox: Ajustes → Privacidad → Borrar datos), porque así no se corrompen sus bases de datos.

## Mantenimiento opcional

Ofrécelo solo si viene al caso (problemas de red, búsqueda de Spotlight rota, errores de disco), siempre preguntando antes. Todos necesitan administrador, así que el usuario los ejecuta en la app Terminal:

| Qué | Comando | Cuándo |
|---|---|---|
| Vaciar la caché DNS | `sudo dscacheutil -flushcache; sudo killall -HUP mDNSResponder` | Sitios que no cargan o cambiaron de servidor |
| Reconstruir el índice de Spotlight | `sudo mdutil -E /` | Spotlight no encuentra archivos (tarda horas en reindexar) |
| Verificar el disco | `diskutil verifyVolume /` (sin sudo, solo lee) | Errores, cuelgues o SMART dudoso |

Sé honesto con "reparar permisos": macOS lo eliminó en 2015 (El Capitan); hoy el sistema protege sus permisos solo. Lo equivalente es Primeros auxilios de Utilidad de Discos, que en el disco de arranque se hace mejor desde el modo de recuperación.

## Qué hacen los scripts por sí solos

Aunque el plan diga otra cosa, `limpiar.sh`:
- rechaza las rutas protegidas (`es_protegida` en `scripts/comun.sh`): sistema, iCloud, Llaveros, Mail, Mensajes, Fotos, `~/.ssh`, Ollama, Docker, máquinas virtuales, Lightroom, Capture One, Final Cut, Premiere, gestores de contraseñas, respaldos de iPhone y otras cuentas del Mac;
- solo borra lo que `es_borrable` reconoce como caché, registro, temporal o instalador. Todo lo demás va a la Papelera; las carpetas de caché se vacían pero se conservan;
- salta la caché de un navegador abierto, rutas con `..` y acciones que no están en su lista;
- detiene un servicio en segundo plano antes de quitar su archivo.

Si un plan legítimo choca con estas reglas, explícaselo al usuario en vez de buscar otra forma de borrar.

## Archivos

| Archivo | Para qué |
|---|---|
| `scripts/escanear.sh` | Escaneo por módulos (solo lectura) |
| `scripts/duplicados.sh`, `scripts/memoria.sh` | Duplicados por huella; fugas de memoria en el tiempo |
| `scripts/resumen.sh` | Informe en Markdown, JSON para el panel, detalle por módulo, comparación |
| `scripts/plan.sh` → `scripts/limpiar.sh` | Lista exacta → limpieza con historial |
| `scripts/deshacer.sh`, `scripts/desinstalar.sh`, `scripts/programar.sh` | Deshacer, desinstalar, escaneo semanal |
| `scripts/actualizar.sh` | Lista de actualizaciones y actualización solo de lo elegido |
| `scripts/panel.sh` | Rellena los paneles gráficos con los datos (escaneo, actualizaciones, final) |
| `scripts/temperaturas.swift` | Lector de sensores de temperatura (solo lee; se compila una vez) |
| `references/interpretar.md` | Cómo explicar alertas, servicios, permisos, puertos, memoria, batería y disco |
| `references/clasificacion.md` | Qué revisa cada módulo y por qué cada cosa es SEGURO, REVISAR o MANTENER |
| `assets/panel.html`, `panel-actualizaciones.html`, `panel-final.html` | Plantillas de los paneles (usa `panel.sh`, no las edites a mano) |

Todo lo que genera la skill vive en `~/LimpiadorMac/`: `escaneos/`, `informes/`, `planes/`, `historial/` (limpiezas y actualizaciones) y `bin/` (el lector de temperaturas).
