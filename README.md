# Eminus

Cliente nativo de Eminus para iPhone y iPad, desarrollado en SwiftUI para iOS y iPadOS 26 o posterior. Se conecta directamente a las API de la plataforma de cursos de la Universidad Veracruzana, sin WebKit, iframes ni vistas web embebidas.

> **Proyecto no oficial.** Esta aplicación es un proyecto personal independiente y no está afiliada ni respaldada por la Universidad Veracruzana. Si formas parte de la UV, [aquí está cómo contactarme](#para-la-universidad-veracruzana).

<div align="center">
  <table>
    <tr>
      <td align="center">
        <img src="docs/screenshots/iphone-01-hoy.png" width="200" alt="Pantalla Hoy en iPhone" />
        <br /><sub><strong>Hoy</strong><br />Saludo, resumen de pendientes, siguiente entrega, clases de mañana y agenda</sub>
      </td>
      <td align="center">
        <img src="docs/screenshots/iphone-02-actividades.png" width="200" alt="Detalle de una actividad en iPhone" />
        <br /><sub><strong>Actividades</strong><br />Instrucciones, archivos y botón para preparar la entrega</sub>
      </td>
      <td align="center">
        <img src="docs/screenshots/iphone-03-cursos.png" width="200" alt="Pantalla Cursos en iPhone" />
        <br /><sub><strong>Cursos</strong><br />Favoritos, docente, pendientes y avance</sub>
      </td>
    </tr>
  </table>
  <table>
    <tr>
      <td align="center">
        <img src="docs/screenshots/iphone-04-calificaciones.png" width="200" alt="Pantalla Calificaciones en iPhone" />
        <br /><sub><strong>Calificaciones</strong><br />Promedio y notas por curso</sub>
      </td>
      <td align="center">
        <img src="docs/screenshots/iphone-05-miuv.png" width="200" alt="Pantalla MiUV en iPhone" />
        <br /><sub><strong>MiUV</strong><br />Credencial, horario, kárdex, avance y exámenes</sub>
      </td>
    </tr>
  </table>
  <p><sub>Capturas tomadas en modo de ejemplo (<code>--demo</code>), con datos ficticios.</sub></p>
</div>

## Qué puedes hacer

La app organiza el seguimiento escolar en cinco pestañas principales, búsqueda global y vistas nativas para cada módulo del curso. Para Eminus no descarga HTML ni JavaScript al iniciar sesión ni al navegar; las descripciones que devuelve la API se convierten a texto y enlaces nativos.

| Sección | Qué incluye |
| --- | --- |
| **Hoy** | Resumen de pendientes, siguiente entrega, clases del día (o del siguiente día con clases al terminar la última), agenda por fecha y marcas locales de lista y archivada. |
| **Actividades** | Pestaña propia con filtros, detalle por página, instrucciones, archivos adjuntos, entregas y retroalimentación. |
| **Cursos** | Cursos actuales y anteriores, favoritos, docente, avance, e ícono y color personalizables. |
| **Calificaciones** | Notas de actividades, promedios calculados por la app y acceso directo a las notas de MiUV. |
| **MiUV** | Credencial electrónica y resúmenes; horario, kárdex (calificaciones), avance de créditos y calendario de exámenes en pantallas separadas, con accesos desde Hoy y Calificaciones. Consulta [docs/miuv.md](docs/miuv.md). |
| **Buscar** | Accesible desde Hoy y Cursos. Busca cursos, actividades y docentes sin distinguir acentos ni mayúsculas. |
| **Perfil** | Foto de Eminus, nombre completo, personalización, integraciones de iOS, actualización manual y cierre de sesión. |

Dentro de cada curso también puedes consultar sus módulos:

- **Contenido**: unidades, sección de Inicio, texto, enlaces y descarga de adjuntos.
- **Integrantes**: foto, nombre, rol, último acceso y correo que abre la app de correo del sistema.
- **Foros**: lista de foros, comentarios y publicación de texto.
- **Mensajes**: bandeja del curso, detalle del hilo y respuesta de texto.
- **Exámenes**: consulta de fechas, duración y nota (resolver intentos aún no está implementado).
- **Seguimiento**: recursos, puntos y desglose individual que devuelve la API.
- **Sala**: consulta de reuniones y enlaces externos.

### Entregas

La pantalla de entrega consulta primero la actividad y el estado actual de tu envío. Puedes redactar texto, elegir archivos con el selector de iOS y guardar un borrador o entregar, conservando siempre el identificador de equipo y de entrega.

Cuando adjuntas archivos nuevos, la app guarda un borrador, sube cada archivo y al final envía la entrega. Si una subida falla, muestra el error y conserva los archivos pendientes para reintentar. Nada se envía al abrir una actividad: toda escritura requiere pulsar su botón.

Los cuerpos de envío se contrastaron con el cliente oficial y se probaron con respuestas controladas; durante el desarrollo no se enviaron entregas, mensajes ni comentarios reales. Las confirmaciones de lectura especiales y la edición de adjuntos ya enviados todavía no están implementadas.

### Descargas, ZIP y prioridad de red

- **Quick Look y ZIP**: los documentos se descargan con `URLSession` directamente a disco (no en memoria) y se abren en Quick Look. Cuando hay dos o más archivos, puedes bajarlos todos o elegir algunos con **Seleccionar** para reunirlos en un ZIP; en Contenido, **Descargar todo el contenido en ZIP** crea una carpeta por unidad.
- **Descargas en paralelo**: baja hasta cuatro archivos a la vez. Si alguno falla, el ZIP incluye los demás y la app te indica cuál faltó; desde Quick Look puedes compartirlo o guardarlo en Archivos.
- **QoS de red**: las consultas en pantalla y las descargas usan prioridad interactiva, la actualización en segundo plano usa tráfico de fondo, y las fotos de perfil e integrantes cargan con prioridad de utilidad.
- **Enlaces externos**: videos, reuniones y Biblioteca se abren en aplicaciones del sistema, sin ejecutar scripts ni incrustar reproductores web.

### Personalización

En **Perfil > Personalización** puedes elegir entre ocho temas (Clásico, Medianoche, Bosque, Atardecer, Océano, Sakura, Grafito y OLED) y ajustar cada elemento por separado con una vista previa en vivo:

- **Apariencia**: modo claro u oscuro, ocho colores de acento o cualquier color con el selector de iOS, tarjetas suaves o sencillas, y fondo (Brillo, Aurora, Liso o Negro puro para OLED) con control de intensidad.
- **Tipografía**: Sistema, Redondeada, Serif o Allo. Allo se aplica solo a títulos y cifras cuando agregas sus archivos antes de compilar, y los títulos de la barra de navegación la toman al volver a abrir la app.
- **Ícono de la app**: el diseño principal muestra `>E` (Better Than Eminus) en Allo Black sobre azul, con variantes negra y blanca en **Ícono de la app**. El script `scripts/generate_app_icon.swift` genera los archivos y requiere Allo instalada en `~/Library/Fonts`.
- **Inicio y saludo**: puedes cambiar el nombre del saludo sin alterar tus datos de Eminus ni tu credencial, elegir la pestaña de inicio y ocultar el resumen, las clases o la siguiente entrega en Hoy (la lista de actividades siempre queda visible).
- **Cursos**: desde el detalle de un curso (**Personalizar**) o manteniendo pulsada su tarjeta (**Cambiar icono y color**), puedes elegir entre 24 íconos, ocho colores y el selector de iOS, o restaurar el ícono automático y el color original.

Las preferencias se guardan en el dispositivo y se pueden restablecer juntas; los enlaces desde widgets y avisos siguen abriendo su destino. La personalización de cursos se guarda por cuenta y se conserva al actualizar desde Eminus (en modo de ejemplo dura hasta cerrar la app).

## Diseñada para iPad

La misma app se instala en iPad con el mismo identificador y almacenamiento local por dispositivo. Los diseños responden al ancho disponible de la ventana, no al modelo de iPad, por lo que funcionan en cualquier orientación, Split View y Stage Manager.

<p align="center">
  <img src="docs/screenshots/ipad-hoy.png" width="720" alt="Pantalla Hoy en iPad a dos columnas" />
  <br /><sub>Hoy en iPad con diseño de dos columnas (modo de ejemplo).</sub>
</p>

- **Navegación adaptable**: las pestañas permiten elegir entre barra lateral y barra de pestañas. Cuando el ancho lo permite, Actividades, Cursos y MiUV muestran lista y detalle lado a lado; Hoy y Calificaciones usan dos columnas; Buscar muestra cuadrícula; Perfil y ajustes usa barra lateral (`NavigationSplitView`); y el Horario de MiUV agrega una vista semanal.
- **Puntero y arrastrar y soltar**: incluye efectos al pasar el cursor, menús contextuales y soporte para arrastrar actividades, cursos, clases o exámenes a otras apps, además de soltar archivos directamente en el formulario de entrega.
- **Widget extragrande**: el widget de agenda ofrece un tamaño extragrande con hasta diez entregas en dos columnas.
- **Diferencias de plataforma**: iPadOS no muestra Actividades en vivo ni Isla Dinámica; los recordatorios, widgets y Atajos funcionan igual que en iPhone.

Con teclado externo están disponibles los siguientes atajos:

| Atajo | Acción | Menú |
| --- | --- | --- |
| `⌘1` a `⌘5` | Cambiar entre pestañas | Ir |
| `⌘F` | Buscar | Ir |
| `⌘R` | Actualizar | Ir |
| `⇧⌘C` | Mostrar credencial UV | Ir |
| `⌘L` | Marcar actividad como lista | Actividad |
| `⇧⌘A` | Archivar actividad | Actividad |
| `⌘E` | Abrir entrega | Actividad |
| `⌘,` | Abrir Perfil y ajustes | App |

## Widgets y funciones de iOS

Todas las integraciones del sistema se configuran en **Perfil > Widgets y funciones de iOS**.

- **Widgets**: tamaños pequeño, mediano y grande (más extragrande en iPad) con pendientes y próxima entrega, además de versiones para pantalla bloqueada y compatibilidad con En reposo. Tocar una actividad abre su detalle nativo.
- **Recordatorios locales**: avisos a las 24 horas, 1 hora y 10 minutos antes del vencimiento. El permiso se solicita al activarlos, permiten abrir la entrega o posponer 15 minutos, y el contador en el ícono es opcional.
- **Actividad en vivo e Isla Dinámica**: muestra la próxima entrega que vence en 8 horas o menos con curso, cuenta regresiva y otras entregas próximas en pantalla bloqueada, Isla Dinámica y una vista compacta para dispositivos compatibles con la familia suplementaria, como Apple Watch.
- **Siri, Atajos y Centro de control**: accesos rápidos para abrir agenda, próxima entrega y cursos, más el control **Agenda de Eminus** para Centro de control, pantalla bloqueada o botón de acción.
- **Compartir y Calendario**: desde el menú de compartir de una actividad puedes enviar fecha e instrucciones o añadir el vencimiento a Calendario mediante el editor del sistema. El evento solo se guarda si pulsas **Añadir**; la app no lee tus calendarios.

Al sincronizar la agenda local, las actividades marcadas como listas, archivadas o entregadas salen automáticamente de widgets, recordatorios y Actividad en vivo. Todos los enlaces a actividades comprueban la cuenta activa antes de abrirse.

**Límites del sistema que conviene conocer:**

- No existe servicio push para mensajes o nuevas calificaciones; los avisos se calculan con las fechas de la última consulta. La app pide actualización en segundo plano cada 30 minutos, pero iOS decide cuándo ejecutarla y cuándo refrescar los widgets.
- Una Actividad en vivo solo puede iniciarse mientras la app está en primer plano y iOS la limita a 8 horas. Si una entrega entra en esa ventana con la app cerrada, hay que abrirla para iniciarla; la pantalla bloqueada puede seguir mostrándola al terminar. Consulta la [documentación de ActivityKit](https://developer.apple.com/documentation/activitykit/displaying-live-data-with-live-activities) y la [documentación de EventKitUI](https://developer.apple.com/documentation/eventkit/accessing-calendar-using-eventkit-and-eventkitui).

## Privacidad y seguridad

- **Sin intermediarios**: la app se comunica solo con `https://eminus.uv.mx` (y con `dsia.uv.mx` / `dsiapes.uv.mx` al usar MiUV). No tiene servidor propio, analítica, publicidad ni SDK de terceros.
- **Autenticación cifrada**: el acceso realiza un único `POST /eminusapi/api/auth` y cifra la contraseña con CommonCrypto siguiendo el protocolo oficial de Eminus. La clave pública del protocolo viene incluida en la app; si Eminus cambia ese contrato, será necesario actualizarla.
- **Llavero solo en este dispositivo**: el token se guarda en el llavero con `AfterFirstUnlockThisDeviceOnly`. Si activas **Mantener sesión iniciada**, también guarda usuario y contraseña para renovar antes del vencimiento (y comprueba la vigencia al volver de segundo plano). Una contraseña incorrecta pide entrar de nuevo, y una renovación nunca cambia de cuenta ni reactiva una sesión cerrada.
- **Privacidad del App Group**: `group.mx.hiram.EminusGlass.Experiment` comparte únicamente títulos, cursos, fechas y una clave de cuenta calculada con SHA-256. No comparte el token, la contraseña, la foto ni el texto de las entregas. Desactivar los widgets elimina esa copia, y el modo `--demo` no publica agenda, no programa avisos ni inicia Actividades en vivo.
- **Caché protegida por cuenta**: se almacena en Application Support con protección de datos de iOS y archivos separados por cuenta. La app muestra esa copia desde el primer cuadro, lanza hasta seis consultas de actividades en paralelo y actualiza cursos anteriores una vez al día. Vuelve a consultar al regresar si pasaron cinco minutos y permite deslizar hacia abajo para actualizar.
- **Limpieza completa**: cerrar sesión borra credenciales, caché local, datos compartidos y avisos propios. Reinstalar la app descarta las credenciales de la instalación anterior. Las marcas de lista y archivada solo viven en el dispositivo.

En cuanto al manejo de respuestas de la API, la app distingue un borrador de una entrega mediante `idEstado` o `estadoEntrega` (una fecha por sí sola no convierte el estado `0` en entrega) y trata el `404` con `"No se encontraron actividades"` como lista vacía sin ocultar otros `404`.

## Requisitos

- **Dispositivo o simulador**: iPhone o iPad con **iOS / iPadOS 26 o posterior**.
- **Herramientas de compilación**: Xcode (con runtime de simulador iOS 26 o posterior) y [XcodeGen](https://github.com/yonaskolb/XcodeGen).
- **Tipografía Allo (opcional)**: Allo no está incluida en el repositorio por licencia. Para incluirla, copia `Allo-Regular.otf`, `Allo-Medium.otf`, `Allo-SemiBold.otf`, `Allo-Bold.otf`, `Allo-ExtraBold.otf` y `Allo-Black.otf` en `Resources/Fonts/` antes de generar el proyecto. Sin esos archivos la app compila sin errores y los títulos usan la tipografía del sistema.
- **Firma en dispositivo físico**: al compilar para tu iPhone o iPad, habilita el App Group `group.mx.hiram.EminusGlass.Experiment` tanto para el identificador de la app como para `EminusWidgets` en tu equipo de firma. La extensión ya viene incluida en el proyecto generado.

## Compilar y ejecutar

Con Xcode y XcodeGen instalados, puedes compilar y lanzar la app en el simulador desde la terminal:

```sh
./run-sim.sh                        # cuenta real en iPhone (simulador "Eminus · prueba")
./run-sim.sh --demo                 # datos de ejemplo, sin red
./run-sim.sh --ipad --demo          # iPad Pro o Air de 11" (simulador "Eminus · iPad")
./run-sim.sh --demo-miuv-signed-out # bienvenida de MiUV sin red ni credenciales reales
```

Si prefieres abrirla en Xcode o instalarla en tu dispositivo, genera el proyecto con `xcodegen generate`, abre `Eminus.xcodeproj` y ejecuta el esquema `Eminus`.

**Nota sobre el identificador histórico:** la app tiene proyecto, identificador y sesión propios (antes vivía en `EminusGlass/` del repositorio `BetterThanEminus`). Conserva el bundle ID `mx.hiram.EminusGlass.Experiment` para actualizar instalaciones existentes sin perder sus datos; es un identificador histórico, no una versión experimental.

## Comprobar

Para ejecutar todas las comprobaciones locales y la suite de pruebas en simulador:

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

Qué cubre cada conjunto de pruebas:

- **Acceso y API**: exigen una única petición a `/auth` y cubren caché, separación de cuentas, fallos parciales, perfil rechazado o sin conexión, nombre antes que la foto, borradores, rutas de descarga y envíos JSON/multipart con archivos ficticios.
- **Sesión**: usan un llavero separado y comprueban el vencimiento sin conexión, conservando la cuenta y los datos guardados.
- **Integraciones de iOS**: cubren selección de entregas, ventana de 8 horas, planificación y límite de recordatorios, enlaces, aislamiento de cuenta, transiciones del widget y configuración.
- **Interfaz**: recorren SwiftUI con datos de ejemplo, abren actividades mediante enlaces, recorren los ajustes de iOS y verifican que no haya vistas web.

Los permisos del sistema, la entrega de notificaciones y el comportamiento de la Isla Dinámica con la app suspendida requieren validación adicional en un iPhone físico.

Las lecturas reales investigadas el 23 de octubre de 2026 cubren perfil, foto, cursos, docentes, actividades y contenido. La sesión de investigación venció antes de terminar la conversión nativa y no se ha validado un envío real.

### Rendimiento

- **Agenda y widgets**: la app conserva el orden por fecha y los textos normalizados de búsqueda mientras no cambien las actividades, reutiliza grupos en Hoy y construye la agenda de widgets solo al sincronizar.
- **Consultas y caché**: las actualizaciones simultáneas con el mismo token comparten consulta, guardar una entrega fuerza una lectura posterior, y perfil y foto se refrescan por separado. La codificación y escritura de caché ocurren fuera del hilo principal; las lecturas y el cierre de sesión esperan las escrituras previas conservando formato, separación por cuenta y protección de archivos.

Medición local del 23 de octubre de 2026 con `swiftc -O`, 10 cursos y una foto sintética de 500 KB (mediana de 7 series de 10 operaciones, misma suma de comprobación antes y después; mide CPU con datos sintéticos, sin red ni FPS en iPhone):

| Operación con 3,000 actividades | Antes | Después |
| --- | ---: | ---: |
| Preparar agenda | 4.99 ms | 0.37 ms |
| Agrupar por fecha | 7.80 ms | 3.15 ms |
| Ejecutar 6 búsquedas | 52.76 ms | 7.91 ms |
| Preparar datos del widget | 12.86 ms | 0.52 ms |
| Consultar pendientes y próxima entrega de 10 cursos | 3.82 ms | 0.28 ms |
| Marcar y desmarcar una actividad (hilo principal) | 12.72 ms | 0.04 ms |

El tiempo posterior de marcado mide la puesta en cola; la escritura a disco concluye después. Para repetir la medición con 300 y 3,000 actividades:

```sh
swiftc -O -D GLASS_PERFORMANCE_CHECKS -parse-as-library \
  Sources/Core/Models.swift Sources/Core/EminusAPI.swift Sources/Core/NetworkQoS.swift Sources/Core/NativeAPI.swift Sources/Core/FileBundle.swift \
  Sources/Core/EminusText.swift Sources/Core/CampusCache.swift Sources/Core/CampusStore.swift Sources/Core/SystemAgenda.swift \
  Shared/GlassAgenda.swift Tests/PerformanceChecks.swift -o /tmp/eminus-glass-performance
/tmp/eminus-glass-performance
```

## Para la Universidad Veracruzana

Si trabajas en la UV, por ejemplo en la DGTI o en el equipo de Eminus, y ves algo en la forma en que la app usa la plataforma que deba corregirse, escríbeme y lo atiendo cuanto antes. La [ficha técnica](docs/ficha-tecnica-dgti.md) resume qué servidores consulta, cómo maneja las credenciales y qué escrituras hace.

También me interesa colaborar con la universidad: llevar la app a más estudiantes, integrarla de forma oficial o desarrollar algo nuevo. Si quieren contratarme para eso, con gusto platicamos.

- **Correo UV**: [zs23014120@estudiantes.uv.mx](mailto:zs23014120@estudiantes.uv.mx)
- **Correo personal**: [manzanita77723@gmail.com](mailto:manzanita77723@gmail.com)
- **GitHub**: [@Hiramrr](https://github.com/Hiramrr)
- **Reportes técnicos**: [issues del repositorio](https://github.com/Hiramrr/Eminus_iOS/issues)

## Documentación

- [docs/api.md](docs/api.md) — Rutas, cifrado del acceso, descargas y contratos investigados de Eminus.
- [docs/miuv.md](docs/miuv.md) — Integración con MiUV (`dsia.uv.mx` y `dsiapes.uv.mx`), páginas consultadas y límites.
- [docs/ficha-tecnica-dgti.md](docs/ficha-tecnica-dgti.md) — Resumen técnico sobre red, credenciales, escrituras y riesgos conocidos.
- [docs/guia-android.md](docs/guia-android.md) — Guía del protocolo de Eminus orientada a una implementación en Android.

### Estructura del repositorio

```text
Sources/Core/    API, autenticación nativa, llavero, caché y almacén
Sources/Views/   pantallas SwiftUI y vistas previas de archivos
Shared/          agenda compartida, enlaces, App Intents y atributos de ActivityKit
Widgets/         widgets, controles y vistas de la Actividad en vivo
Configuration/   Info.plist y App Group de app y extensión
Tests/           comprobaciones de API, modelos, sesión, rendimiento e interfaz
docs/            documentación técnica y capturas de pantalla
```
