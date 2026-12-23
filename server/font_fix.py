"""Nut 'Sua font' tren ribbon Steve AI (lenh SUAFONT trong CAD). Khong can AI, khong can tai khoan, khong gui gi ra ngoai.
pythonw font_fix.py zwcad|autocad <HWND cua cua so CAD>
Quet ban ve dang mo, cho xem truoc, hoi, roi doi chu TCVN3 / VNI sang Unicode trong MOT buoc UNDO. Khong luu file."""
import ctypes
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
TITLE = 'Steve AI: sửa font tiếng Việt'
INFO, ASK, WARN = 0x40, 0x24, 0x30   # icons; ASK = Yes / No


def box(text, kind=INFO):
    return ctypes.windll.user32.MessageBoxW(0, text, TITLE, kind | 0x10000 | 0x40000)   # to the front, on top


def question(s, name):
    enc = ' và '.join({'tcvn3': 'TCVN3 (.VnTime…)', 'vni': 'VNI', 'mtext': 'font cũ trong MTEXT'}[k] for k in s['by_encoding'])
    t = 'Bản vẽ %s: có %d chữ dùng bảng mã cũ%s, trên tổng số %d chữ đã xem.\n' % (name, s['to_change'], ': ' + enc if enc else '', s['texts_checked'])
    if s['fonts']:
        t += '%d kiểu chữ sẽ đổi sang Arial, Times New Roman hoặc Courier New.\n' % len(s['fonts'])
    if s['samples']:
        t += '\nXem trước:\n' + '\n'.join('•  %s\n    →  %s' % (x['before'], x['after']) for x in s['samples'])
    return t + '\n\nChuyển cả bản vẽ sang Unicode? File chưa bị lưu, gõ U để hoàn tác.'


def result(k):
    t = 'Đã chuyển %d chữ và %d kiểu chữ sang Unicode.' % (k['changed'], k['fonts_changed'])
    if k['styles_failed']:
        t += '\n\nGiữ nguyên %d chữ vì CAD không cho sửa, thuộc kiểu chữ: %s.' % (k['failed'], ', '.join(k['styles_failed'][:8]))
    if k['layers_left_unlocked']:
        t += '\n\nLayer chưa khoá lại được: ' + ', '.join(map(str, k['layers_left_unlocked'][:8])) + '.'
    return t + '\n\nNên xem lại các chữ dài trong khung tên và bảng, vì font mới có thể rộng hơn.\nChưa ưng thì gõ U trong CAD. Bản vẽ chưa được lưu.'


def main():
    import pythoncom
    from stevecad import com, errlog, fontfix
    from stevecad.drawing import cmd_active, undo_group
    pythoncom.CoInitialize()
    cad, hwnd = sys.argv[1], int(sys.argv[2])
    try:
        app = next((c['app'] for c in com.Connection(cad).running() if int(c['app'].HWND) == hwnd), None)
        if app is None:
            box('Không nối được với CAD. Đóng các hộp thoại đang mở, bấm Esc rồi thử lại.', WARN)
            return 1
        d = app.ActiveDocument
        if not fontfix.undo_ready(d):
            box('Chức năng hoàn tác (UNDO) của bản vẽ này đang tắt nên chưa sửa gì. Gõ UNDO, chọn All để bật rồi thử lại.', WARN)
            return 1
        r = fontfix.scan(d)
        if not r['plan'] and not r['fonts']:
            box('Không thấy chữ dùng font cũ (TCVN3, VNI) trong bản vẽ này. Không có gì phải sửa.\n\nChữ nằm trong bản vẽ tham chiếu (xref) thì mở file đó ra để sửa.')
            return 0
        if box(question(fontfix.summary(r), d.Name), ASK) != 6:
            return 0
        if cmd_active(d):
            box('CAD đang dở một lệnh. Bấm Esc trong CAD rồi bấm lại nút Sửa font.', WARN)
            return 1
        if app.ActiveDocument.FullName != d.FullName or app.ActiveDocument.Name != d.Name:
            box('Bạn đã chuyển sang bản vẽ khác nên chưa sửa gì. Mở lại bản vẽ cần sửa rồi bấm Sửa font.', WARN)
            return 1
        with undo_group(d):
            k = fontfix.apply(d, r)
        box(result(k), WARN if k['styles_failed'] or k['layers_left_unlocked'] else INFO)
        return 0
    except Exception as e:
        errlog.record('font_fix ' + cad, e)
        box('Không sửa được: %s\n\nBấm Esc trong CAD rồi thử lại. Nếu bản vẽ đã đổi một phần, gõ U để hoàn tác.' % com.com_message(e), WARN)
        return 1


if __name__ == '__main__':
    sys.exit(main())
