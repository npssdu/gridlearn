# GridLearn (Flutter)

Bingo de vocabulario inglés ↔ español, portado desde la versión web original (React + Tailwind) a Flutter para **móvil, tablet y web** (más escritorio Windows).

## Funciones

- **Cuentas:** registro e inicio de sesión (correo y contraseña) con Supabase Auth, recuperación de contraseña y cierre de sesión. Cada usuario ve solo sus datos.
- **Título opcional** del vocabulario; aparece sobre la grilla y también al **imprimir / exportar a PDF**.
- **Guardar** bingos y volver a abrirlos o **repasarlos** (evaluación) desde *Guardados › Mis bingos*. Aparte, *Guardados › Palabras aprendidas* reúne las palabras de los planes que ya aprendiste.
- **Limpiar** sobre la grilla quita todas las palabras para empezar otra.
- **Imágenes en la grilla (opcional):** cada casilla puede mostrar en el centro un icono alusivo a la palabra (house 🏠, dog 🐕; 4814 de las 6485 palabras del catálogo) o una **imagen propia** elegida del dispositivo, que se guarda solo en el dispositivo. El botón **Imágenes** permite ocultarlas. Ver [`docs/PLANES.md`](docs/PLANES.md#iconos-e-imágenes).
- **Evaluación con fondo desenfocado:** al empezar, todo lo de atrás se desenfoca y oscurece para que no se vean las palabras.
- Alta, edición y baja de palabras (inglés, traducción, fonética), guardadas en local.
- Grilla de bingo (las casillas no se marcan aquí: para jugar está el juego **Bingo** de la evaluación). Por defecto es de **5 columnas × 6 filas**; el botón con el tamaño (por ejemplo **5 x 6**) sobre la grilla permite elegir otra: 3 x 3, 4 x 4, 4 x 5, 5 x 5, 6 x 6 o a medida (3 a 6 columnas, 3 a 8 filas). El tamaño se recuerda por usuario. Cada palabra ocupa **una sola casilla**, por orden de llegada: la nueva va a la primera casilla libre (las libres muestran su número). Las palabras que no caben quedan solo en el listado.
- Cada fila tiene su propio color (`lib/theme/row_colors.dart`) para distinguirlas a simple vista.
- **Practicar por fila (opcional):** el botón a la izquierda de cada fila permite **difuminar** u **ocultar** el inglés (con su fonética) o el español de esa fila, para repasarla por tu cuenta. **Mostrar todas las filas** lo deshace. Los botones no salen al imprimir; las palabras tapadas sí, así sirve como hoja de práctica.
- **Imprimir / PDF:** el botón sobre la grilla abre el cuadro de impresión o guarda un PDF con *solo* la grilla, tal como se ve (colores y casillas marcadas incluidos).
- **Planes de aprendizaje** listos para usar (10 planes, 6485 palabras, lecciones de un cartón): 1000 palabras esenciales, Oxford A1–C1, NGSL (inglés general), NAWL (académico), TOEIC (trabajo) y BSL (negocios). Cada palabra trae traducción y **fonética AFI** (inglés americano). En cada lección eliges las palabras que quieres llevar a la grilla; quedan *en uso* y pasan a *aprendidas* cuando las aciertas todas en una evaluación (calificación perfecta). Ver [`docs/PLANES.md`](docs/PLANES.md).
- **Evaluación lúdica** con 5 juegos (**Bingo**: tu cartón para marcar, mezclar, cantar palabras y comprobar; Aventura, Relámpago, Parejas y Bingo cantado) y preguntas al azar en ambos sentidos: opción múltiple, verdadero/falso, ordenar letras y escribir. Puntos, rachas, vidas, estrellas y repaso de las falladas. Ver [`docs/EVALUACION.md`](docs/EVALUACION.md).

## Diseño responsive

| Tamaño | Ancho | Diseño |
|---|---|---|
| Móvil | < 600 px | Una columna, letra grande en las casillas y **barra flotante inferior** (Grilla, Palabras, Evaluar, Planes, Guardados) |
| Tablet | 600–1023 px | Igual que móvil, más ancho; listado a 2 columnas |
| Web / escritorio | ≥ 1024 px | **Riel lateral** con el mismo menú; grilla a la izquierda y formulario y listado a la derecha |

Los puntos de corte viven en `lib/layout/breakpoints.dart`.

## Estructura

```
lib/
  main.dart, app.dart        arranque y MaterialApp
  models/word.dart           modelo (JSON compatible con la versión web)
  logic/                     grilla del bingo y normalización de texto
  services/auth/             autenticación (Supabase y modo local)
  services/*_repository.dart vocabularios guardados (Supabase y local)
  services/draft_storage.dart borrador local por usuario
  services/grid_exporter.dart captura de la grilla → PDF / impresión
  state/vocab_controller.dart estado (ChangeNotifier)
  layout/breakpoints.dart    móvil / tablet / web
  screens/                   login, pantalla principal adaptable, mis vocabularios
  widgets/                   formulario, grilla, listado, evaluación
```

## Diseño

El lenguaje visual (paleta, tipografía, formas, logo) sale del logo en `assets/logo/` y está descrito en [`docs/DISENO.md`](docs/DISENO.md).

## Base de datos y despliegue

El esquema relacional (PostgreSQL con seguridad por filas) está en `supabase/migrations/`. La guía completa para **Supabase + Vercel / Render**, con seguridad y checklist, está en [`docs/DESPLIEGUE.md`](docs/DESPLIEGUE.md).

Sin configurar Supabase la app arranca en **modo local** (sin cuentas, datos solo en el navegador).

## Comandos

```bash
flutter pub get
flutter run -d chrome --dart-define-from-file=env.json   # web con Supabase (ver env.example.json)
flutter run -d chrome        # web en modo local, sin cuentas
flutter run                  # dispositivo/emulador
flutter test
flutter build web --release  # salida en build/web
```

> En Windows, compilar Android o escritorio exige activar el **Modo desarrollador**
> (`start ms-settings:developers`) para que Flutter pueda crear enlaces simbólicos.

Los iconos de lanzamiento se generan con `dart run flutter_launcher_icons` a partir de `assets/icon/`.
