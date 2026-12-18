"""Genera los planes de aprendizaje a partir de las listas de vocabulario.

Entradas:
  tool/plans/data/essential1000.json, tool/plans/data/oxford_us.json  (de los PDFs, ver parse_sources.py)
  tool/plans/data/ngsl/*.csv                         NGSL, NAWL, TSL y BSL 1.2 (newgeneralservicelist.com,
                                                     CC BY-SA 4.0, Browne, Culligan y Phillips)
  tool/plans/data/cmudict/cmudict.dict               fonética (CMU Pronouncing Dictionary, BSD)
  tool/plans/translations/oxford_es_*.tsv            traducciones al español (Oxford)
  tool/plans/translations/service_lists_es_*.tsv     traducciones de las palabras nuevas de NGSL/NAWL/TSL/BSL
  tool/plans/translations/essential1000_corrections.tsv  correcciones a la lista de 1000
  tool/plans/translations/phonetics_overrides.tsv    fonética fija (heterónimos y palabras raras)

Salidas (mismo contenido, dos formatos):
  assets/plans/catalog.json                                         catálogo que usa la app
  supabase/migrations/20261114000001_seed_plans_v2_phonetics.sql    semilla de la base de datos

La semilla anterior (20261105000001_seed_learning_plans.sql) queda congelada: la nueva la
actualiza con upserts, sin borrar el progreso de los usuarios.

Uso:  python tool/plans/build_plans.py
"""
import csv
import json
import math
import re
import sys
import unicodedata
from collections import defaultdict
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from icons import assign_icons  # noqa: E402
from phonetics import Phonetics  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
DATA = ROOT / "tool" / "plans" / "data"
SERVICE_LISTS = DATA / "ngsl"
TRANSLATIONS = ROOT / "tool" / "plans" / "translations"
CATALOG = ROOT / "assets" / "plans" / "catalog.json"
SEED = ROOT / "supabase" / "migrations" / "20261114000001_seed_plans_v2_phonetics.sql"
ICONS_SQL = ROOT / "supabase" / "migrations" / "20261114000003_catalog_icons.sql"

LEVELS = ["A1", "A2", "B1", "B2", "C1"]
MAX_LESSON = 30  # una lección = un cartón de bingo (5 x 6)

# Categorías para agrupar las lecciones por tipo de palabra (regla "filtro temático").
CATEGORIES = [
    ("Sustantivos", {"n."}),
    ("Verbos", {"v.", "modal v.", "auxiliary v."}),
    ("Adjetivos", {"adj.", "adj./adv."}),
    ("Adverbios", {"adv."}),
]
OTHER = "Conectores y otras"

PLANS = [
    {
        "id": "esenciales-1000",
        "title": "1000 palabras esenciales",
        "level": "A1–A2",
        "source": "1000englishwords.com",
        "description": "Las 1000 palabras más usadas del inglés, ordenadas por frecuencia en 50 "
        "lecciones de 20. Ideal para empezar desde cero.",
    },
    {
        "id": "oxford-a1",
        "title": "Oxford A1 · Principiante",
        "level": "A1",
        "source": "Oxford 3000 (inglés americano)",
        "description": "Las palabras de nivel A1 de la Oxford 3000: lo imprescindible para "
        "presentarte, hablar de tu día a día y entender frases sencillas.",
    },
    {
        "id": "oxford-a2",
        "title": "Oxford A2 · Básico",
        "level": "A2",
        "source": "Oxford 3000 (inglés americano)",
        "description": "Nivel A2 de la Oxford 3000: compras, viajes, trabajo y situaciones habituales.",
    },
    {
        "id": "oxford-b1",
        "title": "Oxford B1 · Intermedio",
        "level": "B1",
        "source": "Oxford 3000 (inglés americano)",
        "description": "Nivel B1 de la Oxford 3000: opinar, contar experiencias y desenvolverte "
        "con soltura en temas conocidos.",
    },
    {
        "id": "oxford-b2",
        "title": "Oxford B2 · Intermedio alto",
        "level": "B2",
        "source": "Oxford 3000 y Oxford 5000 (inglés americano)",
        "description": "Nivel B2 de la Oxford 3000 y de su ampliación Oxford 5000: textos más "
        "complejos, argumentos y temas abstractos.",
    },
    {
        "id": "oxford-c1",
        "title": "Oxford C1 · Avanzado",
        "level": "C1",
        "source": "Oxford 5000 (inglés americano)",
        "description": "Nivel C1 de la Oxford 5000: vocabulario académico, profesional y de "
        "prensa para un inglés avanzado.",
    },
]

NGSL_SOURCE = "Browne, Culligan y Phillips · newgeneralservicelist.com (CC BY-SA 4.0)"

# Listas del proyecto NGSL: (plan, archivo, columna del rango de frecuencia o None para
# agrupar por categoría gramatical).
SERVICE_PLANS = [
    ({
        "id": "ngsl",
        "title": "NGSL · Inglés general",
        "level": "A1–B2",
        "source": f"New General Service List 1.2 · {NGSL_SOURCE}",
        "description": "Las 2800 palabras que cubren cerca del 92 % de cualquier texto en inglés, "
        "ordenadas por frecuencia en lecciones de 30. La base para leer y conversar con soltura.",
    }, "NGSL_12_stats.csv", 1),
    ({
        "id": "nawl",
        "title": "NAWL · Inglés académico",
        "level": "B2–C1",
        "source": f"New Academic Word List 1.2 · {NGSL_SOURCE}",
        "description": "Unas 960 palabras clave de textos universitarios y científicos, agrupadas por "
        "tipo de palabra. Complementa a la NGSL para estudiar o investigar en inglés.",
    }, "NAWL_12_with_en_definitions.csv", None),
    ({
        "id": "toeic",
        "title": "TOEIC · Inglés para el trabajo",
        "level": "B1–B2",
        "source": f"TOEIC Service List 1.2 · {NGSL_SOURCE}",
        "description": "Unas 1250 palabras frecuentes en el examen TOEIC: oficina, viajes, compras, "
        "reuniones y atención al cliente. Ordenadas por frecuencia.",
    }, "TSL_12_stats.csv", 1),
    ({
        "id": "negocios",
        "title": "BSL · Inglés de negocios",
        "level": "B2–C1",
        "source": f"Business Service List 1.2 · {NGSL_SOURCE}",
        "description": "Unas 1700 palabras de economía, finanzas y empresa: contratos, mercados y "
        "contabilidad. Ordenadas por frecuencia.",
    }, "BSL_120_stats.csv", 1),
]

# Entradas de esas listas que no son palabras sueltas (prefijos).
SERVICE_SKIP = {"pre", "non", "anti", "sub", "mid", "semi", "neo", "multi", "inter", "macro", "micro"}
# Grafías que ya están en el catálogo con otra forma.
SERVICE_ALIASES = {"okay": "ok", "dialog": "dialogue", "café": "cafe", "e-mail": "email",
                   "a": "a, an", "an": "a, an", "founds": "found"}
NAWL_POS = {"n": "n.", "n pl.": "n.", "verb": "v.", "adj": "adj.", "adv": "adv.", "prep": "prep.",
            "det": "det.", "pron": "pron.", "conj": "conj.", "prefix": "n."}

# Erratas del PDF.
ENGLISH_FIXES = {"Abolish": "abolish"}


def slug(text):
    return re.sub(r"[^a-z0-9]+", "-", text.lower()).strip("-")


def ascii_slug(text):
    """Como slug(), pero quitando tildes (entrée -> entree)."""
    folded = unicodedata.normalize("NFKD", text)
    return slug("".join(c for c in folded if not unicodedata.combining(c)))


def lower_first(text):
    return text[:1].lower() + text[1:] if text else text


def normalize_en(text):
    return text.replace("’", "'").replace("™", "").replace("®", "").strip().lower()


def load_tsv(path):
    rows = {}
    for line in path.read_text(encoding="utf-8").splitlines():
        if not line.strip() or line.startswith("#"):
            continue
        parts = line.split("\t")
        rows[parts[0]] = parts[1]
    return rows


def read_csv(name):
    raw = (SERVICE_LISTS / name).read_bytes()
    try:
        text = raw.decode("utf-8-sig")
    except UnicodeDecodeError:  # la TSL viene en Windows-1252
        text = raw.decode("cp1252")
    return list(csv.reader(text.splitlines()))[1:]


def load_oxford():
    raw = json.loads((DATA / "oxford_us.json").read_text(encoding="utf-8"))
    merged = {}
    for e in raw:
        if e["key"] == "an":  # repetida de "a, an"
            continue
        k = e["key"]
        e = dict(e, english=ENGLISH_FIXES.get(e["english"], e["english"]))
        if k in merged:  # aparece en la 3000 y en la 5000 (sentido extra): se fusiona
            m = merged[k]
            m["pos"] += [p for p in e["pos"] if p not in m["pos"]]
            m["level"] = min(m["level"], e["level"], key=LEVELS.index)
        else:
            merged[k] = dict(e)
    translations = {}
    for f in sorted(TRANSLATIONS.glob("oxford_es_*.tsv")):
        translations.update(load_tsv(f))
    missing = [k for k in merged if k not in translations]
    if missing:
        raise SystemExit(f"Faltan traducciones: {missing[:20]} ({len(missing)})")
    for k, e in merged.items():
        e["spanish"] = translations[k]
    return merged


def category_of(pos):
    first = pos[0] if pos else ""
    for name, tags in CATEGORIES:
        if first in tags:
            return name
    return OTHER


def balanced_chunks(items, size):
    """Parte en ceil(n/size) trozos de tamaño casi igual (p. ej. 47 -> 24 + 23)."""
    if not items:
        return []
    k = math.ceil(len(items) / size)
    base, extra = divmod(len(items), k)
    out, i = [], 0
    for j in range(k):
        n = base + (1 if j < extra else 0)
        out.append(items[i:i + n])
        i += n
    return out


def lessons_by_category(entries, make_word, merge_small_other=False):
    """Lecciones agrupadas por tipo de palabra, cada grupo en orden alfabético."""
    by_cat = defaultdict(list)
    for e in entries:
        by_cat[category_of(e["pos"])].append(e)
    order = [c for c, _ in CATEGORIES] + [OTHER]
    # Si quedan muy pocas "otras" (p. ej. 3 en C1), van con los adverbios.
    if merge_small_other and 0 < len(by_cat.get(OTHER, [])) < 10:
        merged_name = "Adverbios y otras"
        by_cat[merged_name] = sorted(by_cat.pop("Adverbios", []) + by_cat.pop(OTHER), key=lambda e: e["key"])
        order = [c for c, _ in CATEGORIES[:-1]] + [merged_name]
    lessons, n = [], 0
    for cat in order:
        chunks = balanced_chunks(by_cat.get(cat, []), MAX_LESSON)
        for i, chunk in enumerate(chunks, 1):
            n += 1
            lessons.append({"n": n, "t": cat if len(chunks) == 1 else f"{cat} {i}",
                            "w": [make_word(e) for e in chunk]})
    return lessons


def build():
    oxford = load_oxford()
    by_english = defaultdict(list)
    for k, e in sorted(oxford.items()):
        by_english[e["english"].lower()].append(k)

    words = {}  # clave -> {en, s, ph}
    plans = []
    pos_by_key = {k: e["pos"] for k, e in oxford.items()}
    spanish_by_key = {k: e["spanish"] for k, e in oxford.items()}

    # --- 1000 palabras esenciales (lecciones del PDF) -------------------------
    essential = json.loads((DATA / "essential1000.json").read_text(encoding="utf-8"))
    corrections = load_tsv(TRANSLATIONS / "essential1000_corrections.tsv")
    lessons = defaultdict(list)
    for e in essential:
        english = re.sub(r"\s*\((v|n|adj)\)$", "", e["english"]).strip()
        spanish = corrections.get(str(e["rank"]), lower_first(e["spanish"].strip()))
        # Comparte la clave con Oxford cuando existe: aprenderla cuenta en ambos planes.
        candidates = by_english.get(english.lower(), [])
        key = candidates[0] if candidates else slug(english)
        words.setdefault(key, {"en": english, "s": None})
        spanish_by_key.setdefault(key, spanish)
        lessons[e["lesson"]].append({"k": key, "es": spanish})
    plans.append(dict(PLANS[0], lessons=[
        {"n": n, "t": f"Lección {n}", "w": lessons[n]} for n in sorted(lessons)
    ]))

    # --- Oxford por nivel -------------------------------------------------------
    for spec in PLANS[1:]:
        level = spec["level"]
        entries = sorted((e for e in oxford.values() if e["level"] == level), key=lambda e: e["key"])
        for e in entries:
            words.setdefault(e["key"], {"en": e["english"], "s": e["sense"]})
        plan_lessons = lessons_by_category(
            entries,
            lambda e: {"k": e["key"], "es": e["spanish"], "pos": ", ".join(e["pos"]), "lv": e["level"]},
            merge_small_other=True,
        )
        plans.append(dict(spec, lessons=plan_lessons))

    # --- Listas NGSL, NAWL, TSL y BSL ------------------------------------------
    translations = {}
    for f in sorted(TRANSLATIONS.glob("service_lists_es_*.tsv")):
        translations.update(load_tsv(f))
    key_by_english = {}
    for k, w in sorted(words.items()):
        key_by_english.setdefault(normalize_en(w["en"]), k)
    missing = []
    for spec, filename, rank_col in SERVICE_PLANS:
        rows = [r for r in read_csv(filename) if r and r[0].strip()]
        if rank_col is not None:
            rows.sort(key=lambda r: int(r[rank_col]))
        entries, seen = [], set()
        for r in rows:
            raw = normalize_en(r[0])
            if raw in SERVICE_SKIP:
                continue
            english = SERVICE_ALIASES.get(raw, raw)
            key = key_by_english.get(english)
            if key is None:
                if english not in translations:
                    missing.append(english)
                    continue
                key = ascii_slug(english)
                assert key not in words, f"clave repetida: {key}"
                words.setdefault(key, {"en": r[0].strip().replace("’", "'"), "s": None})
                spanish_by_key.setdefault(key, translations[english])
                key_by_english[english] = key
            if key in seen:
                continue
            seen.add(key)
            pos = pos_by_key.get(key, [])
            if filename.startswith("NAWL") and len(r) > 2 and r[2].strip() in NAWL_POS:
                pos = [NAWL_POS[r[2].strip()]]
                pos_by_key.setdefault(key, pos)
            entries.append({"key": key, "pos": pos})

        def make_word(e):
            w = {"k": e["key"], "es": spanish_by_key[e["key"]]}
            if e["pos"]:
                w["pos"] = ", ".join(e["pos"])
            return w

        if rank_col is not None:  # por frecuencia
            plan_lessons = [{"n": i, "t": f"Lección {i}", "w": [make_word(e) for e in chunk]}
                            for i, chunk in enumerate(balanced_chunks(entries, MAX_LESSON), 1)]
        else:  # por tipo de palabra
            plan_lessons = lessons_by_category(sorted(entries, key=lambda e: e["key"]), make_word,
                                                merge_small_other=True)
        plans.append(dict(spec, lessons=plan_lessons))
    if missing:
        missing = sorted(set(missing))
        raise SystemExit(f"Faltan traducciones de NGSL/NAWL/TSL/BSL: {missing[:30]} ({len(missing)})")

    # --- Fonética de todas las palabras ----------------------------------------
    phonetics = Phonetics()
    for k, w in words.items():
        w["ph"] = phonetics.lookup(k, w["en"], pos_by_key.get(k))
    if phonetics.missing:
        raise SystemExit(f"Sin fonética: {phonetics.missing} (añádelas a phonetics_overrides.tsv)")

    # --- Icono de cada palabra (opcional en la grilla) -------------------------
    # ic: emoji; ik: "e" (específico de la palabra) o "c" (de su categoría).
    for k, (icon, kind) in assign_icons(words, pos_by_key).items():
        words[k]["ic"] = icon
        words[k]["ik"] = kind

    for p in plans:
        p["count"] = sum(len(l["w"]) for l in p["lessons"])
    return {"version": 3, "words": dict(sorted(words.items())), "plans": plans}


def sql_str(value):
    if value is None:
        return "null"
    return "'" + str(value).replace("'", "''") + "'"


def write_sql(catalog):
    out = [
        "-- GENERADO por tool/plans/build_plans.py: no editar a mano.",
        "-- Planes de aprendizaje de GridLearn, versión 2: fonética de cada palabra y planes",
        "-- NGSL, NAWL, TOEIC y BSL. Actualiza la semilla anterior sin borrar el progreso de los",
        "-- usuarios (learned_words): planes y palabras se insertan o actualizan (upsert) y solo",
        "-- se rehacen las lecciones, que no guardan datos de usuarios.",
        "-- Sin begin/commit: la CLI de Supabase ya ejecuta cada migración en una transacción.",
        "",
    ]

    def insert(table, columns, rows, conflict=None, chunk=500):
        tail = ""
        if conflict:
            keys, updates = conflict
            tail = f"\non conflict ({keys}) do update set " + ", ".join(f"{c} = excluded.{c}" for c in updates)
        for i in range(0, len(rows), chunk):
            values = ",\n".join("  (" + ", ".join(r) + ")" for r in rows[i:i + chunk])
            out.append(f"insert into public.{table} ({', '.join(columns)}) values\n{values}{tail};\n")

    insert("learning_plans", ["id", "title", "description", "level", "source", "position", "word_count"], [
        [sql_str(p["id"]), sql_str(p["title"]), sql_str(p["description"]), sql_str(p["level"]),
         sql_str(p["source"]), str(i), str(p["count"])]
        for i, p in enumerate(catalog["plans"])
    ], conflict=("id", ["title", "description", "level", "source", "position", "word_count"]))
    insert("catalog_words", ["id", "english", "sense", "phonetic"], [
        [sql_str(k), sql_str(w["en"]), sql_str(w["s"]), sql_str(w["ph"])] for k, w in catalog["words"].items()
    ], conflict=("id", ["english", "sense", "phonetic"]))
    ids = ", ".join(sql_str(p["id"]) for p in catalog["plans"])
    out.append("-- Las lecciones (y sus palabras, en cascada) se rehacen desde cero.")
    out.append(f"delete from public.plan_lessons where plan_id in ({ids});\n")
    insert("plan_lessons", ["plan_id", "number", "title"], [
        [sql_str(p["id"]), str(l["n"]), sql_str(l["t"])]
        for p in catalog["plans"] for l in p["lessons"]
    ])
    insert("plan_words", ["plan_id", "lesson_number", "position", "word_id", "spanish", "part_of_speech", "cefr_level"], [
        [sql_str(p["id"]), str(l["n"]), str(i), sql_str(w["k"]), sql_str(w["es"]),
         sql_str(w.get("pos", "")), sql_str(w.get("lv"))]
        for p in catalog["plans"] for l in p["lessons"] for i, w in enumerate(l["w"])
    ])
    SEED.write_text("\n".join(out) + "\n", encoding="utf-8")


def write_icons_sql(catalog):
    """Migración con las columnas de iconos y su contenido (solo actualiza filas)."""
    kinds = {"e": "word", "c": "category"}
    rows = [
        f"  ({sql_str(k)}, {sql_str(w['ic'])}, {sql_str(kinds[w['ik']])})"
        for k, w in catalog["words"].items() if w.get("ic")
    ]
    out = [
        "-- GENERADO por tool/plans/build_plans.py: no editar a mano.",
        "-- Icono (emoji) de cada palabra del catálogo, para mostrarlo en la grilla (opcional).",
        "--   icon_kind = 'word'     emoji de la palabra misma (house 🏠, dog 🐕)",
        "--   icon_kind = 'category' emoji de su campo de significado según WordNet (💬, 🍽️…)",
        "-- Las palabras sin icono (the, of, whether…) quedan con icon = ''.",
        "-- Fuentes: emojilib y unicode-emoji-json (MIT), WordNet 3.1 (Princeton) y",
        "-- correcciones a mano (tool/plans/translations/icon_overrides.tsv).",
        "",
        "alter table public.catalog_words",
        "  add column if not exists icon text not null default '' check (char_length(icon) <= 16),",
        "  add column if not exists icon_kind text check (icon_kind in ('word', 'category'));",
        "",
        "comment on column public.catalog_words.icon is 'Emoji alusivo a la palabra (vacío si no tiene).';",
        "comment on column public.catalog_words.icon_kind is",
        "  'word: emoji de la palabra misma; category: emoji de su campo de significado.';",
        "",
    ]
    for i in range(0, len(rows), 1000):
        values = ",\n".join(rows[i:i + 1000])
        out.append(
            "update public.catalog_words c\n"
            "   set icon = v.icon, icon_kind = v.kind\n"
            f"  from (values\n{values}\n  ) as v(id, icon, kind)\n"
            " where c.id = v.id;\n"
        )
    ICONS_SQL.write_text("\n".join(out) + "\n", encoding="utf-8")


def main():
    sys.stdout.reconfigure(encoding="utf-8")
    catalog = build()
    CATALOG.parent.mkdir(parents=True, exist_ok=True)
    CATALOG.write_text(json.dumps(catalog, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
    write_sql(catalog)
    write_icons_sql(catalog)

    print(f"Palabras en el catálogo: {len(catalog['words'])} (todas con fonética)")
    with_icon = [w for w in catalog["words"].values() if w.get("ic")]
    specific = sum(1 for w in with_icon if w["ik"] == "e")
    print(f"Iconos: {specific} específicos, {len(with_icon) - specific} de categoría, "
          f"{len(catalog['words']) - len(with_icon)} sin icono")
    for p in catalog["plans"]:
        sizes = [len(l["w"]) for l in p["lessons"]]
        print(f"  {p['id']:16} {p['count']:5} palabras, {len(p['lessons']):3} lecciones "
              f"(de {min(sizes)} a {max(sizes)})")
    print(f"catalog.json: {CATALOG.stat().st_size / 1024:.0f} KB | semilla SQL: {SEED.stat().st_size / 1024:.0f} KB")
    too_long = [w for p in catalog["plans"] for l in p["lessons"] for w in l["w"] if len(w["es"]) > 120]
    assert not too_long, too_long
    bad_ids = [k for k in catalog["words"] if not re.fullmatch(r"[a-z0-9-]{1,80}", k)]
    assert not bad_ids, bad_ids
    long_ph = [(k, w["ph"]) for k, w in catalog["words"].items() if not w["ph"] or len(w["ph"]) > 120]
    assert not long_ph, long_ph


if __name__ == "__main__":
    main()
