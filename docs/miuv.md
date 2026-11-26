# MiUV

Verificado el 23 de octubre de 2026 con una sesión de estudiante iniciada en el navegador. MiUV (`https://dsia.uv.mx/MIUV/`) es una aplicación ASP.NET WebForms en IIS. No tiene una API JSON para los datos escolares. Sus páginas se generan en el servidor y los periodos se cambian con postbacks. Eminus lee ese HTML con URLSession y expresiones regulares, sin WebKit ni JavaScript, y muestra los datos en vistas nativas.

## Acceso

1. GET `escritorio/login.aspx`. Responde con la cookie `ASP.NET_SessionId` (HttpOnly) y un formulario con `__VIEWSTATE`, `__VIEWSTATEGENERATOR`, `__EVENTVALIDATION` y los campos ocultos `hdmNavega`, `hdmSO`, `hdmDispo` y `hdmModCel`, que el sitio llena con el navegador y el dispositivo.
2. POST del mismo formulario con `txtUser`, `txtPassword` y `btnValidacion=Iniciar sesión`. No hay captcha. Con datos incorrectos responde 200 con el mismo formulario y sin mensaje en el HTML.
3. Con datos correctos responde 302 a `login.aspx` de **otro servidor**, `https://dsiapes.uv.mx/MIUV/Escritorio/login.aspx`, y deja la cookie `UVCookie` para `.uv.mx`. Ese servidor redirige al escritorio `smutiles.aspx` y abre ahí su propia `ASP.NET_SessionId`. Verificado con una cuenta real el 6 de noviembre de 2026.
4. Las páginas escolares solo responden en el servidor donde terminó la cadena. En `dsia.uv.mx` responden 302 a `Portales/errorpage.html`. Sin sesión, cualquier página responde 302 a `login.aspx?ReturnUrl=…`.

La app sigue la cadena del acceso paso a paso. Solo acepta HTTPS en `dsia.uv.mx` y `dsiapes.uv.mx`, y solo las rutas `escritorio/login.aspx`, `escritorio/smutiles.aspx` y las cinco páginas escolares. El escritorio se abre únicamente durante el acceso y no se lee su contenido. Después guarda el servidor final y consulta ahí las páginas. Cualquier otro destino detiene el acceso y el error muestra solo su ruta, sin la consulta. Una redirección a `login.aspx` o a `errorpage.html` se trata como sesión terminada. Si el servidor confirma la contraseña pero la credencial redirige a `login.aspx`, la contraseña no es válida. Antes de enviar la contraseña comprueba que el formulario contiene `__VIEWSTATE` y `__EVENTVALIDATION`. Una credencial sin nombre o matrícula se trata como respuesta desconocida y conserva la copia anterior.

La cuenta es la institucional (`zs…`). La app usa el usuario y la contraseña que "Mantener sesión iniciada" guarda en el llavero para Eminus. Si no existen o MiUV no los acepta, la pantalla MiUV los pide y solo los guarda en memoria. El 6 de noviembre de 2026 se probó el cliente con una cuenta real: horario, avance, exámenes y tres periodos de calificaciones.

## Navegación en la app

MiUV tiene una pestaña visible en la barra inferior del iPhone. El panel muestra la credencial, la fecha de actualización y cuatro filas con un resumen de horario, calificaciones, avance y exámenes. Cada fila abre una pantalla con título propio y botón para volver. Buscar está en la barra superior de Hoy y Cursos para evitar que iOS oculte pestañas en "Más".

La credencial en pantalla completa usa una composición vertical azul claro y verde, con foto, datos sin truncar y el QR original de MiUV. El nombre personalizado del saludo no la modifica. La hora amarilla bajo la credencial es la del dispositivo. El logotipo incluido procede del [manual gráfico de la UV, tomo de logosímbolo](https://www.uv.mx/comunicacionuv/files/2020/04/T120-Logosimbolo.pdf), página 3. La app no descarga ese documento ni otros recursos gráficos al ejecutarse.

Hoy muestra las clases que quedan para ese día y las anteriores del mismo día. Después de la última clase, muestra el siguiente día con clases, también durante el fin de semana. Tocar el horario abre ese día. El botón Credencial la abre en pantalla completa. Calificaciones tiene un acceso directo a las notas de MiUV. El enlace `eminusglass://miuv` abre el panel.

Sin acceso guardado, MiUV explica qué consulta y muestra el formulario al principio. Si falla una actualización, conserva los datos anteriores y muestra una acción para reintentar o volver a entrar. El menú "Usar otra cuenta de MiUV" pide las credenciales de nuevo sin reutilizar las anteriores. Los datos guardados siguen visibles hasta completar la consulta nueva.

Para revisar la bienvenida sin red ni credenciales reales, ejecuta `./run-sim.sh --demo-miuv-signed-out`. Cualquier usuario y contraseña no vacíos muestran después los datos ficticios. `--demo` abre directamente esos datos.

## Páginas de `portales/estudiantes/`

| Página | Contenido | Ids que lee la app |
| --- | --- | --- |
| `szicred.aspx` | Credencial electrónica | `lblNombreE`, `lblPrograma`, `lblCampus`, `lblMatricula`, `lblVigencia`. Foto en `img#…imgFoto2` y QR en `img#…imagen`, ambos como `data:…;base64` |
| `szihorc.aspx` | Horario del periodo actual | Por experiencia `i`, `dlHorario_lblCampoExp_i`, `lblCampoNRC_i`, `lblCampoCreditos_i`, `lblModalidad_i` y `lblCampoSituacion_i`. Por sesión `j`, `dlHorariosDias_i_lblCampo{Lunes…Sabado}_j`, `lblCampoEdificio_j`, `lblCampoSalon_j`, `lblCampoAcademico_j` y `lblCorreo_j`. El nombre se recorta a 30 caracteres |
| `szipalc.aspx` | Avance de créditos | `lblCreProgram`, `lblCreObt` y `lblCreXcu`. Por área (`Bg`, `Id`, `Fd`, `Ft`, `El`), `lbl{X}CrMin`, `lbl{X}CrOb`, `lbl{X}Por` y los títulos `lblTiArea{X}` y `lbltituTile{X}` |
| `szipaca2.aspx` | Calificaciones por periodo | Selector `ddlPeriodo` con códigos como `202701`. Por fila, `dlCalifica_lblMateria_i` (NRC y nombre completo), `lblCalifica_i` (solo con nota), `lblError_i` ("Sin Calificar"), `lblCar_i` (SI cuando está en kárdex), `lblFechaAprob_i`, `lblInscripción_i`, `lblModoExa_i` y `lblCreditos_i` |
| `szibec.aspx` | Calendario de exámenes | Tabla `gvCalendario`. Clases de celda `colNrc`, `colEEd`, `colFe`/`colHi` (ordinario), `coleFe`/`coleHi` (extraordinario), `coltFe`/`coltHi` (título), `colrFe`/`colrHi`, `colEdA`…`colEdD`, `colSalA`…`colSalD` y `colAca`. La app lee fecha y hora del ordinario, fechas de extraordinario y título, y `colEdA`/`colSalA` |
| `szigral.aspx` | Datos generales | Incluye CURP, NSS, domicilio y teléfono. La app no la consulta |

Para cambiar de periodo en Calificaciones, la app reenvía los campos ocultos de la página con `__EVENTTARGET` y el `name` del selector, `ctl00$content$wucCali$ddlPeriodo`, y el código del periodo. Solo aparecen los tres periodos más recientes.

## Otras rutas

- POST `escritorio/ajaxPersona.aspx`, `sRequest=getDeskMiuv&sParams=<usuario>`. Devuelve JSON con nombre, foto y la lista de sistemas del perfil. La app no lo usa.
- POST `escritorio/SMUTILES.aspx/encEminus4`. Cifra la matrícula para abrir Eminus 4. La app no lo usa.

## Límites

- Si la UV cambia los ids, la lectura queda vacía. Las comprobaciones de `Tests/MiUVChecks.swift` reproducen la estructura del 23 de octubre de 2026 con datos ficticios.
- El portal advierte que sus datos son informativos y no oficiales.
- La app consulta MiUV al abrir si la copia tiene más de seis horas. También puedes deslizar hacia abajo en la pantalla MiUV para actualizar. Cerrar sesión borra la copia.
- Las pruebas de interfaz recorren el panel, las cuatro secciones, la credencial, los accesos desde Hoy y Calificaciones, el enlace directo y el formulario de acceso. Las comprobaciones locales cubren el siguiente día de clases, notas pendientes, cambio de credenciales y caché por cuenta.
