// Bấm nút trên ribbon khi khung chat đang mở: lúc nào cũng phải có phản hồi. node tests/ask.test.js
const rd = f => require('fs').readFileSync(require('path').join(__dirname, '..', f), 'utf8');
let bad = 0; const check = (n, ok) => { console.log((ok ? 'PASS  ' : 'FAIL  ') + n); if (!ok) bad++; };
const src = (rd('chat/web/chat.js').match(/^function ask\(m\) \{[\s\S]*?^\}/m) || [''])[0];
function run(m, st) {   // the real ask() with everything around it replaced
  const log = [], sel = {};
  const f = new Function('Ui', 'Panels', '$', 'box', 'start', 'runSkill', 'st', `let { client, running, started, tables } = st; ${src}; ask(${JSON.stringify(m)}); return client;`);
  const client = f({ open: n => { if (/^ui-/.test(n)) { log.push('view'); return true; } return false; }, hide: () => log.push('hide') }, { open: () => false, hide() {} }, () => sel, { focus() {} },
    s => log.push('start:' + (s || '')), s => log.push('skill:' + s), Object.assign({ client: 'antigravity', running: false, started: false, tables: true }, st));
  return log.join(' ') + ' ' + client;
}
check('có hàm ask', !!src);
if (src) {
  check('đang xem trang giới thiệu, bấm Steve AI: mở trợ lý mặc định', run({ client: '', skill: '' }) === 'hide start: antigravity');
  check('bấm đúng trợ lý đang chọn mà chưa mở: mở nó', run({ client: 'antigravity', skill: '' }) === 'hide start: antigravity');
  check('bấm trợ lý khác: đổi và mở', run({ client: 'codex', skill: '' }, { running: true, started: true }) === 'hide start: codex');
  check('đang chat, bấm Steve AI: không mở lại phiên', run({ client: '', skill: '' }, { running: true, started: true }) === 'hide antigravity');
  check('trợ lý đang khởi động, bấm lần nữa: không mở hai lần', run({ client: '', skill: '' }, { started: true }) === 'hide antigravity');
  check('bấm skill: chạy skill', run({ client: '', skill: 'cong-3d' }) === 'hide skill:cong-3d antigravity');
  check('bấm Hướng dẫn: mở trang, không động tới trợ lý', run({ client: '', skill: 'ui-help' }) === 'view antigravity');
  check('chưa có trợ lý nào: không mở phiên rỗng', run({ client: '', skill: '' }, { client: '' }).trim() === 'hide');
}
check('khung trong CAD luôn báo cho trang khi bấm nút', /else \{ chat\.StandardInput\.WriteLine\(client \+ "\|" \+ skill\)/.test(rd('chat/SteveAIPanel.cs')));
check('mở lần đầu sau khi cài (cửa sổ ngoài): vào thẳng trợ lý, trang Hướng dẫn chỉ tự hiện trong CAD', /if \(inPanel\) \{\s*if \(!m\.skill && !localStorage\.guideSeen/.test(rd('chat/web/chat.js')));
// a sample waiting in the box while the assistant asks to sign in; and the green light
const kd = (rd('chat/web/chat.js').match(/box\.addEventListener\('keydown', (e => \{[\s\S]*?^\})\);/m) || [])[1];
function key(k, st) {
  const out = [];
  new Function('st', 'out', 'e', `let { held, menu } = st; const running = true, box = { value: st.box }, keys = { Enter: 'CR', ArrowDown: 'DOWN' }, menuShown = () => menu, pics = [], hist = [], hi = 0, hint = st.hint || '', single = () => !!st.one, put = s => out.push('put:' + s), sendBox = () => out.push('send'), post = m => out.push(m.d); (${kd})(e);`)(st, out, { key: k, preventDefault() {} });
  return out.join();
}
check('đăng nhập khi có câu mẫu chờ sẵn: Enter, mũi tên, số trả lời màn đăng nhập', key('Enter', { held: 'a', box: 'a', menu: true }) === 'CR' && key('ArrowDown', { held: 'a', box: 'a', menu: true }) === 'DOWN' && key('1', { held: 'a', box: 'a', menu: true }) === '1');
check('đã đăng nhập, hoặc đã sửa câu mẫu: Enter gửi câu', key('Enter', { held: 'a', box: 'a', menu: false }) === 'send' && key('Enter', { held: 'a', box: 'ab', menu: true }) === 'send');
// one input box: the assistant's own input line is hidden, its keys are ours
check('một ô nhập: ô trống, trợ lý không hỏi: Enter không gửi nhầm câu gợi ý, Tab lấy câu gợi ý', key('Enter', { box: '', one: true, hint: 'vẽ' }) === '' && key('Tab', { box: '', one: true, hint: 'vẽ' }) === 'put:vẽ');
check('trợ lý đang hỏi: Enter, mũi tên vẫn trả lời', key('Enter', { box: '' }) === 'CR' && key('ArrowDown', { box: '' }) === 'DOWN');
const grab = n => (rd('chat/web/chat.js').match(new RegExp('^function ' + n + '\\([\\s\\S]*?^\\}', 'm')) || [''])[0];
const composer = new Function(grab('composer') + '; return composer;')(), statusText = new Function(grab('statusText') + '; return statusText;')(), R = '─'.repeat(40);
// the screens below are copied from the real programs (31/12/2026)
const cc = ['● Xong.', '', R, '❯ Try "fix typecheck errors"', R, '   ▸ Steve-CAD-AI', '  ⏵⏵ auto mode on (shift+tab to cycle)', ''], cx = ['Hi', R, '› Ask Codex to do anything', R, '  GPT-6.3 Astra high · ~\\Steve-CAD-AI', '  ← for agents · ? for shortcuts'], ag = ['Hi', R, '>', R, '? for shortcuts        auto · Gemini Helium · high', '', ''];
check('nhận ra ô nhập của Claude Code, Codex, Antigravity', [cc, cx, ag].map(s => (composer(s) || {}).top).join() === '2,1,1');
const ghost = (text, cur, st = {}) => new Function('text', 'cur', 'st', `const row = { length: text.length, getCell: x => ({ getChars: () => text[x], isDim: () => !!st.dim, isInverse: () => false, isFgDefault: () => !st.colour }) }, line = () => text, term = { buffer: { active: { baseY: 0, cursorY: 0, cursorX: cur, getLine: () => row } } }; ${grab('ghostOnly')}; return ghostOnly({ from: 0, to: 0 });`)(text, cur, st);
check('chữ gợi ý (mờ, có màu, hoặc không màu mà con trỏ đứng trước) thì giấu; chữ gõ thật thì hiện', ghost('> Auto mode: edits', 2) && ghost('❯ Try "x"', 9, { dim: true }) && ghost('> Auto', 6, { colour: true }) && !ghost('> ab cd', 7));
check('màn hỏi, đăng nhập, bảng trong câu trả lời: không giấu gì', !composer(['Do you want to proceed?', '❯ 1. Yes', '  2. No']) && !composer([R, 'Mục   Khối lượng', R, 'Hết bảng']) && !composer([R, '/model   chọn', '/mcp', '/a', '/b', '/c', '/d']) && !composer([]));
check('câu dài nhiều dòng trong ô của trợ lý vẫn nhận ra', composer(['a', R, '❯ một', '  hai', '  ba', R, '  ⏵⏵ plan mode on']).to === 4);
check('chế độ của trợ lý hiện bằng tiếng Việt', statusText('claudecode', composer(cc).status) === 'Tự làm' && statusText('claudecode', ['⏸ plan mode on (shift+tab to cycle)']) === 'Chỉ lập kế hoạch' && statusText('claudecode', ['⏵⏵ accept edits on']) === 'Tự sửa file' && statusText('claudecode', ['? for shortcuts']) === 'Hỏi trước khi làm' && statusText('codex', composer(cx).status) === 'GPT-6.3 Astra high' && statusText('antigravity', composer(ag).status) === 'auto · Gemini Helium · high');
check('có bản mới mà không có gì để chọn: không hiện dòng dịch', (() => { const v = new Function(rd('chat/web/chat.js').match(/^const VI = \[[\s\S]*?^\];/m)[0] + ' return VI;')(), f = s => v.some(([x, t]) => /bản mới/.test(t) && x.test(s)); return !f('Update available · run winget upgrade Anthropic.ClaudeCode') && f('Update available!\n 1. Update now\n 2. Skip'); })());
check('ảnh dán: trang gửi, chương trình lưu trong Steve-CAD-AI', /post\(\{ t: 'pic'/.test(rd('chat/web/chat.js')) && /case "pic":/.test(rd('chat/SteveAIChat.cs')) && rd('chat/SteveAIChat.cs').includes('@"Steve-CAD-AI\\Anh"'));
const sh = (rd('chat/web/chat.js').match(/^function shown\(\) \{[\s\S]*?^\}/m) || [''])[0];
const light = lines => new Function('lines', `let loading = true, r = 'chờ'; const docName = '', state = (t, c) => { r = c; }, term = { buffer: { active: { length: lines.length, getLine: i => ({ translateToString: () => lines[i] }) } } }; ${sh}; shown(); return r;`)(lines);
check('đèn xanh chỉ sau khi trợ lý hiện chữ', light(['', '  ']) === 'chờ' && light(['', 'Hi']) === 'on');
process.exit(bad ? 1 : 0);
