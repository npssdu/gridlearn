"""Fonética (AFI / IPA, inglés americano) de las palabras de los planes.

Fuente: CMU Pronouncing Dictionary (tool/plans/data/cmudict/, licencia BSD de 2
cláusulas, ver LICENSE en esa carpeta), descargado de
https://github.com/cmusphinx/cmudict. Se pasa de ARPAbet a AFI con la notación de
los diccionarios para estudiantes de inglés americano (Oxford / Cambridge US):
/ʌ/ y /ə/, /ər/, /r/, /oʊ/, y las marcas de acento ˈ (principal) y ˌ (secundario)
delante de la sílaba acentuada.

Reglas para elegir entre variantes del diccionario:
  * por defecto, la principal de CMUdict (la más habitual);
  * pares sustantivo/verbo que solo cambian el acento (record, present, increase):
    sustantivo o adjetivo -> acento en la primera sílaba; verbo -> en la segunda;
  * palabras en -ate (estimate, separate): verbo -> /-eɪt/; sustantivo o adjetivo -> /-ət/;
  * el resto de casos especiales y las palabras que no están en CMUdict se fijan
    en tool/plans/translations/phonetics_overrides.tsv.

Uso como script (informe de cobertura):  python tool/plans/phonetics.py
"""
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
CMUDICT = ROOT / "tool" / "plans" / "data" / "cmudict" / "cmudict.dict"
OVERRIDES = ROOT / "tool" / "plans" / "translations" / "phonetics_overrides.tsv"

VOWELS = {
    "AA": "ɑ", "AE": "æ", "AO": "ɔ", "AW": "aʊ", "AY": "aɪ", "EH": "ɛ", "ER": "ər",
    "EY": "eɪ", "IH": "ɪ", "IY": "i", "OW": "oʊ", "OY": "ɔɪ", "UH": "ʊ", "UW": "u",
}
CONSONANTS = {
    "B": "b", "CH": "tʃ", "D": "d", "DH": "ð", "F": "f", "G": "g", "HH": "h", "JH": "dʒ",
    "K": "k", "L": "l", "M": "m", "N": "n", "NG": "ŋ", "P": "p", "R": "r", "S": "s",
    "SH": "ʃ", "T": "t", "TH": "θ", "V": "v", "W": "w", "Y": "j", "Z": "z", "ZH": "ʒ",
}

# Ataques silábicos posibles en inglés (principio de ataque máximo).
_ONSETS = {
    tuple(o.split())
    for o in """
    P R|P L|P Y|B R|B L|B Y|T R|T W|D R|D W|K R|K L|K W|K Y|G R|G L|G W|F R|F L|F Y|
    TH R|TH W|SH R|S P|S T|S K|S M|S N|S L|S W|S F|M Y|N Y|HH Y|V Y|
    S P R|S P L|S T R|S K R|S K W|S K Y|S P Y
    """.replace("\n", "").split("|")
    if o.strip()
}


def _is_vowel(phone):
    return phone[:2] in VOWELS or phone[:2] == "AH"


def _valid_onset(cluster):
    if not cluster:
        return True
    if len(cluster) == 1:
        return cluster[0] != "NG"
    return tuple(cluster) in _ONSETS


def arpabet_to_ipa(phones):
    """Lista ARPAbet (con acento 0/1/2 en las vocales) -> AFI con marcas de acento."""
    phones = list(phones)
    vowel_idx = [i for i, p in enumerate(phones) if _is_vowel(p)]
    stresses = [phones[i][2:] or "0" for i in vowel_idx]
    # Dos acentos principales (sixteen): el primero pasa a secundario.
    if stresses.count("1") > 1:
        first = stresses.index("1")
        stresses[first] = "2"
    if stresses and "1" not in stresses:
        stresses[stresses.index("2") if "2" in stresses else 0] = "1"
    # En palabras de dos sílabas no se marca el secundario (access, contract).
    if len(stresses) == 2 and "1" in stresses:
        stresses = ["1" if s == "1" else "0" for s in stresses]
    # Un secundario pegado justo antes del principal sobra (enjoy, require).
    for j in range(len(stresses) - 1):
        if stresses[j] == "2" and stresses[j + 1] == "1":
            stresses[j] = "0"

    # Inicio de cada sílaba: ataque máximo con las consonantes entre vocales.
    starts = []
    for n, vi in enumerate(vowel_idx):
        if n == 0:
            starts.append(0)
            continue
        prev = vowel_idx[n - 1]
        cluster = phones[prev + 1:vi]
        cut = len(cluster)
        for k in range(len(cluster) + 1):
            if _valid_onset(cluster[k:]):
                cut = k
                break
        starts.append(prev + 1 + cut)

    marks = {}
    if len(vowel_idx) > 1:
        for start, s in zip(starts, stresses):
            if s == "1":
                marks[start] = "ˈ"
            elif s == "2":
                marks[start] = "ˌ"

    out = []
    for i, p in enumerate(phones):
        out.append(marks.get(i, ""))
        base = p.rstrip("012")
        if base == "AH":
            out.append("ʌ" if p.endswith(("1", "2")) else "ə")
        elif base in VOWELS:
            out.append(VOWELS[base])
        else:
            out.append(CONSONANTS[base])
    return "".join(out)


def load_cmudict(path=CMUDICT):
    """palabra -> [variantes ARPAbet] en el orden del diccionario (la 1.ª es la principal)."""
    entries = {}
    for line in path.read_text(encoding="utf-8").splitlines():
        line = line.split("#", 1)[0].strip()
        if not line:
            continue
        word, *phones = line.split()
        word = re.sub(r"\(\d+\)$", "", word)
        entries.setdefault(word, []).append(phones)
    return entries


def load_overrides(path=OVERRIDES):
    """clave del catálogo o palabra en inglés -> fonética fija (sin barras)."""
    out = {}
    if path.exists():
        for line in path.read_text(encoding="utf-8").splitlines():
            if line.strip() and not line.startswith("#"):
                key, value = line.split("\t")[:2]
                out[key.strip()] = value.strip()
    return out


def _stress_pattern(phones):
    return [p[2:] for p in phones if _is_vowel(p)]


def _without_stress(phones):
    return [p.rstrip("012") for p in phones]


def _pick(variants, pos):
    """Elige la variante según la categoría gramatical (lista tipo ['n.', 'v.'])."""
    first_pos = pos[0] if pos else ""
    is_verb = first_pos.startswith("v") or first_pos in {"modal v.", "auxiliary v."}
    is_noun_adj = first_pos.startswith(("n", "adj"))
    if len(variants) > 1 and (is_verb or is_noun_adj):
        # Pares que solo cambian el acento: récord (n.) / recórd (v.).
        main = variants[0]
        for v in variants[1:]:
            if len(_stress_pattern(v)) == len(_stress_pattern(main)) >= 2:
                if _stress_pattern(v) == _stress_pattern(main):
                    continue
                candidates = [main, v]
                first_stressed = [c for c in candidates if _stress_pattern(c)[0] == "1"]
                later_stressed = [c for c in candidates if _stress_pattern(c)[0] != "1"]
                if first_stressed and later_stressed:
                    # Solo si los sonidos son casi iguales (no palabras distintas).
                    a, b = _without_stress(first_stressed[0]), _without_stress(later_stressed[0])
                    if len(a) == len(b) and sum(x != y for x, y in zip(a, b)) <= 2:
                        return later_stressed[0] if is_verb else first_stressed[0]
        # Palabras en -ate: estimate (v.) /-eɪt/ frente a (n.) /-ət/.
        ends_eyt = [v for v in variants if _without_stress(v)[-2:] == ["EY", "T"]]
        ends_at = [v for v in variants if _without_stress(v)[-2:] in (["AH", "T"], ["IH", "T"])]
        if ends_eyt and ends_at:
            return ends_eyt[0] if is_verb else ends_at[0]
    return variants[0]


class Phonetics:
    def __init__(self):
        self.cmu = load_cmudict()
        self.overrides = load_overrides()
        self.missing = []

    def _word(self, word, pos=None):
        w = word.lower().strip()
        if w in self.overrides:
            return self.overrides[w]
        variants = self.cmu.get(w)
        if not variants:
            return None
        return arpabet_to_ipa(_pick(variants, pos or []))

    def lookup(self, key, english, pos=None):
        """Fonética entre barras (/…/) o "" si no se encuentra."""
        if key in self.overrides:
            return f"/{self.overrides[key]}/"
        text = english.replace("’", "'").replace("®", "").strip()
        if text.lower() in self.overrides:
            return f"/{self.overrides[text.lower()]}/"
        # "a, an" -> /ə/, /æn/
        if ", " in text:
            parts = [self.lookup(key + "#" + str(i), p.strip(), pos) for i, p in enumerate(text.split(", "))]
            return ", ".join(parts) if all(parts) else ""
        whole = self._word(text, pos)
        if whole is None and re.search(r"[ -]", text):
            # Expresiones y compuestos: according to, part-time.
            pieces = [self._word(p) for p in re.split(r"[ -]+", text) if p]
            whole = " ".join(pieces) if all(pieces) else None
        if whole is None:
            self.missing.append((key, english))
            return ""
        return f"/{whole}/"


if __name__ == "__main__":
    import json
    import sys

    sys.stdout.reconfigure(encoding="utf-8")
    catalog = json.loads((ROOT / "assets" / "plans" / "catalog.json").read_text(encoding="utf-8"))
    ph = Phonetics()
    for key, w in list(catalog["words"].items())[:40]:
        print(f"{key:20} {ph.lookup(key, w['en'])}")
    for key, w in catalog["words"].items():
        ph.lookup(key, w["en"])
    print("Sin fonética:", ph.missing)
