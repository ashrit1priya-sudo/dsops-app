/* DSOPS shared logic: backend client, demo sign-in, reference data, demo clock, live updates and small UI helpers. */
(function () {
  const C = window.DS_CONFIG;
  const DS = window.DS = {};
  const LS = DS.LS = {
    get(k, d) { try { const v = localStorage.getItem('ds_' + k); return v == null ? d : JSON.parse(v); } catch (e) { return d; } },
    set(k, v) { try { localStorage.setItem('ds_' + k, JSON.stringify(v)); } catch (e) {} },
    del(k) { try { localStorage.removeItem('ds_' + k); } catch (e) {} }
  };

  /* ── Backend ── */
  DS.sb = null;
  try {
    if (window.supabase && C.supabaseUrl) {
      DS.sb = window.supabase.createClient(C.supabaseUrl, C.supabaseKey, {
        auth: { persistSession: true, autoRefreshToken: true, storageKey: 'ds_auth_' + (document.body.dataset.screen || 'x') },
        realtime: { params: { eventsPerSecond: 20 } }
      });
    }
  } catch (e) { console.warn('Backend unavailable', e); }
  DS.surv = () => DS.sb.schema('surv');
  DS.refdb = () => DS.sb.schema('ref');

  /* ── Text and format ── */
  DS.esc = s => String(s == null ? '' : s).replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
  DS.initials = n => String(n || '').replace(/^(Dr|Shri|Smt)\s+/i, '').split(/\s+/).filter(Boolean).slice(0, 2).map(w => w[0]).join('').toUpperCase();
  const tzOpt = { timeZone: C.tz };
  DS.fmtTime = d => d ? new Date(d).toLocaleTimeString('en-GB', Object.assign({ hour: '2-digit', minute: '2-digit' }, tzOpt)) : '';
  DS.fmtDate = d => d ? new Date(d).toLocaleDateString('en-GB', Object.assign({ day: 'numeric', month: 'short' }, tzOpt)) : '';
  DS.fmtDT = d => d ? DS.fmtDate(d) + ' ' + DS.fmtTime(d) : '';
  DS.dayKey = d => new Date(d).toLocaleDateString('en-CA', tzOpt);
  DS.ago = function (d) {
    if (!d) return '';
    const s = (DS.now() - new Date(d)) / 1000;
    if (s < 0) { const f = -s; return f < 3600 ? 'in ' + Math.round(f / 60) + ' min' : f < 172800 ? 'in ' + Math.round(f / 3600) + ' h' : 'in ' + Math.round(f / 86400) + ' days'; }
    if (s < 60) return 'just now';
    if (s < 3600) return Math.round(s / 60) + ' min ago';
    if (s < 172800) return Math.round(s / 3600) + ' h ago';
    return Math.round(s / 86400) + ' days ago';
  };
  DS.plural = (n, one, many) => n + ' ' + (n === 1 ? one : (many || one + 's'));

  /* ── Reference data (cached so the field app opens offline) ── */
  DS.ref = LS.get('ref', null);
  const REF_TABLES = ['country', 'district', 'block', 'subcentre', 'village', 'facility', 'symptom', 'syndrome', 'condition', 'item', 'task_type', 'persona', 'setting'];
  DS.loadRef = async function (force) {
    if (DS.ref && !force && DS.ref._at && Date.now() - DS.ref._at < 6e5) { index(); refreshRef(); return DS.ref; }
    await refreshRef();
    return DS.ref;
  };
  async function refreshRef() {
    if (!DS.sb) { index(); return; }
    try {
      const res = await Promise.all(REF_TABLES.map(t => DS.refdb().from(t).select('*')));
      const bad = res.find(r => r.error);
      if (bad) throw bad.error;
      const ref = { _at: Date.now() };
      REF_TABLES.forEach((t, i) => { ref[t] = res[i].data; });
      DS.ref = ref; LS.set('ref', ref);
    } catch (e) { console.warn('ref load failed', e); }
    index();
  }
  function index() {
    const R = DS.ref; if (!R) return;
    DS.by = {};
    REF_TABLES.forEach(t => { DS.by[t] = {}; (R[t] || []).forEach(r => { DS.by[t][r.id] = r; }); });
    (R.symptom || []).sort((a, b) => a.sort - b.sort);
    (R.syndrome || []).sort((a, b) => a.sort - b.sort);
    (R.persona || []).sort((a, b) => a.sort - b.sort);
    (R.village || []).sort((a, b) => a.code - b.code);
    DS.setting = {}; (R.setting || []).forEach(s => { DS.setting[s.key] = s.value; });
  }
  DS.village = id => (DS.by && DS.by.village[id]) || { name: id };
  DS.block = id => (DS.by && DS.by.block[id]) || { name: id || '' };
  DS.sc = id => (DS.by && DS.by.subcentre[id]) || { name: id };
  DS.fac = id => (DS.by && DS.by.facility[id]) || { name: id || '' };
  DS.syn = id => (DS.by && DS.by.syndrome[id]) || { name_en: id, colour: '#718096' };
  DS.cond = id => (DS.by && DS.by.condition[id]) || null;
  DS.item = id => (DS.by && DS.by.item[id]) || { name: id };
  DS.who = id => (DS.by && DS.by.persona[id]) || { name: id || 'System', title: '' };
  DS.villageCode = id => { const v = DS.village(id); return v.code ? 'V' + v.code : ''; };

  /* ── Demo sign-in: each device picks a demo role ── */
  DS.persona = LS.get('persona_' + (document.body.dataset.screen || 'x'), null);
  DS.ensureAuth = async function () {
    if (!DS.sb) throw new Error('No connection to the demo database');
    const { data } = await DS.sb.auth.getSession();
    if (data && data.session) return data.session;
    const r = await DS.sb.auth.signInAnonymously();
    if (r.error) throw r.error;
    return r.data.session;
  };
  DS.signInAs = async function (personaId) {
    await DS.ensureAuth();
    const { data, error } = await DS.surv().rpc('set_persona', { p_persona: personaId });
    if (error) throw error;
    DS.persona = data;
    LS.set('persona_' + (document.body.dataset.screen || 'x'), data);
    return data;
  };
  DS.requirePersona = async function (screens) {
    const q = new URLSearchParams(location.search);
    const want = q.get('as');
    await DS.loadRef();
    if (want && (!DS.persona || DS.persona.id !== want)) {
      try { await DS.signInAs(want); } catch (e) { DS.toast(DS.errText(e), 'err'); }
      q.delete('as'); history.replaceState(null, '', location.pathname + (q.toString() ? '?' + q : '') + location.hash);
    }
    if (!DS.persona || screens.indexOf(DS.persona.screen) < 0) {
      location.href = 'index.html?for=' + encodeURIComponent(screens[0]);
      return null;
    }
    // re-assert the role on the server (a reset or a new session may have lost it)
    if (navigator.onLine) { DS.signInAs(DS.persona.id).catch(() => {}); }
    return DS.persona;
  };
  DS.switchRole = () => { location.href = 'index.html'; };

  /* ── Calls to the database ── */
  DS.errText = e => {
    const m = (e && (e.message || e.error_description || e.hint)) || String(e);
    if (/Failed to fetch|NetworkError|network/i.test(m)) return 'No connection: saved on this device and will send when you are back online.';
    return m.replace(/^.*?ERROR:\s*/, '');
  };
  DS.rpc = async function (fn, args, opts) {
    if (!DS.sb) throw new Error('No connection to the demo database');
    const { data, error } = await DS.surv().rpc(fn, args || {});
    if (error) { if (!(opts && opts.quiet)) DS.toast(DS.errText(error), 'err'); throw error; }
    return data;
  };
  DS.q = async function (table, build) {
    let q = DS.surv().from(table).select('*');
    if (build) q = build(q);
    const { data, error } = await q;
    if (error) { console.warn(table, error); return []; }
    return data || [];
  };

  /* ── Demo clock: server time can run faster than real time ── */
  let anchor = { demo: Date.parse('2026-08-20T04:30:00Z'), local: Date.now(), speed: 1 };
  DS.now = () => new Date(anchor.demo + (Date.now() - anchor.local) * anchor.speed);
  DS.speed = () => anchor.speed;
  DS.syncClock = async function () {
    if (!DS.sb) return;
    try {
      const t0 = Date.now();
      const [{ data: now }, { data: clock }] = await Promise.all([DS.surv().rpc('now'), DS.surv().from('clock').select('*').maybeSingle()]);
      const t1 = Date.now();
      if (now) anchor = { demo: Date.parse(now), local: (t0 + t1) / 2, speed: clock ? Number(clock.speed) : 1 };
      DS.emit('clock');
    } catch (e) {}
  };

  /* ── Tiny event bus ── */
  const subs = {};
  DS.on = (ev, fn) => { (subs[ev] = subs[ev] || []).push(fn); };
  DS.emit = (ev, x) => { (subs[ev] || []).forEach(fn => { try { fn(x); } catch (e) { console.error(e); } }); };

  /* ── Live updates: one channel, many tables ── */
  DS.live = function (tables) {
    if (!DS.sb) return;
    const ch = DS.sb.channel('ds-' + Math.random().toString(36).slice(2));
    tables.forEach(t => ch.on('postgres_changes', { event: '*', schema: 'surv', table: t }, p => DS.emit('db:' + t, p)));
    ch.subscribe(st => { DS.emit('live', st); });
    DS.on('db:clock', () => DS.syncClock());
    DS.on('db:state', p => { if (p && p.new && p.old && p.new.script_started && p.new.script_started !== p.old.script_started && !p.new.script) DS.emit('reset'); });
    return ch;
  };

  /* ── Server tick: releases demo-script steps, background reports and escalations ── */
  DS.startTick = function (ms) {
    const run = async () => { if (!DS.sb || !DS.persona || document.hidden) return; try { await DS.surv().rpc('tick'); } catch (e) {} };
    run(); return setInterval(run, ms || 5000);
  };

  /* ── UI helpers ── */
  DS.toast = function (msg, kind) {
    let box = document.getElementById('toasts');
    if (!box) { box = document.createElement('div'); box.id = 'toasts'; document.body.appendChild(box); }
    const el = document.createElement('div'); el.className = 'toast ' + (kind || ''); el.textContent = msg;
    box.appendChild(el); setTimeout(() => el.remove(), kind === 'err' ? 6000 : 3800);
  };
  DS.beep = function () {
    try {
      const a = new (window.AudioContext || window.webkitAudioContext)(); const o = a.createOscillator(); const g = a.createGain();
      o.connect(g); g.connect(a.destination); o.frequency.value = 880; g.gain.value = 0.06; o.start();
      setTimeout(() => { o.frequency.value = 660; }, 140); setTimeout(() => { o.stop(); a.close(); }, 300);
    } catch (e) {}
  };
  DS.modal = function (opts) {
    return new Promise(resolve => {
      const back = document.createElement('div'); back.className = 'modal-back';
      back.innerHTML = `<div class="modal" role="dialog" aria-modal="true"><div class="hd"><h2 class="grow">${DS.esc(opts.title || '')}</h2>
        <button class="btn ghost sm" data-x aria-label="Close">✕</button></div><div class="bd">${opts.body || ''}</div>
        <div class="ft">${(opts.actions || [{ label: 'Close' }]).map((a, i) => `<button class="btn ${a.cls || ''}" data-i="${i}">${DS.esc(a.label)}</button>`).join('')}</div></div>`;
      document.body.appendChild(back);
      const close = v => { back.remove(); resolve(v); };
      back.addEventListener('click', async e => {
        if (e.target === back || e.target.closest('[data-x]')) return close(null);
        const b = e.target.closest('[data-i]'); if (!b) return;
        const a = (opts.actions || [])[+b.dataset.i];
        if (!a || !a.onClick) return close(a ? a.value : null);
        b.disabled = true;
        try { const v = await a.onClick(back.querySelector('.modal')); if (v !== false) close(v === undefined ? true : v); }
        catch (err) { b.disabled = false; }
      });
      if (opts.onOpen) opts.onOpen(back.querySelector('.modal'));
      const f = back.querySelector('input,select,textarea'); if (f) setTimeout(() => f.focus(), 30);
    });
  };
  DS.levelChip = l => `<span class="chip ${l}">${{ watch: 'Watch', warning: 'Warning', outbreak: 'Outbreak' }[l] || l}</span>`;
  DS.STATUS = { raised: 'Alert raised', acknowledged: 'Acknowledged', investigating: 'Investigating', declared: 'Outbreak declared', dismissed: 'Dismissed', response: 'Response', monitoring: 'Monitoring', closed: 'Closed' };
  DS.statusChip = s => `<span class="chip ${s === 'closed' || s === 'dismissed' ? '' : s === 'raised' ? 'warning' : 'info'}">${DS.STATUS[s] || s}</span>`;
  DS.taskChip = s => `<span class="chip ${{ open: '', in_progress: 'info', blocked: 'warning', done: 'brand', verified: 'ok' }[s]}">${{ open: 'Open', in_progress: 'In progress', blocked: 'Blocked', done: 'Done', verified: 'Verified' }[s] || s}</span>`;
  DS.icdList = arr => (arr || []).map(c => `<span class="mono">${DS.esc(c)}</span>`).join(', ');

  /* ── Simulated phone: SMS-style messages for one demo role ── */
  DS.Phone = function (el, opts) {
    const st = { persona: opts.persona, msgs: [], as: opts.simAs || '' };
    async function load() {
      st.msgs = await DS.q('message', q => q.eq('persona_id', st.persona).order('id', { ascending: true }).limit(200));
      render();
    }
    function render() {
      const p = DS.who(st.persona);
      el.innerHTML = `
        ${opts.picker ? `<div class="row" style="padding:10px 12px;border-bottom:1px solid var(--line);background:#fff">
          <span class="small b">Phone of</span><select class="input" data-pick style="padding:6px 8px">${DS.ref.persona.filter(x => x.phone).map(x =>
            `<option value="${x.id}" ${x.id === st.persona ? 'selected' : ''}>${DS.esc(x.name)} · ${DS.esc(x.title.split(',')[0])}</option>`).join('')}</select></div>` : ''}
        <div class="sim-label">Simulated SMS · no real message is sent</div>
        <div class="phone"><div class="thread">${st.msgs.length ? st.msgs.map(m => `<div class="bub ${m.direction} ${m.ok ? '' : 'bad'}">${DS.esc(m.text)}
          <div class="m">${m.direction === 'in' ? 'Sent by ' + DS.esc(p.name.split(' ')[0]) : 'DSOPS'} · ${DS.fmtDT(m.at)}</div></div>`).join('')
          : `<div class="empty small">No messages yet for ${DS.esc(p.name)}.</div>`}</div>
        ${opts.compose ? `<form class="composer" data-send>
          ${opts.simAs !== undefined ? `<select class="input" data-as style="width:130px;padding:6px">${DS.ref.persona.filter(x => ['asha', 'anm', 'rrt'].includes(x.role)).map(x =>
            `<option value="${x.id}" ${x.id === st.as ? 'selected' : ''}>${DS.esc(x.name.split(' ')[0])}</option>`).join('')}</select>` : ''}
          <input class="input" data-text placeholder="${DS.esc(opts.placeholder || 'FEVER 3 RASH 2 V117')}" autocomplete="off">
          <button class="btn primary" type="submit">Send</button></form>` : ''}</div>`;
      const th = el.querySelector('.thread'); th.scrollTop = th.scrollHeight;
      const pick = el.querySelector('[data-pick]'); if (pick) pick.onchange = () => { st.persona = pick.value; load(); };
      const asSel = el.querySelector('[data-as]'); if (asSel) asSel.onchange = () => { st.as = asSel.value; if (opts.followAs) { st.persona = asSel.value; load(); } };
      const f = el.querySelector('[data-send]');
      if (f) f.onsubmit = async e => {
        e.preventDefault();
        const inp = f.querySelector('[data-text]'); const text = inp.value.trim(); if (!text) return;
        inp.value = '';
        try {
          if (opts.onSend) await opts.onSend(text, st.as);
          else await DS.rpc('sms_in', { p_text: text, p_as: st.as || null });
        } catch (err) { inp.value = text; }
      };
    }
    DS.on('db:message', p => { if (p.new && p.new.persona_id === st.persona) { st.msgs.push(p.new); render(); } });
    DS.on('reset', load);
    load();
    return { reload: load, setPersona(id) { st.persona = id; st.as = id; load(); } };
  };

  /* ── Service worker for the installable app ── */
  if ('serviceWorker' in navigator && location.protocol === 'https:') {
    window.addEventListener('load', () => navigator.serviceWorker.register('sw.js').catch(() => {}));
  }
})();
