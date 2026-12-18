"""Icono (emoji) para cada palabra del catálogo, para mostrarlo en la grilla.

Cada palabra recibe, si se puede, uno de estos dos tipos de icono:

  * **específico** ("e"): un emoji que representa la palabra misma
    (house 🏠, dog 🐕, bank 🏦, run 🏃). Sale de los nombres y palabras clave de
    los emojis (emojilib / unicode-emoji-json, licencia MIT, en
    tool/plans/data/emoji/) y de las correcciones a mano de
    tool/plans/translations/icon_overrides.tsv;
  * **de categoría** ("c"): si no hay uno específico, un emoji del campo de
    significado de la palabra según WordNet (alimentos 🍽️, sentimientos 💗,
    comunicación 💬, movimiento 🏃…). Las categorías salen de WordNet 3.1
    (Princeton, licencia tipo BSD) y se guardan ya calculadas en
    tool/plans/data/wordnet_categories.tsv.

Las palabras gramaticales (the, of, and, whether…) no tienen icono: en la grilla
se muestran solo con texto.

Regenerar las categorías (solo hace falta si cambian las listas de palabras),
con los archivos de datos de WordNet (data.*, index.*) en una carpeta:

    python tool/plans/icons.py --wordnet RUTA/A/wordnet/dict

Informe de cobertura:   python tool/plans/icons.py
"""
import json
import re
import sys
from collections import defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
EMOJI_DIR = ROOT / "tool" / "plans" / "data" / "emoji"
CATEGORIES_TSV = ROOT / "tool" / "plans" / "data" / "wordnet_categories.tsv"
OVERRIDES = ROOT / "tool" / "plans" / "translations" / "icon_overrides.tsv"
CATALOG = ROOT / "assets" / "plans" / "catalog.json"

# Emojis hasta la versión 13.0 (2020): se ven bien en Android, iOS, Windows y web.
MAX_EMOJI_VERSION = 13.0

# Categorías léxicas de WordNet -> emoji de la categoría (None = sin icono).
LEXNAMES = [
    "adj.all", "adj.pert", "adv.all", "noun.Tops", "noun.act", "noun.animal", "noun.artifact",
    "noun.attribute", "noun.body", "noun.cognition", "noun.communication", "noun.event",
    "noun.feeling", "noun.food", "noun.group", "noun.location", "noun.motive", "noun.object",
    "noun.person", "noun.phenomenon", "noun.plant", "noun.possession", "noun.process",
    "noun.quantity", "noun.relation", "noun.shape", "noun.state", "noun.substance", "noun.time",
    "verb.body", "verb.change", "verb.cognition", "verb.communication", "verb.competition",
    "verb.consumption", "verb.contact", "verb.creation", "verb.emotion", "verb.motion",
    "verb.perception", "verb.possession", "verb.social", "verb.stative", "verb.weather", "adj.ppl",
]
CATEGORY_ICONS = {
    # noun.attribute (big, red, quality…) y noun.state (health, peace…) son demasiado
    # generales: no llevan icono de categoría.
    "noun.act": "🎯", "noun.animal": "🐾", "noun.artifact": "🧰",
    "noun.body": "💪", "noun.cognition": "🧠", "noun.communication": "💬", "noun.event": "📅",
    "noun.feeling": "💗", "noun.food": "🍽️", "noun.group": "👥", "noun.location": "📍",
    "noun.motive": "🎯", "noun.object": "🌍", "noun.person": "🧑", "noun.phenomenon": "✨",
    "noun.plant": "🌱", "noun.possession": "💰", "noun.process": "⚙️", "noun.quantity": "🔢",
    "noun.relation": "🔗", "noun.shape": "🔷", "noun.substance": "🧪",
    "noun.time": "⏰", "verb.body": "🧍", "verb.change": "🔄", "verb.cognition": "🧠",
    "verb.communication": "💬", "verb.competition": "🏆", "verb.consumption": "🍴",
    "verb.contact": "✋", "verb.creation": "🎨", "verb.emotion": "💗", "verb.motion": "🏃",
    "verb.perception": "👀", "verb.possession": "🤲", "verb.social": "🤝", "verb.weather": "⛅",
}

WN_POS = {"n": "noun", "v": "verb", "a": "adj", "r": "adv"}
FUNCTION_POS = {"det.", "prep.", "conj.", "pron.", "number", "exclam.", "indefinite article",
                "definite article", "infinitive marker", "auxiliary v.", "modal v."}


def _pos_order(pos):
    """Categoría gramatical del catálogo ('n.', 'v.'…) -> partes de WordNet a probar."""
    first = pos[0] if pos else ""
    if first.startswith("n"):
        return ["n"]
    if first.startswith("v") and first not in FUNCTION_POS:
        return ["v"]
    if first.startswith("adj"):
        return ["a"]
    if first.startswith("adv"):
        return ["r"]
    if first in FUNCTION_POS:
        return []
    return ["n", "v", "a", "r"]  # sin categoría (listas NGSL, 1000 esenciales)


# --- WordNet (solo al regenerar las categorías) ------------------------------------------

class WordNet:
    def __init__(self, folder):
        self.folder = Path(folder)
        self.index = {}  # (pos, lemma) -> (offsets, tagged_count)
        for p, name in WN_POS.items():
            for line in (self.folder / f"index.{name}").read_text(encoding="utf-8", errors="replace").splitlines():
                if line.startswith(" "):
                    continue
                parts = line.split()
                lemma, _pos, synset_cnt, p_cnt = parts[0], parts[1], int(parts[2]), int(parts[3])
                rest = parts[4 + p_cnt:]
                tagged = int(rest[1])
                offsets = rest[2:2 + synset_cnt]
                self.index[(p, lemma)] = (offsets, tagged)
        self._data = {p: (self.folder / f"data.{name}").read_bytes() for p, name in WN_POS.items()}

    def synset(self, pos, offset):
        data = self._data[pos]
        start = int(offset)
        end = data.index(b"\n", start)
        parts = data[start:end].decode("utf-8", errors="replace").split()
        lex = LEXNAMES[int(parts[1])]
        w_cnt = int(parts[3], 16)
        i = 4 + 2 * w_cnt
        p_cnt = int(parts[i])
        pointers = []
        for j in range(p_cnt):
            sym, off, ppos = parts[i + 1 + 4 * j: i + 4 + 4 * j]
            pointers.append((sym, off, "a" if ppos in ("s", "a") else ppos))
        return lex, pointers

    def lexname(self, lemma, pos_order):
        """Categoría del sentido más frecuente (con la mejor parte de la oración)."""
        lemma = lemma.lower().replace(" ", "_")
        candidates = [(self.index[(p, lemma)][1], -k, p) for k, p in enumerate(pos_order) if (p, lemma) in self.index]
        if not candidates:
            return None
        _, _, p = max(candidates)
        offsets = self.index[(p, lemma)][0]
        lex, pointers = self.synset(p, offsets[0])
        if p == "a" or p == "r":
            # Adjetivos y adverbios: la categoría del sustantivo relacionado
            # (hot -> temperature, angry -> anger, quickly -> quick -> quickness).
            for depth in range(2):
                found = None
                for sym, off, ppos in pointers:
                    if ppos == "n" and sym in ("=", "+", "\\"):
                        found = self.synset("n", off)[0]
                        break
                if found:
                    return found
                nxt = [(off, ppos) for sym, off, ppos in pointers if sym in ("\\", "+", "&") and ppos == "a"]
                if not nxt or depth:
                    return None
                lex, pointers = self.synset("a", nxt[0][0])
            return None
        return lex


def regenerate_categories(wordnet_dir):
    wn = WordNet(wordnet_dir)
    catalog = json.loads(CATALOG.read_text(encoding="utf-8"))
    pos_by_key = {}
    for plan in catalog["plans"]:
        for lesson in plan["lessons"]:
            for w in lesson["w"]:
                if w.get("pos"):
                    pos_by_key.setdefault(w["k"], [p.strip() for p in w["pos"].split(",")])
    rows = []
    for key, w in sorted(catalog["words"].items()):
        english = w["en"].replace("’", "'").replace("™", "").strip()
        if "," in english:
            continue
        lex = wn.lexname(english, _pos_order(pos_by_key.get(key, [])))
        if lex:
            rows.append(f"{key}\t{lex}")
    CATEGORIES_TSV.write_text(
        "# Categoría léxica de WordNet 3.1 del sentido más frecuente de cada palabra.\n"
        "# GENERADO por tool/plans/icons.py --wordnet (ver su docstring).\n" + "\n".join(rows) + "\n",
        encoding="utf-8",
    )
    print(f"{len(rows)} categorías en {CATEGORIES_TSV.relative_to(ROOT)}")


# --- Emojis ---------------------------------------------------------------------------------

def _load_tsv(path):
    out = {}
    if path.exists():
        for line in path.read_text(encoding="utf-8").splitlines():
            if line.strip() and not line.startswith("#"):
                parts = line.split("\t")
                out[parts[0].strip()] = parts[1].strip() if len(parts) > 1 else ""
    return out


class EmojiIndex:
    def __init__(self):
        data = json.loads((EMOJI_DIR / "data-by-emoji.json").read_text(encoding="utf-8"))
        keywords = json.loads((EMOJI_DIR / "emoji-en-US.json").read_text(encoding="utf-8"))
        self.by_name = {}
        self.by_head = defaultdict(list)
        self.by_keyword = defaultdict(list)
        for order, (emoji, info) in enumerate(data.items()):
            if float(info["emoji_version"]) > MAX_EMOJI_VERSION or info["group"] == "Flags":
                continue
            if "‍" in emoji and info["group"] == "People & Body":  # combinaciones de personas
                continue
            name = info["name"].lower()
            self.by_name.setdefault(name, emoji)
            tokens = re.findall(r"[a-z]+", name)
            if 1 < len(tokens) <= 2:
                self.by_head[tokens[-1]].append((order, emoji))
                if tokens[-1] == "face":
                    self.by_head[tokens[0]].append((order, emoji))
            for kw in keywords.get(emoji, [])[1:]:
                kw = kw.lower().strip()
                if re.fullmatch(r"[a-z][a-z' -]*", kw):
                    self.by_keyword[kw].append((order, emoji))

    def lookup(self, word):
        """Emoji específico para [word], o None."""
        w = word.lower().strip()
        forms = [w]
        if w.endswith("s") and len(w) > 3:
            forms.append(w[:-1])
        for f in forms:
            if f in self.by_name:
                return self.by_name[f]
        for f in forms:
            if len(self.by_head.get(f, [])) == 1:
                return self.by_head[f][0][1]
        for f in forms:
            # Palabra clave poco ambigua: aparece en 1 o 2 emojis como mucho.
            hits = self.by_keyword.get(f, [])
            if 1 <= len(hits) <= 2:
                return min(hits)[1]
        return None


def check_overrides(overrides):
    """Los emojis fijados a mano deben existir y ser de la versión 13.0 o anterior."""
    data = json.loads((EMOJI_DIR / "data-by-emoji.json").read_text(encoding="utf-8"))
    bad = [(k, v) for k, v in overrides.items()
           if v not in ("-", "0") and (v not in data or float(data[v]["emoji_version"]) > MAX_EMOJI_VERSION)]
    if bad:
        raise SystemExit(f"Emojis no válidos o demasiado nuevos en icon_overrides.tsv: {bad}")


def assign_icons(words, pos_by_key):
    """words: clave -> {"en": ...}. Devuelve clave -> (emoji, "e" | "c")."""
    index = EmojiIndex()
    overrides = _load_tsv(OVERRIDES)
    check_overrides(overrides)
    categories = _load_tsv(CATEGORIES_TSV)
    out = {}
    for key, w in words.items():
        english = w["en"].replace("’", "'").replace("™", "").strip().lower()
        fixed = overrides.get(key, overrides.get(english))
        if fixed == "0":  # sin icono a propósito
            continue
        if fixed and fixed != "-":
            out[key] = (fixed, "e")
            continue
        pos = pos_by_key.get(key, [])
        if pos and pos[0] in FUNCTION_POS:
            continue
        icon = None
        if fixed != "-":  # "-": el emoji automático era incorrecto
            icon = index.lookup(english) if " " not in english and "," not in english else index.by_name.get(english)
        if icon:
            out[key] = (icon, "e")
            continue
        lex = categories.get(key)
        if lex in CATEGORY_ICONS:
            out[key] = (CATEGORY_ICONS[lex], "c")
    return out


def main():
    sys.stdout.reconfigure(encoding="utf-8")
    if len(sys.argv) == 3 and sys.argv[1] == "--wordnet":
        regenerate_categories(sys.argv[2])
        return
    catalog = json.loads(CATALOG.read_text(encoding="utf-8"))
    pos_by_key = {}
    for plan in catalog["plans"]:
        for lesson in plan["lessons"]:
            for w in lesson["w"]:
                if w.get("pos"):
                    pos_by_key.setdefault(w["k"], [p.strip() for p in w["pos"].split(",")])
    icons = assign_icons(catalog["words"], pos_by_key)
    total = len(catalog["words"])
    specific = sum(1 for v in icons.values() if v[1] == "e")
    print(f"{total} palabras: {specific} con icono específico, {len(icons) - specific} de categoría, "
          f"{total - len(icons)} sin icono")


if __name__ == "__main__":
    main()
