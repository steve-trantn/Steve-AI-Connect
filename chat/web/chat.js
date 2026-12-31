'use strict';
const host = window.chrome.webview, $ = id => document.getElementById(id);
const post = m => host.postMessage(m);
let size = +(localStorage.font || 13), running = false, client = '', skills = [], inPanel = false, tables = false, started = false, docName = '', loading = false, held = '';
const term = new Terminal({ fontFamily: 'Cascadia Mono, Consolas, monospace', fontSize: size, cursorBlink: true, scrollback: 8000,
  // the assistants print hints in dim grey (Antigravity: "? for shortcuts", account line): lighter grey and a minimum
  // contrast so faint text stays readable on the dark panel
  theme: { background: '#0d1421', foreground: '#e6edf6', cursor: '#60a5fa', selectionBackground: '#2b4a7d', brightBlack: '#9aa8bb' },
  minimumContrastRatio: 4.5,
  linkHandler: { activate: (e, u) => post({ t: 'link', u }) } });
const fit = new FitAddon.FitAddon();
term.loadAddon(fit); term.open($('term')); fit.fit();
term.onData(d => running && post({ t: 'in', d }));
let rs = 0;
new ResizeObserver(() => { clearTimeout(rs); rs = setTimeout(() => { try { fit.fit(); } catch (e) {} }, 60); }).observe($('term'));
term.onResize(s => post({ t: 'size', cols: s.cols, rows: s.rows }));
// Ctrl+C copies when text is selected, Ctrl+V pastes
term.attachCustomKeyEventHandler(e => {
  if (e.type === 'keydown' && e.ctrlKey && e.key.toLowerCase() === 'c' && term.hasSelection()) { navigator.clipboard.writeText(term.getSelection()); term.clearSelection(); return false; }
  if (e.ctrlKey && e.key.toLowerCase() === 'v') return false;
  return true;
});

function state(text, cls) { $('state').textContent = text; $('state').title = text; $('dot').className = cls || ''; }
function setRun(on) { running = on; $('send').disabled = !on; }
function start(skill, resume) {
  started = true; loading = false; term.reset(); setRun(false); state('Đang mở…');
  post({ t: 'start', client, skill: skill || '', resume: !!resume });
  box.focus();
}
// Vietnamese input methods misbehave inside terminals, so typing happens in a normal text box and is pasted as one block
function send(text) {
  text = text.replace(/\r\n?/g, '\n').replace(/[\x00-\x08\x0b-\x1f\x7f]/g, '').trim();
  if (!text || !running) return false;
  post({ t: 'in', d: text[0] === '/' && !text.includes('\n') ? text : '\x1b[200~' + text + '\x1b[201~' });   // /commands are typed, not pasted
  setTimeout(() => post({ t: 'in', d: '\r' }), 250);
  term.scrollToBottom();
  return true;
}
let lastSkill = '', lastAt = 0;
function runSkill(name) {
  Ui.hide(); Panels.hide();   // a table left open would cover the answer
  // impatient clicks: the same skill again within 15 s is not sent twice
  if (name === lastSkill && Date.now() - lastAt < 15000 && started) { state('Đã gửi skill này, trợ lý đang xử lý…', running ? 'on' : ''); return; }
  lastSkill = name; lastAt = Date.now();
  if (!running) { start(name); return; }
  send(client === 'claudecode' ? '/' + name : 'Dùng skill ' + name + ': gọi tool get_skill với name=' + name + ' của server CAD đang nối, đọc hướng dẫn rồi làm theo từng bước. Hỏi tôi thông tin còn thiếu trước khi vẽ.');
}
// green light only when the assistant has put something on the screen: some need 10-20 s
function shown() {
  if (!loading) return;
  const b = term.buffer.active;
  for (let i = 0; i < b.length; i++) if (b.getLine(i).translateToString(true).trim()) { loading = false; state(docName, 'on'); return; }
}
// a command in the CAD asked for an assistant and / or a skill while the panel is open
function ask(m) {
  if (Ui.open(m.skill)) return;
  Ui.hide();
  if (tables && Panels.open(m.skill)) return;
  Panels.hide();
  if (m.client && m.client !== client) { client = m.client; $('client').value = client; start(m.skill); }
  else if (m.skill) runSkill(m.skill);
  else if (client && !running && !started) start();   // a view (help, ADSCivil BIM) was opened first: no assistant yet
  box.focus();
}
const box = $('box');
function grow() { box.style.height = '30px'; if (box.scrollHeight > 32) box.style.height = Math.min(box.scrollHeight + 2, 120) + 'px'; }
function sendBox() { if (send(box.value)) { box.value = ''; grow(); } box.focus(); }
box.addEventListener('input', grow);
const keys = { ArrowUp: '\x1b[A', ArrowDown: '\x1b[B', ArrowLeft: '\x1b[D', ArrowRight: '\x1b[C', Escape: '\x1b', Enter: '\r', Tab: '\t' };
// the numbered question an assistant shows (sign-in, permission)
function menuShown() {
  const b = term.buffer.active;
  for (let i = 0; i < term.rows; i++) { const l = b.getLine(b.viewportY + i); if (l && /^\s*[❯›>]\s*\d\.\s/.test(l.translateToString(true))) return true; }
  return false;
}
box.addEventListener('keydown', e => {
  if (e.isComposing) return;
  // a sample waits in the box while the assistant asks to sign in: the keys answer the question, the sample stays
  if (held && box.value === held && running && !e.ctrlKey && !e.altKey && !e.shiftKey && (/^(Arrow(Up|Down)|Enter)$/.test(e.key) || /^[1-9]$/.test(e.key)) && menuShown()) { e.preventDefault(); post({ t: 'in', d: keys[e.key] || e.key }); return; }
  if (e.key === 'Enter' && !e.shiftKey && box.value.trim()) { e.preventDefault(); sendBox(); return; }
  if (e.key === 'Escape' && running) { e.preventDefault(); post({ t: 'in', d: '\x1b' }); return; }
  if (box.value || !running || e.ctrlKey || e.altKey) return;
  const seq = e.key === 'Tab' && e.shiftKey ? '\x1b[Z' : keys[e.key];
  if (seq && !(e.key === 'Enter' && e.shiftKey)) { e.preventDefault(); post({ t: 'in', d: seq }); }
});
// digits 1-9 answer a question of the assistant when the box is empty and the terminal shows a numbered menu
box.addEventListener('beforeinput', e => {
  if (!running || box.value || !/^[1-9]$/.test(e.data || '')) return;
  if (menuShown()) { e.preventDefault(); post({ t: 'in', d: e.data }); }
});
$('send').onclick = sendBox;
$('new').onclick = () => start();
$('client').onchange = () => { client = $('client').value; start(); };
const zoom = d => { size = Math.max(9, Math.min(24, size + d)); localStorage.font = size; term.options.fontSize = size; fit.fit(); };

// ---------- popup menus ----------
const pop = $('pop');
function popup(btn, items, up) {
  if (!pop.hidden && pop.owner === btn) { pop.hidden = true; return; }
  pop.owner = btn;
  pop.replaceChildren(...items.map(i => {
    if (i.head) { const h = document.createElement('h4'); h.textContent = i.head; return h; }
    const b = document.createElement('button'); b.textContent = i.text; b.disabled = !!i.off;
    if (i.sub) { const s = document.createElement('small'); s.textContent = i.sub; b.append(s); }
    b.onclick = () => { if (!i.keep) pop.hidden = true; i.act(); };
    return b;
  }));
  pop.hidden = false;
  const r = btn.getBoundingClientRect();
  pop.style.left = Math.max(4, Math.min(r.left, innerWidth - pop.offsetWidth - 4)) + 'px';
  pop.style.top = up ? 'auto' : r.bottom + 2 + 'px';
  pop.style.bottom = up ? innerHeight - r.top + 2 + 'px' : 'auto';
}
addEventListener('pointerdown', e => { if (!pop.hidden && !pop.contains(e.target) && e.target !== pop.owner) pop.hidden = true; }, true);
addEventListener('keydown', e => { if (e.key === 'Escape' && !pop.hidden) { pop.hidden = true; e.stopPropagation(); } }, true);
addEventListener('blur', () => { pop.hidden = true; });
// prompts are put in the box so the person can finish the sentence before sending
const fill = p => { held = box.value = p; grow(); box.focus(); box.setSelectionRange(p.length, p.length); };
$('add').onclick = () => popup($('add'), [
  ...(tables ? [{ head: 'Bảng (không tốn lượt AI)' }, ...skills.filter(s => Panels.has(s.name)).map(s => ({ text: s.title, act: () => Panels.open(s.name) }))] : []),
  { head: 'Skill (nhờ AI)' }, ...skills.filter(s => !tables || !Panels.has(s.name)).map(s => ({ text: s.title || s.name, sub: s.description, act: () => runSkill(s.name) })),
  { head: 'Câu gợi ý' }, ...[['Với đối tượng đang chọn, hãy…', 'Với các đối tượng tôi đang chọn trong CAD, hãy '],
    ['Liệt kê layer', 'Bản vẽ đang mở có những layer nào, mỗi layer bao nhiêu đối tượng?'], ['Đếm block', 'Đếm số lượng từng loại block trong bản vẽ.'],
    ['Tổng chiều dài, diện tích', 'Tính tổng chiều dài và diện tích các polyline tôi đang chọn.'],
    ['Tìm đối tượng trùng', 'Tìm các đối tượng bị trùng nhau (chưa xoá).']].map(([text, p]) => ({ text, act: () => fill(p) })),
], true);
$('more').onclick = () => popup($('more'), [
  { text: 'Phiên mới', act: () => start() },
  { text: 'Tiếp tục phiên cũ…', sub: 'Chọn bằng ↑ ↓ rồi Enter', off: client === 'gemini', act: () => start('', true) },
  ...(inPanel ? [{ text: 'Hoàn tác bước cuối trong CAD (U)', sub: 'Kể cả thao tác bạn vừa làm tay', act: () => post({ t: 'undo' }) }] : []),
  { text: 'Dừng trợ lý', off: !running, act: () => { post({ t: 'stop' }); setRun(false); state('Đã dừng. Bấm ✚ để mở lại.'); } },
  { text: 'Chữ lớn hơn', keep: true, act: () => zoom(1) }, { text: 'Chữ nhỏ hơn', keep: true, act: () => zoom(-1) },
  { text: 'Thiết lập', sub: 'Chọn hoặc cài trợ lý AI', act: () => Ui.open('ui-setup') },
  { text: 'ADSCivil BIM', sub: 'Giới thiệu, dùng thử miễn phí', act: () => Ui.open('ui-adscivil') },
  { text: 'Giới thiệu', sub: 'Đào tạo AI, làm app theo yêu cầu, S-Studio', act: () => Ui.open('ui-about') },
  { text: 'Hướng dẫn, câu lệnh mẫu', sub: 'Bấm ví dụ là dùng được ngay', act: () => Ui.open('ui-help') }, { text: 'Báo lỗi cho Steve', act: () => Ui.open('ui-diag') },
  { head: 'AI có thể nhầm. Sai thì gõ UNDO trong CAD.' },
]);

// ---------- Vietnamese help for the assistants' English screens (sign-in, trust, permission) ----------
// The assistant's own screen stays as it is; the bar under it says in Vietnamese what to press.
const VI = [
  [/Choose the text style/i, 'Chọn màu chữ cho khung này: cứ bấm <b>Enter</b> (giữ mặc định).'],
  [/Select login method|Claude account with subscription/i, 'Chọn cách đăng nhập: bấm <b>1</b> (tài khoản Claude Pro/Max) rồi <b>Enter</b>. Trình duyệt mở trang đăng nhập Claude. Chưa có tài khoản: <span class="lnk" data-signup="1">đăng ký tại đây</span> (cần gói Pro hoặc Max).'],
  [/Sign in with ChatGPT/i, 'Chọn <b>Sign in with ChatGPT</b> (dòng 1) rồi <b>Enter</b>. Trình duyệt mở ra: đăng nhập tài khoản ChatGPT, bấm <b>Continue</b>, rồi quay lại đây.'],
  [/(Sign|Log) ?in with Google|accounts\.google\.com/i,'Đăng nhập Google: trình duyệt mở ra, chọn tài khoản Gmail, bấm <b>Allow / Cho phép</b>, rồi quay lại đây.'],
  [/Sign in required|Please sign in|not signed in|(Sign|Log) ?in to continue/i, 'Trợ lý cần đăng nhập tài khoản của hãng. Làm theo các dòng trên, trình duyệt sẽ mở trang đăng nhập.'],
  [/Browser didn.t open|use the (url|link) below|open (this|the following) (url|link)|Visit .*https?:/i, 'Nếu trình duyệt không tự mở: bấm vào đường link trong khung đen (hoặc chọn link, Ctrl+C, dán vào trình duyệt).'],
  [/Paste (the )?code|authori[sz]ation code|Enter (the )?code/i, 'Trang web cho một <b>mã (code)</b>: chép mã đó, dán vào ô nhập bên dưới rồi bấm <b>Enter</b>.'],
  [/Login successful|Logged in (successfully|as)|Successfully (signed|logged) in|Signed in as/i, 'Đăng nhập xong. Bấm <b>Enter</b> nếu trợ lý chờ, rồi gõ yêu cầu.'],
  [/Security notes/i,'Lưu ý an toàn của hãng AI: đọc xong bấm <b>Enter</b>.'],
  [/Do you trust|Trust this folder|trust the (files|contents)/i, 'Trợ lý hỏi có tin thư mục làm việc <b>Steve-CAD-AI</b> không: chọn <b>Yes</b> (bấm <b>1</b>) rồi <b>Enter</b>. Thư mục này chỉ chứa lời dặn của Steve AI.'],
  [/Do you want to (proceed|allow|make)|Allow (this|execution|command)|Would you like to run|grant permission|requires (your )?approval/i, 'Trợ lý <b>xin phép</b> dùng công cụ (đọc, vẽ trong CAD): bấm <b>1</b> để cho phép lần này, hoặc chọn dòng <i>don&#39;t ask again / always</i> để không hỏi lại.'],
  [/usage limit|rate limit|RESOURCE_EXHAUSTED|quota exceeded|Too Many Requests/i, 'Tài khoản AI <b>hết lượt dùng</b> (giới hạn của hãng). Chờ một lúc rồi thử lại, hoặc đổi sang trợ lý khác ở ô chọn trên cùng.'],
  [/PERMISSION_DENIED|free tier is not available|no longer supported for Gemini/i, 'Hãng AI <b>từ chối</b> tài khoản hoặc khoá API (cần gói trả phí). Đổi sang ChatGPT hoặc Antigravity ở ô chọn trên cùng.'],
  [/Update available|new version (is )?available/i, 'Trợ lý có bản mới: chọn <b>Skip</b> để bỏ qua, hoặc cập nhật nếu muốn.'],
  [/Press Enter to continue/i,'Bấm <b>Enter</b> để tiếp tục.'],
];
let viT = 0;
function viScan() {
  const b = term.buffer.active, lines = [];
  for (let i = 0; i < term.rows; i++) { const l = b.getLine(b.viewportY + i); if (l) lines.push(l.translateToString(true)); }
  const text = lines.join('\n'), out = [];
  for (const [rx, vi] of VI) { if (rx.test(text) && out.length < 2) out.push(vi); }
  const bar = $('vi'), html = out.map(x => '<div>🇻🇳 ' + x + '</div>').join('');
  if (bar.innerHTML !== html) { bar.innerHTML = html; bar.hidden = !out.length; try { fit.fit(); } catch (e) {} }
}
$('vi').onclick = e => { if (e.target.closest('[data-signup]')) post({ t: 'link', u: CLAUDE_SIGNUP }); };
const viLater = () => { clearTimeout(viT); viT = setTimeout(viScan, 250); };

host.addEventListener('message', ev => {
  const m = ev.data;
  if (m.t === 'out') { term.write(Uint8Array.from(atob(m.d), c => c.charCodeAt(0)), loading ? shown : undefined); viLater(); }
  else if (m.t === 'info') {
    const ok = m.clients.filter(c => c.ok);
    $('client').replaceChildren(...m.clients.map(c => { const o = document.createElement('option'); o.value = c.id; o.textContent = c.label; o.disabled = !c.ok; return o; }));
    skills = m.skills; inPanel = !!m.panel; tables = !!m.tables; docName = m.doc || '';
    client = [m.client, m.default].find(x => ok.some(c => c.id === x)) || (ok[0] && ok[0].id) || '';
    $('client').value = client;
    post({ t: 'snap' });
    // no assistant yet: set it up right here (v1.10, nothing outside the CAD). The tables need neither.
    if (!client) {
      if (tables && Panels.open(m.skill)) { state('Trợ lý AI chưa sẵn sàng (bảng này không cần AI)'); return; }
      state('Chưa có trợ lý AI: chọn hoặc cài ở Thiết lập', 'err');
      if (!Ui.isOpen()) Ui.open('ui-setup');
      return;
    }
    // first time in the CAD: how to use it, with samples to click; closing it starts the assistant. The window Setup opens goes straight to the assistant.
    if (inPanel) {
      if (!m.skill && !localStorage.guideSeen && !Ui.isOpen()) Ui.open('ui-help');
      localStorage.guideSeen = '1';
    }
    // a skill that has a table opens the table: instant, and no AI is used
    if (Ui.isOpen()) state('Trợ lý AI chưa mở');
    else if (tables && Panels.open(m.skill)) state('Trợ lý AI chưa mở (không cần cho bảng này)'); else start(m.skill);
  }
  else if (m.t === 'started') { setRun(true); client = m.client; $('client').value = client; loading = true; state('Đang khởi động trợ lý, có thể mất 10-20 giây…'); }
  else if (m.t === 'uiopen') Ui.open(m.name);
  else if (m.t === 'uires') Ui.reply(m);
  else if (m.t === 'savedpath') Panels.reply({ id: m.id, ok: true, r: m });
  else if (m.t === 'toolres') Panels.reply(m);
  else if (m.t === 'toolfail') Panels.fail(m.text);
  else if (m.t === 'doc') { docName = m.name; if (running && !loading) state(docName, 'on'); }
  else if (m.t === 'files') {   // dropped files: their paths go into the box
    const p = m.paths.map(x => '"' + x + '"').join(' ');
    if (p) { box.value = (box.value ? box.value.trimEnd() + ' ' : '') + p + ' '; grow(); box.focus(); }
  }
  else if (m.t === 'ask') ask(m);
  else if (m.t === 'exit') { setRun(false); state('Phiên đã kết thúc. Bấm ✚ để mở lại.'); }
  else if (m.t === 'error') { setRun(false); state(m.text, 'err'); term.write('\r\n' + m.text.replace(/\n/g, '\r\n')); }
});
// drag files from Explorer into the panel
for (const n of ['dragover', 'drop']) addEventListener(n, e => {
  e.preventDefault(); e.stopPropagation();
  if (n === 'drop' && e.dataTransfer.files.length) host.postMessageWithAdditionalObjects({ t: 'files' }, [...e.dataTransfer.files].slice(0, 10));
}, true);
