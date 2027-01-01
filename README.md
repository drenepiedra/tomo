# Tomo

Lector minimalista de manga, comics, libros y documentos para Android, hecho con Flutter.
Interfaz inspirada en iOS: tipografía limpia, superficies suaves, modo claro/oscuro,
biblioteca tipo estantería y lector a pantalla completa.

Probado con **Flutter 3.47.7 / Dart 3.13.5**: `flutter analyze` sin errores,
15 tests en verde y APK debug generado correctamente.

## Funciones

- Biblioteca con portadas, buscador, filtros (leyendo, favoritos, comics, libros) y orden configurable.
- Importación múltiple desde el selector del sistema (CBZ, CBR, PDF, EPUB y DOCX).
- Importación de una **carpeta completa**: recorre subcarpetas, detecta los tomos compatibles y
  los añade de una vez. La carpeta aparece como una colección en la biblioteca y los tomos
  quedan dentro, sin mezclarse con los archivos sueltos. Los archivos SAF se copian de uno
  en uno para no duplicar toda la carpeta en el almacenamiento de la app.
- Vista de biblioteca conmutable entre **cuadrícula de portadas** y **lista compacta**; la
  preferencia se guarda.
- Márgenes inferiores adaptados a la barra de navegación del sistema en las hojas modales
  (importar, ajustes, detalles, índice y marcadores).
- Agrupación por serie y tomo: al terminar un tomo, el lector ofrece un botón para abrir el
  siguiente tomo de la misma serie. Las series que ya estaban importadas se agrupan
  automáticamente en una carpeta si hay dos o más tomos.
- Selector sin filtro MIME: cualquier archivo se puede elegir y Tomo valida la extensión
  dentro de la app. Esto evita que Android oculte o bloquee los `.cbr`, que no tienen un
  MIME fiable.
- Barra superior de los lectores con efecto glass hasta el borde superior, incluida la zona
  de la barra de estado.
- Zoom con pellizco y doble toque en páginas, con mayor resolución de renderizado; en modo
  tira vertical, doble toque abre la página actual en un visor ampliable.
- Diagnóstico visible al importar CBR: formato RAR4/RAR5, contraseña, multivolumen,
  archivos sólidos, número de entradas e imágenes, cabeceras dañadas y espacio libre.
- Detección automática del formato, extracción de páginas, portada y metadatos.
- Progreso por título, reanudación automática y tarjeta «Continuar leyendo».
- Favoritos, marcadores por página, renombrar, borrar y reiniciar progreso.
- Lector de comics/PDF:
  - Página a página con deslizamiento o tira vertical continua.
  - Dirección manga (derecha a izquierda) u occidental.
  - Zoom con pellizco y doble toque, fondos negro/gris/blanco, brillo del lector.
  - Salto a página, marcadores, pantalla inmersiva y pantalla siempre encendida.
- Lector de EPUB/DOCX:
  - Índice de capítulos y navegación anterior/siguiente.
  - Temas claro, sepia y oscuro; fuente con/sin serifas, tamaño e interlineado.
  - Texto seleccionable e imágenes del documento.
- Ajustes persistentes (tema, dirección, modo, tipografía, orden).
- Todo se procesa y guarda en el dispositivo. Sin permisos de almacenamiento (selector SAF).

## Formatos

| Formato | Contenido | Notas |
| --- | --- | --- |
| CBZ | ZIP de imágenes | Orden natural de páginas (1, 2, 10…) |
| CBR | RAR de imágenes | RAR 4 y RAR 5 con `junrar` 8.1.2 nativo; si el .cbr es en realidad un ZIP se detecta solo. El diálogo muestra el diagnóstico de la extracción. |
| PDF | Documentos y comics | Renderizado nativo con `pdfx` |
| EPUB | Libros electrónicos | Índice, capítulos e imágenes |
| DOCX | Word moderno | Texto, títulos, tablas básicas e imágenes |

No se admiten archivos con DRM/contraseña ni el formato antiguo `.doc`.

## Diagnóstico de CBR

Al importar un CBR, Tomo mantiene abierto el diálogo para mostrar:

- Nombre, tamaño y origen del archivo (ruta directa, SAF o copia temporal).
- Formato real: RAR4, RAR5, ZIP o desconocido.
- Si está sólido, cifrado, protegido con contraseña o es multivolumen.
- Número de entradas, imágenes y cabeceras dañadas.
- Espacio libre en el almacenamiento de la app.

Si falla, el mensaje indica si es contraseña, multivolumen, archivo dañado, ausencia de
imágenes o falta de espacio. Los CBR multivolumen se detectan y se explican, pero todavía
no se reconstruyen automáticamente; para importarlos hay que unirlos antes a un solo RAR.
Los CBR con contraseña tampoco se abren todavía.

## Requisitos

- Flutter **3.38 o superior** (probado con 3.47.7). Dart 3.10+.
- JDK 17 o superior (probado con JDK 21; el proyecto compila a Java 17).
- Android SDK **Platform 36** y Build-Tools 36.
- NDK: el proyecto fija `27.1.12297006` (el instalado en este equipo). Si tienes otro,
  cambia `ndkVersion` en `android/app/build.gradle.kts`. El aviso que menciona NDK 28.2
  es informativo y no impide compilar.
- Android 8.0 (API 26) o superior en el dispositivo.

## Compilar

1. Extrae el ZIP y entra en la carpeta `tomo`.
2. Descarga dependencias:
   ```bash
   flutter pub get
   ```
3. Compila/ejecuta:
   ```bash
   flutter run
   ```
   o bien:
   ```bash
   flutter build apk --debug
   ```
   El APK queda en `build/app/outputs/flutter-apk/app-debug.apk`.

`android/local.properties` no se incluye porque es específico de cada equipo. Flutter lo
genera al ejecutar `flutter run` o `flutter build`. Si abres primero Android Studio y la
sincronización se queja de `flutter.sdk`, ejecuta antes `flutter pub get` y `flutter run`
en la terminal, o `flutter create --platforms=android .` (no sobrescribe archivos existentes).

### Release para Google Play

La firma se lee de `android/key.properties`, que no se sube al repositorio. Copia en `android/`
ese archivo y el almacén `tomo-upload.jks`, sube el número tras el `+` en `version`
(`pubspec.yaml`) y ejecuta:

```bash
flutter build appbundle --release
```

El AAB queda en `build/app/outputs/bundle/release/app-release.aab`. Sin `key.properties` se firma
con la clave debug y Google Play lo rechaza.

### Redes con proxy / Google Maven bloqueado

Este equipo tiene un proxy que bloquea `dl.google.com`. El proyecto ya está preparado:

- `android/settings.gradle.kts` y `android/build.gradle.kts` usan los mirrors de Aliyun
  (`maven.aliyun.com`) antes de los repositorios oficiales.
- Algunos plugins (`pdfx`, `android_file_picker`) declaran su propio `buildscript` con
  `google()`. Para cubrirlos hay un init script de Gradle en
  `tool/gradle-mirror.init.gradle`. Cópialo a:
  ```
  %USERPROFILE%\.gradle\init.d\gradle-mirror.init.gradle
  ```
  En este equipo ya queda instalado como `opencode-aliyun-mirror.gradle`.
- Para pub/Flutter:
  ```powershell
  $env:PUB_HOSTED_URL="https://pub.flutter-io.cn"
  $env:FLUTTER_STORAGE_BASE_URL="https://storage.flutter-io.cn"
  flutter pub get
  ```

Si tu red no bloquea nada, puedes borrar los mirrors y el init script; el proyecto también
funciona con `google()` y `mavenCentral()` normales.

Si otro proyecto dejó un `%USERPROFILE%\.gradle\init.gradle` global que añade un repositorio
`localM2` a todos los proyectos, Gradle puede fallar con «prefer settings repositories».
Desactívalo temporalmente para compilar Tomo o limita ese repositorio a los grupos de aquel
proyecto.

### SDK Platform 36 en este equipo

El SDK instalado solo tenía `android-36` y `android-37.0`. Para compilar en este equipo se
creó una copia local `platforms/android-36` y se ajustó `pdfx` a `compileSdk 36` en la caché
de pub. En un equipo normal, instala **Android SDK Platform 36** y **Platform 35** (pdfx usa
35 por defecto) desde el SDK Manager de Android Studio.

## Versiones Android

- Gradle 9.4.1 · AGP 9.2.1 · Kotlin 2.2.21 (declarado en `settings.gradle.kts`).
- `compileSdk = 36`, `targetSdk = 36`, `minSdk = 26`, Java 17.
- `android.newDsl=false` y `android.builtInKotlin=false` (compatibilidad Flutter).
- Flutter 3.47.7 muestra un aviso de que 9.4.1/9.2.1 «will soon be dropped»; es solo un
  aviso y la compilación termina correctamente.

## Estructura

```
lib/
  main.dart / app.dart         Punto de entrada y MaterialApp
  theme.dart                   Colores y tipografía estilo iOS
  models/                      Book, ImportCandidate, ReaderSettings, DocumentContent, DocBlock
  state/app_state.dart         Biblioteca, progreso, importación y persistencia
  services/
    storage_service.dart       Almacenamiento privado (MethodChannel nativo)
    comic_extractor.dart       Extracción CBZ y normalización CBR
    pdf_page_loader.dart       Renderizado y caché de páginas PDF
    document_loader.dart       Carga EPUB/DOCX en isolates
    parsers/                   Parsers propios de EPUB, DOCX y utilidades XML
    native_bridge.dart         Canal con Android (RAR, almacenamiento, pantalla)
  screens/
    home_screen.dart           Biblioteca
    settings_screen.dart       Ajustes
    reader_screen.dart         Selector de lector
    readers/comic_reader.dart  Lector de comics y PDF
    readers/text_reader.dart   Lector de EPUB y DOCX
  widgets/                     Portadas, controles, hojas y diálogos
android/
  app/src/main/java/com/tomo/reader/MainActivity.java
  app/src/main/java/com/tomo/reader/RarInspector.java  Extracción y diagnóstico RAR (Java puro)
  app/src/main/java/com/tomo/reader/FolderInspector.java  Recorrido SAF de carpetas
  app/src/main/res/            Iconos, splash y estilos
tool/gradle-mirror.init.gradle Init script opcional para redes restringidas
test/parsers_test.dart         Tests de CBZ, EPUB y DOCX
```

## Datos de la app

Se guardan en el almacenamiento privado (`getFilesDir()`):

- `tomo_library.json`: biblioteca y ajustes.
- `books/<id>/source.*`: archivo original importado.
- `books/<id>/pages/`: páginas extraídas de CBZ/CBR.
- `books/<id>/cover.*`: portada.
- `books/<id>/epub/` y `books/<id>/media/`: recursos de EPUB/DOCX.

Desinstalar la app borra la biblioteca. Los archivos originales del dispositivo no se tocan.

## Verificación realizada

- `flutter analyze`: 0 errores (solo avisos de deprecación de `material.dart` en Flutter 3.50).
- `flutter test`: 15/15 tests (extracción CBZ, EPUB con índice/portada, DOCX con estilos/imágenes,
  validación de importación, diagnóstico RAR, series/tomos, carpetas SAF, siguiente tomo y
  vista de biblioteca).
- `flutter build apk --debug`: correcto, APK generado.
