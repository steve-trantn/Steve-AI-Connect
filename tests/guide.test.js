// Trang Hướng dẫn và ADSCivil BIM: nội dung đủ, câu mẫu gửi được, đường dẫn dùng thử an toàn. node tests/guide.test.js
const { GUIDE } = require('../chat/web/guide.js'), { ADSCIVIL } = require('../chat/web/adscivil.js');
let bad = 0; const check = (n, ok) => { console.log((ok ? 'PASS  ' : 'FAIL  ') + n); if (!ok) bad++; };
const ex = GUIDE.groups.flatMap(g => g[1]);
check(`hướng dẫn: ${ex.length} ví dụ, đủ tên và câu mẫu`, ex.length >= 10 && ex.every(e => e[0] && e[1].length > 20 && !e[1].includes('\n')));
check('hướng dẫn: tên ví dụ không trùng', new Set(ex.map(e => e[0])).size === ex.length);
check('hướng dẫn: có bước, mẹo, xử lý trục trặc', GUIDE.steps.length === 3 && GUIDE.tips.length && GUIDE.faq.length);
check('ADSCivil BIM: link để trống hoặc https', ADSCIVIL.trialUrl === '' || /^https:\/\//.test(ADSCIVIL.trialUrl));
{
  const fs = require('fs'), f = require('path').join(__dirname, '../chat/web', ADSCIVIL.image);
  check('ADSCivil BIM: ảnh có trong bộ cài và nhẹ (dưới 200 KB)', !ADSCIVIL.image || (fs.existsSync(f) && fs.statSync(f).size < 200000));
  const files = ADSCIVIL.clips.map(c => require('path').join(__dirname, '../chat/web', c[0]));
  check('ADSCivil BIM: đoạn phim có trong bộ cài, có chú thích, tổng dưới 2 MB', ADSCIVIL.clips.length >= 2 && ADSCIVIL.clips.every(c => c[1]) && files.every(x => fs.existsSync(x)) && files.reduce((s, x) => s + fs.statSync(x).size, 0) < 2e6);
  const ui = fs.readFileSync(require('path').join(__dirname, '../chat/web/ui.js'), 'utf8'), html = fs.readFileSync(require('path').join(__dirname, '../chat/web/index.html'), 'utf8');
  check('ADSCivil BIM: nút dùng thử nằm trên cùng, trang được phép chạy phim', /body\.replaceChildren\(el\('div', \{ className: 'aask' \}/.test(ui) && html.includes("media-src 'self'"));
  check('ADSCivil BIM: ngắn gọn, tối đa 6 ý', ADSCIVIL.points.length >= 4 && ADSCIVIL.points.length <= 6 && ADSCIVIL.points.every(p => p[0].length <= 32 && p[1].length <= 85));
}
// Mỗi nút trên ribbon mở một mục: khung chat trong CAD, cửa sổ riêng (CAD không có khung) đều phải biết mục đó
{
  const rd = f => require('fs').readFileSync(require('path').join(__dirname, '..', f), 'utf8');
  const parts = [...new Set([...rd('templates/SteveAI.lsp').matchAll(/steveai-open-in "+([a-z]+)"/g)].map(m => m[1]))];
  const panel = rd('chat/SteveAIPanel.cs').match(/Array\.IndexOf\(new\[\] \{([^}]+)\}/)[1], open = rd('app/SteveCADConnect.ps1').match(/ValidateSet\(([^)]*)\)\]\[string\]\$Open/)[1], gui = rd('app/gui.ps1');
  const web = rd('chat/web/ui.js');
  check('nút ribbon: đọc được danh sách mục', parts.length >= 7 && parts.includes('adscivil'));
  for (const p of parts) {
    check('nút ribbon "' + p + '": khung chat trong CAD nhận', panel.includes('"' + p + '"') && web.includes("'ui-" + p + "'"));
    if (p !== 'setup') check('nút ribbon "' + p + '": cửa sổ riêng nhận', open.includes("'" + p + "'") && gui.includes("'" + p + "' {"));
  }
}
process.exit(bad ? 1 : 0);
