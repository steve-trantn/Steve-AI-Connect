// Trang Hướng dẫn và ADSCivil BIM: nội dung đủ, câu mẫu gửi được, đường dẫn dùng thử an toàn. node tests/guide.test.js
const { GUIDE, CLAUDE_SIGNUP } = require('../chat/web/guide.js'), { ADSCIVIL } = require('../chat/web/adscivil.js');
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
// Trang Giới thiệu: nội dung đủ, đường dẫn https, giống cửa sổ Giới thiệu & ghi nguồn, mở được từ menu ⋯
{
  const { ABOUT } = require('../chat/web/about.js'), fs = require('fs'), path = require('path'), rd = f => fs.readFileSync(path.join(__dirname, '..', f), 'utf8');
  const core = rd('app/core.ps1'), P = ABOUT.product;
  check('giới thiệu: ba việc nhận làm, S-Studio có ảnh trong gói', ABOUT.points.length === 3 && P.points.length >= 3 && fs.existsSync(path.join(__dirname, '../chat/web', P.image)));
  check('giới thiệu: đường dẫn https, giống nhau ở khung chat và core.ps1', [ABOUT.facebook, P.url].every(u => /^https:\/\//.test(u) && core.includes("'" + u + "'")));
  check('giới thiệu: menu ⋯ mở được, trang được nạp trước ui.js', rd('chat/web/chat.js').includes("Ui.open('ui-about')") && rd('chat/web/ui.js').includes("'ui-about': [") && /about\.js.*ui\.js/.test(rd('chat/web/index.html')));
}
// Link đăng ký Claude: khung chat và phần mở tự động (core.ps1) phải cùng một địa chỉ
{
  const core = require('fs').readFileSync(require('path').join(__dirname, '../app/core.ps1'), 'utf8');
  check('đăng ký Claude: trang chính thức, không phải link giới thiệu, giống nhau ở khung chat và core.ps1', CLAUDE_SIGNUP === 'https://claude.ai/login' && core.includes("$script:ClaudeSignupUrl = '" + CLAUDE_SIGNUP + "'"));
}
process.exit(bad ? 1 : 0);
