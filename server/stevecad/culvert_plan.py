"""Culvert build plan: type library + one placement row -> the list of 3D steps that build the culvert.

Pure Python (no CAD, no COM), so it can be tested on its own. culvert_build.py runs the steps in the drawing.

Local frame of every culvert (millimetres): s along the axis from the OUTER face of the upstream headwall, y across
the axis (left positive), z up from the inner invert. Both ends are built in their own frame with s pointing into the
culvert, so the downstream end is the upstream end turned by 180 degrees.

Every number marked ASSUMED is a design assumption of this module, not a value read from a drawing or a standard."""
from __future__ import annotations

import copy
import csv
import difflib
import io
import json
import math
import os

LIB_PATH = os.path.join(os.path.dirname(__file__), "culvert_types.json")
STEEL_KG_M3 = 7850.0
KINDS = ("round", "box_precast", "box_cast", "slab")
BASE_COLS = ("name", "type", "x", "y", "z", "az", "l", "slope", "rebar", "hoop_d", "hoop_s", "long_d", "long_s", "cover", "manholes")
BT, BT_LEAN, SAND, BTCT, STEEL = "Bê tông M150", "Bê tông M100", "Cát", "Bê tông cốt thép", "Thép CB400-V"
_LIB: dict | None = None


class PlanError(ValueError):
    """User-facing (Vietnamese) message."""


# ------------------------------------------------------------------ library
def library() -> dict:
    global _LIB
    if _LIB is None:
        with open(LIB_PATH, encoding="utf-8") as f:
            data = json.load(f)
        _LIB = {t["id"].upper(): t for t in data["types"]}
    return _LIB


def find_type(tid: str) -> dict:
    lib = library()
    k = (tid or "").strip().upper()
    if k in lib:
        return lib[k]
    near = difflib.get_close_matches(k, list(lib), n=3, cutoff=0.4)
    raise PlanError("Không có loại cống '%s'.%s" % (tid, (" Gần giống: " + ", ".join(near) + ".") if near else " Gọi culvert_types để xem danh sách."))


def summary(filter_text: str = "") -> list[str]:
    f = (filter_text or "").lower()
    out = []
    for t in library().values():
        line = "%s | %s" % (t["id"], t["name"])
        if f in line.lower():
            out.append(line)
    return out


# ------------------------------------------------------------------ input rows
def _truthy(v) -> bool | None:
    if v is None or str(v).strip() == "":
        return None
    return str(v).strip().lower() in ("1", "true", "yes", "y", "co", "có", "x")


def parse_rows(rows) -> list[dict]:
    """CSV text (delimiter ; , or tab; header line first) or a list of dicts -> list of dicts with lower-case keys."""
    if isinstance(rows, str):
        text = rows.strip()
        if not text:
            raise PlanError("Bảng đặt cống trống.")
        head = text.splitlines()[0]
        dl = ";" if ";" in head else ("\t" if "\t" in head else ",")
        rows = list(csv.DictReader(io.StringIO(text), delimiter=dl))
    out = []
    for r in rows:
        d = {str(k).strip().lower(): (str(v).strip() if v is not None else "") for k, v in r.items() if k is not None}
        if any(d.values()):
            out.append(d)
    if not out:
        raise PlanError("Bảng đặt cống không có dòng nào.")
    return out


def _num(d: dict, key: str, default=None, need=False) -> float:
    v = d.get(key, "")
    if v == "":
        if need:
            raise PlanError("Dòng '%s': thiếu cột %s." % (d.get("name", "?"), key.upper()))
        return default
    try:
        return float(v.replace(",", "."))
    except ValueError:
        raise PlanError("Dòng '%s': cột %s = '%s' không phải số." % (d.get("name", "?"), key.upper(), v))


def end_keys(e: dict) -> dict:
    """name -> (container, key) for every plain number of an end: foot_half, hw_h, wing_h, outer_t, apron_depth..."""
    out = {}
    for k, v in e.items():
        if isinstance(v, dict):
            for k2, v2 in v.items():
                if isinstance(v2, (int, float)):
                    out[k + "_" + k2] = (v, k2)
        elif isinstance(v, (int, float)):
            out[k] = (e, k)
    return out


def with_overrides(tp: dict, row: dict) -> dict:
    """Extra columns of the row override numbers of the type: wall_t=250; hw_h=1500 (both ends); up_hw_h / down_hw_h;
    wing_s_far, outer_t, apron_depth... (see culvert_types for the names)."""
    tp = copy.deepcopy(tp)
    ku, kd = end_keys(tp["up"]), end_keys(tp["down"])
    km = end_keys(tp["manhole"]) if tp.get("manhole") else {}
    kc = end_keys(tp["cradle"]) if tp.get("cradle") else {}
    for k, v in row.items():
        if k in BASE_COLS or v == "":
            continue
        x = _num(row, k)
        if k in tp and isinstance(tp[k], (int, float)) and not isinstance(tp[k], bool):
            tp[k] = x
        elif k.startswith("mh_") and k[3:] in km:
            km[k[3:]][0][km[k[3:]][1]] = x
        elif k.startswith("cradle_") and k[7:] in kc:
            kc[k[7:]][0][kc[k[7:]][1]] = x
        elif k in ku:
            ku[k][0][ku[k][1]] = kd[k][0][kd[k][1]] = x
        elif k.startswith("up_") and k[3:] in ku:
            ku[k[3:]][0][ku[k[3:]][1]] = x
        elif k.startswith("down_") and k[5:] in kd:
            kd[k[5:]][0][kd[k[5:]][1]] = x
        else:
            raise PlanError("Dòng '%s': cột '%s' không phải thông số của loại cống." % (row.get("name", "?"), k))
    return tp


# ------------------------------------------------------------------ plan
class _Rec:
    def __init__(self):
        self.steps: list[dict] = []

    def extrude(self, view, loops, a, b, part, color, mat, origin, azim, slope=0.0, pieces=None, tmp=False, number=None):
        s = {"op": "extrude", "id": len(self.steps), "view": view, "loops": loops, "from": a, "to": b, "pieces": pieces,
             "part": part, "color": color, "material": mat, "origin": origin, "azimuth_deg": azim, "slope_pct": slope,
             "tmp": tmp, "number": number}
        self.steps.append(s)
        return s["id"]

    def slice(self, target, point, normal, org, azim):
        self.steps.append({"op": "slice", "id": len(self.steps), "target": target, "point": point, "normal": normal, "origin": org, "azimuth_deg": azim})

    def boolean(self, op, target, others):
        self.steps.append({"op": op, "id": len(self.steps), "target": target, "others": list(others)})


def _poly(pts):
    return {"points": [[float(x), float(y)] for x, y in pts]}


def _rect(x1, y1, x2, y2):
    return _poly([(x1, y1), (x2, y1), (x2, y2), (x1, y2)])


def section_of(tp: dict) -> dict:
    """Cross-section of the barrel: outer loops, inner loops (voids), width W, depth below the invert yb, top yt."""
    kind, cells = tp["kind"], int(tp["cells"])
    wall, span, rise = tp["wall_t"], tp["clear_w"], tp["clear_h"]
    if kind == "round":
        ri = span / 2
        ro = ri + wall
        pitch = 2 * ro + tp["cell_gap"]
        xs = [(k - (cells - 1) / 2.0) * pitch for k in range(cells)]
        return {"outer": [{"circle": [x, ri, ro]} for x in xs], "inner": [{"circle": [x, ri, ri]} for x in xs],
                "W": (cells - 1) * pitch + 2 * ro, "yb": wall, "yt": span + wall, "xs": xs, "ri": ri, "ro": ro}
    roof = tp["roof_t"] or wall
    floor = tp["floor_t"] or wall
    W = cells * span + (cells + 1) * wall
    xs = [-W / 2 + wall + span / 2 + k * (span + wall) for k in range(cells)]
    h = tp["haunch"]

    def cell(x):
        a, b = x - span / 2, x + span / 2
        if h <= 0:
            return _rect(a, 0, b, rise)
        return _poly([(a + h, 0), (b - h, 0), (b, h), (b, rise - h), (b - h, rise), (a + h, rise), (a, rise - h), (a, h)])
    return {"outer": [_rect(-W / 2, -floor, W / 2, rise + roof)], "inner": [cell(x) for x in xs], "W": W, "yb": floor,
            "yt": rise + roof, "xs": xs, "ri": None, "ro": None}


def barrel_pieces(tp: dict, s0: float, s1: float) -> list[list[float]]:
    seg, gap = tp["unit_len"], tp["joint_gap"]
    if tp["kind"] in ("box_cast", "slab"):            # cast in place: equal pours, no tiny closure pour
        n = max(1, int(math.ceil((s1 - s0 + gap) / (seg + gap))))
        ln = ((s1 - s0) - (n - 1) * gap) / n
        return [[s0 + i * (ln + gap), s0 + i * (ln + gap) + ln] for i in range(n)]
    n = int(math.ceil((s1 - s0 + gap) / (seg + gap) - 1e-9))   # precast: fixed length, last unit trimmed to the end
    return [[s0 + i * (seg + gap), min(s0 + i * (seg + gap) + seg, s1)] for i in range(n)]


def _ring_bars(rect, spacing):
    """Points spaced <= spacing along the perimeter of rect (x1,y1,x2,y2), corners included."""
    a, b, c, d = rect
    pts = []
    for (xa, ya, xb, yb) in ((a, b, c, b), (c, b, c, d), (c, d, a, d), (a, d, a, b)):
        n = max(1, int(math.ceil(math.hypot(xb - xa, yb - ya) / spacing)))
        pts += [(xa + (xb - xa) * j / n, ya + (yb - ya) * j / n) for j in range(n)]
    return pts


def _end_flare(R, tp, e, sec, tag, org, a_end):
    """Flared head of a box culvert: apron slab that widens away from the barrel (side slope k), two wing walls along
    its edges whose top rises from wing_far to the top of the barrel, lot concrete under the slab. Outward is negative s."""
    W, yb, yt = sec["W"], sec["yb"], sec["yt"]
    k, Ls, Lc, tw, st = e["flare_k"], e["flare_len"], e["straight_len"], e["wing_t"], e["slab_t"]
    sfar = -(Ls + Lc)
    wf = W / 2 + k * Ls
    ex = lambda view, pts, a, b, part, color, mat, tmp=False: R.extrude(view, [_poly(pts)], a, b, part, color, mat, org, a_end, tmp=tmp)
    out = [(sfar, -wf), (sfar, wf), (-Lc, W / 2), (0, W / 2), (0, -W / 2), (-Lc, -W / 2)]
    z0 = -yb
    ex("plan", out, z0, z0 + st, "Sân cống " + tag, 5, BTCT)
    if e["lot_t"] > 0:
        ex("plan", out, z0 - e["lot_t"], z0, "Lót sân cống %s BT M100" % tag, 8, BT_LEAN)
    yi = -W / 2 + tw                                   # inner face of the straight part
    inner_far = -wf + tw * math.sqrt(1 + k * k)
    s_meet = sfar + (yi - inner_far) / k
    ztop_far = z0 + e["wing_far"]
    for sg, side in ((1, "trái"), (-1, "phải")):
        Y = lambda pts: [(s_, sg * y) for s_, y in pts]
        w1 = ex("plan", Y([(sfar, -wf), (sfar, inner_far), (s_meet, yi), (-Lc, yi), (-Lc, -W / 2)]), z0 + st, yt, "Tường cánh %s %s" % (side, tag), 6, BTCT)
        cut = ex("elevation", [(sfar, z0), (0, z0), (0, yt), (-Lc, yt), (sfar, ztop_far)], -wf - 500, wf + 500, "tmp", 6, BTCT, tmp=True)
        R.boolean("intersect", w1, [cut])
        ex("plan", Y([(-Lc, -W / 2), (-Lc, yi), (0, yi), (0, -W / 2)]), z0 + st, yt, "Tường cánh %s %s (đoạn thẳng)" % (side, tag), 6, BTCT)


def _end_wing(R, tp, e, sec, tag, org, a_end):
    """Small pipe-culvert head: thin headwall with the pipe opening, two splayed wing walls (sloping top), apron that
    splays with the wings, cut-off wall at the far end, lot concrete under apron and cut-off. Outward is negative s.
    z values in e are measured from the top of the apron (slab_top_z is that level in the culvert frame)."""
    ht, half = e["head_t"], e["head_half"]
    z0 = e["slab_top_z"]
    ex = lambda view, pts, a, b, part, color, mat, tmp=False: R.extrude(view, [_poly(pts)], a, b, part, color, mat, org, a_end, tmp=tmp)
    ta = math.tan(math.radians(e["splay_deg"]))
    ca = math.cos(math.radians(e["splay_deg"]))
    in0, tw, xi, ln = e["wing_in"], e["wing_t"], e["splay_from"], e["len"]
    out0 = in0 + e["wing_out_extra"]
    y_in = lambda x: in0 + max(0.0, x - xi) * ta                  # x = distance outward from the outer face of the headwall
    y_out = lambda x: max(out0, y_in(x) + tw / ca)
    xo = xi - (tw / ca - e["wing_out_extra"]) / ta if ta > 0 else xi   # where the outer face starts to splay
    # headwall (s from 0 to ht): rectangle minus the pipe opening
    wall = ex("elevation", [(0, z0 - e["apron_t"]), (ht, z0 - e["apron_t"]), (ht, z0 + e["head_top"]), (0, z0 + e["head_top"])], -half, half, "Tường đầu " + tag, 1, BT)
    hole = R.extrude("section", sec["outer"], -10, ht + 10, "tmp", 1, BT, org, a_end, tmp=True)
    R.boolean("subtract", wall, [hole])
    # apron
    xs = sorted({0.0, xo, ln})
    ap = [(0.0, -half)] + [(-x, -y_out(x)) for x in xs if x > 0] + [(-x, y_out(x)) for x in reversed(xs) if x > 0] + [(0.0, half)]
    ex("plan", ap, z0 - e["apron_t"], z0, "Sân cống " + tag, 5, BTCT)
    # cut-off wall at the far end
    cl, cd = e["cutoff_len"], e["cutoff_depth"]
    cf = [(-(ln - cl), -y_out(ln - cl)), (-ln, -y_out(ln)), (-ln, y_out(ln)), (-(ln - cl), y_out(ln - cl))]
    ex("plan", cf, z0 - e["apron_t"] - cd, z0 - e["apron_t"], "Tường chống xói " + tag, 150, BT)
    lt, lm = e["lot_t"], e["lot_margin"]
    if lt > 0:
        lp = [(ht, -(half + lm))] + [(-x, -(y_out(x) + lm)) for x in xs if x > 0 and x <= ln - cl] + [(-(ln - cl), -(y_out(ln - cl) + lm)), (-(ln - cl), y_out(ln - cl) + lm)] \
            + [(-x, y_out(x) + lm) for x in reversed(xs) if 0 < x <= ln - cl] + [(ht, half + lm)]
        ex("plan", lp, z0 - e["apron_t"] - lt, z0 - e["apron_t"], "Lót sân cống %s BT M150" % tag, 8, BT_LEAN)
        cb = [(-(ln - cl), -(y_out(ln - cl) + lm)), (-(ln + cl), -(y_out(ln) + lm + cl * ta)), (-(ln + cl), y_out(ln) + lm + cl * ta), (-(ln - cl), y_out(ln - cl) + lm)]
        ex("plan", cb, z0 - e["apron_t"] - cd - lt, z0 - e["apron_t"] - cd, "Lót chân chống xói %s BT M150" % tag, 8, BT_LEAN)
    # wing walls: plan strips with the top sloping down from wing_near_z to wing_far_z
    xcut = sorted({0.0, xo, xi, e["wing_flat"], ln})
    for sg, side in ((1, "trái"), (-1, "phải")):
        A = ex("plan", [(0.0, sg * in0)] + [(-x, sg * y_in(x)) for x in xcut if x > 0] + [(-x, sg * y_out(x)) for x in reversed(xcut) if x > 0] + [(0.0, sg * out0)],
               z0, z0 + e["wing_near_z"], "Tường cánh %s %s" % (side, tag), 6, BTCT)
        cut = ex("elevation", [(0.0, z0 - 10), (-ln, z0 - 10), (-ln, z0 + e["wing_far_z"]), (-e["wing_flat"], z0 + e["wing_near_z"]), (0.0, z0 + e["wing_near_z"])],
                 -3 * half - ln, 3 * half + ln, "tmp", 6, BT, tmp=True)
        R.boolean("intersect", A, [cut])


def _end(R, tp, e, sec, tag, org, a_end):
    if e.get("style") == "wing":
        return _end_wing(R, tp, e, sec, tag, org, a_end)
    if e.get("style") == "flare":
        return _end_flare(R, tp, e, sec, tag, org, a_end)
    """One end of the culvert: footing + headwall (tapered, with cap and opening), two wing walls with neck and toe,
    apron between the wings with its cut-off, outer apron with its toe. Frame: s outward is negative."""
    ex = lambda view, pts, a, b, part, color, mat, tmp=False: R.extrude(view, [_poly(pts)], a, b, part, color, mat, org, a_end, tmp=tmp)
    LOT_T, CAT_T = e["lot_t"], e["cat_t"]

    def under(pts, z, label):
        ex("plan", pts, z - LOT_T, z, "Lót %s %s BT M100" % (label, tag), 8, BT_LEAN)
        ex("plan", pts, z - LOT_T - CAT_T, z - LOT_T, "Cát đệm %s %s" % (label, tag), 2, SAND)
    fs0, fs1 = e["foot_s"]
    fh, fz, nt = e["foot_half"], e["foot_z"], e["foot_notch"]
    ex("elevation", [(fs0, fz), (fs1, fz), (fs1, -nt), (0, -nt), (0, 0), (fs0, 0)], -fh, fh, "Móng tường đầu " + tag, 30, BT)
    under([(fs0, -fh), (fs1, -fh), (fs1, fh), (fs0, fh)], fz, "móng tường đầu")
    hh, (ts0, ts1), hhalf = e["hw_h"], e["hw_top_s"], e["hw_half"]
    wall = ex("elevation", [(0, -nt), (fs1, -nt), (fs1, 0), (ts0, 0), (ts1, hh), (0, hh)], -hhalf, hhalf, "Tường đầu " + tag, 1, BT)
    tq = R.extrude("section", [_poly([(-hhalf, -nt), (hhalf, -nt), (hhalf, 0), (e["hw_top_half"], hh), (-e["hw_top_half"], hh), (-hhalf, 0)])],
                   0, fs1, "tmp", 1, BT, org, a_end, tmp=True)
    R.boolean("intersect", wall, [tq])
    cp = e["cap"]
    cap = ex("elevation", [(cp["s"][0], cp["z"][0]), (cp["s"][1], cp["z"][0]), (cp["top_s"], cp["z"][1]), (cp["s"][0], cp["z"][1])], -cp["half"], cp["half"], "tmp", 1, BT, tmp=True)
    R.boolean("union", wall, [cap])
    hole = R.extrude("section", sec["outer"], e["hole_ext"][0], e["hole_ext"][1], "tmp", 1, BT, org, a_end, tmp=True)
    R.boolean("subtract", wall, [hole])
    W = e["wing"]
    sf, sn = W["s_far"], W["s_near"]
    for sg, side in ((1, "trái"), (-1, "phải")):
        Y = lambda pts: [(s, sg * y) for s, y in pts]
        A = ex("plan", Y([(sf, W["in_far"]), (sn, W["in_near"]), (sn, W["out_near"]), (sf, W["out_far"])]), 0, W["h"], "Tường cánh %s %s" % (side, tag), 6, BT)
        cut = ex("elevation", [(sf, 0), (sn, 0), (sn, W["top_near_z"]), (sf, W["top_far_z"])], -2000, 2000, "tmp", 6, BT, tmp=True)
        R.boolean("intersect", A, [cut])
        R.slice(A, [sf, sg * W["out_far"], 0], [W["nx"], sg, W["nz"]], org, a_end)
        B = ex("plan", Y([(sn, W["in_near"]), (0, W["in_near"]), (0, W["cut_y"]), (sn, W["cut_y"])]), 0, W["neck_h"], "tmp", 6, BT, tmp=True)
        R.slice(B, [0, sg * W["cut_y"], 0], [0, sg, W["nz"]], org, a_end)
        R.boolean("union", A, [B])
        fp = Y([(sf, W["in_far"]), (sn, W["in_near"]), (sn, W["foot_in"]), (sf, W["foot_out"])])
        ex("plan", fp, W["foot_z"], 0, "Móng tường cánh %s %s" % (side, tag), 200, BT)
        under(fp, W["foot_z"], "móng tường cánh " + side)
        tp_ = Y([(sf, W["foot_out"]), (W["khay_s"][1], W["khay_y"][0]), (W["khay_s"][1], W["khay_y"][1]), (sf, W["khay_y"][1])])
        ex("plan", tp_, W["foot_z"], 0, "Chân khay taluy %s %s" % (side, tag), 150, BT)
        under(tp_, W["foot_z"], "chân khay taluy " + side)
    AP = e["apron"]
    kz = AP["khay_s"]
    w = lambda s_: W["in_far"] - (s_ - sf) * ((W["in_far"] - W["in_near"]) / (sn - sf))
    ex("plan", [(sf, -W["in_far"]), (sn, -W["in_near"]), (sn, W["in_near"]), (sf, W["in_far"])], -AP["depth"], 0, "Sân cống giữa tường cánh " + tag, 5, BT)
    tk = [(sf, -W["in_far"]), (kz, -w(kz)), (kz, w(kz)), (sf, W["in_far"])]
    ex("plan", tk, AP["khay_z"], -AP["depth"], "Chân khay sân cống " + tag, 150, BT)
    under(tk, AP["khay_z"], "chân khay sân cống")
    under([(kz, -w(kz)), (sn, -W["in_near"]), (sn, W["in_near"]), (kz, w(kz))], -AP["depth"], "sân cống")
    OU = e["outer"]
    oh, (o0, o1) = OU["half"], OU["s"]
    rr = lambda a, b: [(a, -oh), (b, -oh), (b, oh), (a, oh)]
    ex("plan", rr(o0, o1), -OU["t"], 0, "Sân gia cố %s BT M150" % tag, 5, BT)
    ex("plan", rr(o0, o0 + OU["khay_w"]), OU["khay_z"], -OU["t"], "Chân khay sân gia cố " + tag, 150, BT)
    under(rr(o0, o0 + OU["khay_w"]), OU["khay_z"], "chân khay sân gia cố")
    under(rr(o0 + OU["khay_w"], o1), -OU["t"], "sân gia cố")


def manhole_positions(row: dict, tp: dict, L: float) -> list[float]:
    """Column manholes = centres of the manholes along the axis (mm from the upstream outer face), separated by | or space."""
    txt = (row.get("manholes") or "").replace(",", " ").replace("|", " ").replace(";", " ").split()
    if not txt:
        return []
    if not tp.get("manhole"):
        raise PlanError("Dòng '%s': loại %s chưa có kích thước hố thu trong thư viện; dựng hố thu theo quy trình thủ công."
                        % (row.get("name", "?"), tp["id"]))
    lo = tp["manhole"]["len_out"]
    out = []
    for t in txt:
        try:
            c = float(t)
        except ValueError:
            raise PlanError("Dòng '%s': vị trí hố thu '%s' không phải số." % (row.get("name", "?"), t))
        if not (lo < c < L - lo):
            raise PlanError("Dòng '%s': hố thu tại %g mm nằm ngoài thân cống (0..%g)." % (row.get("name", "?"), c, L))
        out.append(c)
    return sorted(out)


def _manhole(R, M, sec, c, sg, tag, org, az, zoff):
    """Inspection manhole on the barrel at s = c: bottom slab on lean concrete and sand, walls with the pipe passing
    through and a side window, top slab with an opening, neck and cover. u = distance along the axis from c, measured
    towards the middle of the culvert (sg = +1 when the manhole is in the upstream half)."""
    hi, ho, lo, wi = M["half_in"], M["half_out"], M["len_out"], M["width_in"]
    zb, bt, wt, st = M["z_bot"] + zoff, M["bottom_t"], M["wall_top"] + zoff, M["slab_t"]

    def box(u1, u2, w, z1, z2, part, color, mat, tmp=False):
        a, b = sorted([c + sg * u1, c + sg * u2])
        return R.extrude("plan", [_rect(a, -w, b, w)], z1, z2, part, color, mat, org, az, tmp=tmp)

    def cut(t, u1, u2, w, z1, z2):
        R.boolean("subtract", t, [box(u1, u2, w, z1, z2, "tmp", 7, BTCT, tmp=True)])
    box(-lo, lo, ho, zb - bt, zb, "Đáy hố thu " + tag, 140, BTCT)
    m = M["lot_margin"]
    box(-lo - m, lo + m, ho + m, zb - bt - M["lot_t"], zb - bt, "Lót đáy hố thu %s BT M100" % tag, 8, BT_LEAN)
    box(-lo - m, lo + m, ho + m, zb - bt - M["lot_t"] - M["cat_t"], zb - bt - M["lot_t"], "Cát đệm hố thu " + tag, 2, SAND)
    wl = box(-lo, lo, ho, zb, wt, "Thành hố thu " + tag, 140, BTCT)
    cut(wl, -hi, hi, wi, zb, wt)
    pipe = R.extrude("section", sec["outer"], c - lo - 100, c + lo + 100, "tmp", 7, BTCT, org, az, tmp=True)
    R.boolean("subtract", wl, [pipe])
    so = M["side_open"]
    if so["half"] > 0:
        cut(wl, so["u0"], so["u1"], so["half"], so["z0"] + zoff, so["z1"] + zoff)
    op = M["open"]
    ts = box(-lo, lo, ho, wt, wt + st, "Bản đỉnh hố thu " + tag, 141, BTCT)
    cut(ts, op["u0"], op["u1"], op["half"], wt, wt + st)
    nk, cv = M["neck"], M["cover"]
    ztop = nk["z_top"] + zoff
    nb = box(nk["u0"], nk["u1"], nk["half"], wt + st, ztop, "Cổ hố thu " + tag, 142, BTCT)
    cut(nb, op["u0"], op["u1"], op["half"], wt + st, ztop)
    cut(nb, cv["u0"], cv["u1"], cv["half"], ztop - cv["t"], ztop)
    box(cv["u0"], cv["u1"], cv["half"], ztop - cv["t"], ztop, "Tấm đan hố thu " + tag, 7, BTCT)


def numbers_used(tp: dict) -> dict:
    """Every number the culvert was built with, under the column name that changes it (for checking against the drawing)."""
    out = {k: v for k, v in tp.items() if isinstance(v, (int, float)) and not isinstance(v, bool)}
    for key, pre in (("cradle", "cradle_"), ("manhole", "mh_")):
        if tp.get(key):
            out.update({pre + k: c[k2] for k, (c, k2) in end_keys(tp[key]).items()})
    for key in ("up", "down"):
        out.update({key + "_" + k: c[k2] for k, (c, k2) in end_keys(tp[key]).items()})
    return out


def plan(tp: dict, row: dict) -> dict:
    name = row.get("name") or "CONG"
    X0, Y0 = _num(row, "x", need=True), _num(row, "y", need=True)
    Z0 = _num(row, "z", 0.0)
    az, L, slope = _num(row, "az", 0.0), _num(row, "l", need=True), _num(row, "slope", 0.0)
    tp = with_overrides(tp, row)
    sec = section_of(tp)
    W, yb, yt = sec["W"], sec["yb"], sec["yt"]
    hT = tp["up"].get("hw_top_s", [tp["up"].get("head_t", 0.0)])[0]
    s0, s1 = hT, L - tp["down"].get("hw_top_s", [tp["down"].get("head_t", 0.0)])[0]       # between the headwalls (reinforcement, footing)
    if tp["kind"] not in KINDS:
        raise PlanError("Loại '%s' chưa hỗ trợ." % tp["kind"])
    if s1 - s0 < 500:
        raise PlanError("Dòng '%s': L = %g mm quá ngắn (cần lớn hơn hai bề dày tường đầu + 500 mm)." % (name, L))
    R = _Rec()
    frame = [X0, Y0, Z0]
    # ---- barrel
    mhs = manhole_positions(row, tp, L)
    pieces = [p for p in barrel_pieces(tp, 0.0, L) if not any(p[0] <= c <= p[1] for c in mhs)]   # the unit at a manhole is left out
    nm =("Đốt cống D%d" % round(tp["clear_w"])) if tp["kind"] == "round" else ("Đốt cống hộp %dx%d" % (round(tp["clear_w"]), round(tp["clear_h"])))
    R.extrude("section", sec["outer"] + sec["inner"], 0, 0, nm, 4, BTCT, frame, az, slope, pieces=pieces, number=nm)
    cr = tp.get("cradle")
    if cr:                                              # precast cradle: shaped concrete + M100 + sand, between the end footings
        rng, a = [], cr["first"]
        for c in mhs:                                   # the cradle stops at each manhole
            g = tp["manhole"]["len_out"]
            rng.append([a, c - g])
            a = c + g
        rng.append([a, L - cr["first"]])
        R.extrude("section", [{"points": cr["profile"], "bulges": cr["bulges"]}], 0, 0, "Móng cống lắp ghép", 3, "Bê tông", frame, az, slope, pieces=rng)
        hw = cr["half"]
        R.extrude("section", [_rect(-hw, cr["lot_z"][0], hw, cr["lot_z"][1])], 0, 0, "Lót móng cống BT đệm M100", 8, BT_LEAN, frame, az, slope, pieces=rng)
        R.extrude("section", [_rect(-hw, cr["cat_z"][0], hw, cr["cat_z"][1])], 0, 0, "Cát phủ đầu cọc móng cống", 2, SAND, frame, az, slope, pieces=rng)
    else:
        fx = W / 2 + tp["base_ext"]
        zb = -yb
        if tp["base_t"] > 0:
            R.extrude("section", [_rect(-fx, zb - tp["base_t"], fx, zb)], 0, 0, "Móng thân cống", 3, BT, frame, az, slope, pieces=[[s0, s1]])
            zb -= tp["base_t"]
        lx = fx + tp["layer_ext"]
        if tp["lean_t"] > 0:
            R.extrude("section", [_rect(-lx, zb - tp["lean_t"], lx, zb)], 0, 0, "Lót móng thân cống BT M100", 8, BT_LEAN, frame, az, slope, pieces=[[s0, s1]])
            zb -= tp["lean_t"]
        if tp["sand_t"] > 0:
            R.extrude("section", [_rect(-lx, zb - tp["sand_t"], lx, zb)], 0, 0, "Cát đệm thân cống", 2, SAND, frame, az, slope, pieces=[[s0, s1]])
    # ---- the two ends (frame: origin at the outer face, azimuth turned 180 degrees downstream, no slope)
    th = math.atan(slope / 100.0)
    run, rise_z = L * math.cos(th), L * math.sin(th)
    down = [X0 + run * math.cos(math.radians(az)), Y0 + run * math.sin(math.radians(az)), Z0 + rise_z]
    for key, tag, org, a_end in (("up", "thượng lưu", frame, az), ("down", "hạ lưu", down, az + 180.0)):
        _end(R, tp, tp[key], sec, tag, org, a_end)
    for i, c in enumerate(mhs):
        _manhole(R, tp["manhole"], sec, c, 1 if c < L / 2 else -1, "%d" % (i + 1), frame, az, c * slope / 100.0)
    # ---- reinforcement (cast-in-place box / slab): hoops round the section + longitudinal bars
    rows, kg = [], 0.0
    want = _truthy(row.get("rebar"))
    rb = copy.deepcopy(tp.get("rebar"))
    if rb is None and want and tp["kind"] in ("box_cast", "slab", "box_precast"):
        rb = {"hoop": [12, 200], "long": [10, 200], "cover": 50}
    if rb:
        rb["hoop"] = [_num(row, "hoop_d", rb["hoop"][0]), _num(row, "hoop_s", rb["hoop"][1])]
        rb["long"] = [_num(row, "long_d", rb["long"][0]), _num(row, "long_s", rb["long"][1])]
        rb["cover"] = _num(row, "cover", rb["cover"])
    if (want is None and rb) or (want and rb):
        c = float(rb["cover"])
        dh, sh = float(rb["hoop"][0]), float(rb["hoop"][1])
        dl, sl_ = float(rb["long"][0]), float(rb["long"][1])
        span, rise = tp["clear_w"], tp["clear_h"]
        nh = int((s1 - s0 - 2 * c) // sh) + 1
        hp = [[s0 + c + i * sh, s0 + c + i * sh + dh] for i in range(nh)]
        rings = [(-W / 2 + c + dh / 2, -yb + c + dh / 2, W / 2 - c - dh / 2, yt - c - dh / 2)]
        rings += [(x - span / 2 - c - dh / 2, -c - dh / 2, x + span / 2 + c + dh / 2, rise + c + dh / 2) for x in sec["xs"]]
        hoop_len = 0.0
        for (a, b, c2, d) in rings:
            R.extrude("section", [_rect(a - dh / 2, b - dh / 2, c2 + dh / 2, d + dh / 2), _rect(a + dh / 2, b + dh / 2, c2 - dh / 2, d - dh / 2)],
                      0, 0, "Cốt đai Ø%d a%d" % (dh, sh), 30, STEEL, frame, az, slope, pieces=hp)
            hoop_len += 2 * ((c2 - a) + (d - b)) * len(hp)
        bars = []
        for i, (a, b, c2, d) in enumerate(rings):
            off = dh / 2 + dl / 2 if i == 0 else -(dh / 2 + dl / 2)     # outer ring: bars inside; cell rings: bars outside
            bars += _ring_bars((a + off, b + off, c2 - off, d - off), sl_)
        bar_len = (s1 - s0) - 2 * c
        R.extrude("section", [{"circle": [x, y, dl / 2]} for x, y in bars], 0, 0, "Thép dọc Ø%d a%d" % (dl, sl_), 210, STEEL, frame, az, slope,
                  pieces=[[s0 + c, s0 + c + bar_len]])
        kg_h = math.pi * (dh / 1000) ** 2 / 4 * (hoop_len / 1000) * STEEL_KG_M3
        kg_l = math.pi * (dl / 1000) ** 2 / 4 * (bar_len * len(bars) / 1000) * STEEL_KG_M3
        rows = [("Cốt đai Ø%d a%d" % (dh, sh), len(hp) * len(rings), round(hoop_len / 1000, 1), round(kg_h, 1)),
                ("Thép dọc Ø%d a%d" % (dl, sl_), len(bars), round(bar_len * len(bars) / 1000, 1), round(kg_l, 1))]
        kg = kg_h + kg_l
    return {"name": name, "type": tp["id"], "type_name": tp["name"], "steps": R.steps, "rebar": rows, "kg": kg,
            "down_origin": down, "section": {"W": W, "yb": yb, "yt": yt}, "manholes": mhs, "L": L, "used": numbers_used(tp)}
