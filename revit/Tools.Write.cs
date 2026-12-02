// Tools that change the model. Each call is ONE Transaction = ONE Undo step in Revit.
using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using Autodesk.Revit.DB;
using Autodesk.Revit.UI;

namespace SteveRevit
{
    using Dict = Dictionary<string, object>;

    static partial class Tools
    {
        static T Tx<T>(Document d, string name, Func<T> work)
        {
            using (var t = new Transaction(d, "Steve AI: " + name))
            {
                t.Start();
                try
                {
                    T r = work();
                    if (t.Commit() != TransactionStatus.Committed) throw new UserError("Revit không chấp nhận thay đổi (Transaction bị huỷ).");
                    return r;
                }
                catch
                {
                    if (t.GetStatus() == TransactionStatus.Started) t.RollBack();
                    throw;
                }
            }
        }

        static Level FindLevel(Document d, string name, UIApplication ui, double zMm = double.NaN)
        {
            var levels = new FilteredElementCollector(d).OfClass(typeof(Level)).Cast<Level>().OrderBy(l => l.Elevation).ToList();
            if (levels.Count == 0) throw new UserError("Dự án chưa có Level nào. Dùng create_level trước.");
            if (name != null)
            {
                var hit = levels.FirstOrDefault(l => string.Equals(l.Name, name, StringComparison.OrdinalIgnoreCase));
                if (hit == null) throw new UserError("Không có level '" + name + "'. Có: " + string.Join(", ", levels.Select(l => l.Name)));
                return hit;
            }
            var v = ui.ActiveUIDocument != null ? ui.ActiveUIDocument.ActiveView : null;
            if (v != null && v.GenLevel != null) return v.GenLevel;
            return levels[0];
        }

        static ElementType FindType(Document d, BuiltInCategory cat, string name, Type cls = null)
        {
            var col = new FilteredElementCollector(d).WhereElementIsElementType().OfCategory(cat);
            var all = col.Cast<ElementType>().Where(t => cls == null || cls.IsInstanceOfType(t)).ToList();
            if (all.Count == 0) throw new UserError("Dự án không có type nào của loại này.");
            if (name == null) return all[0];
            var hit = all.Where(t => string.Equals(t.Name, name, StringComparison.OrdinalIgnoreCase)
                || string.Equals((t.FamilyName ?? "") + ": " + t.Name, name, StringComparison.OrdinalIgnoreCase)).ToList();
            if (hit.Count == 1) return hit[0];
            if (hit.Count > 1) throw new UserError("Tên type '" + name + "' trùng nhiều loại, ghi đủ dạng 'Family: Type': " + string.Join("; ", hit.Select(t => t.FamilyName + ": " + t.Name)));
            throw new UserError("Không có type '" + name + "'. Có: " + string.Join("; ", all.Take(25).Select(t => t.FamilyName + ": " + t.Name)) + (all.Count > 25 ? " ..." : ""));
        }

        // ---------------------------------------------------------------- set_params
        static bool SetOne(Parameter p, object v, out string why)
        {
            why = null;
            if (p.IsReadOnly) { why = "tham số chỉ đọc"; return false; }
            switch (p.StorageType)
            {
                case StorageType.String:
                    return p.Set(Convert.ToString(v, Inv));
                case StorageType.Double:
                    {
                        string s = v is double ? ((double)v).ToString("R", Inv) : Convert.ToString(v, Inv);
                        if (p.SetValueString(s)) return true;
                        double raw;
                        if (v is double) raw = (double)v; else if (!double.TryParse(s, System.Globalization.NumberStyles.Float, Inv, out raw)) { why = "không đọc được giá trị '" + s + "'"; return false; }
                        return p.Set(raw);
                    }
                case StorageType.Integer:
                    {
                        if (v is bool) return p.Set((bool)v ? 1 : 0);
                        string s = Convert.ToString(v, Inv);
                        int n;
                        if (int.TryParse(s, out n)) return p.Set(n);
                        if (p.SetValueString(s)) return true;
                        why = "không đọc được giá trị '" + s + "'"; return false;
                    }
                case StorageType.ElementId:
                    {
                        double n;
                        if (!double.TryParse(Convert.ToString(v, Inv), System.Globalization.NumberStyles.Float, Inv, out n)) { why = "cần mã phần tử (số)"; return false; }
                        return p.Set(Id((long)n));
                    }
                default: why = "kiểu tham số không hỗ trợ"; return false;
            }
        }

        static object SetParams(Dict a, UIApplication ui)
        {
            Document d = Doc(a, ui);
            var ids = Ids(a, "ids");
            var ps = Has(a, "params") ? a["params"] as Dict : null;
            if (ps == null || ps.Count == 0) throw new UserError("Thiếu 'params': {\"tên tham số\": giá trị}.");
            bool onType = string.Equals(Str(a, "target", "instance"), "type", StringComparison.OrdinalIgnoreCase);
            return Tx(d, "set_params", () =>
            {
                int ok = 0; var fails = new List<object>();
                foreach (var id in ids)
                {
                    Element e = d.GetElement(id);
                    if (e == null) { fails.Add(D("id", IdNum(id), "error", "không có phần tử")); continue; }
                    if (onType) e = d.GetElement(e.GetTypeId());
                    if (e == null) { fails.Add(D("id", IdNum(id), "error", "phần tử không có type")); continue; }
                    foreach (var kv in ps)
                    {
                        var p = e.LookupParameter(kv.Key);
                        if (p == null) { fails.Add(D("id", IdNum(id), "param", kv.Key, "error", "không có tham số này" + (onType ? " trên type" : " (thử target=type nếu là tham số của type)"))); continue; }
                        string why;
                        bool done;
                        try { done = SetOne(p, kv.Value, out why); } catch (Exception ex) { done = false; why = ex.Message; }
                        if (done) ok++; else fails.Add(D("id", IdNum(id), "param", kv.Key, "error", why ?? "Revit không nhận giá trị"));
                    }
                }
                return D("set", ok, "failed", fails.Count, "failures", fails,
                    "note", onType ? "Đã sửa trên TYPE: ảnh hưởng mọi phần tử cùng type." : "Giá trị số kiểu chiều dài được hiểu theo đơn vị hiển thị của dự án.");
            });
        }

        // ---------------------------------------------------------------- create_*
        static object CreateWall(Dict a, UIApplication ui)
        {
            Document d = Doc(a, ui);
            var lv = FindLevel(d, Str(a, "level"), ui);
            var pts = Pts(a, "points", lv.Elevation * FtToMm);
            bool closed = Bool(a, "closed", false);
            if (closed && pts.Count > 2) pts.Add(pts[0]);
            if (pts.Count < 2) throw new UserError("Cần ít nhất 2 điểm.");
            var wt = FindType(d, BuiltInCategory.OST_Walls, Str(a, "wall_type"), typeof(WallType));
            double h = Dbl(a, "height", 3000) / FtToMm, off = Dbl(a, "base_offset", 0) / FtToMm;
            bool structural = Bool(a, "structural", false);
            return Tx(d, "create_wall", () =>
            {
                var ids = new List<object>();
                for (int i = 0; i + 1 < pts.Count; i++)
                {
                    var p0 = new XYZ(pts[i].X, pts[i].Y, lv.Elevation); var p1 = new XYZ(pts[i + 1].X, pts[i + 1].Y, lv.Elevation);
                    if (p0.DistanceTo(p1) < 0.01) throw new UserError("Đoạn tường " + (i + 1) + " quá ngắn (< 3 mm).");
                    var w = Wall.Create(d, Line.CreateBound(p0, p1), wt.Id, lv.Id, h, off, false, structural);
                    ids.Add(IdNum(w.Id));
                }
                return D("created", ids, "level", lv.Name, "wall_type", wt.Name, "height_mm", R(h * FtToMm));
            });
        }

        static object CreateFloor(Dict a, UIApplication ui)
        {
            Document d = Doc(a, ui);
            var lv = FindLevel(d, Str(a, "level"), ui);
            var pts = Pts(a, "points", lv.Elevation * FtToMm);
            if (pts.Count < 3) throw new UserError("Sàn cần ít nhất 3 điểm (đường bao khép kín, không cần lặp điểm đầu).");
            var ft = FindType(d, BuiltInCategory.OST_Floors, Str(a, "floor_type"), typeof(FloorType));
            return Tx(d, "create_floor", () =>
            {
                var loop = new CurveLoop();
                for (int i = 0; i < pts.Count; i++)
                {
                    var p0 = new XYZ(pts[i].X, pts[i].Y, lv.Elevation); var p1 = new XYZ(pts[(i + 1) % pts.Count].X, pts[(i + 1) % pts.Count].Y, lv.Elevation);
                    loop.Append(Line.CreateBound(p0, p1));
                }
                var f = Floor.Create(d, new List<CurveLoop> { loop }, ft.Id, lv.Id);
                return D("created", new List<object> { IdNum(f.Id) }, "level", lv.Name, "floor_type", ft.Name);
            });
        }

        static object CreateLevel(Dict a, UIApplication ui)
        {
            Document d = Doc(a, ui);
            string name = Str(a, "name");
            double el = Dbl(a, "elevation", double.NaN);
            if (double.IsNaN(el)) throw new UserError("Thiếu 'elevation' (mm).");
            return Tx(d, "create_level", () =>
            {
                var l = Level.Create(d, el / FtToMm);
                if (name != null) l.Name = name;
                return D("created", new List<object> { IdNum(l.Id) }, "name", l.Name, "elevation_mm", R(l.Elevation * FtToMm));
            });
        }

        static object PlaceFamily(Dict a, UIApplication ui)
        {
            Document d = Doc(a, ui);
            string tn = Str(a, "type");
            if (tn == null) throw new UserError("Thiếu 'type' (tên type, hoặc 'Family: Type'). Xem list_types.");
            var lv = FindLevel(d, Str(a, "level"), ui);
            XYZ p = Pt(a.ContainsKey("point") ? a["point"] : null, lv.Elevation * FtToMm);
            var col = new FilteredElementCollector(d).OfClass(typeof(FamilySymbol));
            if (Has(a, "category")) col = col.OfCategory(Cat(d, Str(a, "category")));
            var cand = col.Cast<FamilySymbol>().Where(s => string.Equals(s.Name, tn, StringComparison.OrdinalIgnoreCase)
                || string.Equals(s.FamilyName + ": " + s.Name, tn, StringComparison.OrdinalIgnoreCase)).ToList();
            if (cand.Count == 0) throw new UserError("Không có family type '" + tn + "' trong dự án (phải đã nạp family). Xem list_types.");
            if (cand.Count > 1) throw new UserError("Tên '" + tn + "' trùng nhiều loại, ghi 'Family: Type': " + string.Join("; ", cand.Select(s => s.FamilyName + ": " + s.Name)));
            var sym = cand[0];
            Element host = Has(a, "host_id") ? Get(d, (long)Dbl(a, "host_id", 0)) : null;
            double rot = Dbl(a, "rotation", 0) * Math.PI / 180;
            return Tx(d, "place_family", () =>
            {
                if (!sym.IsActive) { sym.Activate(); d.Regenerate(); }
                var st = Autodesk.Revit.DB.Structure.StructuralType.NonStructural;
                if (sym.Category != null)
                {
                    var bc = (BuiltInCategory)IdNum(sym.Category.Id);
                    if (bc == BuiltInCategory.OST_StructuralColumns) st = Autodesk.Revit.DB.Structure.StructuralType.Column;
                    else if (bc == BuiltInCategory.OST_StructuralFoundation) st = Autodesk.Revit.DB.Structure.StructuralType.Footing;
                }
                FamilyInstance fi = host != null
                    ? d.Create.NewFamilyInstance(p, sym, host, lv, st)
                    : d.Create.NewFamilyInstance(p, sym, lv, st);
                if (Math.Abs(rot) > 1e-9) ElementTransformUtils.RotateElement(d, fi.Id, Line.CreateBound(p, p + XYZ.BasisZ), rot);
                return D("created", new List<object> { IdNum(fi.Id) }, "type", sym.FamilyName + ": " + sym.Name, "level", lv.Name);
            });
        }

        // ---------------------------------------------------------------- move / copy / rotate / delete
        static object MoveEl(Dict a, UIApplication ui)
        {
            Document d = Doc(a, ui);
            var ids = Ids(a, "ids");
            XYZ v = Pt(a.ContainsKey("vector") ? a["vector"] : null, 0);
            return Tx(d, "move", () =>
            {
                ElementTransformUtils.MoveElements(d, ids, v);
                return D("moved", ids.Count);
            });
        }

        static object CopyEl(Dict a, UIApplication ui)
        {
            Document d = Doc(a, ui);
            var ids = Ids(a, "ids");
            XYZ v = Pt(a.ContainsKey("vector") ? a["vector"] : null, 0);
            return Tx(d, "copy", () =>
            {
                var n = ElementTransformUtils.CopyElements(d, ids, v);
                return D("created", n.Select(IdNum).ToList());
            });
        }

        static object RotateEl(Dict a, UIApplication ui)
        {
            Document d = Doc(a, ui);
            var ids = Ids(a, "ids");
            XYZ c = Pt(a.ContainsKey("center") ? a["center"] : null, 0);
            double ang = Dbl(a, "angle", double.NaN);
            if (double.IsNaN(ang)) throw new UserError("Thiếu 'angle' (độ, ngược chiều kim đồng hồ khi nhìn từ trên xuống).");
            return Tx(d, "rotate", () =>
            {
                ElementTransformUtils.RotateElements(d, ids, Line.CreateBound(new XYZ(c.X, c.Y, 0), new XYZ(c.X, c.Y, 1)), ang * Math.PI / 180);
                return D("rotated", ids.Count);
            });
        }

        static object DeleteEl(Dict a, UIApplication ui)
        {
            Document d = Doc(a, ui);
            var ids = Ids(a, "ids");
            return Tx(d, "delete", () =>
            {
                var gone = d.Delete(ids);
                return D("requested", ids.Count, "deleted_total", gone.Count,
                    "note", gone.Count > ids.Count ? "Revit xoá thêm " + (gone.Count - ids.Count) + " phần tử phụ thuộc (cửa, nhãn, kích thước...)." : null);
            });
        }

        // ---------------------------------------------------------------- selection / view
        static object SelectEl(Dict a, UIApplication ui)
        {
            if (ui.ActiveUIDocument == null) throw new UserError("Revit chưa mở dự án nào.");
            var ids = Ids(a, "ids", false);
            ui.ActiveUIDocument.Selection.SetElementIds(ids);
            if (Bool(a, "show", false) && ids.Count > 0) ui.ActiveUIDocument.ShowElements(ids);
            return D("selected", ids.Count);
        }

        static object SetView(Dict a, UIApplication ui)
        {
            if (ui.ActiveUIDocument == null) throw new UserError("Revit chưa mở dự án nào.");
            Document d = ui.ActiveUIDocument.Document;
            View v = null;
            if (Has(a, "view_id")) v = Get(d, (long)Dbl(a, "view_id", 0)) as View;
            else if (Has(a, "name"))
                v = new FilteredElementCollector(d).OfClass(typeof(View)).Cast<View>().FirstOrDefault(x => !x.IsTemplate && string.Equals(x.Name, Str(a, "name"), StringComparison.OrdinalIgnoreCase));
            if (v == null) throw new UserError("Không tìm thấy view. Xem list_views.");
            ui.ActiveUIDocument.RequestViewChange(v);
            return D("view", v.Name);
        }

        // ---------------------------------------------------------------- files
        static object ExportIfc(Dict a, UIApplication ui)
        {
            Document d = Doc(a, ui);
            string path = Str(a, "path");
            if (path == null) throw new UserError("Thiếu 'path' (đường dẫn file .ifc).");
            string dir = Path.GetDirectoryName(path), file = Path.GetFileNameWithoutExtension(path);
            if (string.IsNullOrEmpty(dir)) throw new UserError("'path' phải là đường dẫn đầy đủ.");
            Directory.CreateDirectory(dir);
            IFCVersion ver;
            string vs = Str(a, "version", "IFC4").Replace(" ", "");
            if (!Enum.TryParse(vs, true, out ver))
                throw new UserError("Phiên bản IFC '" + vs + "' không có trong Revit này. Có: " + string.Join(", ", Enum.GetNames(typeof(IFCVersion))));
            var o = new IFCExportOptions { FileVersion = ver, ExportBaseQuantities = Bool(a, "base_quantities", true), WallAndColumnSplitting = false };
            if (Has(a, "view_id")) o.FilterViewId = Id((long)Dbl(a, "view_id", 0));
            bool ok;
            using (var t = new Transaction(d, "Steve AI: export IFC"))
            {
                t.Start();
                try { ok = d.Export(dir, file, o); } finally { t.RollBack(); }
            }
            string full = Path.Combine(dir, file + ".ifc");
            if (!ok || !File.Exists(full)) throw new UserError("Revit xuất IFC không thành công.");
            return D("path", full, "version", ver.ToString(), "size_bytes", new FileInfo(full).Length);
        }

        static object SaveDoc(Dict a, UIApplication ui)
        {
            Document d = Doc(a, ui);
            if (string.IsNullOrEmpty(d.PathName)) throw new UserError("Dự án chưa có tên file: nhờ người dùng tự Save As lần đầu.");
            d.Save();
            return D("saved", d.PathName);
        }

        static object PostUndo(UIApplication ui, bool undo)
        {
            var cid = RevitCommandId.LookupPostableCommandId(undo ? PostableCommand.Undo : PostableCommand.Redo);
            if (cid == null || !ui.CanPostCommand(cid)) throw new UserError(undo ? "Hiện không có gì để hoàn tác (hoặc Revit đang ở chế độ không cho Undo)." : "Hiện không có gì để làm lại.");
            ui.PostCommand(cid);
            return D("queued", undo ? "undo" : "redo");
        }
    }
}
