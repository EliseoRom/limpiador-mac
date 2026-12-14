# Cómo interpretar los hallazgos

Explica cada hallazgo en una o dos frases sencillas: qué es, si es normal y qué haría el usuario. No asustes con lo normal ni minimices lo raro. Si algo no lo reconoces, dilo y explica cómo averiguarlo (quién lo firmó, dónde está, desde cuándo).

## Contenido
1. Estado general
2. Alertas de protección
3. Servicios en segundo plano
4. Permisos sensibles (teclado, pantalla, accesibilidad)
5. Red y puertos
6. Extensiones de navegador
7. Rendimiento y memoria
8. Salud: batería, disco, temperatura, Time Machine
9. Temperaturas (sensores)
10. Hábitos: reiniciar, apagar, batería
11. Actualizaciones

## 1. Estado general y puntuación de salud

El script parte de 100 y resta por cada problema: poco disco libre (hasta −25), swap alto o presión de memoria (hasta −15), calor (hasta −12), batería por debajo de 80 % (−10), macOS sin actualizar (−8), apps sin actualizar (−3 a −5), alertas ALTA (−15 cada una) y MEDIA (−4), muchos días sin reiniciar (hasta −6) y mucha basura SEGURO acumulada (−5). 80 o más = **bueno**; 60–79 = **regular**; menos de 60 = **malo**.

Al explicarla, nombra lo que más puntos restó ("tienes 70: lo que más resta es la memoria, con 15 GB pasados al disco").

Ajústalo con criterio. Una alerta MEDIA que el usuario ya conoce (una app propia sin firmar) no empeora el estado; una app de control remoto que no reconoce sí lo empeora.

## 2. Alertas de protección

| Hallazgo | Qué significa | Qué hacer |
|---|---|---|
| SIP desactivado | El sistema queda sin la protección que impide modificar macOS | Reactivarlo desde el modo de recuperación (`csrutil enable`), salvo que el usuario lo apagó a propósito |
| Gatekeeper desactivado | La Mac abre apps sin verificar quién las hizo | `sudo spctl --master-enable` (el usuario, en Terminal) |
| FileVault apagado | Si roban la Mac, el disco se lee sin contraseña | Ajustes → Privacidad y seguridad → FileVault |
| Firewall apagado | Normal en casa detrás de un router; recomendable en redes públicas | Ajustes → Red → Firewall |
| App sin firma / rechazada | Nadie verificable firmó la app, o la firma cambió | Preguntar si la reconoce y de dónde la bajó; si no la reconoce, desinstalarla |
| Perfil de configuración | Puede imponer proxy, certificados, VPN o restricciones | Si no es del trabajo ni del colegio y no lo reconoce, es una señal de riesgo seria: Ajustes → General → Gestión de dispositivos |
| Perfil `com.apple.ManagedSettings.*` | Lo crea Tiempo de uso o la Familia de Apple | Normal |
| MDM inscrito | La Mac la administra una organización | Normal si es del trabajo |

Las web apps que crean Chrome, Brave o Edge (en `~/Applications/… Apps.localized`) no tienen firma de desarrollador: son accesos directos y no se reportan como alerta.

## 3. Servicios en segundo plano

Cada fila dice dónde está (usuario, todos los usuarios, sistema), su etiqueta, el programa que ejecuta, quién lo firmó y si está activo.

**Normales y conocidos** (actualizadores y ayudantes): Google Updater/Keystone, Microsoft AutoUpdate y OneDrive, Adobe Creative Cloud (`com.adobe.*`), Dropbox, Zoom (`us.zoom.*`), Docker (`com.docker.*`), DisplayLink, Logitech, bases de datos instaladas a propósito (MySQL, PostgreSQL).

**Para mirar con atención**:
- Programas de **control remoto** (AnyDesk, TeamViewer, Splashtop, RustDesk, ScreenConnect, VNC): normales si el usuario los usa; si no los reconoce, alguien podría entrar a su Mac. Recomienda desinstalarlos.
- **Sin firma** o con "firma ad-hoc" fuera de herramientas de desarrollo.
- Programas en rutas raras: `/tmp`, `/Users/Shared`, carpetas ocultas (que empiezan con punto) dentro de `~/Library`, nombres aleatorios.
- Etiquetas que imitan a Apple (`com.apple…` mal escrito) o que no corresponden a ninguna app instalada.
- **"Programa no indicado" o "no existe"**: restos de una app desinstalada. Inofensivos, pero se pueden quitar (aparecen en el módulo restos si el programa ya no existe).

Explica qué hace cada servicio desconocido según su firma y nombre. Si no sabes qué es, dilo: es mejor que inventar.

## 4. Permisos sensibles

Solo se leen con Acceso total al disco. Si no se pudieron leer, indica dónde verlos: Ajustes del Sistema → Privacidad y seguridad → Accesibilidad, Grabación de pantalla y audio del sistema, Monitorización de entrada.

| Permiso | Qué puede hacer la app | Normal en |
|---|---|---|
| Monitorización de entrada | Leer todo lo que se teclea | Lanzadores (Raycast, Alfred), gestores de atajos, apps de mouse/teclado |
| Accesibilidad | Controlar la Mac: clics, teclas, ventanas | Gestores de ventanas, automatizadores, apps de soporte remoto |
| Grabación de pantalla | Ver todo lo que hay en pantalla | Zoom, Teams, Meet, OBS, apps de capturas |
| Acceso total al disco | Leer cualquier archivo | Antivirus, respaldos, terminales |

Un keylogger necesita "Monitorización de entrada" o "Accesibilidad". Cualquier app con esos permisos que el usuario no reconozca merece explicarse y, si no la usa, quitarle el permiso.

## 5. Red y puertos

La tabla "Procesos con conexiones de red" muestra solo los procesos del usuario (los del sistema necesitan administrador). Muchas conexiones en el navegador o en apps de chat es normal.

Puertos comunes en escucha:
| Puerto | Qué suele ser |
|---|---|
| 5000, 7000 | Receptor AirPlay de macOS (ControlCenter) |
| 22 | Inicio de sesión remoto (SSH); revisa que el usuario lo haya activado |
| 5900 | Compartir pantalla |
| 3000, 5173, 8000, 8080 | Servidores de desarrollo |
| 11434 | Ollama |
| 3306 / 5432 | MySQL / PostgreSQL |
| 49152 en adelante | Puertos temporales de apps |

## 6. Extensiones de navegador

Las extensiones pueden leer y cambiar las páginas que visita el usuario. Sugiere quitar las que no reconozca o no use, sobre todo las que ofrecen "descuentos", "convertir a PDF", "VPN gratis" o buscadores alternativos. Las de gestores de contraseñas, bloqueadores conocidos (uBlock Origin) y Google Docs sin conexión son normales. Se quitan desde el propio navegador.

## 7. Rendimiento y memoria

Cómo leer la RAM (igual que el Monitor de Actividad):
- **Apps**: lo que usan los programas abiertos.
- **Sistema** ("cableada"): lo que macOS necesita fijo; no se libera.
- **Comprimida**: memoria que macOS comprimió para que entre más; un valor alto no es un problema por sí solo, pero si es mucho mayor que "Apps" la Mac está apretada.
- **Caché de archivos**: archivos recientes guardados en RAM para abrirlos rápido; macOS la libera sola cuando hace falta. No es memoria "perdida".
- **Libre**: casi siempre poca, y está bien: macOS usa la RAM libre como caché. Lo que importa es la **presión**, no la memoria libre.
- **Presión de memoria**: verde (normal) = todo bien; amarilla (alta) = la Mac comprime y usa el disco, se nota lenta al cambiar de app; roja (crítica) = falta memoria de verdad.
- Las "apps que más consumen" suman todos sus procesos: Chrome con 40 procesos "Helper" aparece como un solo Chrome. Son cifras aproximadas (la memoria compartida se cuenta en cada proceso).
- **"Limpiar la RAM"**: no ofrezcas comandos tipo `purge` ni apps que "liberan memoria": macOS la administra solo y vaciarla a la fuerza hace que todo vuelva a cargarse más lento. Lo que sirve es cerrar lo que no se usa y reiniciar.
- **Memoria libre (presión)**: más del 30 % libre es holgado; 10–30 % aceptable; menos del 10 % significa que la Mac está usando el disco como memoria y se pone lenta.
- **Swap**: algo de swap es normal. Varios GB de swap con poca memoria libre indican que falta RAM para lo que se tiene abierto: cerrar pestañas o apps pesadas ayuda más que cualquier limpieza.
- **Memoria comprimida**: macOS comprime antes de usar el swap; un valor alto no es un problema por sí solo.
- **Carga**: comparar con el número de núcleos. Una carga sostenida por encima de los núcleos indica que algo trabaja de más.
- **Fugas (`memoria.sh`)**: "POSIBLE FUGA" = el proceso creció más de 100 MB y más de 20 % de forma casi constante. Reiniciar esa app devuelve la memoria; si se repite, actualizarla. "Vigilar" = repetir la medición más tarde.
- Un renderer de navegador con mucha CPU suele ser una pestaña concreta: el Administrador de tareas del navegador (Chrome: Más herramientas → Administrador de tareas) dice cuál.

## 8. Salud

- **Batería**: menos de 1000 ciclos es normal en Macs recientes. Capacidad máxima menor de 80 % o estado "Service Recommended" → conviene cambiarla.
- **Disco (SMART)**: "Verified" es bueno. Cualquier otro valor → respaldo urgente.
- **Temperatura**: avisos de temperatura o de límite de velocidad indican que la Mac se calienta y baja su rendimiento: ventilación, superficie dura, menos carga.
- **Time Machine**: si no está configurado, recomiéndalo siempre (es la mejor defensa contra cualquier error, incluida una limpieza). Si lo está, di cuándo fue el último respaldo.
- **Instantáneas locales**: copias temporales de Time Machine en el disco. Hacen que el espacio liberado tarde en aparecer; macOS las borra solo cuando necesita espacio.

## 9. Temperaturas (sensores)

Se leen sin administrador desde los sensores del chip (Apple Silicon). Valores orientativos:

| Sensor | Normal | Tibio | Alto |
|---|---|---|---|
| Chip (máximo) | menos de 85 °C | 85–100 °C con trabajo pesado (exportar video, compilar) | más de 100 °C, o alto en reposo |
| SSD | menos de 60 °C | 60–70 °C | más de 70 °C |
| Batería | menos de 38 °C | 38–42 °C | más de 42 °C (la desgasta) |

- La **presión térmica** de macOS dice si la Mac está frenando por calor: normal = no; moderada = empieza; alta = baja la velocidad. Es el dato más útil para el usuario, más que los grados.
- `kernel_task` con mucha CPU suele ser macOS frenando por calor, no un virus.
- Qué hacer si se calienta: cerrar la app que más CPU usa, usarla sobre superficie dura (no cama ni tela), no taparle las rejillas, evitar el sol y cargar sin trabajo pesado. Las Mac sin ventilador (MacBook Air) bajan su velocidad antes; es normal.
- En Intel o si faltan las herramientas de Apple, solo hay presión térmica; dilo sin alarmar.
- La velocidad de los ventiladores no se lee (necesitaría administrador); no hace falta para el diagnóstico.

## 10. Hábitos: reiniciar, apagar, batería

- **Reiniciar una vez por semana**: libera la memoria de intercambio (swap), cierra procesos colgados y termina actualizaciones pendientes. Si lleva 14 días o más, es lo primero que se recomienda.
- **Apagar**: no hace falta cada noche; en reposo una Mac moderna gasta muy poco y hace tareas de mantenimiento. Apagarla si no se va a usar 2–3 días o más, para viajar, o si se va a guardar con la batería a medio cargar (~50 %).
- **Batería**: si pasa casi siempre enchufada, la Carga optimizada (Ajustes → Batería) mantiene la carga cerca del 80 % y alarga su vida. Evitar el calor importa más que los ciclos.
- **Disco**: mantener 15–20 % libre. Con menos, macOS no tiene dónde poner el swap ni las actualizaciones y todo va más lento.
- **Escanear una vez al mes** o activar el escaneo semanal (solo avisa).

## 11. Actualizaciones

- **RECOMENDADA**: arreglos de seguridad o versiones menores; conviene instalarlas.
- **REVISAR**: versión mayor (2.x → 3.x). Puede cambiar cómo funciona la app, pedir pago (apps de la App Store con versión mayor nueva) o, en programas de desarrollo (Python, Node, PostgreSQL…), afectar proyectos que dependen de esa versión. Pregunta si la usa para trabajo antes de recomendarla.
- **Dependencias de Homebrew**: bibliotecas que usan otros programas (openssl, sqlite, xz…). Actualizarlas es seguro y suele ir junto con el programa que las usa.
- **Se actualizan solas** (Chrome, Brave, Microsoft, Zoom, apps Electron): no se puede saber desde fuera si están al día; basta con abrirlas y reiniciarlas cuando avisen.
- **macOS**: las actualizaciones menores (27.2 → 27.2.1) traen seguridad: recomiéndalas. Un macOS nuevo (27 → 28) conviene después de un respaldo y de confirmar que sus apps de trabajo (Adobe, DaVinci, plugins) lo soportan.
- Para buscar versiones, la skill consulta a Apple (la tienda, por el identificador de cada app) y al sitio de cada app con actualizador propio. No envía datos personales y no descarga instaladores.

