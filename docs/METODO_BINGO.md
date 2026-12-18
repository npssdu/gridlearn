# Método: Recuerdo Activo basado en contexto

> Anotado el 2026-11-01 para usarlo más adelante. Es un método de estudio con el bingo;
> no está implementado completo en la app (ver el final).

Para que el bingo sea un método de estudio real y no un simple pasatiempo, se usa el
**Recuerdo Activo** (*Active Recall*) combinado con **pistas de contexto**. Tres reglas:

## 1. El cartón bilingüe inverso

- En el cartón van las palabras **en inglés**.
- El cantor dice la **definición sencilla o el significado en español**.
- Ejemplo: al oír «Entender», hay que buscar activamente su equivalente escrito
  «Understand». Buscar la respuesta, en lugar de solo reconocerla, es lo que fortalece
  las conexiones correctas.

## 2. Filtro temático

- No mezclar palabras al azar: organizar las **tandas de 30 palabras** por categorías lógicas.
- Ejemplo de plan semanal:
  - Semana 1: 30 verbos de acción cotidianos.
  - Semana 2: 30 conectores y preposiciones de lugar.
  - Semana 3: 30 palabras del entorno laboral.

## 3. Gamificación con penalización

- Si se **marca** una palabra en el cartón pero, al final de la partida, **no se recuerda
  qué significa o cómo se usa en una frase**, esa palabra «se cae» de la lista de aprendidas.
- La palabra **regresa obligatoriamente al mazo de la siguiente semana**.

## Cómo se relaciona con GridLearn hoy

| Regla | Estado en la app |
|---|---|
| 1. Cartón inverso | **Ya existe** en el juego *Bingo cantado*: el cartón muestra las palabras en inglés y se canta el significado en español. |
| 2. Filtro temático / tandas de 30 | **Parcial.** La grilla tiene exactamente 30 casillas y cada vocabulario puede llevar título (por ejemplo «Semana 1: verbos de acción»), pero no hay categorías ni etiquetas. |
| 3. Penalización | **No existe.** La app no guarda qué palabras están «aprendidas»; las falladas solo se muestran al final de cada partida y se pueden repasar en el momento. |

## Ideas para implementarlo más adelante

Son propuestas, no decisiones tomadas:

- **Estado por palabra** guardado en la base de datos (por ejemplo `nueva`, `en repaso`, `aprendida`),
  para poder recordar qué se sabe de una sesión a otra.
- **Comprobación al final del bingo:** pedir que, de las palabras marcadas, se explique qué
  significan o se escriba una frase; las que no se recuerden pasan a `en repaso`.
- **Mazo de la semana siguiente:** al crear un vocabulario nuevo, ofrecer incluir
  automáticamente las palabras devueltas.
- **Categorías o etiquetas** en cada vocabulario (verbos, conectores, trabajo…) y un plan
  semanal que sugiera la siguiente tanda de 30.
- **Pista de contexto:** mostrar, junto al significado cantado, una frase de ejemplo con la palabra.
- **Relación con la repetición espaciada:** la penalización de esta regla es una forma simple de
  repetición espaciada (ver `docs/EVALUACION.md`, «Otras formas de evaluar»).
