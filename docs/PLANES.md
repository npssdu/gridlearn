# Planes de aprendizaje

GridLearn incluye **estrategias de vocabulario ya preparadas** para quien no quiera
escribir las palabras a mano. Cada palabra trae su **traducción** y su **fonética**
(pronunciación en AFI, inglés americano). El usuario elige palabras de una lección,
las lleva a la grilla y las **aprende** al acertarlas todas en una evaluación.

## Los planes

| Plan | Palabras | Lecciones | Orden | Fuente |
|---|---|---|---|---|
| **1000 palabras esenciales** | 1000 | 50 de 20 | frecuencia | 1000englishwords.com |
| **Oxford A1 · Principiante** | 900 | 33 | tipo de palabra | Oxford 3000 |
| **Oxford A2 · Básico** | 801 | 29 | tipo de palabra | Oxford 3000 |
| **Oxford B1 · Intermedio** | 698 | 25 | tipo de palabra | Oxford 3000 (+1 de la 5000) |
| **Oxford B2 · Intermedio alto** | 1301 | 46 | tipo de palabra | Oxford 3000 + Oxford 5000 |
| **Oxford C1 · Avanzado** | 1280 | 45 | tipo de palabra | Oxford 5000 |
| **NGSL · Inglés general** | 2809 | 94 | frecuencia | New General Service List 1.2 |
| **NAWL · Inglés académico** | 950 | 34 | tipo de palabra | New Academic Word List 1.2 |
| **TOEIC · Inglés para el trabajo** | 1250 | 42 | frecuencia | TOEIC Service List 1.2 |
| **BSL · Inglés de negocios** | 1733 | 58 | frecuencia | Business Service List 1.2 |

En total, **6485 palabras distintas**, todas con fonética.

- **1000 esenciales:** respeta las 50 lecciones del PDF, por frecuencia de uso.
- **Oxford por nivel y NAWL:** lecciones de **hasta 30 palabras** (un cartón de bingo)
  agrupadas por tipo de palabra: Sustantivos, Verbos, Adjetivos, Adverbios y
  Conectores. Es la regla 2 del método de `docs/METODO_BINGO.md`.
- **NGSL, TOEIC y BSL:** lecciones de 30 palabras en orden de frecuencia: primero las
  más útiles.
- **Progreso por plan:** cada palabra tiene una **clave estable** (`house`,
  `bank-money`, `bank-river`…), pero su estado es **de cada plan**: *house* en
  Oxford A1 y *house* en NGSL se usan y se aprenden por separado.
- De las listas del proyecto NGSL se omitieron las entradas que son solo prefijos
  (`pre`, `non`, `anti`, `sub`, `mid`, `semi`, `neo`, `multi`, `inter`, `macro`,
  `micro`). Algunas grafías se unificaron con las de Oxford: `okay → OK`,
  `dialog → dialogue`, `café → cafe`, `e-mail → email`.

## Fonética

Cada palabra lleva su pronunciación en el **Alfabeto Fonético Internacional (AFI)**,
inglés americano, con la notación de los diccionarios para estudiantes:
`house /haʊs/`, `abolish /əˈbɑlɪʃ/`, `university /ˌjunəˈvərsəti/`.

- `ˈ` marca la sílaba con acento principal y `ˌ` la de acento secundario.
- Fuente: el **CMU Pronouncing Dictionary** (Carnegie Mellon University, licencia BSD).
  `tool/plans/phonetics.py` lo convierte de ARPAbet a AFI y divide las sílabas para
  colocar los acentos.
- **Heterónimos** (misma escritura, otra pronunciación): se elige según el sentido o la
  categoría gramatical. Por ejemplo, `live` (v.) es `/lɪv/` y `live` (adj.) es `/laɪv/`;
  `close` (v.) es `/kloʊz/` y `close` (adj.) es `/kloʊs/`; `record` (n.) es `/ˈrɛkərd/`;
  `estimate` (v.) es `/ˈɛstəˌmeɪt/`.
- Los casos especiales y las ~20 palabras que no están en CMUdict se fijan a mano en
  `tool/plans/translations/phonetics_overrides.tsv`.
- Algunas palabras tienen varias pronunciaciones correctas (`data`, `either`, `tomato`):
  se muestra la principal del diccionario.

En la app, la fonética se ve junto a cada palabra de la lección y, al pulsar
**Agregar a la grilla**, se copia a las casillas del cartón.

## En la app

Cada palabra de un plan pasa por tres estados:

| Estado | Cuándo | Cómo se ve en la lección |
|---|---|---|
| **Por aprender** | todavía no se usó | arriba, con casilla para seleccionarla |
| **En uso** | se agregó a la grilla, pero aún no se aprende | en el grupo «En uso» (se puede volver a elegir si ya no está en la grilla) |
| **Aprendida** | se acertó en una evaluación con calificación perfecta | al final, con ✓; ya no se puede elegir |

1. **Planes** en la barra de navegación, o **Ver planes** cuando la grilla está vacía.
2. Cada tarjeta muestra el avance: *aprendidas / total* y el porcentaje.
3. Dentro de un plan, cada lección muestra su avance y cuántas palabras tiene en uso. Se
   marca con ✓ cuando **todas** sus palabras están aprendidas.
4. En una lección:
   - el usuario **selecciona** las palabras que quiere estudiar (o **Seleccionar
     todas**) y pulsa **Agregar N palabras a la grilla**. Solo se agregan esas palabras,
     de esa lección, al final de la grilla actual (no la reemplazan);
   - no se pueden elegir más palabras que casillas libres, ni palabras que ya están en
     la grilla (se ven con la etiqueta «En la grilla»);
   - al agregarlas quedan **en uso**. El aviso trae el botón **Ver grilla**.
5. **Evaluar.** Una palabra pasa a **aprendida** solo con calificación perfecta:
   - si la partida termina **sin ningún error**, se aprenden las palabras acertadas en
     ella (en Relámpago y Bingo cantado, las que salieron en la partida);
   - si hubo errores, no se aprende ninguna todavía. **Repasar falladas** permite
     corregirlas: si el repaso sale perfecto, se aprenden las falladas y también las
     que se acertaron en la partida anterior. Empezar otro juego desde cero lo reinicia;
   - la pantalla final avisa cuántas palabras se aprendieron, o que hace falta 100 %.
   - También funciona al evaluar un **bingo guardado**: cada palabra recuerda de qué
     plan y lección viene.
6. **Guardados** tiene dos apartados distintos:
   - **Mis bingos**: los vocabularios que el usuario guardó para repetirlos;
   - **Palabras aprendidas**: solo las palabras aprendidas, con su plan y lección.
     **Volver a estudiar** quita una de las aprendidas.
7. **Limpiar** (sobre la grilla) quita todas las palabras, tras confirmar. Las de los
   planes que aún no se aprendieron vuelven a quedar libres en su lección; lo mismo pasa
   al borrar una palabra suelta. Los bingos guardados no cambian.

Al escribir palabras a mano, el formulario avisa «Ya está en tu vocabulario» si la
palabra en inglés ya está en la grilla.

El progreso se guarda en **Supabase** (tabla `plan_word_progress`, protegida con RLS)
cuando hay cuentas, o **en el dispositivo** en modo local.

## Iconos e imágenes

Cada palabra del catálogo puede llevar un **icono (emoji)** que se ve en el centro de su
casilla de la grilla. Es **opcional**: el botón **Imágenes** sobre la grilla permite
elegir entre:

| Opción | Qué se ve |
|---|---|
| **Mostrar todos los iconos** (por defecto) | icono de la palabra, de su categoría y las imágenes propias |
| **Solo iconos de la palabra y mis imágenes** | sin los iconos de categoría |
| **Sin imágenes (solo texto)** | la grilla como antes |

La elección se recuerda por usuario en el dispositivo. Con imágenes, las casillas son un
poco más altas para que quepan.

**Dos tipos de icono** (6485 palabras):

| Tipo | Palabras | Ejemplos |
|---|---|---|
| **De la palabra** | 1533 | house 🏠, dog 🐕, apple 🍎, car 🚗, bank 🏦, run 🏃, sad 😢 |
| **De su categoría** (aproximado) | 3281 | talk 💬 (comunicación), absorb ✋ (contacto), academy 👥 (grupo) |
| **Sin icono** | 1671 | palabras gramaticales (the, of, whether), números altos y adjetivos abstractos |

- Los de **la palabra** salen de los nombres y palabras clave de los emojis (emojilib y
  unicode-emoji-json) y de unas 900 correcciones y elecciones hechas a mano para las
  palabras más frecuentes (`tool/plans/translations/icon_overrides.tsv`).
- Los de **categoría** usan el campo de significado del sentido más frecuente según
  **WordNet** (alimentos 🍽️, animales 🐾, sentimientos 💗, movimiento 🏃, tiempo ⏰…).
  En la grilla se ven más pequeños y suaves, para distinguirlos de los de la palabra.
- Solo se usan emojis hasta la versión 13.0, que se ven en Android, iOS, Windows y web.
  En web, el navegador descarga la fuente de emojis de Google la primera vez.
- Las palabras escritas a mano también usan el icono si coinciden con una del catálogo.

**Imagen propia.** El usuario puede poner su propia imagen a cualquier palabra:
manteniendo pulsada su casilla, o con el botón de imagen en el listado de **Palabras**.

- Se elige un archivo del dispositivo (PNG, JPG, GIF, WebP o BMP).
- Se reduce a 192 px como mucho y se guarda **solo en este dispositivo**, por usuario.
  No se sube a Supabase.
- Va asociada a la palabra en inglés, así que vale en todos los bingos donde aparezca.
- Tiene prioridad sobre el icono. **Quitar mi imagen** vuelve al icono.
- Hay un máximo de 150 imágenes propias, por el espacio del almacenamiento local del
  navegador.

## Fuentes y licencias

Los PDFs originales van en `assets/plans/sources/` y las listas descargadas en
`tool/plans/data/`. **No se empaquetan en la app**; solo se distribuye el catálogo generado.
Los PDFs **no están en el repositorio** (tienen derechos de autor y están en `.gitignore`):
para volver a ejecutar `parse_sources.py` hay que descargarlos y ponerlos en esa carpeta.

- **The Oxford 3000™ / Oxford 5000™** — © Oxford University Press. Son listas de libre
  descarga para estudiantes y docentes. Antes de publicar GridLearn de forma comercial,
  revisa las condiciones de uso de Oxford University Press.
- **1000 English words** — 1000englishwords.com.
- **NGSL, NAWL, TSL y BSL 1.2** — Charles Browne, Brent Culligan y Joseph Phillips,
  [newgeneralservicelist.com](https://www.newgeneralservicelist.com/). Licencia
  **Creative Commons Atribución-CompartirIgual 4.0 (CC BY-SA 4.0)**: la app cita la
  fuente en cada plan, y el catálogo derivado (`assets/plans/catalog.json`, las
  traducciones y la semilla SQL de estos planes) se comparte con la misma licencia.
- **CMU Pronouncing Dictionary** — © Carnegie Mellon University, licencia BSD de 2
  cláusulas ([cmusphinx/cmudict](https://github.com/cmusphinx/cmudict)). El aviso está
  en `tool/plans/data/cmudict/LICENSE`.
- **emojilib** y **unicode-emoji-json** — Mu-An Chiou, licencia MIT
  (`tool/plans/data/emoji/`). Los emojis se dibujan con la fuente del sistema o con Noto
  Color Emoji en web.
- **WordNet 3.1** — © Princeton University, licencia tipo BSD
  (`tool/plans/data/WORDNET_LICENSE`). Solo se guarda la categoría ya calculada de cada
  palabra (`tool/plans/data/wordnet_categories.tsv`).
- **Variante:** las listas y la fonética son de **inglés americano** (`color`, `center`).

## Traducciones

- Oxford y las listas NGSL **no traen traducción**. Se tradujeron al español neutro con
  1 a 3 acepciones, verbos en infinitivo: `tool/plans/translations/oxford_es_*.tsv`
  (4980 entradas) y `service_lists_es_*.tsv` (≈1500 palabras de NGSL, NAWL, TSL y BSL que
  no estaban en Oxford). Las palabras que ya estaban reutilizan la traducción de Oxford.
  Son **generadas, no revisadas por un traductor**: conviene revisarlas, sobre todo las
  palabras con muchos sentidos.
- La lista de 1000 trae traducciones del PDF, con errores claros: `sun → Dom`,
  `go → Vamos`, `address → habla a`. Hay **150 correcciones** documentadas en
  `tool/plans/translations/essential1000_corrections.tsv`.

Para corregir una traducción o una fonética, edita el `.tsv` y vuelve a generar (ver abajo).

## Cómo se generan

```bash
python tool/plans/parse_sources.py   # PDFs -> tool/plans/data/*.json (requiere pdfplumber)
python tool/plans/build_plans.py     # -> assets/plans/catalog.json y semilla SQL
```

`build_plans.py` produce, desde los mismos datos:

- `assets/plans/catalog.json` — el catálogo que usa la app (≈1 MB).
- `supabase/migrations/20261114000001_seed_plans_v2_phonetics.sql` — la semilla de la
  base de datos.
- `supabase/migrations/20261114000003_catalog_icons.sql` — los iconos de cada palabra.

Falla si a alguna palabra le falta traducción o fonética, o si un icono fijado a mano no
existe o es demasiado nuevo.

Las categorías de WordNet ya están calculadas. Solo si cambian las listas de palabras, se
regeneran con los archivos de datos de WordNet (`data.*` e `index.*`, por ejemplo del
paquete npm `wordnet-db`):

```bash
python tool/plans/icons.py --wordnet RUTA/A/wordnet/dict
python tool/plans/icons.py            # informe de cobertura
```

## Base de datos

Esquema en `supabase/migrations/20261105000000_learning_plans.sql`, más la columna
`catalog_words.phonetic` de `20261114000000_catalog_phonetics.sql` y el progreso por plan
de `20261114000002_plan_word_progress.sql`:

```
learning_plans 1 ──< plan_lessons 1 ──< plan_words >── 1 catalog_words (english, sense, phonetic, icon, icon_kind)
auth.users     1 ──< plan_word_progress (status: used | learned) >── 1 learning_plans
                              └──────────────────────────────────── 1 catalog_words
```

- **Catálogo** (`learning_plans`, `plan_lessons`, `catalog_words`, `plan_words`):
  lectura pública (también sin sesión) y **nadie puede modificarlo desde la API**.
- **`catalog_words.icon` / `icon_kind`:** el emoji de cada palabra (`''` si no tiene) y
  si es de la palabra (`word`) o de su categoría (`category`). Los carga
  `20261114000003_catalog_icons.sql`. Las imágenes propias no están en la base: se
  guardan en el dispositivo.
- **`plan_word_progress`:** una fila por usuario, plan y palabra, con `status`
  `used` (en uso) o `learned` (aprendida). Cada usuario solo ve y cambia sus filas
  (RLS). Las claves foráneas van a `learning_plans` y `catalog_words`, que la semilla
  actualiza sin borrar, así que actualizar el catálogo no borra el progreso.
- **`plan_progress()`:** devuelve, para el usuario con sesión, `plan_id`, `used`,
  `learned` y `total` de cada plan.
- **`vocabulary_words.source`:** en los bingos guardados, de qué plan viene cada
  palabra (`plan|palabra`, o vacío si se escribió a mano). `save_vocabulary` lo guarda.
- La migración copia lo aprendido con el esquema anterior (`learned_words`, una marca
  compartida entre planes) como aprendido en cada plan que incluye la palabra, y luego
  borra esa tabla.

**Actualizar el catálogo sin perder el progreso.** La primera semilla
(`20261105000001_seed_learning_plans.sql`) queda tal cual. La de la versión 2 la
actualiza: inserta o actualiza planes y palabras (*upsert*) y rehace solo las
lecciones, que no guardan datos de usuarios. Así, las palabras aprendidas se conservan.
Para futuras versiones del catálogo, crea una migración nueva del mismo modo.

Las pruebas de `supabase/tests` (`npm test`) comprueban:

- que la semilla coincide con `catalog.json`, que ninguna lección pasa de 30 palabras y
  que todas las palabras tienen fonética;
- que reaplicar la semilla conserva el progreso y no duplica palabras;
- la lectura pública del catálogo y que no se pueda escribir en él;
- el aislamiento del progreso entre usuarios, los estados, las claves foráneas y
  `plan_progress()`;
- que la migración conserva lo aprendido con el esquema anterior;
- que `save_vocabulary` guarda el origen de cada palabra.
