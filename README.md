# Eminus

Versión principal de Eminus para iPhone y iPad, hecha con SwiftUI para iOS y iPadOS 26 o posterior. Consume las API de Eminus de la Universidad Veracruzana directamente. No usa WebKit, iframes ni páginas dentro de la app. El acceso tampoco descarga HTML ni JavaScript.

Tiene proyecto, identificador y sesión propios. Antes vivía en la carpeta `EminusGlass/` del repositorio BetterThanEminus.

## Ejecutar

Con Xcode y XcodeGen instalados:

```sh
./run-sim.sh          # cuenta real
./run-sim.sh --demo   # datos de ejemplo, sin red
```

La tipografía Allo no está en el repositorio porque tiene licencia. Para incluirla, copia `Allo-Regular`, `Allo-Medium`, `Allo-SemiBold`, `Allo-Bold`, `Allo-ExtraBold` y `Allo-Black` (`.otf`) a `Resources/Fonts/` antes de generar el proyecto. Sin ellas la app compila y los títulos usan la fuente del sistema.

El script compila e instala en el simulador `Eminus · prueba`. Con `--ipad` usa el simulador `Eminus · iPad` (iPad Pro u Air de 11 pulgadas), por ejemplo `./run-sim.sh --ipad --demo`. También puedes generar el proyecto con `xcodegen generate`, abrir `Eminus.xcodeproj` y ejecutar el esquema `Eminus` en tu iPhone. Conserva el identificador `mx.hiram.EminusGlass.Experiment` para actualizar las instalaciones existentes sin perder sus datos. Es un identificador histórico, no una versión experimental.

## Pantallas y funciones

| Pantalla | Funciones |
| --- | --- |
| Hoy | Pendientes, siguiente entrega y agenda por fecha. Marcas locales de lista y archivada |
| Cursos | Actuales, anteriores, favoritos, docente, icono y color personalizables |
| Calificaciones | Notas de actividades y promedios calculados por la app |
| Buscar | Botón en Hoy y Cursos. Busca cursos, actividades y docentes, sin distinguir acentos ni mayúsculas |
| Perfil | Foto de Eminus, nombre completo, personalización, actualización y cierre de sesión |
| Funciones de iOS | Widgets, recordatorios, Isla Dinámica, Atajos, Siri y Centro de control |
| Contenido | Unidades, Inicio, texto, enlaces y descarga de adjuntos |
| Actividades | Pestaña propia con filtros, detalle por página, instrucciones, archivos, entregas y retroalimentación |
| Integrantes | Foto, nombre, rol, último acceso y correo que abre la app de correo del sistema |
| Foros | Lista, comentarios y publicación de texto |
| Mensajes | Bandeja del curso, detalle y respuesta de texto |
| Exámenes | Consulta de exámenes, fechas, duración y nota. Resolver intentos aún no está implementado |
| Seguimiento | Recursos, puntos y desglose individual que devuelve la API |
| Sala | Consulta de reuniones y enlaces externos |
| MiUV | Pestaña propia con credencial y resúmenes. Horario, calificaciones, avance y exámenes en pantallas separadas. Accesos desde Hoy y Calificaciones. Ver [docs/miuv.md](docs/miuv.md) |

Los documentos se descargan con URLSession y se abren con Quick Look. Cuando hay dos o más archivos, puedes descargarlos todos o elegir algunos con Seleccionar, y la app los reúne en un ZIP. En Contenido, Descargar todo el contenido en ZIP crea una carpeta por unidad. Se descargan hasta cuatro archivos a la vez. Si uno falla, el ZIP incluye los demás y la app indica cuál faltó. El ZIP se abre en Quick Look y se puede compartir o guardar en Archivos.

Las consultas usan QoS. Lo que pides en pantalla y las descargas tienen prioridad de red interactiva. La actualización en segundo plano usa tráfico de fondo, y las fotos de perfil y de integrantes se cargan con prioridad de utilidad. Las descargas se escriben en disco y no en memoria. Los enlaces externos, incluidos vídeos, reuniones y Biblioteca, se abren en aplicaciones del sistema. El HTML de la API se convierte a texto y enlaces nativos, sin ejecutar scripts ni incrustar reproductores web.

En Perfil > Personalización puedes aplicar uno de ocho temas (Clásico, Medianoche, Bosque, Atardecer, Océano, Sakura, Grafito y OLED), que combinan color, modo, fondo, estilo y tipografía, y después ajustar cada parte: modo claro u oscuro, ocho colores de acento o cualquier color con el selector de iOS, tarjetas suaves o sencillas, tipografía (Sistema, Redondeada, Serif o Allo; Allo cambia solo títulos y cifras, va incluida en la app y los títulos de la barra de navegación la toman al volver a abrirla), fondo (Brillo, Aurora, Liso o Negro puro para pantallas OLED) y su intensidad. El ícono dice «>E», Better Than Eminus, con la tipografía Allo Black sobre azul. En Ícono de la app puedes elegir también la versión negra o la blanca. `scripts/generate_app_icon.swift` los genera; necesita Allo instalada en `~/Library/Fonts`. Una vista previa muestra los cambios. Puedes escribir el nombre que usa el saludo sin cambiar los datos de Eminus ni de la credencial. También puedes elegir la pestaña de inicio y ocultar el resumen, las clases o la siguiente entrega en Hoy. La lista de actividades permanece visible. Las preferencias se guardan en este dispositivo y se pueden restablecer juntas. Los enlaces de widgets y avisos siguen abriendo su destino.

En el detalle de un curso, el botón Personalizar abre el editor de icono y color. También puedes mantener pulsada su tarjeta y elegir "Cambiar icono y color". El editor tiene 24 iconos, ocho colores y el selector de color de iOS. Guardar aplica los cambios en las pantallas de la app. Cancelar descarta la edición. Puedes recuperar el icono automático y el color original. La personalización se guarda en este dispositivo por cuenta y se conserva al actualizar desde Eminus. En el modo de ejemplo dura hasta cerrar la app.

## iPad

La misma app se instala en iPad, con el mismo identificador y los mismos datos por dispositivo.

- Las pestañas usan el estilo adaptable: en iPad pueden mostrarse como barra lateral, y la persona elige entre barra lateral y barra de pestañas.
- Cuando el ancho de la ventana lo permite, Actividades, Cursos y MiUV muestran lista y detalle lado a lado; Hoy y Calificaciones usan un diseño de dos columnas; Buscar muestra resultados en cuadrícula; y Perfil y ajustes se abre con barra lateral (`NavigationSplitView`). En MiUV, Horario incluye además una vista semanal.
- Admite todas las orientaciones, Split View y ventanas de Stage Manager: los diseños cambian según el ancho disponible de la ventana, no según el modelo de iPad.
- Incluye soporte para puntero (efectos al pasar el cursor), menús contextuales y arrastrar y soltar: puedes arrastrar actividades, cursos, clases o exámenes a otras apps, y soltar archivos en el formulario de entrega.
- Con teclado, el menú Ir abre cada pestaña con ⌘1 a ⌘5, busca con ⌘F, actualiza con ⌘R y muestra la credencial UV con ⇧⌘C. El menú Actividad permite marcar como lista (⌘L), archivar (⇧⌘A) y abrir la entrega (⌘E). ⌘, abre Perfil y ajustes.
- El widget de agenda tiene un tamaño extragrande con hasta diez entregas en dos columnas.
- iPadOS no muestra Actividades en vivo ni la Isla Dinámica. Los recordatorios, los widgets y los Atajos funcionan igual que en iPhone.

## Widgets y funciones de iOS

En Perfil > Widgets y funciones de iOS puedes configurar las integraciones.

- Widgets pequeños, medianos y grandes con pendientes y próxima entrega. También hay versiones para la pantalla bloqueada y widgets de Inicio compatibles con En reposo. Cada actividad abre su detalle nativo.
- Recordatorios locales de 24 horas, 1 hora y 10 minutos antes del vencimiento. El permiso se pide al pulsar el botón de activación. Puedes abrir la entrega o posponer el aviso 15 minutos. El número de pendientes en el ícono es opcional.
- Actividad en vivo con la próxima entrega que vence en ocho horas o menos. Muestra curso, cuenta regresiva y otras entregas próximas en la pantalla bloqueada y la Isla Dinámica. Incluye una presentación pequeña para los dispositivos compatibles con la familia suplementaria, como Apple Watch.
- Accesos de Siri y Atajos para abrir agenda, próxima entrega y cursos. El control "Agenda de Eminus" abre la agenda desde el Centro de control, la pantalla bloqueada o el botón de acción.
- El menú de compartir de una actividad permite compartir fecha e instrucciones y añadir el vencimiento a Calendario. El editor del sistema guarda el evento sólo si pulsas Añadir. La app no lee tus calendarios.

Las actividades marcadas como listas, archivadas o entregadas salen de widgets, recordatorios y Actividad en vivo al sincronizar la agenda local. El cierre de sesión retira los datos compartidos y los avisos propios. Los enlaces a actividades comprueban la cuenta antes de abrirlas.

El App Group `group.mx.hiram.EminusGlass.Experiment` sólo comparte títulos, cursos, fechas y una clave de cuenta calculada con SHA-256. No comparte el token, la contraseña, la foto ni el texto de las entregas. Puedes desactivar los widgets para retirar esa copia. El modo `--demo` no publica su agenda, programa avisos ni inicia Actividades en vivo.

Al compilar para un iPhone, Xcode debe habilitar ese App Group para los identificadores de la app y de `EminusWidgets` en el equipo de firma. La extensión ya está incluida en el proyecto generado.

Los avisos usan las fechas de la última consulta. No hay servicio push para mensajes o nuevas calificaciones. La app solicita una actualización en segundo plano después de 30 minutos, pero iOS decide cuándo ejecutarla. Los widgets también se actualizan según el presupuesto del sistema.

La app inicia una Actividad en vivo mientras está en primer plano. Si una entrega entra en la ventana de ocho horas con la app cerrada, habrá que abrirla para iniciar esa actividad. iOS limita una Actividad en vivo a ocho horas. La pantalla bloqueada puede seguir mostrándola después de que termine. Consulta la [documentación de ActivityKit](https://developer.apple.com/documentation/activitykit/displaying-live-data-with-live-activities) y la [documentación de EventKitUI](https://developer.apple.com/documentation/eventkit/accessing-calendar-using-eventkit-and-eventkitui).

## Entregas

La pantalla de entrega consulta primero la actividad y su entrega actual. Puedes escribir texto, elegir archivos con el selector de iOS y guardar un borrador o enviar. La app conserva el identificador del equipo y de la entrega.

Con archivos nuevos, primero guarda un borrador, adjunta los archivos y luego envía. Si una subida falla, muestra el error y conserva los archivos pendientes para reintentar. No envía nada al abrir la actividad. Las operaciones de escritura requieren pulsar su botón.

Los cuerpos de envío se contrastaron con el cliente oficial y se probaron con respuestas controladas. No se enviaron entregas, mensajes ni comentarios reales durante el desarrollo. Las confirmaciones de lectura especiales y la edición de adjuntos existentes todavía no están implementadas.

## Sesión y datos

El acceso hace un POST a `/eminusapi/api/auth`. CommonCrypto cifra la contraseña con el protocolo de Eminus. La clave pública del protocolo está incluida en la app. Si Eminus cambia ese contrato, habrá que actualizar la app.

El llavero guarda el token solo en este dispositivo con `AfterFirstUnlockThisDeviceOnly`. Con "Mantener sesión iniciada", guarda también usuario y contraseña para renovar antes del vencimiento. iOS puede suspender la app en segundo plano. Al volver se comprueba el vencimiento y se renueva si hace falta. Una contraseña incorrecta pide entrar de nuevo. Una renovación no puede cambiar de cuenta ni restablecer una sesión cerrada.

La caché en Application Support usa protección de datos de iOS y archivos separados por cuenta. La app muestra esos datos desde el primer cuadro y actualiza los cursos conforme responde la API. Hace hasta seis consultas de actividades a la vez. Las de cursos anteriores se actualizan una vez al día.

Cerrar sesión borra las credenciales y la caché local. Reinstalar descarta las credenciales de la instalación anterior. Las marcas de lista y archivada solo viven en el iPhone. La app consulta de nuevo al volver si pasaron cinco minutos y permite deslizar hacia abajo para actualizar.

La API distingue un borrador de una entrega mediante `idEstado` o `estadoEntrega`. Una fecha por sí sola no convierte el estado 0 en una entrega. El 404 con "No se encontraron actividades" significa lista vacía. Otros 404 conservan su error.

## Rendimiento

La app conserva el orden por fecha y los textos normalizados de búsqueda mientras no cambien las actividades. Hoy reutiliza los grupos para las estadísticas y la siguiente entrega. Los widgets preparan los nombres una vez por curso y sólo construyen su agenda cuando necesitan sincronizarla.

Las actualizaciones simultáneas con el mismo token comparten una consulta. Guardar una entrega fuerza otra consulta posterior a la escritura. El perfil y la foto se actualizan por separado para que una imagen lenta no retrase la agenda ni los recordatorios.

La caché codifica y escribe en una cola fuera del hilo principal. Las lecturas y el cierre de sesión esperan las escrituras anteriores. Conserva el formato, la separación de cuentas y la protección de archivos.

Medición local del 23 de octubre de 2026, en esta Mac, con `swiftc -O`, 10 cursos y una foto sintética de 500 KB. Cada tiempo es la mediana de 7 series de 10 operaciones. Los resultados antes y después tienen la misma suma de comprobación. Estas cifras miden CPU y tiempo de llamada con datos sintéticos, sin red ni medición de FPS en un iPhone.

| Operación con 3.000 actividades | Antes | Después |
| --- | ---: | ---: |
| Preparar agenda | 4,99 ms | 0,37 ms |
| Agrupar por fecha | 7,80 ms | 3,15 ms |
| Ejecutar 6 búsquedas | 52,76 ms | 7,91 ms |
| Preparar datos del widget | 12,86 ms | 0,52 ms |
| Consultar pendientes y próxima entrega de 10 cursos | 3,82 ms | 0,28 ms |
| Marcar y desmarcar una actividad, tiempo en el hilo principal | 12,72 ms | 0,04 ms |

El tiempo de marcado posterior mide la puesta en cola. La escritura a disco termina después. Para repetir la medición con 300 y 3.000 actividades:

```sh
swiftc -O -D GLASS_PERFORMANCE_CHECKS -parse-as-library \
  Sources/Core/Models.swift Sources/Core/EminusAPI.swift Sources/Core/NetworkQoS.swift Sources/Core/NativeAPI.swift Sources/Core/FileBundle.swift \
  Sources/Core/EminusText.swift Sources/Core/CampusCache.swift Sources/Core/CampusStore.swift Sources/Core/SystemAgenda.swift \
  Shared/GlassAgenda.swift Tests/PerformanceChecks.swift -o /tmp/eminus-glass-performance
/tmp/eminus-glass-performance
```

## Estructura

```text
Sources/Core/     API, autenticación nativa, llavero, caché y almacén
Sources/Views/    pantallas SwiftUI y vistas previas de archivos
Shared/          agenda compartida, enlaces, App Intents y atributos de ActivityKit
Widgets/         widgets, controles y vistas de la Actividad en vivo
Configuration/   Info.plist y App Group de app y extensión
Tests/           comprobaciones de API, modelos, sesión e interfaz
docs/api.md      rutas y contratos investigados
```

## Comprobar

```sh
swiftc -D GLASS_SYSTEM_CHECKS -parse-as-library Shared/GlassAgenda.swift Tests/SystemChecks.swift -o /tmp/eminus-glass-system
/tmp/eminus-glass-system
swiftc -parse-as-library Sources/Core/Models.swift Sources/Core/EminusAPI.swift Sources/Core/NetworkQoS.swift Sources/Core/NativeAPI.swift Sources/Core/FileBundle.swift \
  Sources/Core/EminusText.swift Sources/Core/CampusCache.swift Sources/Core/CampusStore.swift Tests/ModelChecks.swift -o /tmp/eminus-glass-model
/tmp/eminus-glass-model
swiftc -parse-as-library Sources/Core/Models.swift Sources/Core/EminusAPI.swift Sources/Core/NetworkQoS.swift Sources/Core/NativeAPI.swift Sources/Core/FileBundle.swift \
  Sources/Core/CampusCache.swift Sources/Core/CampusStore.swift Sources/Core/EminusText.swift Tests/EminusChecks.swift -o /tmp/eminus-glass-api
/tmp/eminus-glass-api
swiftc -parse-as-library Sources/Core/Models.swift Sources/Core/EminusAPI.swift Sources/Core/NetworkQoS.swift Sources/Core/NativeAPI.swift Sources/Core/FileBundle.swift \
  Sources/Core/EminusText.swift Tests/NativeChecks.swift -o /tmp/eminus-glass-native
/tmp/eminus-glass-native
swiftc -parse-as-library Sources/Core/EminusText.swift Sources/Core/EminusRichText.swift Sources/Core/LinkKind.swift \
  Tests/RichTextChecks.swift -o /tmp/eminus-glass-richtext
/tmp/eminus-glass-richtext
swiftc -parse-as-library Sources/Core/EminusAuth.swift Sources/Core/NetworkQoS.swift Tests/AuthChecks.swift -o /tmp/eminus-glass-auth
/tmp/eminus-glass-auth
swiftc -parse-as-library Sources/Core/MiUV.swift Sources/Core/NetworkQoS.swift Sources/Core/MiUVStore.swift Sources/Core/SessionVault.swift \
  Tests/MiUVChecks.swift -o /tmp/eminus-glass-miuv
/tmp/eminus-glass-miuv
xcodegen generate --spec project.yml
xcodebuild -project Eminus.xcodeproj -scheme Eminus \
  -destination 'platform=iOS Simulator,name=Eminus · prueba' \
  -derivedDataPath build -parallel-testing-enabled NO test
```

Las comprobaciones de acceso exigen una única petición a `/auth`. Las de API cubren caché, separación de cuentas, fallos parciales, perfil rechazado o sin conexión, nombre antes que la foto, borradores, rutas de descarga, envío de JSON y multipart con archivos ficticios. Las pruebas de sesión usan un llavero separado y cubren el vencimiento sin conexión, que conserva la cuenta y los datos guardados. Las de interfaz recorren SwiftUI con datos de ejemplo y comprueban que no haya vistas web.

Las comprobaciones de iOS cubren selección de entregas, ventana de ocho horas, planificación y límite de recordatorios, enlaces, aislamiento de cuenta, transiciones del widget y configuración de la app. Las pruebas de interfaz abren actividades mediante enlaces y recorren los ajustes de iOS. Los permisos, la entrega de avisos y el comportamiento de la Isla Dinámica con la app suspendida requieren una comprobación adicional en un iPhone.

Las lecturas reales investigadas el 23 de octubre de 2026 incluyen perfil, foto, cursos, docentes, actividades y contenido. La sesión de investigación venció antes de terminar la conversión nativa. No se ha validado un envío real.
