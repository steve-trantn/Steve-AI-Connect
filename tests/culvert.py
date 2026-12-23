"""Culvert library + build plan, no CAD. Usage: python tests/culvert.py <repo>"""
import os, sys
sys.path.insert(0, os.path.join(sys.argv[1], 'server'))
sys.modules.setdefault('pythoncom', type(sys)('pythoncom'))
import importlib.util
spec = importlib.util.spec_from_file_location('culvert_plan', os.path.join(sys.argv[1], 'server', 'stevecad', 'culvert_plan.py'))
cp = importlib.util.module_from_spec(spec); spec.loader.exec_module(cp)
bad = 0
def check(n, ok, info=''):
    global bad
    print(('PASS  ' if ok else 'FAIL  ') + 'culvert: ' + n + ('' if ok else '  ' + str(info)[:300]), flush=True); bad += not ok
lib = cp.library()
check('thư viện 33 loại, id không trùng, đủ khoá đơn vị mm', len(lib) == 33 and all('segLength' not in t for t in lib.values()))
check('mọi loại lập được kế hoạch', all(cp.plan(t, {'name': 'T', 'x': '0', 'y': '0', 'l': '12000'}) for t in lib.values()))
r = cp.plan(cp.find_type('tron-d1000'), {'name': 'C1', 'x': '0', 'y': '0', 'l': '12000'})
check('cống tròn có thân + 2 đầu, không thép', r['kg'] == 0 and sum(s['op'] == 'extrude' for s in r['steps']) > 10, r['kg'])
b = cp.plan(cp.find_type('HOP-TC-2000x2000'), {'name': 'C2', 'x': '0', 'y': '0', 'l': '12000'})
check('hộp đổ tại chỗ có thép, kg > 0', b['kg'] > 100 and len(b['rebar']) == 2, b['kg'])
n = cp.plan(cp.find_type('HOP-TC-2000x2000'), {'name': 'C3', 'x': '0', 'y': '0', 'l': '12000', 'rebar': '0'})
check('rebar=0 tắt thép', n['kg'] == 0)
o = cp.plan(cp.find_type('HOP-TC-2000x2000'), {'name': 'C4', 'x': '0', 'y': '0', 'l': '12000', 'wall_t': '300'})
check('cột wall_t ghi đè loại cống', o['section']['W'] > b['section']['W'])
for row, msg in (({'type': 'XXX'}, 'Không có loại'), ({'x': '0', 'y': '0', 'l': '800'}, 'quá ngắn'), ({'x': '0', 'y': '0', 'l': '9000', 'foo': '1'}, 'không phải thông số')):
    try:
        cp.plan(cp.find_type(row.pop('type', 'TRON-D1000')), dict(row, name='E')); check('báo lỗi: ' + msg, False)
    except cp.PlanError as e:
        check('báo lỗi: ' + msg, msg in str(e), e)
check('CSV dấu ; và số thập phân phẩy', cp.parse_rows('name;type;x;y;l\nA;TRON-D1000;1,5;2;3000')[0]['x'] == '1,5')
h = cp.plan(cp.find_type('HOP-TC-2000x2400'), {'name': 'H', 'x': '0', 'y': '0', 'l': '3000', 'rebar': '1'})
check('hộp 2x2,4: đầu loa (không còn tường đầu tròn)', any('Tường cánh' in s.get('part', '') for s in h['steps']) and not any('Tường đầu' in s.get('part', '') for s in h['steps']))
r2 = cp.plan(cp.find_type('HOP-TC-2000x2400'), {'name': 'H', 'x': '0', 'y': '0', 'l': '3000', 'hoop_d': '16', 'hoop_s': '150', 'long_d': '14'})
check('đổi thép trong bảng: Ø16 a150', any('Ø16 a150' in x[0] for x in r2['rebar']) and r2['kg'] > h['kg'], r2['rebar'])
ek = cp.end_keys(cp.find_type('TRON-D1250')['up'])
check('tên cột ghi đè đầu cống có hw_h, wing_s_far', 'hw_h' in ek and 'wing_s_far' in ek)
r3 = cp.plan(cp.find_type('TRON-D1250'), {'name': 'G', 'x': '0', 'y': '0', 'l': '9000', 'up_hw_h': '1500'})
check('up_hw_h chỉ đổi đầu thượng lưu', r3['steps'] != cp.plan(cp.find_type('TRON-D1250'), {'name': 'G', 'x': '0', 'y': '0', 'l': '9000'})['steps'])
m = cp.plan(cp.find_type('TRON-D1250'), {'name': 'M', 'x': '0', 'y': '0', 'l': '46450', 'manholes': '6571|39879'})
bar = [s for s in m['steps'] if s['op'] == 'extrude' and s['number']][0]['pieces']
check('hố thu: bỏ đốt tại tâm hố (đốt 7 và 40), còn 44 đốt', len(bar) == 44 and [6060, 7060] not in bar and [39390, 40390] not in bar, len(bar))
crd = [s for s in m['steps'] if s['op'] == 'extrude' and s['part'] == 'Móng cống lắp ghép'][0]['pieces']
check('hố thu: gối cống ngắt ở hai hố', crd == [[943, 5671.0], [7471.0, 38979.0], [40779.0, 45507.0]], crd)
check('hố thu: đủ 7 bộ phận mỗi hố', sum(1 for s in m['steps'] if s['op'] == 'extrude' and 'hố thu' in s['part']) == 14)
m2 = cp.plan(cp.find_type('TRON-D1250'), {'name': 'M', 'x': '0', 'y': '0', 'l': '46450', 'manholes': '6571', 'mh_neck_z_top': '2500', 'cradle_first': '950'})
check('mục used trả số đã dùng, kể cả cột ghi đè mh_/cradle_', m2['used']['mh_neck_z_top'] == 2500 and m2['used']['cradle_first'] == 950 and 'up_hw_h' in m2['used'])
for row, msg in (({'manholes': '100'}, 'ngoài thân cống'), ({'type': 'TRON-D1000', 'manholes': '5000'}, 'chưa có kích thước hố thu')):
    try:
        cp.plan(cp.find_type(row.pop('type', 'TRON-D1250')), dict(row, name='E', x='0', y='0', l='12000')); check('báo lỗi: ' + msg, False)
    except cp.PlanError as e:
        check('báo lỗi: ' + msg, msg in str(e), e)
sys.exit(1 if bad else 0)
