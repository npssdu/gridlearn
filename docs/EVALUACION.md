# Evaluación lúdica

La evaluación es un pequeño juego con **cinco modos**. Usan las palabras del vocabulario
abierto; el fondo se desenfoca mientras se juega para que no se vean las palabras (ver
`docs/DISENO.md`).

Se abre con **Comenzar Evaluación** o con **Evaluar** en *Mis vocabularios*.

## Los juegos

| Juego | Palabras mínimas | Cómo funciona |
|---|---|---|
| **Bingo** | 1 | Tu **cartón**: todas las palabras de la grilla principal, con su tamaño. Ver abajo. |
| **Aventura** | 1 | Elige hasta 8 palabras al azar. Cada una sube de nivel: **elegir** la traducción → **ordenar las letras** → **escribirla**. Al fallar baja de nivel y vuelve más tarde. Termina cuando todas están dominadas. |
| **Relámpago** | 2 | 60 segundos de preguntas rápidas (opción múltiple y verdadero/falso). Cada 3 aciertos seguidos sube el combo (hasta x4); fallar resta 5 segundos. |
| **Parejas** | 3 | Une hasta 6 palabras en inglés con su traducción. Cada error resta puntos; las parejas resueltas toman un color. |
| **Bingo cantado** | 3 | Cantamos una palabra en español y se busca su traducción en el **cartón** (la grilla). Se gana al completar una fila (o columna) o todo el cartón; 3 vidas. |

### Tipos de pregunta

- **Opción múltiple**: 4 opciones (menos si hay pocas palabras), con distractores tomados de otras palabras del vocabulario.
- **Verdadero o falso**: «*Sun* significa *Sol*» o con la traducción de otra palabra.
- **Ordenar las letras**: fichas de letras mezcladas; se arma tocando (o con el teclado) y se corrige tocando una letra puesta.
- **Escribir**: ignora tildes y mayúsculas. Un error de **una letra** en palabras de 5 o más letras cuenta como acierto parcial («¡Casi!») y muestra la forma correcta.

Las preguntas salen en **ambos sentidos** (español → inglés e inglés → español).
Las palabras de varias palabras («Jelly Beans») no se usan para ordenar letras.

### Lúdico

Puntos y estrellas, rachas con llama, combos, vidas con corazones, barra de
progreso, mensajes de ánimo, sacudida al fallar, confeti al lograr 2–3 estrellas y
vibración suave en móvil. Al final: estrellas, puntos, aciertos, mejor racha, tiempo y
**las palabras para repasar**, con el botón **Repasar falladas** (una Aventura solo con ellas).

## Por qué estos formatos

Resumen de lo que se encontró al investigar (fuentes abajo):

- **Recordar con esfuerzo fija más que reconocer.** Elegir una opción sirve para empezar a
  asociar palabra y significado, pero escribir o armar la palabra retiene más. Por eso Aventura
  empieza reconociendo y termina produciendo.
- **El espaciado importa.** Repetir seguido rinde en el momento pero retiene menos a largo plazo;
  las palabras falladas vuelven *después* de otras preguntas (no de inmediato) y con más peso.
- **Practicar en ambos sentidos** refuerza el recuerdo.
- **Dificultad adaptativa** (más preguntas sobre lo que cuesta) y **un poco de presión de tiempo**
  mantienen el esfuerzo y las ganas de seguir (enfoque de Vocabulary.com, Kahoot o Quizlet).

Fuentes: [Memdora, tarjetas con repetición espaciada (arXiv)](https://arxiv.org/pdf/2607.25096) ·
[Tesis de Nakata: recuerdo vs. reconocimiento y espaciado](https://ir.wgtn.ac.nz/items/5278988f-b1f8-472a-8a79-774d9d5c6842/full) ·
[Vocabulary.com, ciencia del aprendizaje](https://www.vocabulary.com/articles/under-the-hood/want-to-learn-vocab-try-two-methods-that-actually-work) ·
[Kahoot: aprendizaje de vocabulario basado en juegos](https://kahoot.com/blog/2026/07/10/game-based-learning-vocabulary/).
Algunas son preprints o publicaciones de empresas; no compararon directamente estos formatos entre sí,
así que el diseño combina varios en lugar de apostar por uno.

## Otras formas de evaluar (ideas para después)

- **Escuchar y escribir** (dictado) y **pronunciar** con reconocimiento de voz: requieren audio.
- **Repetición espaciada entre sesiones**: guardar el nivel de cada palabra y repasar solo las que toca (tipo Leitner).
- **Completar la frase**: la palabra dentro de una oración con un hueco.
- **Ahorcado** y **sopa de letras** con las palabras del vocabulario.
- **Modo dos jugadores** o retos con un código para compartir.
- **Récords** y racha de días por vocabulario.

## Bingo (el cartón de la grilla)

Es el juego para marcar casillas, solo o en grupo. Antes se marcaban casillas en la grilla
principal, pero no servía para nada más; ahora la grilla principal no se marca y todo el
juego está aquí.

- **Marcar:** tocar una casilla la marca con el color de su fila (✓); tocarla otra vez la
  desmarca.
- **Mezclar:** pone las palabras en otro orden al azar. Las marcas siguen a su palabra.
  En **⋯** está **Volver al orden de la grilla** y **Borrar marcas**.
- **Ver Ambos / Inglés / Español:** qué se ve en las casillas. Con un solo idioma, el
  cartón sirve para practicar: hay que recordar el otro.
- **Cantar palabra:** la app saca una palabra al azar que aún no salió y la muestra en el
  idioma que **no** se ve en el cartón (en español si el cartón está en inglés o en ambos).
  Debajo quedan las anteriores. Sirve para jugar solo, o para que la app sea quien canta
  en un juego en grupo con cartones impresos.
- **Comprobar:** revisa el cartón contra lo cantado. Las marcas de palabras que no se
  cantaron se ven en rojo (✗) y las cantadas sin marcar, en naranja (!).
- **Líneas:** filas, columnas y, si el cartón es cuadrado, las dos diagonales. Las casillas
  vacías cuentan como **LIBRE**. Cada línea nueva avisa «¡Línea! Fila 2»; con todas las
  palabras marcadas, «¡BINGO! Cartón lleno» con confeti.
- **Terminar** muestra los resultados.
  - **Sin cantar** es juego libre: no se califica y no cambia el progreso.
  - **Con palabras cantadas** se califica: aciertos = cantadas bien marcadas; errores =
    marcas de más y cantadas sin marcar. Si todo está bien (calificación perfecta), las
    palabras de los planes que se marcaron bien pasan a **aprendidas**, como en los demás
    juegos. Con errores se pueden **repasar las falladas**.

## Dónde está en el código

```
lib/game/                  lógica pura y probada (sin Flutter)
  question.dart            tipos de pregunta
  question_factory.dart    genera preguntas al azar
  answer_checker.dart      corrige (tildes, "casi")
  adventure_session.dart   niveles y repetición espaciada
  blitz_session.dart       cuenta atrás y combos
  match_round.dart         parejas
  bingo_session.dart       Bingo cantado: cartón, vidas y líneas
  card_bingo_session.dart  Bingo: marcar, mezclar, cantar, comprobar y líneas
lib/widgets/game/          pantallas: menú, cada juego, resultados, efectos
test/game_engine_test.dart motor (con semillas fijas)
test/game_ui_test.dart     juegos completos desde la interfaz
test/card_bingo_test.dart  el juego Bingo (lógica e interfaz)
```
