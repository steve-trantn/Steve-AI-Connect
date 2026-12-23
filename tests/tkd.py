"""Chuyen file trac ngang .tkd -> NTD (server/stevecad/tkd.py). Dung file .tkd nho tu dung trong thu muc tam (khong co du lieu khach).
Usage: python tests/tkd.py <repo>"""
import math
import os
import struct
import sys
import tempfile

root = sys.argv[1]
sys.path.insert(0, os.path.join(root, 'server'))
from stevecad import tkd  # noqa: E402

bad = 0


def check(name, ok, info=''):
    global bad
    print(('PASS  ' if ok else 'FAIL  ') + 'tkd: ' + name + ('' if ok else '  ' + str(info)[:500]), flush=True)
    bad += not ok


def s(t):
    raw = t.encode('utf-16le')
    n = len(t)
    return b'\xff\xfe\xff' + (bytes([n]) if n < 255 else b'\xff' + struct.pack('<H', n)) + raw


def pts(rows):
    return '\r\n'.join('%.3f \t%.3f' % r[:2] + (' \t*' if len(r) > 2 else '') for r in rows) + '\r\n'


data = b'\xde\x07\0\0' + b'\0' * 60 + s('R=') + s('Isc=') + \
    s('H0') + s('0') + s('0.000') + s('20') + s(pts([(-10, 9.0), (-4, 9.5), (-2, 9.8, 1), (0, 10.0), (3, 10.2), (8, 10.4)])) + \
    s('H0+20') + s('0') + s('20') + s('') + s(pts([(-5, 9.1), (-1, 9.9), (2, 10.3), (6, 10.5)])) + \
    s('-3.500 \t4.000*\r\n3.500 \t4.000*\r\n') + s('CAO ' + 'x' * 300)

tmp = tempfile.mkdtemp(prefix='tkd-')
src = os.path.join(tmp, 'TUYENB.tkd')
open(src, 'wb').write(data)

coc = tkd.doc_tkd(src)
check('2 cọc, tên và lý trình', [(c['ten'], c['lt']) for c in coc] == [('H0', 0.0), ('H0+20', 20.0)], coc)
check('cao độ tim lấy đúng điểm có sẵn', abs(coc[0]['z'] - 10.0) < 1e-9, coc[0]['z'])
check('cao độ tim nội suy khi không có điểm ở tim', abs(coc[1]['z'] - (9.9 + (10.3 - 9.9) * 1 / 3)) < 1e-9, coc[1]['z'])
check('cột thứ 3 (dấu *) được đọc, bỏ qua', len(coc[0]['pts']) == 6, coc[0]['pts'])
check('dòng thiết kế (4.000*) không thành cọc', len(coc) == 2)

out = os.path.join(tmp, 'TUYENB_NTD')
dst, soc, sd, a, b, cb = tkd.chuyen(src, out)
L = open(dst, encoding='utf-8', newline='').read().split('\r\n')
check('đầu file NTD', L[:3] == ['TDN\tVersion 3.5', 'SYMBOLS\tND\tTD\tP\tTC\tNC', 'TYPEINPUT\t0\t0\t0\t0\t0'], L[:3])
check('kết quả: số cọc, số điểm, lý trình', (soc, sd, a, b, cb) == (2, 10, 0.0, 20.0, []), (soc, sd, a, b, cb))
check('cọc đi thẳng (π)', 'POLE\tH0\t0.000000\t10.000000\t0.00000\t0.000000\t%.12f' % math.pi in L, L[:5])
i = [k for k, l in enumerate(L) if l.startswith('POLE\tH0\t')][0]
j = [k for k, l in enumerate(L) if l.startswith('POLE\tH0+20')][0]
blk = [l.split('\t') for l in L[i + 1:j]]
check('bên trái từ tim ra ngoài, rồi bên phải tăng dần',
      [(x[0], x[1]) for x in blk] == [('TARGETL', '-2.000000'), ('TARGETL', '-4.000000'), ('TARGETL', '-10.000000'),
                                      ('TARGETR', '3.000000'), ('TARGETR', '8.000000')], blk)
check('điểm không mã ghi NOBLOCK', all(x[3] == 'NOBLOCK*0*' for x in blk), blk)

broken = os.path.join(tmp, 'HONG.tkd')
open(broken, 'wb').write(b'khong phai tkd')
try:
    tkd.chuyen(broken, os.path.join(tmp, 'x'))
    check('file lạ: báo lỗi', False)
except ValueError as e:
    check('file lạ: báo lỗi, không ghi', 'cau truc khong khop' in str(e) and not os.path.isdir(os.path.join(tmp, 'x')), e)

sys.exit(1 if bad else 0)
