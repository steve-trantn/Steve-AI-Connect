"""Doc file trac ngang .tkd (so lieu tuyen, moi coc co ten, ly trinh va cac diem mat dat tu nhien) va ghi NTD cho ADSCivil.
Khong can AI. File .tkd luu cac chuoi dang (0xFFFE 0xFF, do dai, UTF-16); moi coc la 4 chuoi
ten coc, so km, ly trinh cong don, be rong, roi chuoi cac diem 'khoang cach<TAB>cao do' (CRLF) tu trai sang phai.
Cao do thiet ke, ranh, ho ga, cong trong file khong dua vao NTD (NTD chi chua mat dat)."""
import math
import os
import re
import struct

# 'khoang cach<TAB>cao do', mot so diem co them cot thu 3 (dau * danh dau diem, khong dua vao NTD)
_DIEM = re.compile(r'^\s*-?\d+(\.\d+)?\s*\t\s*-?\d+(\.\d+)?\s*(\t\s*\S*\s*)?$')


def doc_chuoi(b):
    """Moi chuoi dang '\\xff\\xfe\\xff' + do dai (1 byte, hoac 0xFF roi 2 byte) + UTF-16LE."""
    out, i = [], 0
    while True:
        j = b.find(b'\xff\xfe\xff', i)
        if j < 0 or j + 4 > len(b):
            return out
        p = j + 4
        n = b[j + 3]
        if n == 0xFF:
            n = struct.unpack_from('<H', b, p)[0]
            p += 2
        if p + 2 * n > len(b):
            raise ValueError('cau truc khong khop: chuoi bi cat tai byte %d' % j)
        out.append(b[p:p + 2 * n].decode('utf-16le', 'replace'))
        i = p + 2 * n


def doc_tkd(path):
    """-> danh sach coc: dict(ten, lt, z, pts) voi pts = [(khoang cach, cao do)] tu trai sang phai; z = cao do tai tim."""
    b = open(path, 'rb').read()
    if b'\xff\xfe\xff' not in b:
        raise ValueError('cau truc khong khop: khong phai file .tkd')
    S = doc_chuoi(b)
    coc = []
    for k, s in enumerate(S):
        lines = [l for l in s.replace('\r', '').split('\n') if l.strip()]
        if len(lines) < 2 or not all(_DIEM.match(l) for l in lines):
            continue
        if k < 4:
            raise ValueError('cau truc khong khop: thieu ten coc truoc cac diem')
        ten, _km, lt, _w = S[k - 4:k]
        try:
            lt = float(lt)
        except ValueError:
            raise ValueError('cau truc khong khop: ly trinh coc "%s" la "%s"' % (ten, lt))
        pts = sorted((float(t[0]), float(t[1])) for t in (l.split('\t') for l in lines))
        z = None
        for (x1, y1), (x2, y2) in zip(pts, pts[1:]):
            if x1 <= 0 <= x2:
                z = y1 if x2 == x1 else y1 + (y2 - y1) * (0 - x1) / (x2 - x1)
                break
        if z is None:
            z = min(pts, key=lambda p: abs(p[0]))[1]
        coc.append(dict(ten=ten.strip(), lt=lt, z=z, pts=pts))
    if not coc:
        raise ValueError('cau truc khong khop: khong tim thay coc nao')
    return coc


def ghi_ntd(coc, dst):
    L = ['TDN\tVersion 3.5', 'SYMBOLS\tND\tTD\tP\tTC\tNC', 'TYPEINPUT\t0\t0\t0\t0\t0']
    for c in coc:
        L.append('POLE\t%s\t%.6f\t%.6f\t0.00000\t0.000000\t%.12f' % (c['ten'], c['lt'], c['z'], math.pi))
        # NTD: diem moi ben di tu tim ra ngoai
        for x, y in reversed([p for p in c['pts'] if p[0] < 0]):
            L.append('TARGETL\t%.6f\t%.6f\tNOBLOCK*0*' % (x, y))
        for x, y in [p for p in c['pts'] if p[0] > 0]:
            L.append('TARGETR\t%.6f\t%.6f\tNOBLOCK*0*' % (x, y))
    txt = '\r\n'.join(L) + '\r\n'
    try:
        data = txt.encode('cp1252')
    except UnicodeEncodeError:
        data = txt.encode('utf-8')
    open(dst, 'wb').write(data)


def chuyen(src, out_dir):
    """-> (duong dan .ntd, so coc, so diem, ly trinh dau, ly trinh cuoi, canh bao)"""
    coc = doc_tkd(src)
    os.makedirs(out_dir, exist_ok=True)
    dst = os.path.join(out_dir, os.path.splitext(os.path.basename(src))[0] + '.ntd')
    ghi_ntd(coc, dst)
    lts = [c['lt'] for c in coc]
    canh_bao = []
    if any(b <= a for a, b in zip(lts, lts[1:])):
        canh_bao.append('ly trinh cac coc khong tang dan, can kiem tra file goc')
    return dst, len(coc), sum(len(c['pts']) for c in coc), lts[0], lts[-1], canh_bao
