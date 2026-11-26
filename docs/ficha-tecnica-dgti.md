# Eminus: ficha técnica

Cliente nativo de iPhone para Eminus 4, hecho por un estudiante de la Universidad Veracruzana. Es un proyecto personal y no oficial. Esta ficha resume cómo funciona y qué datos toca, para que DGTI pueda revisarlo.

## Qué es

- App de iOS 26 escrita en SwiftUI. Versión 0.6.0.
- Muestra agenda, cursos, actividades, calificaciones, contenido, foros, mensajes, exámenes (solo consulta), seguimiento y sala.
- Usa funciones de iOS: widgets, recordatorios locales, Actividad en vivo e Isla Dinámica, Siri y Atajos.
- No usa WebKit ni páginas embebidas. Todo pasa por las mismas API REST que usa el cliente web de Eminus.

## Red

- La app solo se conecta a `https://eminus.uv.mx`, rutas `/eminusapi` y `/eminusapi8`.
- No tiene servidor propio, analítica, publicidad ni SDK de terceros.
- El inicio de sesión es un único `POST /eminusapi/api/auth`. La contraseña se cifra igual que en el formulario oficial antes de enviarse.
- Hace como máximo 6 consultas de actividades a la vez. Las de cursos anteriores se actualizan una vez al día.

## Datos y credenciales

- El token se guarda en el llavero de iOS con `AfterFirstUnlockThisDeviceOnly`, así que no se respalda ni pasa a otro dispositivo.
- La contraseña solo se guarda si el estudiante activa "Mantener sesión iniciada". Sirve para renovar el token cada 2 horas.
- La caché usa la protección de datos de iOS, con archivos separados por cuenta.
- Los widgets reciben solo títulos, cursos, fechas y un identificador de cuenta derivado con SHA-256. No reciben token, contraseña, foto ni texto de entregas.
- Al cerrar sesión se borran las credenciales, la caché, los datos de los widgets y los avisos.

## Operaciones de escritura

- Entregas, borradores, adjuntos, comentarios en foros y respuestas a mensajes.
- Nada se envía sin que el estudiante pulse un botón. Antes de entregar, la app pide confirmación.
- Después de entregar, vuelve a consultar Eminus y solo muestra "Eminus registró tu entrega" si la API devuelve la actividad como entregada.
- Durante el desarrollo no se enviaron entregas, mensajes ni comentarios reales. Las escrituras se probaron con respuestas simuladas.

## Pruebas

- Pruebas automáticas de cifrado del acceso, manejo de errores (400, 401, 429 y 5xx), sesión y renovación, modelos, widgets y recordatorios.
- Pruebas de interfaz que comprueban que no hay vistas web y que la contraseña no sobrevive a reiniciar la app.

## Riesgos conocidos

- Depende de una API sin documentación pública. Si Eminus cambia una ruta o el cifrado del acceso, la app deja de funcionar hasta actualizarla.
- La llave del cifrado está incluida en la app, como en el JavaScript público de Eminus.
- Para el estudiante, pedir la contraseña institucional en una app no oficial se parece al phishing. Por eso la pantalla de acceso dice que la app no es oficial y a qué servidor se conecta.
- Aún no permite responder exámenes.

## Estado

No está publicada en la App Store. [Ajusta: quién la usa hoy, por ejemplo "solo yo" o "yo y N compañeros".]
