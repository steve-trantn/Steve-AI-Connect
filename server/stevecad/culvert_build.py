"""MCP tools that build culverts from the type library and a placement table: culvert_types, culvert_batch.

A standard culvert costs one table row instead of a long script: the model only fills the row (type, position,
length, slope); the geometry comes from culvert_plan (tested without CAD) and is run here in one undo step."""
from __future__ import annotations

import re
import time

from . import culvert_plan as cp
from . import ifc, solids
from .drawing import UserError, by_handle, g
from .tools import editing, tool


@tool("read")
def culvert_types(filter: str = "", detail: str = "") -> dict:
    """List the culvert types of the library (id | name). filter: text to search (e.g. "tròn", "HOP-TC", "2x").
    detail = one type id: every number of that type (mm, degrees) under the column name that changes it in
    culvert_batch (body numbers such as wall_t; end numbers such as hw_h or wing_len change both ends,
    up_<name> / down_<name> one end; cradle_<name> the precast cradle; mh_<name> the manholes).
    Library sizes are sample values. When the culvert is built FROM A DRAWING, every one of these numbers must be
    read from the drawing and passed as a column; a number the drawing does not give is asked from the user."""
    if detail:
        t = cp.find_type(detail)
        body = {k: v for k, v in t.items() if isinstance(v, (int, float)) and not isinstance(v, bool)}
        ends = {k: c[k2] for k, (c, k2) in cp.end_keys(t["up"]).items()}
        style = t["up"].get("style", "headwall")
        out = {"ok": True, "id": t["id"], "name": t["name"], "kind": t["kind"], "end_style": style,
               "body": body, "end": ends, "rebar": t.get("rebar"),
               "rebar_columns": "hoop_d, hoop_s, long_d, long_s, cover (mm); rebar=0 tắt, rebar=1 bật"}
        if t.get("cradle"):
            out["cradle"] = {"cradle_" + k: c[k2] for k, (c, k2) in cp.end_keys(t["cradle"]).items()}
        if t.get("manhole"):
            out["manhole"] = {"mh_" + k: c[k2] for k, (c, k2) in cp.end_keys(t["manhole"]).items()}
            out["manhole_note"] = "cột manholes = tâm các hố thu dọc trục (mm từ mặt ngoài tường đầu thượng lưu), cách nhau bằng |"
        return out
    lines = cp.summary(filter)
    return {"ok": True, "count": len(lines), "types": lines,
            "columns": "name;type;X;Y;Z;az;L;slope[;rebar][;<cột ghi đè>]  (mm, độ). Xem cột ghi đè: culvert_types(detail=<id>)"}


def _layer(name: str) -> str:
    return re.sub(r'[<>/\\":;?*|=`,]', "_", name)[:60] or "CONG"


def _run(p: dict, d) -> tuple[list[str], dict]:
    """Run one plan in the drawing -> (handles that still exist, handles per step id)."""
    by_step: dict[int, list[str]] = {}
    made: list[str] = []
    ms = d.ModelSpace
    n0 = ms.Count
    props = {"structure": p["name"], "type": p["type_name"]}
    for s in p["steps"]:
        if s["op"] == "extrude":
            kw = dict(view=s["view"], origin=s["origin"], loops=s["loops"], name=s["part"], color=s["color"],
                      material=s["material"], props=props, layer=_layer(p["name"]), azimuth_deg=s["azimuth_deg"])
            if s["slope_pct"]:
                kw["slope_pct"] = s["slope_pct"]
            if s["pieces"]:
                kw["pieces"] = s["pieces"]
            else:
                kw.update(extrude_from=s["from"], extrude_to=s["to"])
            r = solids.solid_extrude.__wrapped__(**kw)
            hs = [x["handle"] for x in r["solids"]]
            by_step[s["id"]] = hs
            made += hs
            if s["number"]:
                ifc.tag_solids.__wrapped__(rows=[{"handle": h, "part": "Đốt cống %02d" % (i + 1),
                                                  "name": "%s %02d" % (s["number"], i + 1)} for i, h in enumerate(hs)])
        elif s["op"] == "slice":
            import math as _m
            a = _m.radians(s["azimuth_deg"]); ca, sa = _m.cos(a), _m.sin(a)
            ox, oy, oz = s["origin"]
            (ps, py, pz), (ns, ny, nz) = s["point"], s["normal"]
            solids.solid_slice.__wrapped__(handles=[by_step[s["target"]][0]], point=[ox + ps * ca - py * sa, oy + ps * sa + py * ca, oz + pz],
                                           normal=[ns * ca - ny * sa, ns * sa + ny * ca, nz], keep="back")
        else:
            target = by_step[s["target"]][0]
            others = [h for o in s["others"] for h in by_step[o]]
            solids.solid_boolean.__wrapped__(operation=s["op"], target=target, others=others)
            made = [h for h in made if h not in others]
    for s in p["steps"]:                                   # temporary solids that a boolean left behind
        if s.get("tmp"):
            for h in by_step.get(s["id"], []):
                try:
                    by_handle(d, h).Delete()
                except Exception:
                    pass
                made = [x for x in made if x != h]
    made = []                                              # what really exists now (a slice can replace a solid by a new one)
    for i in range(n0, ms.Count):
        e = ms.Item(i)
        if g(e, "ObjectName") == "AcDb3dSolid":
            made.append(e.Handle)
    # clipping can leave an approximate duplicate of a part: keep the largest one of each part name
    if made:
        info = {x["handle"]: x for x in ifc.solid_info.__wrapped__(handles=made, limit=5000)["items"]}
        best: dict[str, float] = {}
        for h in made:
            x = info.get(h)
            if x and not x.get("approximate"):
                best[x["part"]] = max(best.get(x["part"], 0.0), x["volume"])
        for h in list(made):
            x = info.get(h)
            if x and (x["part"] == "tmp" or (x.get("approximate") and x["volume"] < best.get(x["part"], 0.0))):
                try:
                    by_handle(d, h).Delete()
                    made.remove(h)
                except Exception:
                    pass
    return made, by_step


def _volume(d, handles: list[str]) -> float:
    v = 0.0
    for h in handles:
        try:
            v += float(g(by_handle(d, h), "Volume", 0.0) or 0.0)
        except Exception:
            pass
    return v / 1e9


@tool("write")
def culvert_batch(rows: str | list[dict], export_ifc_path: str = "") -> dict:
    """Build several culverts at once from the library (see culvert_types): barrel in units, bedding and footing,
    two headwalls with openings, splayed wing walls, apron and cut-off wall; cast-in-place boxes and slabs also get
    3D reinforcement (hoops + longitudinal bars) with a steel weight. One undo step for the whole batch.
    rows = CSV text, header first, one culvert per line, delimiter ; or , or tab:
      name;type;X;Y;Z;az;L;slope        e.g.  C1;TRON-D1250;252000;36000;0;0;12000;0
    X,Y,Z = point of the inner invert on the outer face of the upstream headwall (mm); az = direction of the axis in
    plan (degrees, CCW from +X); L = length between the outer faces of the two headwalls (mm); slope in %.
    Optional columns: rebar (0 = off, 1 = on), hoop_d / hoop_s / long_d / long_s / cover (bar sizes, mm), and any
    number of the type to change for that culvert (names from culvert_types(detail=<id>), e.g. wall_t, hw_h, wing_len;
    up_<name> / down_<name> for one end only; cradle_<name>; mh_<name>), manholes = centres of manholes along the axis
    (mm, separated by |; the barrel unit at each centre is left out and the cradle stops there).
    Built from a drawing: pass every number read from the drawing (none left at the library sample); the result lists
    under "used" every number each culvert was built with, to check against the drawing.
    Reinforcement is an illustrative rule, not the project's bar schedule.
    Each culvert takes 15-100 s: send 1-2 culverts per call so the call ends before the client's time limit.
    export_ifc_path: also write one IFC file with the solids of this batch."""
    t0 = time.time()
    plans, errors = [], []
    for r in cp.parse_rows(rows):                       # check every row first: nothing is drawn when a row is wrong
        try:
            plans.append(cp.plan(cp.find_type(r.get("type", "")), r))
        except cp.PlanError as e:
            errors.append(str(e))
    if errors:
        raise UserError("Chưa dựng gì. " + " ".join(errors))
    if export_ifc_path:
        ifc.check_new(export_ifc_path)                  # before minutes of building, not after
    lines, all_h = [], []
    with editing() as d:
        try:                                            # ZWCAD booleans fail on a drawing that is not the active tab
            if d.Application.ActiveDocument.FullName != d.FullName:
                d.Activate()
                lines.append("(đã chuyển sang tab %s để dựng)" % d.Name)
        except Exception:
            pass
        for p in plans:
            t1 = time.time()
            made: list[str] = []
            try:
                made, _ = _run(p, d)
            except Exception as e:                      # undo the partial culvert, keep the others
                for h in made:
                    try:
                        by_handle(d, h).Delete()
                    except Exception:
                        pass
                lines.append("%s | LỖI: %s" % (p["name"], str(e)[:120]))
                continue
            all_h += made
            lines.append("%s | %s | %d khối | %.1f m3 | thép %.0f kg | %.0fs" % (p["name"], p["type"], len(made), _volume(d, made), p["kg"], time.time() - t1))
            for row in p["rebar"]:
                lines.append("   %s: %d thanh, %.1f m, %.1f kg" % row)
    out = {"ok": True, "summary": "\n".join(lines),
           "used": {p["name"]: dict(p["used"], L=p["L"], manholes=p["manholes"]) for p in plans}}
    if export_ifc_path and all_h:
        e = ifc.export_ifc.__wrapped__(path=export_ifc_path, schema="IFC4X3", handles=all_h, units="mm", detail="solid")
        out["ifc"] = "%d cấu kiện, %d chính xác, %d hộp bao" % (e["elements"], e["exact"], len(e["bounding_box_only"]))
    out["seconds"] = round(time.time() - t0)
    return out
