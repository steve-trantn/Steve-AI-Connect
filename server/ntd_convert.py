"""Nut 'Sang NTD' tren ribbon Steve AI (lenh CHUYENNTD trong CAD). Khong can AI, khong can tai khoan.
pythonw ntd_convert.py <file.tkd | file.tdtn>
Ra <ten>_NTD\\<ten>.ntd canh file goc, hien hop thoai ket qua, mo thu muc."""
import contextlib
import ctypes
import importlib.util
import io
import os
import subprocess
import sys

here = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, here)


def hop_thoai(noi_dung, loi=False):
    ctypes.windll.user32.MessageBoxW(0, noi_dung, 'Steve AI: chuyển sang NTD', 0x10 if loi else 0x40)


def tdtn(src, out_dir):
    p = os.path.join(here, 'skills', 'tdtn2ntd', 'scripts', 'tdtn2ntd.py')
    sp = importlib.util.spec_from_file_location('tdtn2ntd', p)
    m = importlib.util.module_from_spec(sp)
    sp.loader.exec_module(m)
    mp = m.ban_ma_mac_dinh()
    import json
    cmap = json.load(open(mp, encoding='utf-8-sig')) if mp else {}
    coc = m.doc_tdtn(src)
    buf = io.StringIO()
    os.makedirs(out_dir, exist_ok=True)
    with contextlib.redirect_stdout(buf):
        m.chuyen(src, out_dir, cmap, set(), False)
    dst = os.path.join(out_dir, os.path.splitext(os.path.basename(src))[0] + '.ntd')
    canh_bao = [l.strip() for l in buf.getvalue().splitlines() if 'CANH BAO' in l or 'goc TDT' in l]
    return dst, len(coc), sum(len(c['trai']) + len(c['phai']) for c in coc), coc[0]['lt'], coc[-1]['lt'], canh_bao


def main():
    if len(sys.argv) < 2:
        return 2
    src = os.path.abspath(sys.argv[1])
    ten = os.path.splitext(os.path.basename(src))[0]
    ext = os.path.splitext(src)[1].lower()
    out_dir = os.path.join(os.path.dirname(src), ten + '_NTD')
    try:
        if ext == '.tkd':
            from stevecad import tkd
            kq = tkd.chuyen(src, out_dir)
        elif ext == '.tdtn':
            kq = tdtn(src, out_dir)
        else:
            raise ValueError('chỉ chuyển được file .tkd hoặc .tdtn')
    except Exception as e:
        goi_y = ('\n\nFile này có thể do phiên bản phần mềm khác tạo ra. Gửi file cho Steve để được hỗ trợ.'
                 if 'cau truc khong khop' in str(e) else '')
        hop_thoai('Không chuyển được file:\n%s\n\n%s%s' % (src, e, goi_y), True)
        return 1
    dst, soc, sd, a, b, cb = kq
    msg = 'Đã chuyển xong.\n\nFile NTD: %s\nSố cọc: %d, số điểm: %d\nLý trình: %.1f → %.1f m\n\n' % (dst, soc, sd, a, b)
    msg += 'Mọi cọc đi thẳng (không có góc chuyển hướng); số liệu NTD chỉ gồm mặt đất tự nhiên.' if ext == '.tkd' else 'Mã địa vật và góc đã đổi như skill TDT sang NTD.'
    if cb:
        msg += '\n\nLưu ý:\n' + '\n'.join(cb[:6])
    hop_thoai(msg)
    subprocess.Popen(['explorer.exe', '/select,', dst])
    return 0


if __name__ == '__main__':
    sys.exit(main())
