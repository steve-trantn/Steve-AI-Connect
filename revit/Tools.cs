// Read-only tools. Units on the wire: length mm, area m2, volume m3, angles in degrees.
using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using Autodesk.Revit.DB;
using Autodesk.Revit.UI;
using Autodesk.Revit.UI.Selection;

namespace SteveRevit
{
    using Dict = Dictionary<string, object>;

    static partial class Tools
    {
        const double FtToMm = 304.8, FtToM = 0.3048, Ft2ToM2 = 0.09290304, Ft3ToM3 = 0.0283168466;
        static readonly CultureInfo Inv = CultureInfo.InvariantCulture;

        public static object Run(string tool, Dict a, UIApplication ui)
        {
            switch (tool)
            {
                case "info": return Info(a, ui);
                case "list_documents": return ListDocuments(ui);
                case "list_levels": return ListLevels(a, ui);
                case "list_views": return ListViews(a, ui);
                case "list_categories": return ListCategories(a, ui);
                case "list_elements": return ListElements(a, ui);
                case "get_element": return GetElement(a, ui);
                case "get_selection": return GetSelection(a, ui);
                case "list_types": return ListTypes(a, ui);
                case "list_rooms": return ListRooms(a, ui);
                case "quantities": return Quantities(a, ui);
                case "list_schedules": return ListSchedules(a, ui);
                case "get_schedule": return GetSchedule(a, ui);
                case "list_sheets": return ListSheets(a, ui);
                case "list_links": return ListLinks(a, ui);
                case "list_warnings": return ListWarnings(a, ui);
                case "screenshot": return Screenshot(a, ui);
                case "pick_objects": return PickObjects(a, ui);
                case "pick_points": return PickPoints(a, ui);
                // writing tools: Tools.Write.cs
                case "set_params": return SetParams(a, ui);
                case "create_wall": return CreateWall(a, ui);
                case "create_floor": return CreateFloor(a, ui);
                case "create_level": return CreateLevel(a, ui);
                case "place_family": return PlaceFamily(a, ui);
                case "move": return MoveEl(a, ui);
                case "copy": return CopyEl(a, ui);
                case "rotate": return RotateEl(a, ui);
                case "delete": return DeleteEl(a, ui);
                case "select": return SelectEl(a, ui);
                case "set_view": return SetView(a, ui);
                case "export_ifc": return ExportIfc(a, ui);
                case "save": return SaveDoc(a, ui);
                case "undo": return PostUndo(ui, true);
                case "redo": return PostUndo(ui, false);
                default: throw new UserError("Tool không có trong add-in Revit: " + tool);
            }
        }

        // ---------------------------------------------------------------- argument helpers
        static Dict D(params object[] kv)
        {
            var d = new Dict();
            for (int i = 0; i + 1 < kv.Length; i += 2) d[(string)kv[i]] = kv[i + 1];
            return d;
        }
        static bool Has(Dict a, string k) { return a.ContainsKey(k) && a[k] != null; }
        static string Str(Dict a, string k, string def = null) { return Has(a, k) ? Convert.ToString(a[k], Inv) : def; }
        static double Dbl(Dict a, string k, double def)
        {
            if (!Has(a, k)) return def;
            object v = a[k];
            if (v is double) return (double)v;
            double d;
            if (double.TryParse(Convert.ToString(v, Inv), NumberStyles.Float, Inv, out d)) return d;
            throw new UserError("Tham số '" + k + "' phải là số.");
        }
        static int Int(Dict a, string k, int def) { return (int)Math.Round(Dbl(a, k, def)); }
        static bool Bool(Dict a, string k, bool def)
        {
            if (!Has(a, k)) return def;
            object v = a[k];
            if (v is bool) return (bool)v;
            string s = Convert.ToString(v, Inv).ToLowerInvariant();
            return s == "true" || s == "1" || s == "yes" || s == "có";
        }
        static ElementId Id(long v) { return new ElementId(v); }
        static long IdNum(ElementId id) { return id.Value; }

        static List<ElementId> Ids(Dict a, string k, bool required = true)
        {
            var r = new List<ElementId>();
            if (Has(a, k))
            {
                var l = a[k] as List<object>;
                if (l == null) l = new List<object> { a[k] };
                foreach (object o in l)
                {
                    double d;
                    if (!double.TryParse(Convert.ToString(o, Inv), NumberStyles.Float, Inv, out d))
                        throw new UserError("Mã phần tử không hợp lệ: " + o);
                    r.Add(Id((long)d));
                }
            }
            if (required && r.Count == 0) throw new UserError("Thiếu '" + k + "' (danh sách mã phần tử, lấy từ list_elements / get_selection).");
            return r;
        }

        static XYZ Pt(object o, double defZMm = 0)
        {
            var l = o as List<object>;
            if (l == null || l.Count < 2) throw new UserError("Điểm phải là [x, y] hoặc [x, y, z] (mm).");
            double x = Convert.ToDouble(l[0], Inv), y = Convert.ToDouble(l[1], Inv);
            double z = l.Count > 2 ? Convert.ToDouble(l[2], Inv) : defZMm;
            return new XYZ(x / FtToMm, y / FtToMm, z / FtToMm);
        }
        static List<XYZ> Pts(Dict a, string k, double zMm = 0)
        {
            var l = Has(a, k) ? a[k] as List<object> : null;
            if (l == null || l.Count < 2) throw new UserError("Thiếu '" + k + "': danh sách điểm [[x,y],...] tính bằng mm.");
            return l.Select(o => Pt(o, zMm)).ToList();
        }
        static double R(double v, int n = 2) { return Math.Round(v, n); }
        static List<object> P3(XYZ p) { return new List<object> { R(p.X * FtToMm), R(p.Y * FtToMm), R(p.Z * FtToMm) }; }

        // ---------------------------------------------------------------- document / view helpers
        static Document Doc(Dict a, UIApplication ui)
        {
            string t = Str(a, "document");
            if (t == null)
            {
                if (ui.ActiveUIDocument == null) throw new UserError("Revit chưa mở dự án nào.");
                return ui.ActiveUIDocument.Document;
            }
            foreach (Document d in ui.Application.Documents)
                if (!d.IsLinked && (string.Equals(d.Title, t, StringComparison.OrdinalIgnoreCase) || string.Equals(d.PathName, t, StringComparison.OrdinalIgnoreCase)))
                    return d;
            throw new UserError("Không có tài liệu '" + t + "' đang mở. Xem list_documents.");
        }

        static Element Get(Document d, long id)
        {
            var e = d.GetElement(Id(id));
            if (e == null) throw new UserError("Không có phần tử mã " + id + ".");
            return e;
        }

        static BuiltInCategory Cat(Document d, string name)
        {
            string t = name.Trim();
            foreach (BuiltInCategory b in Enum.GetValues(typeof(BuiltInCategory)))
            {
                string n = b.ToString();
                if (string.Equals(n, t, StringComparison.OrdinalIgnoreCase) || string.Equals(n, "OST_" + t, StringComparison.OrdinalIgnoreCase))
                    return b;
            }
            Category hit = null;
            foreach (Category c in d.Settings.Categories)
            {
                if (string.Equals(c.Name, t, StringComparison.OrdinalIgnoreCase)) { hit = c; break; }
            }
            if (hit == null)
                foreach (Category c in d.Settings.Categories)
                    if (c.Name.IndexOf(t, StringComparison.OrdinalIgnoreCase) >= 0) { hit = c; break; }
            if (hit == null) throw new UserError("Không tìm thấy category '" + name + "'. Xem list_categories.");
            return (BuiltInCategory)IdNum(hit.Id);
        }

        static string LevelName(Document d, Element e)
        {
            ElementId id = e.LevelId;
            if (id != null && id != ElementId.InvalidElementId)
            {
                var l = d.GetElement(id);
                if (l != null) return l.Name;
            }
            foreach (var bip in new[] { BuiltInParameter.FAMILY_LEVEL_PARAM, BuiltInParameter.SCHEDULE_LEVEL_PARAM,
                BuiltInParameter.WALL_BASE_CONSTRAINT, BuiltInParameter.LEVEL_PARAM, BuiltInParameter.ROOM_LEVEL_ID })
            {
                var p = e.get_Parameter(bip);
                if (p != null && p.StorageType == StorageType.ElementId)
                {
                    var l = d.GetElement(p.AsElementId());
                    if (l != null) return l.Name;
                }
            }
            return null;
        }

        static string TypeName(Document d, Element e, out string family)
        {
            family = null;
            ElementId tid = e.GetTypeId();
            if (tid == null || tid == ElementId.InvalidElementId) return null;
            var t = d.GetElement(tid) as ElementType;
            if (t == null) return null;
            family = t.FamilyName;
            return t.Name;
        }

        static Dict Brief(Document d, Element e)
        {
            string fam;
            string tn = TypeName(d, e, out fam);
            var r = D("id", IdNum(e.Id), "category", e.Category != null ? e.Category.Name : null, "name", e.Name);
            if (fam != null) r["family"] = fam;
            if (tn != null) r["type"] = tn;
            string lv = LevelName(d, e);
            if (lv != null) r["level"] = lv;
            return r;
        }

        // ---------------------------------------------------------------- parameters
        static object ParamValue(Document d, Parameter p)
        {
            switch (p.StorageType)
            {
                case StorageType.String: return p.AsString();
                case StorageType.Double:
                    string s = p.AsValueString();
                    return s ?? (object)R(p.AsDouble(), 6);
                case StorageType.Integer:
                    string si = p.AsValueString();
                    return si ?? (object)p.AsInteger();
                case StorageType.ElementId:
                    ElementId id = p.AsElementId();
                    if (id == null || id == ElementId.InvalidElementId) return null;
                    var el = d.GetElement(id);
                    return el != null ? el.Name : (object)IdNum(id);
                default: return null;
            }
        }

        static List<object> ParamList(Document d, Element e)
        {
            var l = new List<object>();
            foreach (Parameter p in e.Parameters)
            {
                if (p == null || p.Definition == null) continue;
                var r = D("name", p.Definition.Name, "value", ParamValue(d, p), "read_only", p.IsReadOnly);
                if (p.StorageType == StorageType.Double) r["raw_internal"] = R(p.AsDouble(), 6);
                l.Add(r);
            }
            return l.OrderBy(x => (string)((Dict)x)["name"], StringComparer.OrdinalIgnoreCase).ToList();
        }

        static string ParamText(Document d, Element e, string name)
        {
            Parameter p = e.LookupParameter(name);
            if (p == null)
            {
                ElementId tid = e.GetTypeId();
                var t = tid != null && tid != ElementId.InvalidElementId ? d.GetElement(tid) : null;
                if (t != null) p = t.LookupParameter(name);
            }
            if (p == null) return null;
            object v = ParamValue(d, p);
            return v == null ? null : Convert.ToString(v, Inv);
        }

        // ---------------------------------------------------------------- info / documents / levels / views
        static object Info(Dict a, UIApplication ui)
        {
            var uid = ui.ActiveUIDocument;
            var r = D("revit", App.Version, "build", ui.Application.VersionBuild,
                "units_on_wire", "chiều dài mm, diện tích m2, thể tích m3, góc độ");
            if (uid == null) { r["document"] = null; r["note"] = "Revit chưa mở dự án."; return r; }
            Document d = Doc(a, ui);
            r["document"] = d.Title;
            r["path"] = d.PathName;
            r["modified"] = d.IsModified;
            r["workshared"] = d.IsWorkshared;
            r["family_document"] = d.IsFamilyDocument;
            var pi = d.ProjectInformation;
            if (pi != null) r["project"] = D("name", pi.Name, "number", pi.Number, "address", pi.Address, "client", pi.ClientName, "status", pi.Status);
            try
            {
                var fo = d.GetUnits().GetFormatOptions(SpecTypeId.Length);
                r["length_display_unit"] = fo.GetUnitTypeId().TypeId;
            }
            catch { }
            var v = uid.ActiveView;
            if (v != null) r["active_view"] = D("id", IdNum(v.Id), "name", v.Name, "type", v.ViewType.ToString());
            r["levels"] = new FilteredElementCollector(d).OfClass(typeof(Level)).GetElementCount();
            r["selected"] = uid.Selection.GetElementIds().Count;
            try { r["ifc_exporter"] = "Document.Export(IFCExportOptions)"; } catch { }
            return r;
        }

        static object ListDocuments(UIApplication ui)
        {
            var l = new List<object>();
            var active = ui.ActiveUIDocument != null ? ui.ActiveUIDocument.Document : null;
            foreach (Document d in ui.Application.Documents)
            {
                if (d.IsLinked) continue;
                l.Add(D("title", d.Title, "path", d.PathName, "active", active != null && d.Equals(active),
                    "modified", d.IsModified, "family", d.IsFamilyDocument));
            }
            return D("documents", l);
        }

        static object ListLevels(Dict a, UIApplication ui)
        {
            Document d = Doc(a, ui);
            var l = new FilteredElementCollector(d).OfClass(typeof(Level)).Cast<Level>().OrderBy(x => x.Elevation)
                .Select(x => (object)D("id", IdNum(x.Id), "name", x.Name, "elevation_mm", R(x.Elevation * FtToMm))).ToList();
            return D("levels", l);
        }

        static object ListViews(Dict a, UIApplication ui)
        {
            Document d = Doc(a, ui);
            string kind = Str(a, "view_type");
            bool tpl = Bool(a, "templates", false);
            var l = new List<object>();
            foreach (View v in new FilteredElementCollector(d).OfClass(typeof(View)).Cast<View>())
            {
                if (v.IsTemplate != tpl) continue;
                if (v.ViewType == ViewType.ProjectBrowser || v.ViewType == ViewType.SystemBrowser || v.ViewType == ViewType.Internal) continue;
                if (kind != null && !string.Equals(v.ViewType.ToString(), kind, StringComparison.OrdinalIgnoreCase)) continue;
                var r = D("id", IdNum(v.Id), "name", v.Name, "type", v.ViewType.ToString());
                if (v.GenLevel != null) r["level"] = v.GenLevel.Name;
                try { r["scale"] = v.Scale; } catch { }
                l.Add(r);
            }
            return D("views", l, "count", l.Count);
        }

        static object ListCategories(Dict a, UIApplication ui)
        {
            Document d = Doc(a, ui);
            bool all = Bool(a, "all", false);
            var count = new Dictionary<long, int>();
            foreach (Element e in new FilteredElementCollector(d).WhereElementIsNotElementType())
            {
                if (e.Category == null) continue;
                long k = IdNum(e.Category.Id);
                int n; count.TryGetValue(k, out n); count[k] = n + 1;
            }
            var l = new List<object>();
            foreach (Category c in d.Settings.Categories)
            {
                int n; count.TryGetValue(IdNum(c.Id), out n);
                if (n == 0 && !all) continue;
                l.Add(D("name", c.Name, "builtin", ((BuiltInCategory)IdNum(c.Id)).ToString(), "count", n));
            }
            return D("categories", l.OrderByDescending(x => (int)((Dict)x)["count"]).ToList());
        }

        // ---------------------------------------------------------------- elements
        static bool Match(Document d, Element e, Dict w)
        {
            string name = Str(w, "param"), op = Str(w, "op", "="), val = Str(w, "value", "");
            if (name == null) return true;
            string t = ParamText(d, e, name);
            if (t == null) return false;
            double x, y = 0;
            bool num = double.TryParse(t, NumberStyles.Float, Inv, out x) && double.TryParse(val, NumberStyles.Float, Inv, out y);
            switch (op)
            {
                case "=": case "==": return string.Equals(t, val, StringComparison.OrdinalIgnoreCase);
                case "!=": return !string.Equals(t, val, StringComparison.OrdinalIgnoreCase);
                case "contains": return t.IndexOf(val, StringComparison.OrdinalIgnoreCase) >= 0;
                case "empty": return string.IsNullOrWhiteSpace(t);
                case ">": case "<": case ">=": case "<=":
                    if (!num) return false;
                    return op == ">" ? x > y : op == "<" ? x < y : op == ">=" ? x >= y : x <= y;
                default: throw new UserError("Toán tử where.op không hợp lệ: " + op + " (dùng = != contains empty > < >= <=).");
            }
        }

        static List<Element> Collect(Document d, Dict a)
        {
            FilteredElementCollector col = Has(a, "view_id")
                ? new FilteredElementCollector(d, Id((long)Dbl(a, "view_id", 0)))
                : new FilteredElementCollector(d);
            bool types = Bool(a, "types", false);
            col = types ? col.WhereElementIsElementType() : col.WhereElementIsNotElementType();
            string cat = Str(a, "category");
            if (cat != null) col = col.OfCategory(Cat(d, cat));
            string lvl = Str(a, "level"), tn = Str(a, "type"), nm = Str(a, "name_contains");
            Dict w = Has(a, "where") ? a["where"] as Dict : null;
            var res = new List<Element>();
            foreach (Element e in col)
            {
                if (e.Category == null && cat == null) continue;
                if (lvl != null && !string.Equals(LevelName(d, e), lvl, StringComparison.OrdinalIgnoreCase)) continue;
                if (tn != null)
                {
                    string fam; string t = TypeName(d, e, out fam);
                    if (t == null || (t.IndexOf(tn, StringComparison.OrdinalIgnoreCase) < 0 && (fam + ": " + t).IndexOf(tn, StringComparison.OrdinalIgnoreCase) < 0)) continue;
                }
                if (nm != null && (e.Name == null || e.Name.IndexOf(nm, StringComparison.OrdinalIgnoreCase) < 0)) continue;
                if (w != null && !Match(d, e, w)) continue;
                res.Add(e);
            }
            return res;
        }

        static object ListElements(Dict a, UIApplication ui)
        {
            Document d = Doc(a, ui);
            if (!Has(a, "category") && !Has(a, "view_id") && !Has(a, "level") && !Has(a, "where") && !Has(a, "name_contains") && !Has(a, "type"))
                throw new UserError("Cho ít nhất một bộ lọc (category, level, view_id, type, name_contains, where) vì mô hình có thể rất lớn. Xem list_categories để biết có gì.");
            var list = Collect(d, a);
            int limit = Math.Max(1, Math.Min(Int(a, "limit", 200), 1000)), offset = Math.Max(0, Int(a, "offset", 0));
            if (Bool(a, "count_only", false)) return D("total", list.Count);
            var page = list.Skip(offset).Take(limit).Select(e => (object)Brief(d, e)).ToList();
            return D("total", list.Count, "offset", offset, "returned", page.Count, "elements", page,
                "next_offset", offset + page.Count < list.Count ? (object)(offset + page.Count) : null);
        }

        static object GetElement(Dict a, UIApplication ui)
        {
            Document d = Doc(a, ui);
            Element e = Get(d, (long)Dbl(a, "id", 0));
            var r = Brief(d, e);
            var loc = e.Location;
            var lp = loc as LocationPoint;
            var lc = loc as LocationCurve;
            if (lp != null) r["location"] = D("point_mm", P3(lp.Point), "rotation_deg", R(lp.Rotation * 180 / Math.PI));
            else if (lc != null)
            {
                var c = lc.Curve;
                r["location"] = D("start_mm", P3(c.GetEndPoint(0)), "end_mm", P3(c.GetEndPoint(1)), "length_mm", R(c.Length * FtToMm));
            }
            BoundingBoxXYZ bb = e.get_BoundingBox(null);
            if (bb != null) r["bbox_mm"] = D("min", P3(bb.Min), "max", P3(bb.Max));
            r["parameters"] = ParamList(d, e);
            if (Bool(a, "include_type", false))
            {
                var t = d.GetElement(e.GetTypeId());
                if (t != null) r["type_parameters"] = ParamList(d, t);
            }
            var host = e is FamilyInstance ? ((FamilyInstance)e).Host : null;
            if (host != null) r["host_id"] = IdNum(host.Id);
            return r;
        }

        static object GetSelection(Dict a, UIApplication ui)
        {
            if (ui.ActiveUIDocument == null) throw new UserError("Revit chưa mở dự án nào.");
            Document d = ui.ActiveUIDocument.Document;
            var l = ui.ActiveUIDocument.Selection.GetElementIds().Select(id => d.GetElement(id)).Where(e => e != null)
                .Select(e => (object)Brief(d, e)).ToList();
            return D("count", l.Count, "elements", l);
        }

        static object ListTypes(Dict a, UIApplication ui)
        {
            Document d = Doc(a, ui);
            var col = new FilteredElementCollector(d).WhereElementIsElementType();
            if (Has(a, "category")) col = col.OfCategory(Cat(d, Str(a, "category")));
            string nm = Str(a, "name_contains");
            var l = new List<object>();
            foreach (Element e in col)
            {
                var t = e as ElementType;
                if (t == null) continue;
                string n = (t.FamilyName ?? "") + ": " + t.Name;
                if (nm != null && n.IndexOf(nm, StringComparison.OrdinalIgnoreCase) < 0) continue;
                var r = D("id", IdNum(t.Id), "family", t.FamilyName, "type", t.Name, "category", t.Category != null ? t.Category.Name : null);
                var fs = t as FamilySymbol;
                if (fs != null) r["active"] = fs.IsActive;
                l.Add(r);
                if (l.Count >= 1000) break;
            }
            return D("count", l.Count, "types", l);
        }

        static object ListRooms(Dict a, UIApplication ui)
        {
            Document d = Doc(a, ui);
            string lvl = Str(a, "level");
            var l = new List<object>();
            double total = 0;
            foreach (Element e in new FilteredElementCollector(d).OfCategory(BuiltInCategory.OST_Rooms).WhereElementIsNotElementType())
            {
                var room = e as Autodesk.Revit.DB.Architecture.Room;
                if (room == null) continue;
                string ln = LevelName(d, e);
                if (lvl != null && !string.Equals(ln, lvl, StringComparison.OrdinalIgnoreCase)) continue;
                double area = room.Area * Ft2ToM2;
                total += area;
                var r = D("id", IdNum(e.Id), "number", room.Number, "name", e.Name, "level", ln, "area_m2", R(area),
                    "perimeter_mm", R(room.Perimeter * FtToMm), "placed", room.Area > 0);
                string dep = ParamText(d, e, "Department");
                if (dep != null) r["department"] = dep;
                l.Add(r);
            }
            return D("count", l.Count, "total_area_m2", R(total), "rooms", l,
                "source", "Room.Area (diện tích Revit tính, phụ thuộc cài đặt Area and Volume Computations)");
        }

        // ---------------------------------------------------------------- quantities
        static double? Num(Element e, BuiltInParameter[] bips, string[] names, double factor, string kind, HashSet<string> sources)
        {
            foreach (var b in bips)
            {
                var p = e.get_Parameter(b);
                if (p != null && p.StorageType == StorageType.Double && p.HasValue)
                { sources.Add(kind + ": " + p.Definition.Name); return p.AsDouble() * factor; }
            }
            foreach (var n in names)
            {
                var p = e.LookupParameter(n);
                if (p != null && p.StorageType == StorageType.Double && p.HasValue)
                { sources.Add(kind + ": " + n); return p.AsDouble() * factor; }
            }
            return null;
        }

        static string GroupKey(Document d, Element e, string[] parts)
        {
            var k = new List<string>();
            foreach (string part in parts)
            {
                string p = part.Trim();
                if (p == "type") { string f; string t = TypeName(d, e, out f); k.Add(t == null ? "(không có type)" : (f != null ? f + ": " : "") + t); }
                else if (p == "level") k.Add(LevelName(d, e) ?? "(không có level)");
                else if (p == "category") k.Add(e.Category != null ? e.Category.Name : "(không có category)");
                else if (p == "") continue;
                else k.Add(ParamText(d, e, p) ?? "(trống)");
            }
            return k.Count == 0 ? "(tất cả)" : string.Join(" | ", k);
        }

        static object Quantities(Dict a, UIApplication ui)
        {
            Document d = Doc(a, ui);
            List<Element> els;
            if (Has(a, "ids")) els = Ids(a, "ids").Select(i => d.GetElement(i)).Where(x => x != null).ToList();
            else
            {
                if (!Has(a, "category")) throw new UserError("Cần 'category' hoặc 'ids'.");
                els = Collect(d, a);
            }
            string[] parts = Str(a, "group_by", "type").Split('+');
            var src = new HashSet<string>();
            var groups = new Dictionary<string, double[]>();   // count, len, area, vol, nLen, nArea, nVol
            var order = new List<string>();
            double[] tot = new double[7];
            foreach (Element e in els)
            {
                string key = GroupKey(d, e, parts);
                double[] g;
                if (!groups.TryGetValue(key, out g)) { g = new double[7]; groups[key] = g; order.Add(key); }
                double? len = Num(e, new[] { BuiltInParameter.CURVE_ELEM_LENGTH, BuiltInParameter.STRUCTURAL_FRAME_CUT_LENGTH }, new[] { "Length", "Chiều dài" }, FtToM, "chiều dài", src);
                double? area = Num(e, new[] { BuiltInParameter.HOST_AREA_COMPUTED, BuiltInParameter.ROOM_AREA }, new[] { "Area", "Diện tích" }, Ft2ToM2, "diện tích", src);
                double? vol = Num(e, new[] { BuiltInParameter.HOST_VOLUME_COMPUTED, BuiltInParameter.ROOM_VOLUME }, new[] { "Volume", "Thể tích" }, Ft3ToM3, "thể tích", src);
                foreach (var arr in new[] { g, tot })
                {
                    arr[0] += 1;
                    if (len.HasValue) { arr[1] += len.Value; arr[4] += 1; }
                    if (area.HasValue) { arr[2] += area.Value; arr[5] += 1; }
                    if (vol.HasValue) { arr[3] += vol.Value; arr[6] += 1; }
                }
            }
            Func<string, double[], Dict> row = (k, g) => D("group", k, "count", (int)g[0],
                "length_m", g[4] > 0 ? (object)R(g[1], 3) : null, "area_m2", g[5] > 0 ? (object)R(g[2], 3) : null,
                "volume_m3", g[6] > 0 ? (object)R(g[3], 3) : null,
                "n_with_length", (int)g[4], "n_with_area", (int)g[5], "n_with_volume", (int)g[6]);
            var rows = order.OrderBy(x => x, StringComparer.OrdinalIgnoreCase).Select(k => (object)row(k, groups[k])).ToList();
            return D("elements", els.Count, "rows", rows, "total", row("Tổng", tot),
                "sources", src.OrderBy(x => x).ToList(),
                "note", "Số lấy từ tham số của Revit (xem sources). n_with_* < count nghĩa là có phần tử không có tham số đó nên không được cộng.");
        }

        // ---------------------------------------------------------------- schedules / sheets / links / warnings
        static object ListSchedules(Dict a, UIApplication ui)
        {
            Document d = Doc(a, ui);
            var l = new FilteredElementCollector(d).OfClass(typeof(ViewSchedule)).Cast<ViewSchedule>()
                .Where(v => !v.IsTemplate && !v.IsTitleblockRevisionSchedule && !v.Name.StartsWith("<"))
                .Select(v => (object)D("id", IdNum(v.Id), "name", v.Name)).ToList();
            return D("schedules", l);
        }

        static object GetSchedule(Dict a, UIApplication ui)
        {
            Document d = Doc(a, ui);
            var vs = Get(d, (long)Dbl(a, "id", 0)) as ViewSchedule;
            if (vs == null) throw new UserError("Phần tử đó không phải bảng thống kê (schedule).");
            var td = vs.GetTableData();
            Func<SectionType, List<object>> grab = st =>
            {
                var sec = td.GetSectionData(st);
                var rows = new List<object>();
                if (sec == null) return rows;
                int max = Math.Min(sec.NumberOfRows, 2000);
                for (int r = 0; r < max; r++)
                {
                    var cells = new List<object>();
                    for (int c = 0; c < sec.NumberOfColumns; c++) cells.Add(vs.GetCellText(st, r, c));
                    rows.Add(cells);
                }
                return rows;
            };
            var body = grab(SectionType.Body);
            return D("name", vs.Name, "header", grab(SectionType.Header), "rows", body, "row_count", body.Count);
        }

        static object ListSheets(Dict a, UIApplication ui)
        {
            Document d = Doc(a, ui);
            var l = new List<object>();
            foreach (ViewSheet s in new FilteredElementCollector(d).OfClass(typeof(ViewSheet)).Cast<ViewSheet>().OrderBy(x => x.SheetNumber))
            {
                var views = s.GetAllPlacedViews().Select(i => d.GetElement(i)).Where(v => v != null).Select(v => v.Name).ToList();
                l.Add(D("id", IdNum(s.Id), "number", s.SheetNumber, "name", s.Name, "views", views));
            }
            return D("count", l.Count, "sheets", l);
        }

        static object ListLinks(Dict a, UIApplication ui)
        {
            Document d = Doc(a, ui);
            var l = new List<object>();
            foreach (RevitLinkInstance i in new FilteredElementCollector(d).OfClass(typeof(RevitLinkInstance)).Cast<RevitLinkInstance>())
            {
                var ld = i.GetLinkDocument();
                l.Add(D("id", IdNum(i.Id), "name", i.Name, "loaded", ld != null, "document", ld != null ? ld.Title : null));
            }
            return D("count", l.Count, "links", l);
        }

        static object ListWarnings(Dict a, UIApplication ui)
        {
            Document d = Doc(a, ui);
            var ws = d.GetWarnings();
            int limit = Math.Max(1, Math.Min(Int(a, "limit", 200), 1000));
            var l = ws.Take(limit).Select(w => (object)D("severity", w.GetSeverity().ToString(), "text", w.GetDescriptionText(),
                "elements", w.GetFailingElements().Select(IdNum).ToList())).ToList();
            var groups = ws.GroupBy(w => w.GetDescriptionText()).OrderByDescending(g => g.Count())
                .Select(g => (object)D("text", g.Key, "count", g.Count())).Take(30).ToList();
            return D("total", ws.Count, "by_text", groups, "returned", l.Count, "warnings", l);
        }

        // ---------------------------------------------------------------- screenshot / picking
        static object Screenshot(Dict a, UIApplication ui)
        {
            Document d = Doc(a, ui);
            View v = Has(a, "view_id") ? Get(d, (long)Dbl(a, "view_id", 0)) as View : (ui.ActiveUIDocument != null ? ui.ActiveUIDocument.ActiveView : null);
            if (v == null) throw new UserError("Không có view để chụp.");
            string dir = Path.Combine(Path.GetTempPath(), "SteveRevit");
            Directory.CreateDirectory(dir);
            foreach (var old in Directory.GetFiles(dir, "shot-*.png")) { try { File.Delete(old); } catch { } }
            string stem = Path.Combine(dir, "shot-" + DateTime.Now.ToString("HHmmssfff"));
            var o = new ImageExportOptions
            {
                ExportRange = ExportRange.SetOfViews,
                FilePath = stem,
                FitDirection = FitDirectionType.Horizontal,
                HLRandWFViewsFileType = ImageFileType.PNG,
                ShadowViewsFileType = ImageFileType.PNG,
                ImageResolution = ImageResolution.DPI_150,
                ZoomType = ZoomFitType.FitToPage,
                PixelSize = Math.Max(400, Math.Min(Int(a, "width", 1600), 4000))
            };
            o.SetViewsAndSheets(new List<ElementId> { v.Id });
            d.ExportImage(o);
            string file = Directory.GetFiles(dir, Path.GetFileName(stem) + "*").FirstOrDefault(f => f.EndsWith(".png", StringComparison.OrdinalIgnoreCase));
            if (file == null) throw new UserError("Revit không xuất được ảnh view '" + v.Name + "' (view loại này có thể không chụp được).");
            return D("path", file, "view", v.Name);
        }

        static object PickObjects(Dict a, UIApplication ui)
        {
            if (ui.ActiveUIDocument == null) throw new UserError("Revit chưa mở dự án nào.");
            var sel = ui.ActiveUIDocument.Selection;
            try
            {
                var refs = sel.PickObjects(ObjectType.Element, Str(a, "prompt", "Chọn phần tử rồi bấm Finish"));
                Document d = ui.ActiveUIDocument.Document;
                var l = refs.Select(r => d.GetElement(r.ElementId)).Where(e => e != null).Select(e => (object)Brief(d, e)).ToList();
                return D("count", l.Count, "elements", l);
            }
            catch (Autodesk.Revit.Exceptions.OperationCanceledException) { throw new UserError("Người dùng đã huỷ việc chọn."); }
        }

        static object PickPoints(Dict a, UIApplication ui)
        {
            if (ui.ActiveUIDocument == null) throw new UserError("Revit chưa mở dự án nào.");
            int n = Math.Max(1, Math.Min(Int(a, "count", 1), 50));
            var l = new List<object>();
            try
            {
                for (int i = 0; i < n; i++)
                    l.Add(P3(ui.ActiveUIDocument.Selection.PickPoint(Str(a, "prompt", "Chọn điểm") + " (" + (i + 1) + "/" + n + ")")));
            }
            catch (Autodesk.Revit.Exceptions.OperationCanceledException)
            {
                if (l.Count == 0) throw new UserError("Người dùng đã huỷ việc chọn điểm.");
            }
            return D("points_mm", l);
        }
    }
}
