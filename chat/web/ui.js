'use strict';
// Help, report, feature request, share a skill and update check inside the CAD panel. Names: ui-help, ui-diag, ui-feature, ui-share, ui-update.
// The form shows at once; the work is done by app/SteveAIUi.ps1 through the host program.
// The text of a problem report: the preview shows exactly what is sent (server limit: 3000 characters).
function reportText(say, errs, diag) {
  const cut = '\n(đã rút gọn)';
  let t = say.trim().replace(/\r\n?/g, '\n');
  if (errs.length) t += '\n\n--- Lỗi gần đây ---\n' + errs.join('\n');
  if (diag.length) t += '\n\n--- Chẩn đoán ---\n' + diag.join('\n');
  return t.length > 3000 ? t.slice(0, 3000 - cut.length) + cut : t;
}
if (typeof module !== 'undefined') module.exports = { reportText };

/* global ADSCIVIL, GUIDE, fill */
const Ui = typeof document === 'undefined' ? null : (() => {
  const calls = new Map(); let seq = 0, cur = '', ctx = null, gen = 0;
  const el = (tag, props, ...kids) => { const e = Object.assign(document.createElement(tag), props || {}); e.append(...kids.filter(k => k != null)); return e; };
  const call = (op, args) => new Promise((ok, no) => { const id = ++seq; calls.set(id, { ok, no }); post({ t: 'ui', id, op, args: args || {} }); });
  function reply(m) { const c = calls.get(m.id); if (!c) return; calls.delete(m.id); m.error ? c.no(new Error(m.error)) : c.ok(m.r); }
  const view = el('section', { id: 'ui', hidden: true }), ttl = el('b'), body = el('div', { className: 'ubody' }), note = el('div', { className: 'vnote' });
  const x = el('button', { className: 'ic', textContent: '✕', title: 'Đóng, về chat' });
  view.append(el('div', { className: 'vhead' }, ttl, x), body, note);
  document.body.append(view);
  const say = (t, cls) => { note.textContent = t || ''; note.className = 'vnote ' + (cls || ''); };
  let leave = null;   // what to do when the view is left (keeps a draft)
  function hide() { if (leave) { leave(); leave = null; } view.hidden = true; cur = ''; gen++; }
  function close() { hide(); if (client && !running && !started) start(); }
  x.onclick = close;
  addEventListener('keydown', e => { if (e.key === 'Escape' && !view.hidden && pop.hidden && !e.isComposing) { e.preventDefault(); e.stopPropagation(); close(); } }, true);
  const btn = (text, act, cls) => { const b = el('button', { textContent: text, className: 'vb ' + (cls || '') }); b.onclick = act; return b; };
  const field = (label, input) => el('label', { className: 'uf' }, label, input);
  const mail = () => el('input', { type: 'email', maxLength: 120, value: ctx ? ctx.email : '' });
  const okMail = v => /^[A-Za-z0-9][A-Za-z0-9._%+\-]*@[A-Za-z0-9\-]+(\.[A-Za-z0-9\-]+)*\.[A-Za-z]{2,}$/.test(v.trim());
  const outside = part => btn('Mở Steve AI Connect', () => post({ t: 'connect', part }));
  // one send at a time; the buttons stay off until the answer is there
  async function busy(buttons, text, fn) {
    for (const b of buttons) b.disabled = true;
    say(text, 'run');
    try { await fn(); } catch (e) { say(e.message, 'err'); } finally { for (const b of buttons) if (b.isConnected) b.disabled = false; }
  }
  // the account's email etc.; asked once, then known
  async function withCtx(then) { const g = gen; try { ctx = await call('ctx'); } catch (e) { if (g === gen) say(e.message, 'err'); return; } if (g === gen && then) then(ctx); }

  // ---------------------------------------------------------------- help
  function help() {
    const rows = [['AI', 'Mở khung chat với trợ lý AI'], ['STEVEAI', 'Chọn trợ lý rồi mở'], ['STEVEAI-SKILL', 'Chạy một skill, ví dụ dựng cống 3D'], ['STEVECAD', 'Thiết lập: chọn hoặc cài trợ lý AI, kết nối lại'], ['STEVEAI-UPDATE', 'Kiểm tra bản mới']];
    const who = el('p', { textContent: 'Steve Tran  ·  0987 779 228' });
    const qr = el('div', { className: 'uqr' });
    const cf = el('button', { className: 'ulink', textContent: '☕ Mời Steve ly cà phê' });
    cf.onclick = async () => {   // the QR is only read and shown on this click
      if (qr.firstChild) { qr.replaceChildren(); return; }
      cf.disabled = true;
      try { const r = await call('qr'); qr.replaceChildren(el('img', { src: 'data:image/png;base64,' + r.png, alt: 'QR MoMo' }), el('small', { textContent: 'Quét bằng MoMo hoặc app ngân hàng bất kỳ' })); qr.scrollIntoView(); } catch (e) { say(e.message, 'err'); } finally { cf.disabled = false; }
    };
    const use = p => {   // the sample goes into the box, the person sends it
      if (!client) { open('ui-setup'); say('Chọn trợ lý AI trước, rồi quay lại Hướng dẫn.', 'err'); return; }
      close(); fill(p);
    };
    const pairs = list => el('dl', { className: 'gl' }, ...list.flatMap(([a, b]) => [el('dt', { textContent: a }), el('dd', { textContent: b })]));
    const example = ([name, p, hint]) => {
      const b = el('button', { className: 'gex' }, el('b', { textContent: name }), el('span', { textContent: p.trim() }), hint ? el('small', { textContent: hint }) : null);
      b.onclick = () => use(p); return b;
    };
    body.replaceChildren(el('ol', { className: 'gst' }, ...GUIDE.steps.map(([a, b]) => el('li', {}, el('b', { textContent: a }), el('span', { textContent: b })))),
      ...GUIDE.groups.flatMap(([h, ex]) => [el('h3', { textContent: h }), ...ex.map(example)]),
      el('h3', { textContent: 'Mẹo để AI làm đúng ý' }), pairs(GUIDE.tips),
      el('h3', { textContent: 'Khi gặp trục trặc' }), pairs(GUIDE.faq),
      el('h3', { textContent: 'Lệnh gõ trong CAD' }), el('dl', {}, ...rows.flatMap(([a, b]) => [el('dt', { textContent: a }), el('dd', { textContent: b })])),
      el('h3', { textContent: 'Cần hỗ trợ?' }), who,
      el('div', { className: 'ubtn' }, btn('Báo lỗi', () => open('ui-diag'), 'pri'), btn('Đề xuất tính năng', () => open('ui-feature')), btn('Chép số ĐT', () => navigator.clipboard.writeText('0987779228').then(() => say('✓ Đã chép số điện thoại.', 'ok'), () => say('Chưa chép được.', 'err')))),
      el('div', { className: 'ubtn' }, outside('home')), cf, qr);
  }

  // ---------------------------------------------------------------- report a problem
  function report() {
    let diag = [], errs = [], loaded = false, sent = '', g = gen;
    const t = el('textarea', { maxLength: 1200, rows: 5, placeholder: 'Ví dụ: Bấm Bóc khối lượng trong ZWCAD 2026, khung chat báo… (đừng ghi thông tin mật của dự án)' }), m = mail();
    const kd = el('input', { type: 'checkbox', checked: true }), ke = el('input', { type: 'checkbox', checked: true }), el2 = el('span', { textContent: ' Kèm lỗi gần đây của công cụ' });
    const pv = el('textarea', { readOnly: true, rows: 9, className: 'pv' });
    const text = () => reportText(t.value, ke.checked ? errs : [], kd.checked ? diag : []);
    const show = () => { pv.value = text() + (loaded ? '' : '\n\n(đang đọc thông tin chẩn đoán…)'); };
    const go = btn('Gửi cho Steve', send, 'pri'), cp = btn('Chép để gửi Zalo', () => navigator.clipboard.writeText(text()).then(() => say('✓ Đã chép. Dán (Ctrl+V) vào Zalo 0987 779 228.', 'ok'), () => say('Chưa chép được.', 'err')));
    t.oninput = kd.onchange = ke.onchange = show;
    body.replaceChildren(field('Bạn đang làm gì thì gặp lỗi?', t), field('Email để Steve phản hồi', m), el('label', { className: 'uc' }, kd, ' Kèm thông tin chẩn đoán'), el('label', { className: 'uc' }, ke, el2),
      field('Đúng nội dung sẽ gửi, không kèm bản vẽ (phần kèm thêm đã lọc thông tin riêng):', pv), el('div', { className: 'ubtn' }, go, cp));
    show(); t.focus();
    leave = () => { if (t.value !== ((ctx && ctx.draft) || '') || sent) { const d = sent && sent === text() ? '' : t.value; if (ctx) ctx.draft = d; call('draft', { text: d }).catch(() => {}); } };
    withCtx(c => { if (!m.value) m.value = c.email; if (!t.value) t.value = c.draft; show(); });
    call('diag').then(r => { diag = r.diag || []; errs = r.errs || []; }, () => { diag = ['(không đọc được chẩn đoán)']; }).then(() => {
      if (g !== gen) return;
      loaded = true; if (!errs.length) { ke.checked = false; ke.disabled = true; el2.textContent = ' Không có lỗi gần đây được ghi lại'; } else el2.textContent = ` Kèm ${errs.length} lỗi gần đây của công cụ`;
      show();
    });
    function send() {
      if (sent && sent === text()) { say('✓ Nội dung này đã gửi rồi.', 'ok'); return; }
      if (t.value.trim().length < 15) { say('Mô tả thêm một chút (ít nhất 15 ký tự).', 'err'); return; }
      if (!okMail(m.value)) { say('Email chưa đúng.', 'err'); return; }
      if (!loaded) { say('Đang đọc thông tin chẩn đoán, đợi một chút rồi bấm lại.', 'run'); return; }
      const d = text(), one = t.value.trim().replace(/\s+/g, ' ');
      busy([go, cp, t, m, kd], 'Đang gửi…', async () => {
        await call('feature', { email: m.value, kind: 'Báo lỗi', cad: 'Chung', title: 'Báo lỗi: ' + (one.length > 100 ? one.slice(0, 100) + '…' : one), desc: d });
        sent = d; if (ctx) ctx.draft = ''; if (g === gen) say('✓ Đã gửi. Cảm ơn bạn, Steve sẽ xem và phản hồi qua email!', 'ok');
      });
    }
  }

  // ---------------------------------------------------------------- feature request
  function feature() {
    const sel = a => { const s = el('select'); for (const v of a) s.append(el('option', { textContent: v, value: v })); return s; };
    const g = gen, kind = sel(['Tính năng mới', 'Cải tiến tính năng có sẵn']), cad = sel(['Chung', 'ZWCAD', 'AutoCAD', 'ADSCivil']);
    const ti = el('input', { type: 'text', maxLength: 120 }), de = el('textarea', { maxLength: 3000, rows: 7 }), m = mail();
    const go = btn('Gửi đề xuất', send, 'pri');
    body.replaceChildren(el('p', { className: 'dim', textContent: 'Nội dung gửi thẳng tới Steve Tran. Đừng ghi thông tin mật của dự án.' }), field('Loại', kind), field('Dùng với', cad), field('Tên tính năng', ti),
      field('Mô tả: cần làm gì, dùng khi nào, kết quả mong muốn', de), field('Email để Steve phản hồi', m), el('div', { className: 'ubtn' }, go));
    ti.focus(); withCtx(c => { if (!m.value) m.value = c.email; });
    function send() {
      if (ti.value.trim().length < 5) { say('Tên tính năng cần ít nhất 5 ký tự.', 'err'); return; }
      if (de.value.trim().length < 15) { say('Mô tả thêm một chút (ít nhất 15 ký tự).', 'err'); return; }
      if (!okMail(m.value)) { say('Email chưa đúng.', 'err'); return; }
      busy([go, ti, de, m], 'Đang gửi…', async () => { await call('feature', { email: m.value, kind: kind.value, cad: cad.value, title: ti.value, desc: de.value }); if (g !== gen) return; ti.value = de.value = ''; say('✓ Đã gửi. Cảm ơn bạn, Steve sẽ xem và phản hồi qua email!', 'ok'); });
    }
  }

  // ---------------------------------------------------------------- share a skill
  function share() {
    let pack = null, sure = false, n = 0; const g = gen;
    const s = el('select'), pv = el('textarea', { readOnly: true, rows: 12, className: 'pv' }), au = el('input', { type: 'text', maxLength: 80 }), m = mail(), ck = el('input', { type: 'checkbox' });
    const go = btn('Gửi cho Steve', send, 'pri');
    body.replaceChildren(el('p', { className: 'dim', textContent: 'Đang đọc skill của bạn…' }));
    withCtx(c => { if (!m.value) m.value = c.email; });
    call('skills').then(r => {
      if (g !== gen) return;
      if (!r.skills.length) { body.replaceChildren(el('p', { textContent: 'Bạn chưa có skill riêng. Bấm ＋ → Tạo skill trong khung chat để AI giúp bạn viết một skill, rồi quay lại đây chia sẻ.' })); return; }
      for (const k of r.skills) s.append(el('option', { value: k.name, textContent: k.title ? `${k.title} (${k.name})` : k.name }));
      body.replaceChildren(el('p', { className: 'dim', textContent: 'Gửi nguyên cả thư mục skill. Steve đọc và duyệt; được chọn thì skill có trong bản cập nhật, ghi công bạn. Xem kỹ để không gửi tên dự án, khách hàng, mật khẩu.' }),
        field('Skill', s), field('Nội dung gói', pv), field('Tên ghi công (để trống = ẩn danh)', au), field('Email để Steve phản hồi', m),
        el('label', { className: 'uc' }, ck, ' Nội dung này do tôi viết (hoặc tôi được phép chia sẻ) và tôi đồng ý phát hành theo giấy phép Apache 2.0'), el('div', { className: 'ubtn' }, go));
      s.onchange = load; load();
    }, e => { if (g === gen) say(e.message, 'err'); });
    async function load() {
      const me = ++n; pack = null; sure = false; pv.value = 'Đang đóng gói…'; say('');
      try {
        const p = await call('pack', { name: s.value }); if (me !== n || g !== gen) return;
        pack = p;
        pv.value = `GÓI GỒM ${p.files.length} FILE, ${p.kb} KB\n` + p.files.map(f => '  ' + f).join('\n') + (p.skipped.length ? '\nKhông gửi (file tạm, sao lưu): ' + p.skipped.join(', ') : '')
          + (p.notes.length ? '\n\n⚠ XEM LẠI TRƯỚC KHI GỬI\n' + p.notes.map(f => '  ' + f).join('\n') : '') + `\n\nSHA-256: ${p.sha}\n${p.text}`;
      } catch (e) { if (me === n && g === gen) pv.value = 'KHÔNG GỬI ĐƯỢC\n\n' + e.message; }
    }
    function send() {
      if (!pack) { say('Chưa có gói để gửi. Xem thông báo ở khung trên.', 'err'); return; }
      if (!okMail(m.value)) { say('Email chưa đúng.', 'err'); return; }
      if (!ck.checked) { say('Cần tích đồng ý giấy phép để chia sẻ.', 'err'); return; }
      if (pack.notes.length && !sure) { sure = true; say('Có mục cần xem lại (⚠ ở khung trên). Vẫn muốn gửi thì bấm Gửi lần nữa.', 'err'); return; }
      busy([go, s, au, m, ck], 'Đang gửi…', async () => { const r = await call('share', { name: s.value, sha: pack.sha, email: m.value, author: au.value, license: ck.checked }); if (g === gen) say(r.text, 'ok'); });
    }
  }

  // ---------------------------------------------------------------- update check and install (the new Setup.exe runs without a window of the tool)
  function update() {
    const g = gen; body.replaceChildren(); say('Đang kiểm tra bản mới…', 'run');
    call('update').then(r => {
      if (g !== gen) return;
      if (!r.tag) { say(`✓ Bạn đang dùng bản mới nhất (${r.current}).`, 'ok'); return; }
      say('');
      const go = btn('Cập nhật ngay', () => busy([go], 'Đang tải bản mới (kiểm tra mã SHA-256)…', async () => {
        await call('upgrade');
        if (g === gen) say('✓ Đã tải. Cửa sổ cài đặt đang chạy; cài xong hãy lưu bản vẽ, đóng hẳn CAD rồi mở lại.', 'ok');
      }), 'pri');
      body.replaceChildren(el('h3', { textContent: `Có bản mới ${r.tag}` }), el('p', { className: 'dim', textContent: `Bạn đang dùng ${r.current}. Cấu hình được giữ nguyên.` }),
        el('pre', { textContent: r.notes.replace(/[*`#>]/g, '').trim() }), el('div', { className: 'ubtn' }, go));
    }, e => { if (g === gen) say(e.message, 'err'); });
  }

  // ---------------------------------------------------------------- set-up: assistant, connection (v1.10: no outside window)
  function setup() {
    const g = gen; let st = null, acts = [];
    body.replaceChildren(el('p', { className: 'dim', textContent: 'Đang đọc trạng thái…' }));
    const load = () => call('setup').then(r => { if (g !== gen) return; st = r; draw(); }, e => { if (g === gen) say(e.message, 'err'); });
    const key = el('input', { type: 'password', maxLength: 200, placeholder: 'Dán Gemini API key' });
    load();
    function draw() {
      const parts = [];
      parts.push(el('h3', { textContent: 'Trợ lý AI' }));
      const cads = st.cads.filter(c => c.ok).map(c => c.label);
      if (!cads.length) parts.push(el('p', { className: 'dim', textContent: '⚠ Máy chưa có ZWCAD, AutoCAD hoặc ADSCivil.' }));
      else parts.push(el('p', { className: 'dim', textContent: 'Nối với: ' + cads.join(', ') + '. Trợ lý nào cũng cần tài khoản trả phí (gói miễn phí không dùng được): ChatGPT Codex cần ChatGPT Plus/Pro, Antigravity (Gemini) cần Google AI Plus trở lên, Claude Code cần Claude Pro/Max. Lần mở đầu sẽ hỏi đăng nhập ngay trong khung chat.' }));
      acts = [];
      for (const c of st.clients) {
        const done = c.connected && c.key;
        let s = done ? '✓ đã kết nối' : c.installed ? (c.key ? 'đã cài, chưa kết nối' : 'cần API key') : 'chưa cài';
        const b = btn(done ? 'Kết nối lại' : c.installed ? 'Kết nối' : 'Cài và kết nối', () => connect(c), done ? '' : 'pri');
        // without winget: Claude Code and Codex both have their maker's own installer
        b.disabled = !cads.length; acts.push(b);
        parts.push(el('div', { className: 'ubtn' }, el('span', { style: 'min-width:110px;align-self:center', textContent: c.label }), el('span', { className: 'dim', style: 'align-self:center;flex:1', textContent: s }), b));
        if (c.id === 'claudecode' && !done) {
          const t = el('button', { className: 'ulink', style: 'margin-top:0', textContent: 'Chưa có tài khoản Claude? Đăng ký tài khoản Claude (cần gói Pro hoặc Max)' });
          t.onclick = () => { post({ t: 'link', u: CLAUDE_SIGNUP }); say('✓ Đã mở trang đăng ký trong trình duyệt. Đăng ký xong, quay lại đây.', 'ok'); };
          parts.push(t);
        }
        if (c.id === 'gemini' && !c.key) parts.push(field('Gemini API key (aistudio.google.com/apikey, dự án đã bật thanh toán)', key));
      }
      const ready = st.clients.some(c => c.installed && c.key && c.connected);
      const go = btn('Bắt đầu chat', () => { hide(); post({ t: 'reinfo' }); }, ready ? 'pri' : '');
      go.disabled = !ready;
      parts.push(el('div', { className: 'ubtn' }, go));
      const adv = el('button', { className: 'ulink', textContent: `Tùy chọn nâng cao (cửa sổ Steve AI Connect) · ${st.version}` });
      adv.onclick = () => post({ t: 'connect', part: 'home' });
      parts.push(adv);
      body.replaceChildren(...parts);
    }
    function connect(c) {
      if (c.id === 'gemini' && !c.key && !key.value.trim()) { say('Dán Gemini API key vào ô trước.', 'err'); key.focus(); return; }
      const what = c.installed ? 'Đang kết nối…' : `Đang tải và cài ${c.label} từ kho chính thức, khoảng 1-3 phút. Đừng đóng CAD…`;
      busy(acts, what, async () => {
        const r = await call('connect', { install: c.installed ? '' : c.id, client: c.id, key: c.id === 'gemini' ? key.value : '' });
        if (g !== gen) return;
        key.value = '';
        await load();
        if (r.ok) say(`✓ Xong. Bấm “Bắt đầu chat”. Lần đầu ${c.label} hỏi bằng tiếng Anh ngay trong khung chat; dòng chữ vàng phía dưới dịch sang tiếng Việt và chỉ cần bấm gì. Để trống ô nhập, chọn bằng ↑ ↓ (hoặc số 1, 2, 3) rồi Enter. ` +
          (c.id === 'codex' ? 'Chọn “Sign in with ChatGPT”, trình duyệt mở ra để đăng nhập tài khoản ChatGPT.' :
           c.id === 'antigravity' ? 'Trình duyệt mở ra: đăng nhập tài khoản Google (Gmail) rồi bấm Cho phép.' :
           c.id === 'claudecode' ? 'Kiểu chữ: Enter. Sau đó chọn đăng nhập bằng tài khoản Claude, trình duyệt mở ra để đăng nhập.' : ''), 'ok');
        else say('Có lỗi: ' + (r.log || []).filter(x => /lỗi/i.test(x)).slice(-3).join(' · ') + ' Cần hỗ trợ: 0987 779 228', 'err');
      });
    }
  }

  // ---------------------------------------------------------------- ADSCivil BIM: short introduction and the way to the free trial
  function adscivil() {
    const A = ADSCIVIL, url = /^https:\/\//.test(A.trialUrl) ? A.trialUrl : '';
    const go = btn('Dùng thử miễn phí', () => {
      if (url) { post({ t: 'link', u: url }); say('✓ Đã mở trang đăng ký trong trình duyệt.', 'ok'); }
      else say('Để đăng ký dùng thử, liên hệ ' + A.contact + '.', 'ok');
    }, 'pri');
    // the way to the trial stays on top while scrolling: on a low screen the end of the page is out of sight
    body.replaceChildren(el('div', { className: 'aask' }, el('p', { textContent: A.ask }), go), ...media(A), el('p', { className: 'alead', textContent: A.lead }),
      el('ul', { className: 'alist' }, ...A.points.map(([h, t]) => el('li', {}, el('b', { textContent: h }), el('span', { textContent: t })))), toAbout());
    body.scrollTop = 0;
  }
  const toAbout = () => { const b = el('button', { className: 'ulink', textContent: ABOUT.name + ': đào tạo AI, làm app theo yêu cầu ›' }); b.onclick = () => open('ui-about'); return b; };

  // ---------------------------------------------------------------- the author (training, custom apps, BIM) and S-Studio
  function about() {
    const A = ABOUT, P = A.product, list = L => el('ul', { className: 'alist' }, ...L.map(([h, t]) => el('li', {}, el('b', { textContent: h }), el('span', { textContent: t }))));
    const web = (label, u, done, cls) => btn(label, () => { post({ t: 'link', u }); say(done, 'ok'); }, cls);
    body.replaceChildren(
      el('div', { className: 'aask' }, el('p', { textContent: A.name + ' · ' + A.phone }), web('Nhắn qua Facebook', A.facebook, '✓ Đã mở Facebook trong trình duyệt.', 'pri')),
      el('h2', { className: 'ahead', textContent: A.headline }), list(A.points), el('p', { className: 'dim', textContent: A.proof }),
      el('h2', { className: 'ahead', textContent: P.title }), el('p', { textContent: P.lead }),
      el('div', { className: 'ubtn' }, web('Tải S-Studio', P.url, '✓ Đã mở trang S-Studio trong trình duyệt.', 'pri')), el('img', { src: P.image, alt: 'S-Studio', className: 'aimg' }), list(P.points),
      el('div', { className: 'ubtn' }, btn('Xem ' + ADSCIVIL.title, () => open('ui-adscivil'))));
    body.scrollTop = 0;
  }
  // short silent clips, one after the other; the picture alone when there are none, they cannot play, or Windows animations are off
  function media(A) {
    const img = A.image ? [el('img', { src: A.image, alt: A.title, className: 'aimg' })] : [], C = A.clips || [];
    if (!C.length || matchMedia('(prefers-reduced-motion: reduce)').matches) return img;
    const v = el('video', { className: 'aimg', muted: true, playsInline: true, autoplay: true, poster: A.image || '' }), cap = el('span');
    const dots = C.map((c, i) => { const b = el('button', { className: 'adot', title: c[1], ariaLabel: c[1] }); b.onclick = () => show(i); return b; });
    const box = el('div', { className: 'aclip' }, v, el('div', { className: 'acap' }, cap, ...dots));
    let at = 0, bad = 0;
    function show(i) { at = i; v.src = C[i][0]; cap.textContent = C[i][1]; dots.forEach((d, k) => d.classList.toggle('on', k === i)); v.play().catch(() => {}); }
    v.onended = () => { bad = 0; show((at + 1) % C.length); };
    v.onerror = () => { if (++bad < C.length) show((at + 1) % C.length); else box.replaceWith(...img); };
    leave = () => { v.onended = v.onerror = null; v.pause(); v.removeAttribute('src'); v.load(); };
    show(0);
    return [box];
  }

  const list = { 'ui-adscivil': [ADSCIVIL.title, adscivil], 'ui-about': [ABOUT.title, about], 'ui-help': ['Hướng dẫn', help], 'ui-diag': ['Báo lỗi cho Steve', report], 'ui-feature': ['Đề xuất tính năng', feature], 'ui-share': ['Chia sẻ skill', share], 'ui-update': ['Cập nhật', update], 'ui-setup': ['Thiết lập Steve AI', setup] };
  function open(name) {
    if (!list[name]) return false;
    pop.hidden = true;
    if (cur === name && name !== 'ui-update') { view.hidden = false; return true; }   // already there: keep what was typed
    if (leave) { leave(); leave = null; }
    gen++; cur = name; ttl.textContent = list[name][0]; body.replaceChildren(); body.scrollTop = 0; say(''); view.hidden = false; list[name][1]();
    return true;
  }
  return { open, reply, hide, isOpen: () => !view.hidden };
})();
