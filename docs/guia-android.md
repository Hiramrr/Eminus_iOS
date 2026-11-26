# Cómo habla Eminus Glass con Eminus (guía para portarlo a Android)

Eminus Glass es una app nativa de iPhone (SwiftUI). No usa WebView: hace peticiones HTTP directas a la API que usa el sitio oficial de Eminus y pinta los datos con vistas nativas. Para Android puedes hacer exactamente lo mismo con OkHttp/Retrofit (o Ktor) y Jetpack Compose.

Todo lo de aquí se sacó del frontend oficial de Eminus y se probó con una cuenta de alumno. Las escrituras (entregas, mensajes, foros) se copiaron del código del cliente oficial, pero no se probaron contra cuentas reales.

## 1. Bases de la API

| Nombre | URL base | Para qué |
| --- | --- | --- |
| Principal ("legacy") | `https://eminus.uv.mx/eminusapi/api` | Login, perfil, contenido, integrantes, foros, exámenes, seguimiento, salas |
| Nueva | `https://eminus.uv.mx/eminusapi8/api` | Cursos, actividades, entregas, bandeja de mensajes |
| Imágenes | `https://eminus.uv.mx/eminusapi/` | Fotos de perfil y miniaturas (sin `api` al final) |

Todas las peticiones (menos el login y las imágenes) llevan:

```
Authorization: Bearer <accessToken>
Accept: application/json
```

## 2. Login

```
POST https://eminus.uv.mx/eminusapi/api/auth
Content-Type: application/json

{ "username": "zs12345678", "password": "<contraseña cifrada>" }
```

La contraseña **no** va en texto plano. Se cifra igual que lo hace el formulario oficial (CryptoJS):

1. Recorta espacios de la contraseña.
2. Genera 16 bytes aleatorios de sal y 16 de IV.
3. Deriva una llave de 32 bytes con **PBKDF2-HMAC-SHA1**, 100 iteraciones, usando como "contraseña" la clave pública de la app `ow7dxys8glfor9tnc2ansdfo1etkgjcv` y la sal.
4. Cifra la contraseña (UTF-8) con **AES-256-CBC + PKCS7** usando esa llave y el IV.
5. Manda `base64(sal + iv + cifrado)`.

Ejemplo en Kotlin:

```kotlin
import android.util.Base64
import java.security.SecureRandom
import javax.crypto.Cipher
import javax.crypto.SecretKeyFactory
import javax.crypto.spec.IvParameterSpec
import javax.crypto.spec.PBEKeySpec
import javax.crypto.spec.SecretKeySpec

const val APP_KEY = "ow7dxys8glfor9tnc2ansdfo1etkgjcv"

fun sealPassword(password: String, salt: ByteArray = random(16), iv: ByteArray = random(16)): String {
    val spec = PBEKeySpec(APP_KEY.toCharArray(), salt, 100, 256)
    val key = SecretKeyFactory.getInstance("PBKDF2WithHmacSHA1").generateSecret(spec).encoded
    val cipher = Cipher.getInstance("AES/CBC/PKCS5Padding") // PKCS5 en Java = PKCS7 para AES
    cipher.init(Cipher.ENCRYPT_MODE, SecretKeySpec(key, "AES"), IvParameterSpec(iv))
    val encrypted = cipher.doFinal(password.trim().toByteArray(Charsets.UTF_8))
    return Base64.encodeToString(salt + iv + encrypted, Base64.NO_WRAP)
}

private fun random(n: Int) = ByteArray(n).also { SecureRandom().nextBytes(it) }
```

Para comprobar tu implementación hay un vector de prueba en `Tests/AuthChecks.swift`: con la llave `"llave-app"` (en lugar de `APP_KEY`), contraseña `"Secreto-123"`, sal = bytes 0…15 e IV = bytes 16…31, el resultado debe ser:

```
AAECAwQFBgcICQoLDA0ODxAREhMUFRYXGBkaGxwdHh9oZfiMRxMgnOyLHb3eoy2D
```

### Respuesta del login

Puede llegar como objeto, como arreglo (se toma el **último** elemento) o envuelta en `contenido`. Lo que importa:

- `accessToken`: un JWT. Es el Bearer de todo lo demás.
- `estadoUsuarioChecar`: si vale `2`, Eminus pide cambiar la contraseña; trátalo como error.

Códigos: `429` = demasiados intentos; cualquier otro `4xx` = usuario o contraseña incorrectos; `5xx` = error del servidor.

### El JWT

No hace falta verificar la firma. Decodifica la parte del medio (base64url) para leer:

- `exp`: vencimiento (segundos Unix).
- La cuenta del usuario: el primer campo no vacío entre `nameid`, `unique_name`, `sub`, `email`, `idPersona`, `matricula`. Se usa en `/Seguimiento/SegDetalle/{curso}/{usuario}` y para saber si un mensaje es tuyo.

### Renovar la sesión

El `POST /refresh` del sitio oficial no es fiable. Eminus Glass, si el usuario activa "Mantener sesión iniciada", guarda usuario y contraseña en el llavero y **vuelve a hacer login 5 minutos antes de que venza el token**. En Android, guarda las credenciales con EncryptedSharedPreferences o Keystore. Si una consulta devuelve `401`, renueva y reintenta; si la renovación falla, manda al login.

## 3. Rutas de lectura (GET)

`{curso}` es `idCurso`, `{actividad}` es `idActividad`.

| Base | Ruta | Qué devuelve |
| --- | --- | --- |
| Nueva | `/Course/getAllCourses` | `contenido[]`, cada uno con un objeto `curso`: `idCurso`, `nombre`, `codigoHexa` (color), `ruta` (imagen), `fechaTerminoEpoch`, `archivado` |
| Nueva | `/Activity/getActividadesEstudiante/{curso}` | `contenido[]` con actividades: fechas, `estadoEntrega`, `idEstado`, `calificacion`, `valor` |
| Nueva | `/Activity/getActividadEstudiante/{curso}/{actividad}` | Detalle: enunciado, `archivosActsConTamano`, `idEquipo`, `idRubricaUtilizada` |
| Nueva | `/Activity/getActUsuarioMiRevision/{curso}/{actividad}/{equipo}/{rubrica}` | Tu entrega, retroalimentación, nota y archivos. Usa `0` si equipo o rúbrica son null |
| Nueva | `/MessageCenter/GetListadoMensajes/1/{curso}` | Bandeja del curso (`0` = todas) |
| Nueva | `/MessageCenter/folders/{curso}` | Carpetas, en `data[]` |
| Principal | `/Usuario/getUsuario` | Perfil: `nombre`, `paterno`, `materno`, `correo`, `ruta` (foto) |
| Principal | `/Usuario/getIntegrantesRes/{curso}/1` | Docentes del curso |
| Principal | `/Usuario/getIntegrantes/{curso}` | Integrantes: nombre, `tipoPerfil`, `correo`, `ruta`, `ultimoAcceso` |
| Principal | `/Contenido/getUnidades/{curso}/0` | Unidades del contenido |
| Principal | `/Contenido/getElementos/{curso}/{unidad}` | Elementos de una unidad |
| Principal | `/Contenido/getElemento/{curso}/{elemento}` | Detalle de un elemento (HTML, enlaces, adjuntos) |
| Principal | `/Foro/getForos/{curso}/0` | Foros, con `totalComentarios` y `nuevosComentarios` |
| Principal | `/Foro/getComentariosForo/{curso}/{foro}` | Comentarios de un foro |
| Principal | `/centromensajes/GetMensajeDetalle/{mensaje}` | Mensaje y sus respuestas; `remitente`, `destinatarios` |
| Principal | `/Examen/getExamenesEst/{curso}` | Exámenes: fechas, `tiempo`, `calificacion`, `valor` |
| Principal | `/Seguimiento/SegDetalle/{curso}/{usuario}` | Tu avance: `totalRecursos`, `totalPuntos`, `detalle.actividades/foros/examenes` |
| Principal | `/Global/NotificacionesUsuario` | Contadores de nuevos mensajes, actividades, foros, exámenes |
| Principal | `/SalonInteractivo/getSalonesInteractivos/{curso}/0`, `salonInteractivoTeams/{curso}`, `getSalonZoomEst/{curso}`, `getSalonOtros/{curso}` | Reuniones y enlaces |

### Detalles de las respuestas que conviene saber

- Las listas llegan como arreglo directo, dentro de `contenido` o dentro de `data`. Haz un parser que acepte las tres formas.
- `204` = lista vacía.
- `GET /Activity/getActividadesEstudiante` sin actividades responde `404` con `{"codigo":404,"salida":"No se encontraron actividades"}`. Trátalo como lista vacía.
- `401` = sesión vencida. `403` = tu rol no tiene permiso (p. ej. `SeguimientoConcentradoCal` con alumno).
- Estado de entrega (`idEstado` / `estadoEntrega`): `0` o null = sin entregar, `1` = entregada sin revisar, `3` = revisada. `estadoAct` es vigencia (1 vencida, 2 vigente, 3 por iniciar, 4 prórroga), no si entregaste.
- `calificacion = 0` es una nota válida, no "sin nota".
- `ultimoAcceso` viene sin zona horaria (`2026-10-23T01:13:46.35`); interprétalo como hora local.
- Fotos: `ruta` puede venir como `\profiles\foto.png` o `/thumbnail/usuario/foto.png`. Cambia `\` por `/`, quita la barra inicial y pégalo a la base de imágenes. No necesitan token.
- Las descripciones vienen en HTML. Glass las convierte a texto y enlaces; no ejecuta scripts.

## 4. Descargas (GET con Bearer)

| Archivo | Ruta |
| --- | --- |
| Adjunto de contenido | Principal `/contenido/descargaElementoArchivo/{curso}/{elemento}/{idArchivosElementos}` |
| Adjunto de mensaje | Principal `/centromensajes/descargaCentroMensajesArchivo/{mensaje}/{archivo}` |
| Archivo de actividad | Nueva `/Activity/descargaArchivo/{curso}/{actividad}/{archivo}/{tipo}` |

En actividades, `tipo` es `1` = tu entrega (`idArchivosEntregas`), `2` = enunciado (`idArchivosActividades`), `3` = revisión (`idArchivoActividadRevision`). El nombre visible viene en `nombreOriginal`. Si la respuesta es `text/html`, algo falló.

## 5. Escrituras (POST con Bearer)

### Guardar o enviar una entrega

```
POST https://eminus.uv.mx/eminusapi8/api/Activity/InsertaActividadEntrega
Content-Type: application/json

{
  "idActividad": 123,
  "idCurso": 456,
  "idEquipo": 0,            // 0 si es individual
  "idActividadEntrega": 0,  // 0 para crear; el id existente para actualizar
  "texto": "<p>Mi respuesta</p>",
  "esBorrador": 1,          // 1 = borrador, 0 = enviar
  "visible": true
}
```

Respuesta: `respuestaFechaEntrega.estado` (200 o 201) y `respuestaFechaEntrega.salida` (el id de la entrega).

### Subir archivos a una entrega

```
POST https://eminus.uv.mx/eminusapi8/api/Activity/adjuntarEntrega?idCurso={curso}&idActividad={actividad}&idActividadEntregas={entrega}
Content-Type: multipart/form-data; boundary=...

campo "files" con el archivo y su nombre original
```

Orden que usa Glass cuando hay archivos: guardar como borrador (para obtener el id) → subir archivos → enviar con `esBorrador: 0`. Límite que pone la app: 25 MB por archivo.

### Responder un mensaje

```
POST https://eminus.uv.mx/eminusapi/api/centromensajes/insertaActualizaMensaje

{
  "asunto": "RE: Asunto original",
  "destinatarios": [ <objeto del remitente tal como llegó en GetMensajeDetalle> ],
  "destinatarioscc": [],
  "idMensaje": 0,
  "mensaje": "<p>Texto</p>",
  "idMensajeCarpeta": 1,
  "idMensajePadre": <id del mensaje original>
}
```

### Comentar en un foro

```
POST https://eminus.uv.mx/eminusapi/api/Foro/InsertaComentarioForo

{ "listaArchivos": [], "IdComentarioForo": 0, "Descripcion": "<p>Texto</p>", "IdPadre": 0, "IdCurso": 456, "IdForo": 789 }
```

Respeta las mayúsculas de este cuerpo. En todas las escrituras, revisa también el JSON de respuesta: si trae `codigo` o `estado` ≥ 400, fue un error aunque el HTTP sea 200.

## 6. MiUV (opcional)

MiUV (`https://dsia.uv.mx/MIUV/`) no tiene API: es ASP.NET WebForms. Glass hace login con un POST del formulario (`__VIEWSTATE`, `__EVENTVALIDATION`, `txtUser`, `txtPassword`), sigue las redirecciones a `dsiapes.uv.mx` y lee el HTML de las páginas del horario, credencial, calificaciones, avance y exámenes por sus `id`. Todo el detalle está en `docs/miuv.md` y el código en `Sources/Core/MiUV.swift`.

## 7. Recomendaciones para la versión Android

- Usa un cliente HTTP sin caché ni cookies para Eminus; todo va por el Bearer.
- Pide las actividades de varios cursos en paralelo (Glass hace hasta 6 a la vez).
- Guarda una caché local por cuenta para mostrar datos al abrir y actualizar en segundo plano.
- No guardes el token ni la contraseña en texto plano.
