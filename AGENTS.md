# Eminus nativo

La app debe usar SwiftUI y las API de Eminus directamente. Es una instrucción explícita del usuario.

- No añadir WebKit, WKWebView, UIWebView, iframes ni navegadores dentro de la app.
- No descargar HTML ni JavaScript del sitio para autenticar, navegar o descubrir endpoints durante la ejecución de la app.
- Las secciones deben tener vistas nativas. Las descripciones HTML se convierten a texto y enlaces, sin ejecutar scripts.
- Descargar documentos mediante URLSession y abrirlos con Quick Look o PDFKit. Los enlaces externos se abren en aplicaciones del sistema.
- Conservar pruebas del acceso mediante una única petición a la API y de las rutas nativas. No usar la página oficial como alternativa ante un error.

## Excepción para MiUV

MiUV (`dsia.uv.mx`) no tiene API. El usuario pidió el horario, la credencial y las calificaciones, así que solo para MiUV la app puede descargar el HTML de `login.aspx` y de las páginas `portales/estudiantes/*.aspx`, y leer los textos por su `id`. El acceso puede pasar la sesión a `dsiapes.uv.mx` por `login.aspx` y el escritorio `smutiles.aspx`; la app sigue esa cadena solo al entrar, sin leer el escritorio, y consulta las páginas en ese servidor. No debe ejecutar JavaScript, mostrar las páginas ni usar WebKit. Eminus mantiene la regla anterior. Los detalles están en `docs/miuv.md`.

Esta regla corresponde a todo este repositorio.
