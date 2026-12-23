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
  new Function('st', 'out', 'e', `let { held, menu } = st; const running = true, box = { value: st.box }, keys = { Enter: 'CR', ArrowDown: 'DOWN' }, menuShown = () => menu, sendBox = () => out.push('send'), post = m => out.push(m.d); (${kd})(e);`)(st, out, { key: k, preventDefault() {} });
  return out.join();
}
check('đăng nhập khi có câu mẫu chờ sẵn: Enter, mũi tên, số trả lời màn đăng nhập', key('Enter', { held: 'a', box: 'a', menu: true }) === 'CR' && key('ArrowDown', { held: 'a', box: 'a', menu: true }) === 'DOWN' && key('1', { held: 'a', box: 'a', menu: true }) === '1');
check('đã đăng nhập, hoặc đã sửa câu mẫu: Enter gửi câu', key('Enter', { held: 'a', box: 'a', menu: false }) === 'send' && key('Enter', { held: 'a', box: 'ab', menu: true }) === 'send');
const sh = (rd('chat/web/chat.js').match(/^function shown\(\) \{[\s\S]*?^\}/m) || [''])[0];
const light = lines => new Function('lines', `let loading = true, r = 'chờ'; const docName = '', state = (t, c) => { r = c; }, term = { buffer: { active: { length: lines.length, getLine: i => ({ translateToString: () => lines[i] }) } } }; ${sh}; shown(); return r;`)(lines);
check('đèn xanh chỉ sau khi trợ lý hiện chữ', light(['', '  ']) === 'chờ' && light(['', 'Hi']) === 'on');
process.exit(bad ? 1 : 0);
