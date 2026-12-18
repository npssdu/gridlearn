# Lenguaje de diseño de GridLearn

Todo sale del logo (`assets/logo/gridlearn_logo.svg`): una **grilla de celdas
redondeadas** sobre azul marino, con tres **fichas** de colores (A, birrete, B) y la
palabra *Grid* en azul marino + *Learn* en naranja.

La idea que guía la interfaz: **la grilla es el producto**. Las celdas vacías son
solo contorno; cuando se llenan se convierten en fichas de color.

## Logo y recursos

| Archivo | Uso |
|---|---|
| `assets/logo/gridlearn_logo.svg` | Logo completo (icono + palabra). Pantallas de acceso. |
| `assets/logo/gridlearn_mark.svg` | Solo el icono. Encabezado (web), evaluación, favicon. |
| `assets/icon/icon.png` | Icono de aplicación (esquinas redondeadas). |
| `assets/icon/icon_foreground.svg/png` | Primer plano del icono adaptable de Android. |
| `assets/icon/icon_maskable.svg` | Icono "maskable" a sangre (PWA). |

El SVG es una vectorización de la imagen original: la geometría simple (cuerpo,
celdas, fichas) está dibujada con las medidas exactas del logo y las letras, el
birrete y la palabra están trazados con Potrace. En código se usan los widgets de
`lib/widgets/brand_logo.dart`: `BrandMark`, `BrandLogo`, `BrandWordmark` y `BrandLockup`.

Los iconos PNG de `web/icons`, `web/favicon.png` y los de Android/iOS/Windows se
generan desde estos SVG (`dart run flutter_launcher_icons` para los de plataforma).

## Color

Medidos del logo (`lib/theme/app_theme.dart`, clase `AppColors`):

| Token | Valor | Rol |
|---|---|---|
| `navy` | `#1F325C` | Texto, acciones principales, superficies oscuras, "Grid" |
| `navySoft` | `#3F5B8B` | Contorno de celdas vacías, textos secundarios, fonética |
| `sky` | `#43B0EB` | Ficha A. Foco de los campos, información |
| `amber` | `#FFB322` | Ficha del birrete. Resaltado |
| `teal` | `#41C9AF` | Ficha B. Éxito |
| `orange` | `#FF7512` | "Learn". **Acento**: la acción llamativa (Comenzar Evaluación) |

Para tener 6 filas distintas se amplía la paleta con `periwinkle` `#7B8CEA` y
`rose` `#F2698E`, de brillo y saturación similares a las fichas.

Neutros (`slate50`…`slate700`) son grises fríos con matiz del azul marino; el texto
principal es `navy`, no negro. Reglas:

- **Una acción principal por zona**: `navy` para guardar/entrar; `orange` solo para
  la llamada a la acción de la pantalla (evaluar).
- **Texto sobre color de ficha**: siempre `navy` (el blanco sobre ámbar no tiene
  contraste suficiente). El blanco solo se usa sobre `navy`.
- **Estados**: éxito `success`, aviso `warning`, error `danger` (no se usa rojo puro).

### Las filas de la grilla

La grilla es de 5 columnas × 6 filas por defecto (`GridShape.standard` en
`lib/logic/grid_builder.dart`); el usuario puede elegir de 3 a 6 columnas y de 3 a 8 filas.
Orden de colores: `sky`, `amber`, `teal` (las fichas del logo, en su orden), `orange`,
`periwinkle`, `rose`; con más de 6 filas se repiten. De cada color base (`RowColors.fromBase`) salen:

- **Celda vacía**: solo contorno (`border`), como las celdas vacías del logo, con su número.
- **Celda con palabra**: fondo `tint` (color + 84 % blanco) y borde `border`.
- **Celda marcada** (en el juego Bingo de la evaluación; la grilla principal no se marca): la
  **ficha llena** con el color pleno, borde del mismo color y un check `navy`.
- **Botón de práctica de la fila**: una ficha estrecha a la izquierda con el color de la fila
  (`tint`, o `marked` si la fila está tapada), con un ojo (todo visible), un ojo tachado
  (oculto) o el icono de difuminar, y «EN» o «ES» según lo que tapa. Lo oculto se ve como una
  franja `navy` al 12 % con «• • •»; lo difuminado, con un desenfoque que deja ver la forma
  pero no se lee. El botón no sale en la impresión.

## Tipografía

**Nunito** (Google Fonts): sans redondeada de terminales suaves, la más cercana a la
palabra del logo.

- Marca y títulos: Nunito 800–900 (`AppTheme.heading`). El logotipo de texto
  (`BrandWordmark`) usa 900 con "Grid" en `navy` y "Learn" en `orange`.
- Texto y controles: Nunito 400–800 (`ThemeData.textTheme`; botones en 800).

## Forma

Las esquinas del logo son generosas (≈21 % del lado en el icono y ≈22 % en las fichas):

| Token | Valor | Uso |
|---|---|---|
| `AppRadii.tile` | 14 | Casillas de la grilla, fichas, filas del listado |
| `AppRadii.control` | 14 | Botones y campos de texto |
| `AppRadii.card` | 24 | Tarjetas, diálogos y la hoja de evaluación |
| `AppRadii.pill` | 999 | Chips y la cuenta |

Trazos: 2 px en celdas vacías y marcadas, 1,5 px en las demás; campos con foco en
2 px `sky`.

## Superficies y profundidad

- Fondo: `slate50` con un halo `sky` arriba a la izquierda y otro `orange` abajo a la
  derecha, muy suaves.
- Tarjetas: blanco al 92 %, borde blanco y sombra `navy` al 10 % (blur 30).
- **Evaluación**: lo de atrás se desenfoca (σ 18) y se cubre con `navy` al 62 %, de modo
  que ninguna palabra se lee. Es el equivalente a la superficie oscura del logo.
- La pregunta muestra dos **fichas de idioma** (ES ámbar → EN azul, o al revés),
  como las fichas A y B del logo.

## Responsive

Móvil (< 600), tablet (600–1023) y web/escritorio (≥ 1024) en `lib/layout/breakpoints.dart`.
El icono y el logo (`BrandLockup`) solo se ven en **web y escritorio**, arriba del título
de cada sección. En **móvil y tablet** no se muestran, para dejar más espacio a la grilla;
ahí el encabezado es el título con el menú de cuenta (solo el avatar en móvil).

### Navegación

Las mismas cinco entradas en todos los tamaños, con el mismo ícono y color:

| Entrada | Color | Qué hace |
|---|---|---|
| Grilla | `sky` | El cartón de bingo (título, guardar, imprimir) |
| Palabras | `teal` | Agregar y editar palabras; insignia naranja con cuántas hay |
| **Evaluar** | `orange` | Botón destacado: abre la evaluación sin cambiar de sección |
| Planes | `amber` | Planes de aprendizaje y progreso |
| Guardados | `periwinkle` | Mis vocabularios guardados |

- **Móvil y tablet:** barra flotante inferior `navy` (`FloatingNavBar`), con Evaluar como
  círculo naranja que sobresale en el centro. El contenido deja espacio debajo para que la
  barra no tape nada.
- **Web / escritorio:** riel lateral `navy` (`SideNavRail`) con Evaluar
  como ficha naranja. En la sección Grilla el formulario y el listado quedan a la derecha.
- La sección activa se rellena con su color, como las fichas del logo. Tocarla de nuevo
  vuelve al principio de la página.

### Letra de la grilla

`cellTextScale` en `breakpoints.dart`: 1,3 en móvil y 1,45 en tablet y web (inglés ≈ 14–16 px).
Las palabras largas se reducen solas para caber en una casilla.

## Dónde vive cada cosa

```
lib/theme/app_theme.dart     colores, radios, ThemeData y estilos de título
lib/theme/row_colors.dart    paleta de las 6 filas
lib/widgets/brand_logo.dart  logo, icono y palabra
lib/widgets/app_navigation.dart barra flotante inferior y riel lateral
```

Cualquier color o radio nuevo debe salir de estos archivos, no escribirse suelto.
