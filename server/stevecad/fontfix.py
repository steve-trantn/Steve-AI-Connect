"""Whole drawing from the old Vietnamese encodings (TCVN3 / ABC ".VnTime", VNI "VNI-Times", Vietnamese SHX) to Unicode.
The first half is plain text work (no CAD); the second half reads and writes the open drawing over COM.
A text is only changed when there is proof: its font is a known old font, or the decoded words are real Vietnamese syllables
and the words as stored are not. Formatting codes, %%c / %%d, "Ø20" and "2×3" stay as they are."""
from __future__ import annotations

import contextlib
import re
import unicodedata

from .vntext import _TCVN3, _TCVN3_MARK, _vni

# ---------------------------------------------------------------- is this a Vietnamese syllable?
_ONSET = "ngh ng nh gh gi kh ph th tr ch qu b c d đ g h k l m n p r s t v x".split()
_RIME = set("""a ac ach ai am an ang anh ao ap at au ay ăc ăm ăn ăng ăp ăt âc âm ân âng âp ât âu ây e ec em en eng eo ep et
ê êch êm ên êng ênh êp êt êu i ia ich iêc iêm iên iêng iêp iêt iêu im in inh ip it iu o oa oac oach oai oam oan oang oanh oao oap oat oay
oăc oăm oăn oăng oăt oe oen oeo oet oc oi om on ong op ot ooc oong ô ôc ôi ôm ôn ông ôp ôt ơ ơi ơm ơn ơp ơt u ua uân uâng uât uây
uc uê uêch uênh ui um un ung uôc uôi uôm uôn uông uôt uơ up ut uy uya uych uyên uyêt uynh uyt uyu ư ưa ưc ưi ưm ưn ưng ươc ươi ươm
ươn ương ươp ươt ươu ưt ưu y yêm yên yêng yêt yêu""".split())
_TONES = dict.fromkeys(map(ord, "\u0300\u0301\u0303\u0309\u0323"))
_WORD = re.compile(r"[^\W\d_]+")


def syllable(w: str) -> bool:
    if w.lower() == "èng":   # "ống" (pipe) in TCVN3; no such word in Vietnamese
        return False
    w = unicodedata.normalize("NFC", unicodedata.normalize("NFD", w.lower()).translate(_TONES))
    return w in _RIME or any(w.startswith(o) and w[len(o):] in _RIME for o in _ONSET)


def _mixed(w: str) -> bool:
    return not (w.islower() or w.isupper() or w.istitle())


def score(s: str) -> tuple[int, int]:
    """(good, all) of the words that carry a Vietnamese mark."""
    ws = [w for w in _WORD.findall(s) if not w.isascii()]
    return sum(1 for w in ws if syllable(w) and not _mixed(w)), len(ws)


# ---------------------------------------------------------------- decoding
def _byte_chars(s: str) -> str:
    """A drawing saved with code page 1258 gives the same bytes as other characters (0xD0 = Đ, not Ð): back to the 1252 ones."""
    out = []
    for c in s:
        if ord(c) > 0xFF:
            with contextlib.suppress(UnicodeError):
                c.encode("cp1252")
                out.append(c)
                continue
            with contextlib.suppress(UnicodeError):
                c = c.encode("cp1258").decode("latin-1")
        out.append(c)
    return "".join(out)


# signs typed as such, not letters: Ø20, 2×3, 900 × 2200, M×N, B × H, 50 µm
_KEEP = re.compile(r"(?<![^\W\d_])Ø(?=\s?\d)|(?<=\d)\s?×\s?(?=\d)|(?<=\s)×(?=\s)|(?<=(?<!\w)[A-Za-z\d])×(?=[A-Za-z\d](?!\w))|(?<=\d)\s?µm?(?!\w)"
                   r"|(?<!\w)[ĐÐ](?=[B-DF-HJ-NQ-TV-XZ]*(?!\w))")   # ĐC, ĐT, Đ: abbreviations, never "éc" (but ÐP can be "ép")


def _dec(s: str, enc: str) -> str:
    s = _byte_chars(s)
    out, at = [], 0
    for m in list(_KEEP.finditer(s)) + [None]:
        part = s[at:m.start()] if m else s[at:]
        out.append("".join(_TCVN3.get(c, c) for c in part) if enc == "tcvn3" else _vni(part))
        if m:
            out.append(m.group())
            at = m.end()
    return "".join(out)


_UNI = re.compile(r"[\u1ea0-\u1ef9]")


def guess(s: str) -> str | None:
    """'tcvn3' / 'vni' / 'unicode' when the text alone proves it, 'both' when it reads well either way ("mái" / "mỏi"), else None."""
    if s.isascii():
        return None
    if _UNI.search(s):
        return "unicode"
    raw = score(s)
    best = None
    for enc in ("tcvn3", "vni"):
        t = _dec(s, enc)
        if t == s:
            continue
        if enc == "tcvn3":
            t = _fix_case(t, _capitals(s))
        good, n = score(t)
        long = any(len(w) > 1 and not w.isascii() and syllable(w) for w in _WORD.findall(t))
        if n and long and good >= 0.8 * n and (best is None or good / n > best[1]):
            best = (enc, good / n)
    if raw[1] and raw[0] == raw[1] and not any(c in s for c in _TCVN3_MARK if not c.isalpha()):
        return "both" if best else "unicode"   # the other texts of the style decide
    return best[0] if best else None


def _capitals(s: str) -> bool:
    """The text is typed in capitals (its unmarked letters are)."""
    return not re.search("[a-z]", s) and bool(re.search(r"[A-Z][^\W\d_]?[A-Z]", s))


def _fix_case(s: str, capitals: bool) -> str:
    """TCVN3 fonts have no capital marked letters, so "NƯỚC" was typed "NƯíC" and decodes to "NƯớC": the marks follow the word."""
    def word(m):
        w = m.group()
        if w.isascii() or re.search("[a-z]", w):
            return w
        return w.upper() if capitals or re.search(r"[^\x00-\x7f].*[A-Z]", w) and re.search("[A-Z]", w) and not w.istitle() else w
    return _WORD.sub(word, s)


# ---------------------------------------------------------------- fonts
def font_kind(name: str) -> tuple[str | None, bool]:
    """(encoding a font name stands for, capital-only font). '' / unknown -> (None, False)."""
    f = re.sub(r"\.(ttf|ttc|shx)$", "", (name or "").strip().lower())
    shx = (name or "").lower().endswith(".shx")
    if f.startswith("vni"):
        return "vni", False
    if f.startswith(".vn"):
        return "tcvn3", bool(re.search(r"h$", f))
    if (name or "").lower().endswith(".ttf") and re.match(r"v[nh](time|arial|aria|avan|book|teknical|cour|helv|cent|univ|goth|park|cooper|black|exot|frizq|souther|stam|vog|mono|present|aris|antiq)", f):
        return "tcvn3", f.startswith("vh") or bool(re.search(r"h$", f))
    return None, shx and bool(re.match(r"vn(time|arial|avant?|simple|helv)\w*h$", f))   # capital-only SHX; its texts tell the encoding


NARROW = 0.82   # Arial at this width = Arial Narrow, which only comes with Office: a CAD without it silently keeps the old font


def is_narrow(name: str) -> bool:
    return bool(re.search(r"narrow|arialn|arian|condens", (name or "").lower()))


def new_face(name: str) -> str:
    f = (name or "").lower()
    if "time" in f:
        return "Times New Roman"
    if "cour" in f:
        return "Courier New"
    return "Arial"


# ---------------------------------------------------------------- one text with its formatting codes
_PCT = re.compile(r"%%(\d{3})")
_ESC = re.compile(r"\\[Uu]\+([0-9A-Fa-f]{4})")
_PLAIN_TOK = re.compile(r"(%%[A-Za-z%])")
_M_TOK = re.compile(r"(\\[fF][^;]*;|\\S[^;]*;|\\[HWQTACpc][^;]*;|\\[LlOoKkPXN~\\{}]|[{}]|%%[A-Za-z%])")


def _unescape(s: str) -> str:
    """%%181 and \\U+00B5 -> the character; never one that could become a formatting code (\\, {, })."""
    s = _PCT.sub(lambda m: chr(int(m.group(1))) if 127 < int(m.group(1)) < 256 else m.group(), s)
    return _ESC.sub(lambda m: chr(int(m.group(1), 16)) if int(m.group(1), 16) > 127 else m.group(), s)


def visible(s: str, mtext: bool) -> str:
    return _unescape((_M_TOK if mtext else _PLAIN_TOK).sub(lambda m: " " if m.group() in ("\\P", "\\X", "\\N", "\\~") else "", s))


def pick(text: str, enc: str) -> str:
    """The encoding of one text whose font stands for enc: the other one when only that reads as Vietnamese."""
    g = guess(text)
    if g in ("tcvn3", "vni") and g != enc:
        a, b = score(_dec(text, enc)), score(_dec(text, g))
        if b[1] and b[0] == b[1] and a[0] < 0.5 * a[1]:
            return g
    return enc


def _word(w: str, enc: str) -> str:
    """One word of a text that already holds Unicode Vietnamese: decoded only when it is wrong as it stands and right afterwards."""
    if w.isascii() or _UNI.search(w):
        return w
    a, d = score(w), _dec(w, enc)
    b = score(d)
    odd = any(c in _TCVN3_MARK and not c.isalpha() for c in w)
    return d if b[1] and b[0] == b[1] and (odd or a[0] < a[1]) else w


def convert(raw: str, enc: str | None, upper: bool = False, mtext: bool = False, own: bool = False) -> str:
    """raw -> Unicode with every formatting code kept. enc = encoding of the text's style; own = the style itself has an old font
    (so a stretch of MTEXT in another, modern font is judged on its own)."""
    caps = _capitals(visible(raw, mtext))
    changed = False

    def piece(p, e, up):
        nonlocal changed
        s = t = _unescape(p)
        if e in ("tcvn3", "vni") and not t.isascii():
            if _UNI.search(t):
                t = re.sub(r"\S+", lambda m: _word(m.group(), e), t)
            else:
                d = _dec(t, e)
                a, b = score(t), score(d)
                if not (any(c in t for c in "ăđơưĂĐƠƯ") and a[1] and a[0] == a[1] and b[0] < b[1]):   # not Unicode typed over an old font
                    t = _fix_case(d, caps) if e == "tcvn3" else d
        t = t.upper() if up else t
        if t == s:
            return p
        changed = True
        return unicodedata.normalize("NFC", t)

    if not mtext:
        out = [p if _PLAIN_TOK.fullmatch(p) else piece(p, enc, upper) for p in _PLAIN_TOK.split(raw)]
    else:
        out, cur, stack, toks = [], (enc, upper), [], _M_TOK.split(raw)
        for i, p in enumerate(toks):
            if not p:
                continue
            if p == "{":
                stack.append(cur)
            elif p == "}":
                cur = stack.pop() if stack else (enc, upper)
            elif p[:2] in ("\\f", "\\F"):
                face = p[2:-1].split("|")[0]
                k, up = font_kind(face)
                known = bool(k)
                k = k or (guess(visible("".join(toks[i + 1:]), True)) if face.lower().endswith(".shx") or not own else None)
                k = k if k in ("tcvn3", "vni") else (enc if not own else None)
                cur = (k, up)
                if known or (k and face.lower().endswith(".shx")):
                    flags = [x for x in p[2:-1].split("|")[1:] if x[:1] in "bi"] or ["b0", "i0"]
                    p = "\\f" + "|".join([new_face(face)] + flags + ["c0", "p34"]) + ";"
                    changed = True
            elif not _M_TOK.fullmatch(p):
                p = piece(p, *cur)
            out.append(p)
    return "".join(out) if changed else raw


# ---------------------------------------------------------------- the open drawing (COM)
_TYPES = ["Text", "MText", "BlockReference", "Dimension", "MULTILEADER", "ACAD_TABLE", "ATTDEF"]


def _items(e, t, g, as_list):
    """(object, how to write it, text, style name, may hold MTEXT codes) for every text an object shows."""
    if t in ("Text", "MText"):
        yield e, "TextString", g(e, "TextString"), g(e, "StyleName"), t == "MText"
    elif t == "AttributeDefinition":
        for k in ("TextString", "PromptString"):
            yield e, k, g(e, k), g(e, "StyleName"), k == "TextString" and bool(g(e, "MTextAttribute"))
    elif t == "BlockReference":
        if g(e, "HasAttributes"):
            for a in as_list(e.GetAttributes()):
                yield a, "TextString", g(a, "TextString"), g(a, "StyleName"), bool(g(a, "MTextAttribute"))
    elif "Dimension" in t:
        yield e, "TextOverride", g(e, "TextOverride"), g(e, "TextStyle"), True
    elif t in ("MLeader", "MultiLeader"):
        if g(e, "ContentType") == 2:
            yield e, "TextString", g(e, "TextString"), g(e, "TextStyleName"), True
    elif t == "Table":
        for r in range(g(e, "Rows") or 0):
            for c in range(g(e, "Columns") or 0):
                with contextlib.suppress(Exception):
                    yield e, (r, c), e.GetText(r, c), e.GetCellTextStyle(r, c), True


# Run by the CAD itself (AutoLISP walks 100 000 objects in a second; over COM that takes minutes). One line per object with text:
# handle | 1 when the text must be read, 0 when it is plain ASCII | style. No name stays behind in the drawing.
_LISP = """((lambda (/ f b e p s i k x) (setq f (open "@OUT@" "w"))
(setq p (lambda (e / d t0 s) (setq d (entget e) t0 (cdr (assoc 0 d)) s (cdr (assoc 1 d)))
(if (or (member t0 '("TEXT" "MTEXT" "MULTILEADER" "ACAD_TABLE" "ATTDEF")) (and (= t0 "INSERT") (= (cdr (assoc 66 d)) 1)) (and (= t0 "DIMENSION") s (/= s "")))
(write-line (strcat (cdr (assoc 5 d)) "|" (if (and (member t0 '("TEXT" "MTEXT")) (not (assoc 3 d))
(not (vl-some '(lambda (c) (or (< c 32) (> c 126) (member c '(37 63 92)))) (vl-string->list s)))) "0" "1") "|" (cond ((cdr (assoc 7 d))) ("Standard"))) f))))
(if (setq s (ssget "_X" '((0 . "TEXT,MTEXT,MULTILEADER,ACAD_TABLE,ATTDEF,INSERT,DIMENSION"))))
(progn (setq i 0.0) (repeat (sslength s) (p (ssname s i)) (setq i (1+ i)))))
(setq b (tblnext "BLOCK" T)) (while b (if (and (zerop (logand 60 (cdr (assoc 70 b)))) (not (wcmatch (strcase (cdr (assoc 2 b))) "`*D*,`*T*,`*MODEL_SPACE,`*PAPER_SPACE*,*|*")))
(progn (setq e (cdr (assoc -2 b))) (while e (p e) (setq e (entnext e))))) (setq b (tblnext "BLOCK")))
(write-line "END" f) (close f) (princ)))
"""


def _listed(d) -> list | None:
    """[(handle, must be read, style)] from the CAD itself, or None when it cannot run a command now."""
    import os
    import tempfile
    import time

    from .drawing import cmd_active
    fd, path = tempfile.mkstemp(prefix="steveai-font-", suffix=".txt")
    os.close(fd)
    try:
        if cmd_active(d) or d.Application.ActiveDocument.Name != d.Name or not path.isascii():
            return None
        d.SendCommand(_LISP.replace("@OUT@", path.replace("\\", "/")).replace("\n", " ").strip() + "\n")
        size, quiet = -1, 0
        for _ in range(900):   # a very large drawing: up to a minute and a half; no progress for 6 s = the LISP stopped
            raw = open(path, "rb").read()
            size, quiet = len(raw), quiet + 1 if len(raw) == size else 0
            if quiet > 60:
                return None
            if raw.rstrip().endswith(b"END"):
                rows = [x.split("|", 2) for x in raw.decode("latin-1").splitlines()]
                return [(x[0], x[1] == "1", x[2].lower()) for x in rows if len(x) == 3]
            time.sleep(0.1)
        return None
    except Exception:
        return None
    finally:
        with contextlib.suppress(OSError):
            os.remove(path)


def scan(d) -> dict:
    """Read only: every text of model space, layouts and block definitions (not xrefs), and what would change."""
    from .com import Ent
    from .drawing import as_list, etype, g, iter_space
    styles = {}
    for i in range(d.TextStyles.Count):
        st = d.TextStyles.Item(i)
        name = g(st, "Name") or ""
        if "|" in name:   # belongs to an xref
            continue
        file, big, face, bold, ital = g(st, "fontFile") or "", g(st, "BigFontFile") or "", "", False, False
        with contextlib.suppress(Exception):
            f = st.GetFont()
            face, bold, ital = str(f[0] or ""), bool(f[1]), bool(f[2])
        enc, up = font_kind(face)
        if not enc:
            enc, up = font_kind(file.replace("/", "\\").split("\\")[-1])
        styles[name.lower()] = {"o": st, "name": name, "font": face or file, "face": face, "file": file, "shx": not face and bool(file), "big": big, "bold": bold,
                                "ital": ital, "enc": enc, "own": bool(enc), "upper": up, "votes": {}}
    texts, widths = [], []
    for x in styles.values():
        x["narrow"] = is_narrow(x["font"])

    def take(e):
        t = etype(e)
        for o, how, s, st, mt in _items(e, t, g, as_list):
            x = styles.get((st or "").lower())
            if x and x["narrow"] and not mt and how == "TextString":
                widths.append((o, (st or "").lower()))
            if s and not str(s).isspace():
                texts.append((o, how, str(s), (st or "").lower(), mt, e))

    rows, plain = _listed(d), 0
    if rows is not None:
        for h, read, st in rows:
            x = styles.get(st)
            if not read and x and not x["upper"] and not (x["own"] and x["narrow"]):   # plain ASCII looks the same in every encoding
                plain += 1
                continue
            with contextlib.suppress(Exception):
                take(Ent(d.HandleToObject(h)._oleobj_))
    else:
        for e in iter_space(d, _TYPES):
            take(e)
    for i in range(d.Blocks.Count if rows is None else 0):
        b = d.Blocks.Item(i)
        n = g(b, "Name") or ""
        if n.lower() == "*model_space" or g(b, "IsXRef") or "|" in n or n[:2].upper() in ("*D", "*T"):
            continue
        for k in range(b.Count):
            with contextlib.suppress(Exception):
                take(Ent(b.Item(k)._oleobj_))
    # the texts of a style vote for its encoding when the font name does not tell
    for _, _, s, st, mt, _ in texts:
        x = styles.get(st)
        if x and not x["own"]:
            v = guess(visible(s, mt))
            if v:
                x["votes"][v] = x["votes"].get(v, 0) + 1
    for x in styles.values():
        v = x["votes"]
        old = max(("tcvn3", "vni"), key=lambda k: v.get(k, 0))
        # for the texts that prove nothing themselves; a wrong change is worse than a missed one, so the others must agree
        x["lean"] = old if not x["own"] and v.get(old, 0) >= 3 and not v.get("unicode") and v.get(old, 0) >= 2 * (
            v.get("both", 0) + v.get("vni" if old == "tcvn3" else "tcvn3", 0)) else None
    plan, used = [], {}
    for o, how, s, st, mt, host in texts:
        x = styles.get(st)
        seen, own = visible(s, mt), bool(x and x["own"])
        if own:
            enc = pick(seen, x["enc"])
        else:
            v = guess(seen)
            enc = v if v in ("tcvn3", "vni") else x["lean"] if x and v != "unicode" else None
        up = bool(x and x["upper"] and (own or enc or x["lean"]))
        new = convert(s, enc, up, mt, own)
        if new != s:
            plan.append({"o": o, "how": how, "old": s, "new": new, "style": st, "enc": enc or "mtext", "host": host, "mt": mt})
            used[st] = used.get(st, 0) + 1
    # fonts to replace: every known old font, and an SHX / unknown font whose texts were converted (it has no Unicode marks)
    fonts = [x for k, x in styles.items() if x["own"] or (x["shx"] and used.get(k))]
    going = {x["name"].lower() for x in fonts}
    return {"plan": plan, "fonts": fonts, "widths": [w for w in widths if w[1] in going], "texts": len(texts) + plain}


def summary(r: dict, samples: int = 5) -> dict:
    seen, out = set(), []
    for p in sorted(r["plan"], key=lambda p: -min(len(p["new"]), 40)):
        a, b = visible(p["old"], p["mt"]).strip()[:60], visible(p["new"], p["mt"]).strip()[:60]
        if a != b and b not in seen:
            seen.add(b)
            out.append({"before": a, "after": b})
        if len(out) >= samples:
            break
    n = {}
    for p in r["plan"]:
        n[p["enc"]] = n.get(p["enc"], 0) + 1
    return {"texts_checked": r["texts"], "to_change": len(r["plan"]), "by_encoding": n, "samples": out,
            "fonts": [{"style": x["name"], "from": x["font"], "to": new_face(x["font"])} for x in r["fonts"]]}


def undo_ready(d) -> bool:
    """The change can be taken back with one U: undo is on in this drawing."""
    try:
        return bool(int(d.GetVariable("UNDOCTL")) & 1)
    except Exception:
        return False


def _write(o, how, text):
    if isinstance(how, tuple):
        o.SetText(how[0], how[1], text)
        return
    setattr(o, how, text)
    if len(text) > 250 and len(getattr(o, how) or "") < 0.9 * len(text):
        raise ValueError("text cut short")


def apply(d, r: dict) -> dict:
    """Write the plan of scan() into the drawing; the caller holds the undo group. Locked layers are opened for it and locked again.
    A style is changed completely or not at all: decoded text in an old font, or old text in a new font, cannot be read."""
    from .drawing import g
    fonts = {x["name"].lower(): x for x in r["fonts"]}
    texts, widths = {}, {}
    for p in r["plan"]:
        texts.setdefault(p["style"], []).append(p)
    for o, st in r["widths"]:
        widths.setdefault(st, []).append(o)
    locked, still, done_n, failed, fonts_n, bad = [], [], 0, 0, 0, []
    try:
        for i in range(d.Layers.Count):
            with contextlib.suppress(Exception):
                L = d.Layers.Item(i)
                if g(L, "Lock") and "|" not in (g(L, "Name") or "|"):
                    locked.append(L)
                    L.Lock = False
        for st in list(dict.fromkeys(list(fonts) + list(texts))):
            x, back = fonts.get(st), []   # back: how to undo each thing done for this style
            try:
                if x:
                    o, face = x["o"], new_face(x["font"])
                    back.append(lambda o=o, x=x, w=g(o, "Width"): _restore(o, x, w))
                    o.SetFont(face, x["bold"], x["ital"], 0, 34)
                    if str(o.GetFont()[0]).lower() != face.lower():
                        raise ValueError("font not taken")
                    if x["narrow"]:
                        with contextlib.suppress(Exception):
                            o.Width = o.Width * NARROW
                        for t in widths.get(st, []):
                            w = t.ScaleFactor
                            t.ScaleFactor = w * NARROW
                            back.append(lambda t=t, w=w: setattr(t, "ScaleFactor", w))
                for p in texts.get(st, []):
                    back.append(lambda p=p: _write(p["o"], p["how"], p["old"]))
                    _write(p["o"], p["how"], p["new"])
                done_n += len(texts.get(st, []))
                fonts_n += bool(x)
            except Exception:
                for f in reversed(back):
                    with contextlib.suppress(Exception):
                        f()
                failed += len(texts.get(st, []))
                bad.append(x["name"] if x else st)
    finally:
        for L in locked:
            try:
                L.Lock = True
            except Exception:
                still.append(g(L, "Name"))
    with contextlib.suppress(Exception):
        d.Regen(1)
    return {"changed": done_n, "failed": failed, "fonts_changed": fonts_n, "styles_failed": bad, "layers_left_unlocked": still}


def _restore(o, x, width):
    if x["face"]:
        o.SetFont(x["face"], x["bold"], x["ital"], 0, 34)
    else:
        o.fontFile = x["file"]
        if x["big"]:
            o.BigFontFile = x["big"]
    if width:
        o.Width = width
