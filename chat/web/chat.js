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
term.loadAddon(fit); term.open($('tx'));
term.onData(d => running && post({ t: 'in', d }));
let rs = 0;
new ResizeObserver(() => { clearTimeout(rs); rs = setTimeout(refit, 60); }).observe($('term'));
term.onResize(s => post({ t: 'size', cols: s.cols, rows: s.rows }));
// Ctrl+C copies when text is selected, Ctrl+V pastes
term.attachCustomKeyEventHandler(e => {
  if (e.type === 'keydown' && e.ctrlKey && e.key.toLowerCase() === 'c' && term.hasSelection()) { navigator.clipboard.writeText(term.getSelection()); term.clearSelection(); return false; }
  if (e.ctrlKey && e.key.toLowerCase() === 'v') { box.focus(); return false; }   // the paste lands in the box: text or picture
  if (e.type === 'keydown' && e.key.length === 1 && !e.ctrlKey && !e.altKey && single()) { box.focus(); return false; }   // one place to type
  return true;
});

// ---------- one input box ----------
// Claude Code, Codex and Antigravity draw their own input line (a rule, "> …", a rule, status lines) at the end of the screen.
// Typing happens in our box, so that part is pushed out of sight: the terminal is EXTRA rows taller than the space it has and
// slides down by what must not be seen. It comes back at once when it holds text the box does not have, or a question.
const EXTRA = 6;
// rows of the screen as text -> { top, from, to, status } of that input line, or null
function composer(rows) {
  const rule = s => /^\s*[─━]{8,}/.test(s);
  let e = rows.length - 1; while (e >= 0 && !rows[e].trim()) e--;
  let j = e; while (j >= 0 && e - j < 5 && !rule(rows[j])) j--;
  if (j < 2 || !rule(rows[j])) return null;
  for (let i = j - 2; i >= 0 && j - i < 14; i--) if (rule(rows[i])) return /^\s*[❯›>](\s|$)/.test(rows[i + 1]) ? { top: i, from: i + 1, to: j - 1, status: rows.slice(j + 1, e + 1) } : null;
  return null;
}
// what the assistant says under its input line, short: the permission mode (Claude Code), model (Codex, Antigravity)
function statusText(who, st) {
  const all = st.join('\n'), more = st.map(s => s.trim()).filter(s => /again to|context left|until auto-compact/i.test(s));
  if (who === 'claudecode') {
    const m = all.match(/(auto mode|plan mode|accept edits|bypass permissions|don.t ask)[^\n(]*? on\b/i);
    more.unshift(m ? { au: 'Tự làm', pl: 'Chỉ lập kế hoạch', ac: 'Tự sửa file' }[m[1].slice(0, 2).toLowerCase()] || 'Không hỏi phép' : 'Hỏi trước khi làm');
  } else { const s = (st[0] || '').replace(/\? for shortcuts|esc to cancel/, '').replace(/\s+·\s+~.*$/, '').trim(); if (s && !more.includes(s)) more.unshift(s); }
  return more.join(' · ');
}
let comp = null, hint = '', mute = 0, layT = 0, unT = 0;
const cellH = () => { const s = $('tx').querySelector('.xterm-screen'); return s && s.offsetHeight ? s.offsetHeight / term.rows : 17; };
const line = i => { const l = term.buffer.active.getLine(i); return l ? l.translateToString(true) : ''; };
function refit() {
  try {
    const H = $('term').clientHeight - 3, h = cellH();
    $('tw').style.height = H + EXTRA * h + 'px'; fit.fit();
    const h2 = cellH(); if (Math.abs(h2 - h) > .1) { $('tw').style.height = H + EXTRA * h2 + 'px'; fit.fit(); }   // first time, or another font size
  } catch (e) {}
  layout();
}
// text in the assistant's input line that is only a hint -> true. A hint is grey, or (started from a CAD the assistant can be without
// colours) the cursor stands before it: typed text has the cursor behind it. c: the rows from..to of the screen
function ghostOnly(c) {
  const b = term.buffer.active;
  if (b.cursorY === c.from && b.cursorX <= line(b.baseY + c.from).search(/[❯›>]/) + 2) return true;
  for (let y = c.from; y <= c.to; y++) {
    const l = b.getLine(b.baseY + y); if (!l) continue;
    for (let x = y === c.from ? line(b.baseY + y).search(/[❯›>]/) + 1 : 0; x < l.length; x++) { const q = l.getCell(x); if (q && q.getChars().trim() && !q.isDim() && !q.isInverse() && q.isFgDefault()) return false; }
  }
  return true;
}
// a list to choose from is on the screen: arrows and Enter belong to it
function asking() {
  if (menuShown()) return true;
  const b = term.buffer.active, end = comp ? comp.top : term.rows;
  for (let i = Math.max(0, end - 14); i < end; i++) if (/enter (to )?(select|confirm|continue)|↑\/?↓/i.test(line(b.baseY + i))) return true;
  return false;
}
const single = () => running && !!comp && !asking();
function layout() {
  const b = term.buffer.active, rows = []; for (let i = 0; i < term.rows; i++) rows.push(line(b.baseY + i));
  const c = composer(rows), ok = c && (Date.now() < mute || ghostOnly(c));
  // the assistant redraws its screen in pieces: the line gone for a moment is not a question yet
  if (!ok && comp && !unT) { unT = setTimeout(() => { unT = 0; comp = null; layout(); }, 150); return; }
  if (ok) { clearTimeout(unT); unT = 0; comp = c; } else if (unT) return;
  const h = cellH(), up = b.viewportY < b.baseY, cv = $('cover');
  let last = rows.length - 1; while (last > 0 && !rows[last].trim()) last--;
  const hide = up ? EXTRA : Math.max(0, Math.min(EXTRA, comp ? term.rows - comp.top : term.rows - 1 - last));
  $('tw').style.transform = 'translateY(' + (hide - EXTRA) * h + 'px)';
  const y = comp ? comp.top + b.baseY - b.viewportY : term.rows;
  cv.hidden = y >= term.rows; if (!cv.hidden) cv.style.top = y * h + 'px';
  // a next step Claude Code proposes in its input line: shown in our box, Tab takes it
  const g = comp && client === 'claudecode' && Date.now() >= mute ? rows.slice(comp.from, comp.to + 1).join(' ').replace(/^\s*[❯›>]\s*/, '').replace(/\s+/g, ' ').trim() : '';
  hint = /^Try "/.test(g) ? '' : g;
  box.placeholder = !comp && running && !loading && asking() ? 'AI đang hỏi: ↑ ↓ chọn, Enter đồng ý, Esc bỏ qua' : hint ? 'Gợi ý: ' + hint + '  (Tab để dùng)' : 'Nhập yêu cầu… (Ctrl+V dán ảnh)';
  const m = $('mode'), s = comp ? statusText(client, comp.status) : '';
  m.hidden = !s; m.disabled = client !== 'claudecode'; if (m.textContent !== s) m.textContent = s;
  m.title = client === 'claudecode' ? 'Cách Claude làm việc. Bấm để đổi (Shift+Tab)' : s;
}
const layLater = () => { if (!layT) layT = requestAnimationFrame(() => { layT = 0; layout(); }); };
term.onWriteParsed(layLater); term.onScroll(layLater);
$('tx').addEventListener('wheel', layLater, { passive: true });
$('mode').onclick = () => { post({ t: 'in', d: '\x1b[Z' }); box.focus(); };

function state(text, cls) { $('state').textContent = text; $('state').title = text; $('dot').className = cls || ''; }
function setRun(on) { running = on; $('send').disabled = !on; }
function start(skill, resume) {
  started = true; loading = false; term.reset(); setRun(false); state('Đang mở…');
  post({ t: 'start', client, skill: skill || '', resume: !!resume });
  box.focus();
}
// Vietnamese input methods misbehave inside terminals, so typing happens in a normal text box and is pasted as one block
// pics: paths of pictures. Claude Code and Codex turn a pasted path into "[Image #1]"; Antigravity opens the path it reads in the text
function send(text, pics = []) {
  text = text.replace(/\r\n?/g, '\n').replace(/[\x00-\x08\x0b-\x1f\x7f]/g, '').trim();
  if (!(text || pics.length) || !running) return false;
  const paste = s => post({ t: 'in', d: '\x1b[200~' + s + '\x1b[201~' });
  if (pics.length && client !== 'claudecode' && client !== 'codex') { text = (text || 'Xem ảnh này.') + '\nẢnh kèm theo: ' + pics.map(p => '"' + p + '"').join(' '); pics = []; }
  const at = pics.length * 700; mute = Date.now() + at + 2500; setTimeout(layLater, at + 2600);
  pics.forEach((p, i) => setTimeout(() => paste(p), i * 700));
  const go = () => {
    if (text) { if (text[0] === '/' && !text.includes('\n') && !at) post({ t: 'in', d: text }); else paste((at ? ' ' : '') + text); }   // /commands are typed, not pasted
    setTimeout(() => post({ t: 'in', d: '\r' }), 250);
  };
  if (at) setTimeout(go, at); else go();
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
// the box grows with the text, up to almost half of the panel; longer text scrolls inside it
function grow() { box.style.height = '46px'; box.style.height = Math.min(Math.max(46, box.scrollHeight), Math.max(90, Math.round(innerHeight * .45))) + 'px'; box.style.overflowY = box.scrollHeight > box.clientHeight + 1 ? 'auto' : 'hidden'; }
let hist = [], hi = 0;   // what was sent: ↑ brings it back
function put(s) { box.value = s; grow(); box.setSelectionRange(s.length, s.length); box.scrollTop = box.scrollHeight; }
function sendBox() {
  if (pics.some(p => !p.path)) { note('Đang lưu ảnh, chờ một chút rồi gửi lại…'); box.focus(); return; }
  const t = box.value;
  if (send(t, pics.map(p => p.path))) { if (t.trim()) hist.push(t); hi = hist.length; box.value = ''; pics = []; drawPics(); grow(); }
  box.focus();
}
// ---------- pictures: Ctrl+V, the picture button. The program saves them in Steve-CAD-AI\Anh and answers with the path ----------
let pics = [], picId = 0, noteT = 0;
function note(s) { const t = $('state').textContent, c = $('dot').className; if (!noteT) note.back = [t, c]; clearTimeout(noteT); state(s, 'err'); noteT = setTimeout(() => { noteT = 0; if ($('state').textContent === s) state(...note.back); }, 3500); }   // a short message, then the line as it was
function drawPics() {
  $('att').hidden = !pics.length;
  $('att').replaceChildren(...pics.map(p => {
    const d = document.createElement('div'), x = document.createElement('button');
    d.className = 'pic' + (p.path ? '' : ' wait'); d.style.backgroundImage = 'url(' + p.url + ')'; d.title = 'Ảnh kèm theo';
    x.textContent = '✕'; x.title = 'Bỏ ảnh này'; x.ariaLabel = x.title; x.onclick = () => { pics = pics.filter(q => q !== p); drawPics(); box.focus(); };
    d.append(x); return d;
  }));
}
async function addPic(file) {
  if (pics.length >= 6) { note('Mỗi lần gửi tối đa 6 ảnh'); return; }
  const p = { id: ++picId, url: '', path: '' }; pics.push(p);
  try {
    // redrawn as PNG: every assistant reads it, and nothing hidden in the file (place, camera) goes along; big ones get smaller
    const b = await createImageBitmap(file), k = Math.min(1, 2400 / Math.max(b.width, b.height)), c = document.createElement('canvas');
    c.width = Math.max(1, Math.round(b.width * k)); c.height = Math.max(1, Math.round(b.height * k)); c.getContext('2d').drawImage(b, 0, 0, c.width, c.height);
    p.url = c.toDataURL('image/png'); drawPics();
    post({ t: 'pic', id: p.id, d: p.url.slice(p.url.indexOf(',') + 1) });
  } catch (e) { pics = pics.filter(q => q !== p); drawPics(); note('Không đọc được ảnh này'); }
}
addEventListener('paste', e => {
  if (e.target !== box && e.target.closest('#view,#ui')) return;
  const f = [...e.clipboardData.files].filter(x => x.type.startsWith('image/'));
  if (!f.length || e.clipboardData.getData('text/plain')) return;   // Excel, Word put a picture beside the text: the text is meant
  e.preventDefault(); f.forEach(addPic); box.focus();
});
$('pic').onclick = () => $('file').click();
$('file').onchange = () => { [...$('file').files].forEach(addPic); $('file').value = ''; box.focus(); };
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
  // new line: Shift+Enter (the browser's own), and what people try from other programs
  if (e.ctrlKey && e.key.toLowerCase() === 'j' || e.key === 'Enter' && (e.ctrlKey || e.altKey)) { e.preventDefault(); box.setRangeText('\n', box.selectionStart, box.selectionEnd, 'end'); grow(); return; }
  if (e.key === 'Enter' && !e.shiftKey && (box.value.trim() || pics.length)) { e.preventDefault(); sendBox(); return; }
  if (e.key === 'Escape' && running) { e.preventDefault(); post({ t: 'in', d: '\x1b' }); return; }
  const one = single();
  if (one && /^Arrow(Up|Down)$/.test(e.key) && !e.shiftKey && !e.ctrlKey && !e.altKey && (!box.value || box.value === hist[hi])) {
    const n = Math.max(0, Math.min(hist.length, hi + (e.key === 'ArrowUp' ? -1 : 1))); if (n !== hi || !box.value) { e.preventDefault(); hi = n; put(hist[hi] || ''); } return;
  }
  if (box.value || !running || e.ctrlKey || e.altKey) return;
  if (one && !e.shiftKey && /^(Enter|Tab|ArrowLeft|ArrowRight)$/.test(e.key)) { e.preventDefault(); if (e.key === 'Tab' && hint) put(hint); return; }   // nothing is asked: an empty Enter would send the hint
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
const zoom = d => { size = Math.max(9, Math.min(24, size + d)); localStorage.font = size; term.options.fontSize = size; refit(); };

// ---------- popup menus ----------
const pop = $('pop');
function popup(btn, items, up) {
  if (!pop.hidden && pop.owner === btn) { pop.hidden = true; return; }
  pop.owner = btn;
  pop.replaceChildren(...items.map(i => {
    if (i.head) { const h = document.createElement('h4'); h.textContent = i.head; return h; }
    const b = document.createElement('button'); b.textContent = i.text; b.disabled = !!i.off; if (i.tip) b.title = i.tip;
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
addEventListener('resize', () => grow());
// prompts are put in the box so the person can finish the sentence before sending
const fill = p => { held = box.value = p; grow(); box.focus(); box.setSelectionRange(p.length, p.length); };
$('add').onclick = () => popup($('add'), [
  ...(tables ? [{ head: 'Làm ngay, không cần AI' }, ...skills.filter(s => Panels.has(s.name)).map(s => ({ text: s.title, tip: s.description, act: () => Panels.open(s.name) }))] : []),
  { head: 'Nhờ AI làm' }, ...skills.filter(s => !tables || !Panels.has(s.name)).map(s => ({ text: s.title || s.name, sub: s.description, tip: s.description, act: () => runSkill(s.name) })),
  { head: 'Chưa biết hỏi gì?' }, { text: 'Xem câu lệnh mẫu', act: () => Ui.open('ui-help') },
], true);
$('more').onclick = () => popup($('more'), [
  { text: 'Phiên mới', act: () => start() },
  { text: 'Tiếp tục phiên cũ…', sub: 'Chọn bằng ↑ ↓ rồi Enter', off: client === 'gemini', act: () => start('', true) },
  ...(inPanel ? [{ text: 'Hoàn tác bước cuối trong CAD (U)', sub: 'Kể cả thao tác bạn vừa làm tay', act: () => post({ t: 'undo' }) }] : []),
  { text: 'Dừng trợ lý', off: !running, act: () => { post({ t: 'stop' }); setRun(false); state('Đã dừng. Bấm ✚ để mở lại.'); } },
  { text: 'Chữ lớn hơn', keep: true, act: () => zoom(1) }, { text: 'Chữ nhỏ hơn', keep: true, act: () => zoom(-1) },
  { head: 'Công cụ' },
  { text: 'Hướng dẫn, câu lệnh mẫu', act: () => Ui.open('ui-help') },
  { text: 'Thiết lập trợ lý AI', act: () => Ui.open('ui-setup') },
  { text: 'Kiểm tra bản mới', act: () => Ui.open('ui-update') },
  { head: 'Góp ý' },
  { text: 'Báo lỗi', act: () => Ui.open('ui-diag') },
  { text: 'Đề xuất tính năng', act: () => Ui.open('ui-feature') },
  { text: 'Chia sẻ skill của tôi', act: () => Ui.open('ui-share') },
  { text: 'Giới thiệu', act: () => Ui.open('ui-about') },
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
  [/(Update available|new version (is )?available)[\s\S]*\bSkip\b/i, 'Trợ lý có bản mới: chọn <b>Skip</b> để bỏ qua, hoặc cập nhật nếu muốn.'],
  [/Press Enter to continue/i,'Bấm <b>Enter</b> để tiếp tục.'],
];
let viT = 0;
function viScan() {
  const b = term.buffer.active, lines = [];
  for (let i = 0; i < term.rows; i++) { const l = b.getLine(b.viewportY + i); if (l) lines.push(l.translateToString(true)); }
  const text = lines.join('\n'), out = [];
  for (const [rx, vi] of VI) { if (rx.test(text) && out.length < 2) out.push(vi); }
  const bar = $('vi'), html = out.map(x => '<div>🇻🇳 ' + x + '</div>').join('');
  if (bar.innerHTML !== html) { bar.innerHTML = html; bar.hidden = !out.length; refit(); }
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
  else if (m.t === 'pic') { const p = pics.find(x => x.id === m.id); if (p) { if (m.path) p.path = m.path; else { pics = pics.filter(x => x !== p); note('Không lưu được ảnh, dán lại giúp'); } drawPics(); } }
  else if (m.t === 'files') {   // dropped files: their paths go into the box
    const p = m.paths.map(x => '"' + x + '"').join(' ');
    if (p) { box.value = (box.value ? box.value.trimEnd() + ' ' : '') + p + ' '; grow(); box.focus(); }
  }
  else if (m.t === 'ask') ask(m);
  else if (m.t === 'exit') { setRun(false); state('Phiên đã kết thúc. Bấm ✚ để mở lại.'); }
  else if (m.t === 'error') { setRun(false); state(m.text, 'err'); term.write('\r\n' + m.text.replace(/\n/g, '\r\n')); }
});
refit(); grow();
// drag files from Explorer into the panel
for (const n of ['dragover', 'drop']) addEventListener(n, e => {
  e.preventDefault(); e.stopPropagation();
  if (n === 'drop' && e.dataTransfer.files.length) host.postMessageWithAdditionalObjects({ t: 'files' }, [...e.dataTransfer.files].slice(0, 10));
}, true);
