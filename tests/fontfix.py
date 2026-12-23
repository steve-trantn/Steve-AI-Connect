"""Old Vietnamese encodings -> Unicode for a whole drawing (server/stevecad/fontfix.py): the text part and, on a stand-in drawing, the CAD part.
Usage: <venv python> tests/fontfix.py"""
import os
import sys

sys.stdout.reconfigure(encoding="utf-8")
sys.path.insert(0, os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "server"))
from stevecad import fontfix as F  # noqa: E402
from stevecad import vntext  # noqa: E402

bad = 0


def check(name, got, want=True):
    global bad
    ok = got == want
    print(("PASS  " if ok else "FAIL  ") + "font: " + name + ("" if ok else f"  {got!r} != {want!r}"), flush=True)
    bad += not ok


T = {v: k for k, v in vntext._TCVN3.items()}


def tc(s):
    return "".join(T.get(c, c) for c in s)


ALL = "Công trình: đường giao thông, cống hộp bê tông cốt thép, mặt cắt ngang tỷ lệ, thuỷ lợi, kỹ thuật, nước, giữa, những, ngã, ổn định, rãnh"
check("TCVN3 sang Unicode", F.convert(tc(ALL), "tcvn3"), ALL)
check("tự nhận ra TCVN3", F.guess(tc(ALL)), "tcvn3")
check("VNI sang Unicode", F.convert("Coâng trình ñöôøng giao thoâng, maët caét, kyõ thuaät", "vni"), "Công trình đường giao thông, mặt cắt, kỹ thuật")
check("VNI: ỵ", F.convert("kî thò", "vni"), "kỵ thị")
check("tự nhận ra TCVN3 toàn chữ hoa", [F.guess(x) for x in ("MÆT B»NG TÇNG 1", "MÆT C¾T A-A", "èNG CÊP N¦íC")], ["tcvn3"] * 3)
check("tự nhận ra VNI", F.guess("Maët baèng coâng trình"), "vni")
check("chữ Unicode giữ nguyên", F.guess("Mặt bằng công trình"), "unicode")
check("chữ Unicode trong font cũ giữ nguyên", F.convert("Mặt bằng", "tcvn3"), "Mặt bằng")
check("chữ Unicode không có dấu nặng, hỏi trong font cũ", F.convert("Đơn vị".replace("ị", "i"), "tcvn3"), "Đơn vi")
check("bản vẽ mã 1258 (Đ thay cho Ð)", F.convert(tc("bé").replace("Ð", "Đ"), "tcvn3"), "bé")
for s in ("M×N", "B × H", "50 µm", "%%c20", "Ø20 a150", "2×3", "±0.000", "45°", "R=20", "m²", "Café", "Cầu Đá"):
    check(f"không đổi '{s}'", (F.guess(s) in (None, "unicode"), F.convert(s, None)), (True, s))
check("giữ %%c, Ø20, 2×3 khi đổi chữ", F.convert(tc("Thép ") + "%%c20 Ø16 2×3 " + tc("lớp"), "tcvn3"), "Thép %%c20 Ø16 2×3 lớp")
check("chữ cũ lẫn chữ Unicode trong một dòng", F.convert("C«ng tr×nh Mặt bằng trình", "tcvn3", own=True), "Công trình Mặt bằng trình")
check("MTEXT: hai gạch chéo không thành mã xuống dòng", F.convert(r"C«ng \\U+0050", "tcvn3", mtext=True, own=True), r"Công \\U+0050")
check("chữ VNI nằm trong kiểu chữ TCVN3", F.pick("Maët baèng", "tcvn3"), "vni")
check("mã %%nnn", F.convert("C%%171ng", "tcvn3"), "Công")
check(r"mã \U+", F.convert(r"C\U+00ABng", "tcvn3"), "Công")
check("font chữ hoa .VnTimeH", F.convert(tc("mặt bằng km"), "tcvn3", True), "MẶT BẰNG KM")
check("chữ hoa trong font thường: ỐNG CẤP NƯỚC", F.convert("èNG CÊP N¦íC THIÕT KÕ", "tcvn3"), "ỐNG CẤP NƯỚC THIẾT KẾ")
check("chữ hoa đầu câu giữ nguyên", F.convert(tc("Hồ") + " A, " + tc("Độ dốc"), "tcvn3"), "Hồ A, Độ dốc")
check("một từ hoa giữa câu thường", F.convert(tc("đấu nối ") + "T¹I " + tc("hồ"), "tcvn3"), "đấu nối TẠI hồ")
d = 0
for ch in __import__("re").sub(r'"(\\.|[^"\\])*"', "", F._LISP):
    d += (ch == "(") - (ch == ")")
check("đoạn LISP đóng đủ ngoặc", d, 0)
check("MTEXT giữ mã định dạng", F.convert(r"{\f.VnTime|b1|i0|c0|p34;\H2.5;" + tc("Ghi chú") + r"\P" + tc("bê tông") + r" \S1/2;}", None, mtext=True),
      r"{\fTimes New Roman|b1|i0|c0|p34;\H2.5;Ghi chú\Pbê tông \S1/2;}")
check("MTEXT: đoạn font mới trong style cũ", F.convert(tc("cũ") + r"{\fArial|b0|i0|c0|p34;Café}", "tcvn3", mtext=True, own=True), r"cũ{\fArial|b0|i0|c0|p34;Café}")
check("MTEXT: đoạn .VnArialH thành chữ hoa", F.convert(r"{\f.VnArialH|b0|i0|c0|p34;" + tc("tổng") + "} " + tc("số"), "tcvn3", mtext=True), r"{\fArial|b0|i0|c0|p34;TỔNG} số")
check("nhận font", [F.font_kind(x) for x in (".VnTime", ".VnTimeH", "VNTIMEH.TTF", "VNI-Times", "arial.ttf", "vnsimple.shx", "")],
      [("tcvn3", False), ("tcvn3", True), ("tcvn3", True), ("vni", False), (None, False), (None, False), (None, False)])
check("font thay thế", [F.new_face(x) for x in (".VnTime", ".VnArial Narrow", ".VnArialH", "VNI-Helve")], ["Times New Roman", "Arial", "Arial", "Arial"])
OKS = """nhà vườn mái hiên có bê tông cốt đá xây tô trát lát gạch sàn hố ga cống tròn hòm thép hình bản mã khung tên lót nền ngói tôn sóng cô ý kế toán
số cao trình mép hồ kè rãnh thoát xã ấp bãi đỗ xe hoà bình thành công lò vôi hàng rào vệ sinh phòng bếp thang ô thoáng cửa đi sổ hiệu ghi chú hầm dòng sông bờ trái""".split()
check("chữ Unicode đúng sẵn không bao giờ bị đổi lần nữa", [w for x in OKS for w in (x, x.upper(), x.title()) if F.guess(w) in ("tcvn3", "vni")], [])
check("chữ viết tắt ĐC, ĐT không bị đổi khi bấm lần nữa", [F.guess(x) for x in ("ĐC - 01", "ĐT", "Đ", "ĐH2 - ĐC")], [None] * 4)
check("ống viết bằng TCVN3", (F.guess("èng D400-HDPE-GX"), F.convert("èng D400", "tcvn3")), ("tcvn3", "ống D400"))
check("ép cọc vẫn đọc được", F.convert("Ðp cäc", "tcvn3", own=True), "ép cọc")
check("font hẹp", [F.is_narrow(x) for x in (".VnArial Narrow", ".VnArial NarrowH", "VNI-Helve-Condense", ".VnArial")], [True, True, True, False])
check("đọc cho AI: %%c20 vẫn là Ø20", vntext.decode("%%c20 " + tc("thép")), "Ø20 thép")
check("đọc cho AI: chỉ có Ø20", vntext.decode("%%c20"), "Ø20")

# ---- the CAD part on a stand-in drawing: styles, a locked layer, a block with text, an xref, attributes, a dimension
class O:
    def __init__(self, **k):
        self.__dict__.update(k)
        self._oleobj_ = self


class Coll:
    def __init__(self, items, **k):
        self.items = items
        self.__dict__.update(k)

    Count = property(lambda s: len(s.items))

    def Item(self, i):
        return self.items[i]


class Style(O):
    takes = True

    def GetFont(self):
        return (self.face, False, False, 0, 34)

    def SetFont(self, f, *_):
        if self.takes:
            self.face = f


LOCK = O(Name="KHOA", Lock=True)


class Txt(O):
    def __setattr__(self, k, v):
        if k in ("TextString", "ScaleFactor", "TextOverride") and k in self.__dict__ and LOCK.Lock:
            raise RuntimeError("on a locked layer")
        self.__dict__[k] = v


def drawing_():
    old, romans = Style(Name="CU", face=".VnArial Narrow", fontFile="", BigFontFile="", Width=1.0), Style(Name="SHX", face="", fontFile="romans.shx", BigFontFile="", Width=1.0)
    moi, stuck = Style(Name="MOI", face="Arial", fontFile="", BigFontFile="", Width=1.0), Style(Name="KET", face=".VnTime", fontFile="", BigFontFile="", Width=1.0)
    stuck.takes = False
    t = lambda s, st, **k: Txt(ObjectName="AcDbText", TextString=s, StyleName=st, ScaleFactor=1.0, **k)   # noqa: E731
    att = Txt(ObjectName="AcDbAttribute", TextString=tc("Cầu Rồng"), StyleName="cu", ScaleFactor=1.0)
    ms = [t(tc("mặt bằng"), "CU"), t("ABC", "CU"), t("Coâng trình", "SHX"), t("Maët caét", "SHX"), t("Ø20 a150", "SHX"), t("Mặt bằng", "MOI"), t(tc("đường"), "KET"),
          O(ObjectName="AcDbBlockReference", HasAttributes=True, GetAttributes=lambda: [att]),
          Txt(ObjectName="AcDbRotatedDimension", TextOverride=tc("Rộng") + " <>", TextStyle="CU")]
    inb, inx = t(tc("cửa đi"), "CU"), t(tc("cửa sổ"), "CU")
    d = O(TextStyles=Coll([old, romans, moi, stuck]), Layers=Coll([LOCK]), Regen=lambda n: None,
          Blocks=Coll([Coll([], Name="*Model_Space"), Coll([inb], Name="CUA"), Coll([inx], Name="XR", IsXRef=True)]))
    return d, ms, att, inb, inx, old, romans, moi


from stevecad import com, drawing as D  # noqa: E402
d, ms, att, inb, inx, old, romans, moi = drawing_()
D.iter_space, com.Ent, F._listed = (lambda *_: iter(ms)), (lambda o: o), (lambda _: None)
r = F.scan(d)
s = F.summary(r)
check("quét: chưa đổi gì", (ms[0].TextString, LOCK.Lock, old.face), (tc("mặt bằng"), True, ".VnArial Narrow"))
check("quét: số chữ cần đổi", (s["to_change"], s["by_encoding"]), (7, {"tcvn3": 5, "vni": 2}))
k = F.apply(d, r)
check("đổi chữ, block, thuộc tính, kích thước", [ms[0].TextString, ms[2].TextString, ms[3].TextString, att.TextString, inb.TextString, ms[8].TextOverride],
      ["mặt bằng", "Công trình", "Mặt cắt", "Cầu Rồng", "cửa đi", "Rộng <>"])
check("giữ nguyên Ø20, chữ Unicode, xref", [ms[4].TextString, ms[5].TextString, inx.TextString], ["Ø20 a150", "Mặt bằng", tc("cửa sổ")])
check("font hẹp thành Arial 0,82, kể cả chữ không dấu", (old.face, old.Width, ms[1].ScaleFactor), ("Arial", F.NARROW, F.NARROW))
check("SHX không có dấu thành Arial, style mới không đụng", (romans.face, romans.Width, moi.face), ("Arial", 1.0, "Arial"))
check("CAD không nhận font: giữ chữ cũ và báo", (ms[6].TextString, k["failed"], k["styles_failed"]), (tc("đường"), 1, ["KET"]))
check("layer khoá được khoá lại", LOCK.Lock)
check("quét lại: chỉ còn chữ không đổi được", F.summary(F.scan(d))["to_change"], 1)


def small(texts, face="Arial", extra=()):
    st = Style(Name="S", face=face, fontFile="", BigFontFile="", Width=1.0)
    e = [Txt(ObjectName="AcDbText", TextString=x, StyleName="S", ScaleFactor=1.0) for x in texts]
    dd = O(TextStyles=Coll([st]), Layers=Coll([LOCK, *extra]), Regen=lambda n: None, Blocks=Coll([]))
    D.iter_space = lambda *_: iter(e)
    return dd, e, st


d, e, st = small(["M×N", "mái", "Bê tông", "Thép Ø20"])
check("bản vẽ Unicode có M×N: không đổi gì", F.scan(d)["plan"], [])
d, e, st = small([tc(x) for x in ("mặt bằng", "cửa đi", "nền đường", "bê tông")] + ["Maët baèng", tc("có")])
F.apply(d, F.scan(d))
check("bốn dòng TCVN3 lẫn một dòng VNI cùng kiểu chữ", [x.TextString for x in e], ["mặt bằng", "cửa đi", "nền đường", "bê tông", "Mặt bằng", "có"])


class Stuck(Txt):
    def __setattr__(self, k, v):
        if k == "TextString" and k in self.__dict__:
            raise RuntimeError("refused")
        super().__setattr__(k, v)


d, e, st = small([tc("mặt bằng"), tc("cửa đi")], ".VnTime")
e.append(Stuck(ObjectName="AcDbText", TextString=tc("nền"), StyleName="S", ScaleFactor=1.0))
k = F.apply(d, F.scan(d))
check("một chữ không ghi được: cả kiểu chữ trở về như cũ", (st.face, [x.TextString for x in e], k["changed"], k["styles_failed"]),
      (".VnTime", [tc("mặt bằng"), tc("cửa đi"), tc("nền")], 0, ["S"]))


class BadLayer:
    def __getattr__(self, n):
        raise RuntimeError("layer")


d, e, st = small([tc("mặt bằng")], ".VnTime", [BadLayer()])
with __import__("contextlib").suppress(Exception):
    F.apply(d, F.scan(d))
check("lỗi khi đọc layer khác: layer khoá vẫn được khoá lại", LOCK.Lock)
check("UNDO tắt thì không sửa", [F.undo_ready(O(GetVariable=lambda n, v=v: v)) for v in (0, 1, 5)], [False, True, True])
sys.exit(1 if bad else 0)
