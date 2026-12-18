"""Extrae las listas de vocabulario de los PDFs de `assets/plans/sources/`.

Salida (JSON en `tool/plans/data/`):
  essential1000.json  [{lesson, rank, english, spanish}]
  oxford_us.json      [{key, english, sense, pos, level, levels, list}]   (3000 + 5000, inglés americano)
  oxford_uk_levels.json  {nivel: [palabra, ...]}  solo para comparar con la versión británica

Uso:  python tool/plans/parse_sources.py
Requiere: pdfplumber
"""
import json
import re
from collections import defaultdict
from pathlib import Path

import pdfplumber

ROOT = Path(__file__).resolve().parents[2]
SOURCES = ROOT / "assets" / "plans" / "sources"
OUT = ROOT / "tool" / "plans" / "data"

LEVELS = ("A1", "A2", "B1", "B2", "C1")
POS_TOKENS = {
    "n.", "v.", "adj.", "adv.", "prep.", "pron.", "det.", "conj.", "exclam.", "number",
    "modal", "auxiliary", "indefinite", "definite", "article", "infinitive", "marker",
    "ordinal", "adj./adv.", "linking",
}


def lines_with_segments(pdf_path, gap=12.0):
    """Devuelve, por página, las líneas partidas en segmentos (columnas) según los huecos."""
    with pdfplumber.open(pdf_path) as pdf:
        for page in pdf.pages:
            words = page.extract_words(keep_blank_chars=False, use_text_flow=False)
            rows = defaultdict(list)
            for w in words:
                rows[round(w["top"] / 2)].append(w)
            for _, ws in sorted(rows.items()):
                ws.sort(key=lambda w: w["x0"])
                segments, current = [], [ws[0]]
                for prev, w in zip(ws, ws[1:]):
                    if w["x0"] - prev["x1"] > gap:
                        segments.append(current)
                        current = [w]
                    else:
                        current.append(w)
                segments.append(current)
                yield [(" ".join(w["text"] for w in seg), seg[0]["x0"]) for seg in segments]


def clean_token(t):
    t = t.rstrip(",")
    return "n." if t == "noun." else t


def is_pos(t):
    """'det./pron.' o 'number/det.' también son categorías gramaticales."""
    t = clean_token(t)
    return t in POS_TOKENS or all(part in POS_TOKENS for part in t.split("/"))


def parse_entry(text):
    """'about prep., adv. A1, adj. B1' -> headword + grupos (pos, nivel)."""
    text = re.sub(r"/\s+", "/", text)  # "det./ number" -> "det./number"
    tokens = text.split()
    if not tokens or tokens[-1] not in LEVELS:
        return None
    for i in range(1, len(tokens)):
        rest = tokens[i:]
        if all(is_pos(t) or clean_token(t) in LEVELS for t in rest):
            head, spec = tokens[:i], rest
            break
    else:
        return None
    groups, pos = [], []
    for t in spec:
        t = clean_token(t)
        if t in LEVELS:
            groups.append((pos, t))
            pos = []
        else:
            pos.append(t)
    # Une "modal v." / "indefinite article" en una sola etiqueta.
    groups = [(merge_pos(p), lvl) for p, lvl in groups]
    return " ".join(head), groups


def merge_pos(tokens):
    out, buf = [], []
    for t in tokens:
        buf.append(t)
        if t.endswith(".") or t in ("number", "article", "marker"):
            out.append(" ".join(buf))
            buf = []
    if buf:
        out.append(" ".join(buf))
    return out


def split_headword(head):
    """'bank (money)' -> ('bank', 'money', None);  'close2' -> ('close', None, 2)."""
    sense = None
    m = re.search(r"\(([^)]*)\)", head)
    if m:
        sense = m.group(1).strip()
        head = (head[: m.start()] + head[m.end():]).strip()
    homograph = None
    m = re.match(r"^(.*?)(\d)$", head)
    if m and not head.isdigit():
        head, homograph = m.group(1), int(m.group(2))
    return head.strip(), sense, homograph


def make_key(english, sense, homograph):
    base = re.sub(r"[^a-z0-9]+", "-", english.lower()).strip("-")
    if homograph:
        base += f"-{homograph}"
    if sense:
        base += "-" + re.sub(r"[^a-z0-9]+", "-", sense.lower()).strip("-")
    return base


def column_starts(page, columns=4):
    """Bordes izquierdos de las columnas: los x0 más frecuentes, separados entre sí."""
    from collections import Counter
    counts = Counter(round(w["x0"]) for w in page.extract_words())
    starts = []
    for x, _ in counts.most_common():
        if all(abs(x - s) > 60 for s in starts):
            starts.append(x)
        if len(starts) == columns:
            break
    return sorted(starts)


def parse_oxford_alpha(pdf_name, list_name):
    """Versiones alfabéticas: se recorta cada una de las 4 columnas y se lee por
    separado. Una entrada larga puede seguir en la línea siguiente de su columna,
    así que se acumula hasta que termina en un nivel."""
    entries = []
    with pdfplumber.open(SOURCES / pdf_name) as pdf:
        for page in pdf.pages:
            starts = column_starts(page)
            edges = starts + [page.width]
            # El título y la introducción (solo en la 1.ª página) ocupan todo el ancho.
            intro = [w["bottom"] for w in page.extract_words() if w["text"] in ("level.", "here.")]
            top = max(intro) + 1 if intro else 0
            for i in range(len(starts)):
                crop = page.crop((max(0, edges[i] - 2), top, edges[i + 1] - 2, page.height))
                pending = ""
                for line in (crop.extract_text() or "").splitlines():
                    line = line.strip()
                    if not line or line.startswith(("©", "The Oxford", "it includes", "As well", "(American")):
                        continue
                    full = f"{pending} {line}".strip() if pending else line
                    parsed = parse_entry(full)
                    if parsed:
                        entries.append(_entry(parsed, list_name))
                        pending = ""
                    else:
                        pending = full
                if pending and len(pending.split()) > 2:
                    print("  sin nivel (ignorada):", pending)
    return entries


def _entry(parsed, list_name):
    head, groups = parsed
    english, sense, homograph = split_headword(head)
    levels = [lvl for _, lvl in groups]
    pos = []
    for p, _ in groups:
        for item in p:
            if item not in pos:
                pos.append(item)
    return {
        "key": make_key(english, sense, homograph),
        "english": english,
        "sense": sense,
        "homograph": homograph,
        "pos": pos,
        "level": min(levels, key=LEVELS.index),
        "levels": [{"pos": p, "level": lvl} for p, lvl in groups],
        "list": list_name,
    }


def parse_oxford_by_level(pdf_name):
    """Versiones 'by CEFR level': se leen columna por columna (de arriba abajo) y el
    nivel vigente cambia cuando aparece un encabezado A1/A2/B1/B2/C1."""
    by_level = defaultdict(list)
    level = None
    with pdfplumber.open(SOURCES / pdf_name) as pdf:
        for page in pdf.pages:
            width = page.width
            cells = []
            for row_index, row in enumerate(_page_rows(page)):
                for text, x0, top in row:
                    cells.append((int(x0 // (width / 4)), top, text))
            for _, _, text in sorted(cells):
                if text in LEVELS:
                    level = text
                    continue
                if text.startswith(("©", "The Oxford", "(American")):
                    continue
                tokens = text.split()
                for i in range(1, len(tokens)):
                    if all(is_pos(t) for t in tokens[i:]):
                        english, sense, homograph = split_headword(" ".join(tokens[:i]))
                        if level:
                            by_level[level].append(make_key(english, sense, homograph))
                        break
    return by_level


def _page_rows(page, gap=12.0):
    words = page.extract_words()
    rows = defaultdict(list)
    for w in words:
        rows[round(w["top"] / 2)].append(w)
    for _, ws in sorted(rows.items()):
        ws.sort(key=lambda w: w["x0"])
        segments, current = [], [ws[0]]
        for prev, w in zip(ws, ws[1:]):
            if w["x0"] - prev["x1"] > gap:
                segments.append(current)
                current = [w]
            else:
                current.append(w)
        segments.append(current)
        yield [(" ".join(w["text"] for w in seg), seg[0]["x0"], seg[0]["top"]) for seg in segments]


def parse_essential_1000():
    rows = []
    with pdfplumber.open(SOURCES / "1000englishwords_PDF_Spanish.pdf") as pdf:
        for page in pdf.pages:
            for line in (page.extract_text() or "").splitlines():
                m = re.match(r"^L(\d+)\s+(\d+)\s+(.+)$", line.strip())
                if not m:
                    continue
                rows.append((int(m.group(1)), int(m.group(2)), m.group(3)))
            # Las columnas English / Spanish se separan por posición x.
    # Segundo paso con posiciones para separar inglés y español sin ambigüedad.
    english_spanish = {}
    spanish_x = None  # el encabezado solo está en la primera página
    with pdfplumber.open(SOURCES / "1000englishwords_PDF_Spanish.pdf") as pdf:
        for page in pdf.pages:
            words = page.extract_words()
            header = {w["text"]: w["x0"] for w in words if w["text"] in ("English", "Spanish")}
            spanish_x = header.get("Spanish", spanish_x)
            # Agrupa por línea con tolerancia (redondear parte filas en dos).
            lines, current, current_top = [], [], None
            for w in sorted(words, key=lambda w: w["top"]):
                if current_top is not None and abs(w["top"] - current_top) > 3:
                    lines.append(current)
                    current = []
                if not current:
                    current_top = w["top"]
                current.append(w)
            if current:
                lines.append(current)
            for ws in lines:
                ws.sort(key=lambda w: w["x0"])
                if not re.match(r"^\d+$", ws[1]["text"] if len(ws) > 1 else ""):
                    continue
                rank = int(ws[1]["text"])
                if spanish_x is None:
                    continue
                en = " ".join(w["text"] for w in ws[2:] if w["x0"] < spanish_x - 5)
                es = " ".join(w["text"] for w in ws[2:] if w["x0"] >= spanish_x - 5)
                english_spanish[rank] = (en, es)
    out = []
    for lesson, rank, _ in rows:
        en, es = english_spanish[rank]
        out.append({"lesson": lesson, "rank": rank, "english": en, "spanish": es})
    return out


def main():
    OUT.mkdir(parents=True, exist_ok=True)

    essential = parse_essential_1000()
    (OUT / "essential1000.json").write_text(json.dumps(essential, ensure_ascii=False, indent=1), encoding="utf-8")
    print("1000 palabras:", len(essential), "| lecciones:", len({e["lesson"] for e in essential}))

    ox3 = parse_oxford_alpha("The Oxford 3000 (American English).pdf", "oxford3000")
    ox5 = parse_oxford_alpha("The Oxford 5000 (American English).pdf", "oxford5000")
    oxford = ox3 + ox5
    (OUT / "oxford_us.json").write_text(json.dumps(oxford, ensure_ascii=False, indent=1), encoding="utf-8")
    for name, lst in (("Oxford 3000 US", ox3), ("Oxford 5000 US (extra)", ox5)):
        counts = defaultdict(int)
        for e in lst:
            counts[e["level"]] += 1
        print(name, len(lst), dict(sorted(counts.items())))
    dupes = [k for k in {e["key"] for e in oxford} if sum(1 for e in oxford if e["key"] == k) > 1]
    print("claves repetidas:", dupes[:10], len(dupes))

    uk = {}
    for pdf_name in ("The Oxford 3000 by CEFR level.pdf", "The Oxford 5000 by CEFR level.pdf",
                     "The Oxford 5000 by CEFR level (American English).pdf"):
        levels = parse_oxford_by_level(pdf_name)
        uk[pdf_name] = {k: v for k, v in sorted(levels.items())}
        print(pdf_name, {k: len(v) for k, v in sorted(levels.items())})
    (OUT / "oxford_by_level.json").write_text(json.dumps(uk, ensure_ascii=False, indent=1), encoding="utf-8")


if __name__ == "__main__":
    main()
