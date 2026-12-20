/* DSOPS demo admin: scripts, clock, background activity, reset, alert levels, demo roles and the audit log. */
(function () {
  const E = DS.esc;
  const view = document.getElementById('view');
  const S = { state: null, queue: [], audit: [] };
  const SCRIPTS = [
    ['dengue', 'Dengue cluster after rains', 'Murhu block. Fever with rash, bleeding or joint pain across three sub-centres, partly by SMS. The cluster alert fires in about 30 seconds; CHC Murhu runs short of dengue tests and the lab confirms dengue. About 3½ minutes.'],
    ['cholera', 'Cholera from a contaminated well', 'Tapkara, Torpa block. Watery diarrhoea and vomiting in one catchment, starting with an SMS from the Sahiya. The threshold alert fires in about a minute; CHC Torpa uses cholera tests. About 2½ minutes.'],
    ['unknown', 'Unknown fever with rash and jaundice', 'Arki block. Symptoms that match no known condition; flagged as a possible new syndrome after the third case. About 1½ minutes.']];

  async function start() {
    const p = await DS.requirePersona(['admin', 'cc']);
    if (!p) return;
    if (!['admin', 'dso', 'dho'].includes(p.role)) { view.innerHTML = '<div class="card bd">The demo controls are for the administrator, the district surveillance officer and the district health officer.</div>'; return; }
    document.getElementById('who').innerHTML = `<div class="avatar">${DS.initials(p.name)}</div><div><div class="b">${E(p.name)}</div><div class="tiny" style="opacity:.7">${E(p.title.split(',')[0])}</div></div>`;
    document.getElementById('who').onclick = DS.switchRole;
    await DS.syncClock();
    setInterval(clock, 1000); clock();
    await load();
    DS.live(['state', 'clock', 'incident']);
    let t; DS.on('db:state', () => { clearTimeout(t); t = setTimeout(load, 800); });
    DS.on('clock', () => { clock(); load(); });
    DS.on('db:incident', p => { if (p.eventType === 'INSERT') DS.toast('Alert raised: ' + (p.new.code || ''), 'alert'); });
    DS.startTick(4000);
    setInterval(load, 10000);
  }
  function clock() {
    const n = DS.now();
    document.getElementById('clock').innerHTML = `<span>${n.toLocaleDateString('en-GB', { weekday: 'short', day: 'numeric', month: 'short', year: 'numeric', timeZone: 'Asia/Kolkata' })}</span>
      <b>${n.toLocaleTimeString('en-GB', { hour: '2-digit', minute: '2-digit', second: '2-digit', timeZone: 'Asia/Kolkata' })}</b>${DS.speed() > 1 ? `<span class="speed">FAST ×${DS.speed()}</span>` : ''}`;
  }
  async function load() {
    const [st, q, a] = await Promise.all([DS.q('state'), DS.q('sim_queue', x => x.eq('done', false).order('due_at')), DS.q('audit', x => x.order('id', { ascending: false }).limit(60))]);
    S.state = st[0]; S.queue = q; S.audit = a;
    await DS.loadRef(true);
    render();
  }
  function render() {
    const st = S.state || {}; const fast = DS.speed() > 1;
    const base = location.href.replace(/admin\.html.*$/, '');
    view.innerHTML = `<div class="row" style="margin-bottom:12px"><h1>Demo controls</h1><span class="chip synthetic">Synthetic data only</span></div>
      <div class="grid2"><div class="col" style="gap:14px">
        <div class="card"><div class="hd"><h3>Demo scripts</h3>${st.script ? `<span class="chip warning pulse-dot">Running: ${E(st.script)} · ${S.queue.length} steps left</span><button class="btn sm right" data-stop>Stop</button>` : '<span class="chip right">Idle</span>'}</div>
          ${SCRIPTS.map(s => `<div class="bd row" style="border-bottom:1px solid var(--line);align-items:flex-start"><div class="grow"><b>${E(s[1])}</b><div class="small muted">${E(s[2])}</div></div>
            <button class="btn primary" data-script="${s[0]}" ${st.script ? 'disabled' : ''}>Start</button></div>`).join('')}
          <div class="bd small muted">Tip: open the command centre on the laptop and the field app on a phone before you start a script. Alerts, messages and stock changes appear on every screen as they happen.</div></div>
        <div class="card"><div class="hd"><h3>Demo clock</h3></div><div class="bd">
          <div class="small">Demo time runs from <b>20 August 2026</b>, in the monsoon season, so the seasonal patterns and the forecast make sense.</div>
          <div class="row wrap" style="margin-top:10px"><button class="btn ${fast ? '' : 'primary'}" data-speed="1">Normal time</button>
            <button class="btn ${fast ? 'primary' : ''}" data-speed="${(DS.setting && DS.setting.fast_speed) || 120}">Fast clock (2 hours a minute)</button>
            <button class="btn" data-jump="2">Jump ahead 2 hours</button><button class="btn" data-jump="24">Jump ahead 1 day</button></div>
          <div class="tiny muted" style="margin-top:8px">The fast clock shows time limits and escalations live: a 2-hour limit passes in about a minute. Jumping ahead fills the gap with the usual background reports.</div></div></div>
        <div class="card"><div class="hd"><h3>Background activity</h3><label class="row right small"><input type="checkbox" data-bg ${st.background ? 'checked' : ''}> Normal-day reports</label></div>
          <div class="bd small muted">When on, reports arrive at the usual rate for the season (about two an hour across the district at normal speed), so the map is never empty.</div></div>
        <div class="card" style="border-color:rgba(197,48,48,.35)"><div class="hd"><h3>Reset</h3></div><div class="bd small">Returns the demo to a clean starting state: removes alerts, tasks, comments, messages and requests, restores stock and sets the clock back. Run it before each meeting.
          <div style="margin-top:10px"><button class="btn danger" data-reset>Reset the demo</button></div></div></div>
      </div><div class="col" style="gap:14px">
        <div class="card"><div class="hd"><h3>Open on each screen</h3></div><div class="bd small">
          <div class="row" style="align-items:flex-start;gap:14px"><div id="qr" style="width:132px;height:132px;flex:none"></div><div>
            <b>Phone: Sahiya field app</b><div class="muted">Scan to open as Sunita Munda, Sahiya at HSC Murhu.</div>
            <div class="mono tiny" style="word-break:break-all;margin-top:4px">${E(base)}field.html?as=sahiya-murhu</div></div></div>
          <div style="margin-top:12px">${DS.ref.persona.map(p => `<div class="row" style="padding:5px 0;border-bottom:1px solid var(--line)"><span class="grow"><b>${E(p.name)}</b> <span class="tiny muted">${E(p.title)}</span></span>
            <a class="btn sm" target="_blank" href="${{ field: 'field.html', cc: 'cc.html', facility: 'facility.html', admin: 'admin.html' }[p.screen]}?as=${p.id}">Open</a></div>`).join('')}</div></div></div>
        <div class="card"><div class="hd"><h3>Alert levels</h3><span class="tiny muted right">${['dso', 'admin'].includes(DS.persona.role) ? 'the district surveillance officer can change these' : 'view only'}</span></div>
          <table class="t"><thead><tr><th>Syndrome</th><th>ICD-10</th><th class="num">Cases</th><th class="num">Within (hours)</th><th></th></tr></thead><tbody>
          ${DS.ref.syndrome.filter(s => s.id !== 'OT').map(s => `<tr><td>${E(s.name_en)}</td><td class="mono">${E(s.icd)}</td><td class="num">${s.threshold}</td><td class="num">${s.window_hours}</td>
            <td>${['dso', 'admin'].includes(DS.persona.role) ? `<button class="btn sm" data-th="${s.id}">Change</button>` : ''}</td></tr>`).join('')}</tbody></table></div>
        <div class="card"><div class="hd"><h3>Audit log</h3><span class="tiny muted right">every sign-in and change; cannot be edited</span></div>
          <div style="max-height:320px;overflow:auto"><table class="t"><tbody>${S.audit.map(a => `<tr><td class="tiny mono">${DS.fmtDT(a.demo_at || a.at)}</td><td class="small">${E(DS.who(a.persona_id).name)}</td><td class="small"><b>${E(a.action)}</b> ${E(a.entity || '')}</td></tr>`).join('')}</tbody></table></div></div>
      </div></div>`;
    try { if (window.qrcode) { const q = qrcode(0, 'M'); q.addData(base + 'field.html?as=sahiya-murhu'); q.make(); document.getElementById('qr').innerHTML = q.createSvgTag({ cellSize: 3, margin: 2 }); } } catch (e) {}
    bind();
  }
  function bind() {
    view.querySelectorAll('[data-script]').forEach(b => b.onclick = async () => { b.disabled = true; try { const r = await DS.rpc('sim_start', { p_script: b.dataset.script }); DS.toast(`Started: ${r.steps} steps. Watch the command centre.`); } catch (e) {} load(); });
    const stop = view.querySelector('[data-stop]'); if (stop) stop.onclick = async () => { await DS.rpc('sim_stop'); load(); };
    view.querySelectorAll('[data-speed]').forEach(b => b.onclick = async () => { await DS.rpc('set_clock', { p_speed: +b.dataset.speed, p_date: null }); await DS.syncClock(); DS.toast(+b.dataset.speed > 1 ? 'Fast clock on' : 'Normal time'); render(); });
    view.querySelectorAll('[data-jump]').forEach(b => b.onclick = async () => { const d = new Date(DS.now().getTime() + +b.dataset.jump * 3600e3); await DS.rpc('set_clock', { p_speed: DS.speed(), p_date: d.toISOString() }); await DS.syncClock(); DS.toast('Clock moved ahead ' + b.dataset.jump + ' hours'); });
    view.querySelector('[data-bg]').onchange = async e => { await DS.rpc('set_background', { p_on: e.target.checked }); load(); };
    view.querySelector('[data-reset]').onclick = async () => {
      const ok = await DS.modal({ title: 'Reset the demo?', body: '<div class="small">All alerts, tasks, comments, messages and supply requests made during demos are removed, stock is restored and the clock goes back to 20 August 2026, 10:00. The synthetic population and history stay. The audit log keeps a record of the reset.</div>',
        actions: [{ label: 'Cancel' }, { label: 'Reset', cls: 'danger', onClick: () => DS.rpc('reset_demo') }] });
      if (ok) { await DS.syncClock(); DS.toast('Demo reset. Ready.'); load(); }
    };
    view.querySelectorAll('[data-th]').forEach(b => b.onclick = async () => {
      const s = DS.by.syndrome[b.dataset.th];
      const ok = await DS.modal({ title: 'Alert level · ' + s.name_en, body: `<div class="row"><div class="grow"><label class="lbl">Cases</label><input class="input" id="tc" type="number" value="${s.threshold}"></div>
        <div class="grow"><label class="lbl">Within (hours)</label><input class="input" id="tw" type="number" value="${s.window_hours}"></div></div>`,
        actions: [{ label: 'Cancel' }, { label: 'Save', cls: 'primary', onClick: m => DS.rpc('set_threshold', { p_syndrome: s.id, p_threshold: +m.querySelector('#tc').value, p_window: +m.querySelector('#tw').value }) }] });
      if (ok) { DS.toast('Alert level saved'); load(); }
    });
  }
  start().catch(e => { view.innerHTML = `<div class="card bd">Could not start: ${E(DS.errText(e))}</div>`; console.error(e); });
})();
