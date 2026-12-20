/* DSOPS district command centre: map, alerts, incidents, tasks, supplies, forecast and reports. */
(function () {
  const E = DS.esc;
  const view = document.getElementById('view');
  const S = { incidents: [], tasks: [], esc: [], reqs: [], stock: [], moves: [], rep72: [], map: null, weekly: null, rain: null,
    fc: { block: 'MUR', syn: 'FR', scenario: null }, rpt: { week: null }, taskFilter: 'open', stockFac: 'CHC-MUR', seenInc: null, unread: 0 };
  const role = () => DS.persona.role;
  const canAct = () => ['dso', 'dho', 'admin', 'state'].includes(role());
  const canApprove = () => ['dho', 'admin'].includes(role());
  const canIssue = () => ['store', 'dho', 'admin'].includes(role());
  const openInc = i => !['closed', 'dismissed'].includes(i.status);
  const route = () => { const h = location.hash.replace(/^#\/?/, '').split('/'); return { tab: h[0] || 'overview', id: h[1] ? +h[1] : null }; };

  async function start() {
    const p = await DS.requirePersona(['cc']);
    if (!p) return;
    topbar();
    await DS.syncClock();
    setInterval(clock, 1000); clock();
    setInterval(DS.syncClock, 60000);
    await loadAll();
    DS.live(['incident', 'incident_event', 'report', 'task', 'comment', 'escalation', 'requisition', 'stock', 'message', 'diagnosis', 'clock', 'state']);
    wireLive();
    window.addEventListener('hashchange', render);
    render();
    DS.startTick(5000);
    document.getElementById('msgs').onclick = toggleDrawer;
    DS.Phone(document.getElementById('drawer'), { persona: p.id, picker: true, compose: true, simAs: 'sahiya-murhu', placeholder: 'FEVER 3 RASH 2 V117' });
  }

  /* ── Top bar ── */
  function topbar() {
    const p = DS.persona;
    document.getElementById('who').innerHTML = `<div class="avatar">${DS.initials(p.name)}</div><div><div class="b">${E(p.name)}</div><div class="tiny" style="opacity:.7">${E(p.title.split(',')[0])}</div></div>`;
    document.getElementById('who').onclick = DS.switchRole;
    document.getElementById('district').textContent = 'Khunti district, Jharkhand';
  }
  function clock() {
    const n = DS.now(), sp = DS.speed();
    document.getElementById('clock').innerHTML = `<span>${n.toLocaleDateString('en-GB', { weekday: 'short', day: 'numeric', month: 'short', year: 'numeric', timeZone: 'Asia/Kolkata' })}</span>
      <b>${n.toLocaleTimeString('en-GB', { hour: '2-digit', minute: '2-digit', second: sp > 1 ? undefined : undefined, timeZone: 'Asia/Kolkata' })}</b>${sp > 1 ? `<span class="speed">FAST ×${sp}</span>` : ''}`;
  }
  function toggleDrawer() { const d = document.getElementById('drawer'); d.classList.toggle('open'); S.unread = 0; badge(); }
  function badge() { const b = document.getElementById('msgs-badge'); b.textContent = S.unread; b.classList.toggle('hide', !S.unread); }

  /* ── Data ── */
  async function loadAll() {
    await Promise.all([loadIncidents(), loadTasks(), loadEsc(), loadReqs(), loadStock(), loadReports()]);
  }
  async function loadIncidents() { S.incidents = await DS.q('incident', q => q.order('id', { ascending: false }).limit(150)); if (S.seenInc == null) S.seenInc = Math.max(0, ...S.incidents.map(i => i.id)); }
  async function loadTasks() { S.tasks = await DS.q('task', q => q.order('id', { ascending: false }).limit(300)); }
  async function loadEsc() { S.esc = await DS.q('escalation', q => q.order('id', { ascending: false }).limit(100)); }
  async function loadReqs() { S.reqs = await DS.q('requisition', q => q.order('id', { ascending: false }).limit(100)); }
  async function loadStock() {
    S.stock = await DS.q('stock');
    S.moves = await DS.q('stock_move', q => q.eq('kind', 'use').gte('at', new Date(DS.now() - 7 * 864e5).toISOString()).limit(2000));
  }
  async function loadReports() {
    S.rep72 = await DS.q('report', q => q.gte('at', new Date(DS.now() - 3 * 864e5).toISOString()).select('id,village_id,subcentre_id,block_id,syndrome_id,at,source,incident_id').limit(3000));
  }
  const timers = {};
  const later = (k, fn, ms) => { clearTimeout(timers[k]); timers[k] = setTimeout(fn, ms || 350); };
  function wireLive() {
    DS.on('db:incident', p => {
      if (p.eventType === 'INSERT' && p.new) {
        DS.beep(); DS.toast(`New alert ${p.new.code || ''}: ${DS.syn(p.new.syndrome_id).name_en} in ${DS.block(p.new.block_id).name} block`, 'alert');
      } else if (p.eventType === 'UPDATE' && p.new && p.old && p.new.level !== p.old.level && p.new.level === 'warning') { DS.beep(); }
      later('inc', async () => { await loadIncidents(); refresh(); });
    });
    DS.on('db:report', p => {
      if (!p.new || !p.new.id) return;
      const k = S.rep72.findIndex(r => r.id === p.new.id);
      if (k >= 0) S.rep72[k] = p.new; else S.rep72.push(p.new);
      later('rep', refresh, 600);
    });
    DS.on('db:task', () => later('task', async () => { await loadTasks(); refresh(); }));
    DS.on('db:escalation', p => { if (p.eventType === 'INSERT') DS.toast('Escalation: ' + (p.new.text || '').slice(0, 90), 'alert'); later('esc', async () => { await loadEsc(); refresh(); }); });
    DS.on('db:requisition', () => later('req', async () => { await loadReqs(); refresh(); }));
    DS.on('db:stock', () => later('stock', async () => { await loadStock(); refresh(); }, 600));
    ['incident_event', 'comment', 'diagnosis'].forEach(t => DS.on('db:' + t, () => { if (route().tab === 'incident') later('detail', renderIncident, 500); }));
    DS.on('db:message', p => { if (p.new && p.new.persona_id === DS.persona.id && p.new.direction === 'out' && !document.getElementById('drawer').classList.contains('open')) { S.unread++; badge(); } });
    DS.on('reset', async () => { DS.toast('Demo reset'); S.seenInc = 0; await DS.syncClock(); await loadAll(); S.weekly = null; render(); });
    DS.on('clock', clock);
  }
  function refresh() {
    const r = route();
    if (r.tab === 'overview') updateOverview();
    else if (r.tab === 'incident') renderIncident();
    else render();
    navBadges();
  }

  /* ── Navigation ── */
  function navBadges() {
    const open = S.incidents.filter(i => i.status === 'raised').length;
    const over = S.tasks.filter(t => ['open', 'in_progress', 'blocked'].includes(t.status) && new Date(t.deadline) < DS.now()).length;
    const short = S.stock.filter(s => s.qty < s.min_qty && DS.fac(s.facility_id).kind !== 'STORE').length + S.reqs.filter(q => (q.status === 'requested' && canApprove()) || (q.status === 'approved' && canIssue())).length;
    const set = (id, n) => { const b = document.querySelector(`[data-nav="${id}"] .badge`); if (b) { b.textContent = n; b.classList.toggle('hide', !n); } };
    set('incidents', open); set('tasks', over); set('supplies', short);
  }
  function render() {
    const r = route();
    document.querySelectorAll('[data-nav]').forEach(b => b.classList.toggle('on', b.dataset.nav === (r.tab === 'incident' ? 'incidents' : r.tab)));
    if (r.tab !== 'overview' && S.map) { S.map = null; }
    if (r.tab !== 'incident') delete view.dataset.inc;
    if (r.tab === 'overview') renderOverview();
    else if (r.tab === 'incidents') renderIncidents();
    else if (r.tab === 'incident') renderIncident();
    else if (r.tab === 'tasks') renderTasks();
    else if (r.tab === 'supplies') renderSupplies();
    else if (r.tab === 'forecast') renderForecast();
    else if (r.tab === 'reports') renderReports();
    navBadges();
  }
  document.querySelectorAll('[data-nav]').forEach(b => b.onclick = () => { location.hash = '#/' + b.dataset.nav; });

  /* ── Overview ── */
  function renderOverview() {
    view.innerHTML = `<div class="kpis" id="kpis"></div><div class="overview"><div style="position:relative;height:100%">
      <div id="map"></div><div class="leg"><b class="small">Sub-centre areas</b>
        <div class="row"><span class="dot" style="background:#DD6B20"></span>Warning</div><div class="row"><span class="dot" style="background:#D69E2E"></span>Watch</div>
        <div class="row"><span class="dot" style="background:#E53E3E"></span>Outbreak</div><div class="row"><span class="dot" style="background:#1C2B40"></span>Village: reports in 72 h</div>
        <div class="row"><span class="dot" style="background:#0F766E;border-radius:2px"></span>Hospital / CHC</div></div></div>
      <div class="side"><div class="card"><div class="hd"><h3>Open alerts</h3><span class="right tiny muted">newest first</span></div><div id="alerts"></div></div>
      <div class="card"><div class="hd"><h3>Escalations</h3></div><div id="escs"></div></div></div></div>`;
    S.map = DSMap.create(document.getElementById('map'), { onIncident: id => { location.hash = '#/incident/' + id; } });
    updateOverview();
  }
  function counts72() { const c = {}; const from = DS.now() - 3 * 864e5; S.rep72.forEach(r => { if (new Date(r.at) >= from) c[r.village_id] = (c[r.village_id] || 0) + 1; }); return c; }
  function updateOverview() {
    if (!document.getElementById('kpis')) return render();
    const open = S.incidents.filter(openInc);
    const today = DS.dayKey(DS.now());
    const rToday = S.rep72.filter(r => DS.dayKey(r.at) === today).length;
    const over = S.tasks.filter(t => ['open', 'in_progress', 'blocked'].includes(t.status) && new Date(t.deadline) < DS.now()).length;
    const short = S.stock.filter(s => s.qty < s.min_qty && DS.fac(s.facility_id).kind !== 'STORE').length;
    document.getElementById('kpis').innerHTML = `
      <div class="kpi ${open.length ? 'alert' : ''}"><div class="v">${open.length}</div><div class="l">Open alerts and outbreaks</div></div>
      <div class="kpi"><div class="v">${rToday}</div><div class="l">Reports today (district)</div></div>
      <div class="kpi ${over ? 'crit' : ''}"><div class="v">${over}</div><div class="l">Tasks overdue</div></div>
      <div class="kpi ${short ? 'crit' : ''}"><div class="v">${short}</div><div class="l">Stock below minimum</div></div>`;
    document.getElementById('alerts').innerHTML = open.length ? open.map(i => alertItem(i)).join('') : `<div class="empty small">No open alerts. Reports are coming in at the usual level.</div>`;
    document.getElementById('alerts').querySelectorAll('[data-inc]').forEach(a => a.onclick = () => { location.hash = '#/incident/' + a.dataset.inc; });
    const es = S.esc.filter(e => e.status === 'open');
    document.getElementById('escs').innerHTML = es.length ? es.slice(0, 8).map(e => `<div class="bd small" style="border-bottom:1px solid var(--line)">
      <div class="row"><span class="chip ${e.level > 1 ? 'outbreak' : 'warning'}">Level ${e.level}</span><b>${E(DS.who(e.to_persona).name)}</b><span class="right tiny muted">${DS.ago(e.at)}</span></div>
      <div style="margin-top:4px">${E(e.text)}</div></div>`).join('') : `<div class="empty small">No open escalations.</div>`;
    if (S.map) S.map.update({ counts: counts72(), incidents: open });
  }
  function alertItem(i) {
    const col = { watch: '#D69E2E', warning: '#DD6B20', outbreak: '#E53E3E' }[i.level];
    const fresh = i.id > (S.seenInc || 0) && i.status === 'raised';
    return `<div class="alert-item ${fresh ? 'new' : ''}" data-inc="${i.id}"><div class="bar" style="background:${col}"></div><div class="grow">
      <div class="row">${DS.levelChip(i.level)}<b>${E(i.code)}</b>${DS.statusChip(i.status)}<span class="right tiny muted">${DS.ago(i.raised_at)}</span></div>
      <div class="b small" style="margin-top:5px">${E(i.condition_id ? DS.cond(i.condition_id).name + ' (' + DS.cond(i.condition_id).icd + ')' : DS.syn(i.syndrome_id).name_en)} · ${E(DS.block(i.block_id).name)} block</div>
      <div class="small muted" style="margin-top:2px">${E(i.reason)}</div>
      <div class="tiny muted" style="margin-top:4px">${i.cases} cases · ${(i.village_ids || []).length} villages${i.escalation ? ' · <b style="color:var(--crit)">escalated</b>' : ''}</div></div></div>`;
  }

  /* ── Incidents list ── */
  function renderIncidents() {
    view.innerHTML = `<div class="row" style="margin-bottom:12px"><h1>Alerts and outbreaks</h1></div>
      <div class="card"><table class="t"><thead><tr><th>Code</th><th>Level</th><th>Status</th><th>Syndrome or condition</th><th>Block</th><th class="num">Cases</th><th>Raised</th><th>Why</th></tr></thead><tbody>
      ${S.incidents.map(i => `<tr class="click" data-inc="${i.id}"><td class="mono b">${E(i.code)}</td><td>${DS.levelChip(i.level)}</td><td>${DS.statusChip(i.status)}</td>
        <td>${E(i.condition_id ? DS.cond(i.condition_id).name : DS.syn(i.syndrome_id).name_en)}</td><td>${E(DS.block(i.block_id).name)}</td><td class="num">${i.cases}</td>
        <td class="small">${DS.fmtDT(i.raised_at)}</td><td class="small muted" style="max-width:380px">${E(i.reason)}</td></tr>`).join('') || `<tr><td colspan="8" class="empty">No alerts yet. Start a demo script from the admin screen, or report cases from the field app.</td></tr>`}
      </tbody></table></div>`;
    view.querySelectorAll('[data-inc]').forEach(r => r.onclick = () => { location.hash = '#/incident/' + r.dataset.inc; });
  }

  /* ── Incident detail ── */
  const STAGES = [['raised', 'Alert raised', 'raised_at'], ['acknowledged', 'Acknowledged', 'acknowledged_at'], ['investigating', 'Investigation', null],
    ['declared', 'Declared', 'declared_at'], ['response', 'Response', null], ['monitoring', 'Monitoring', null], ['closed', 'Closed', 'closed_at']];
  async function renderIncident() {
    const id = route().id;
    const [incs, ev, reps, tasks, cmts, reqs, escs] = await Promise.all([
      DS.q('incident', q => q.eq('id', id)), DS.q('incident_event', q => q.eq('incident_id', id).order('id', { ascending: false }).limit(400)),
      DS.q('report', q => q.eq('incident_id', id).order('at', { ascending: false }).limit(500)), DS.q('task', q => q.eq('incident_id', id).order('id')),
      DS.q('comment', q => q.eq('incident_id', id).order('id')), DS.q('requisition', q => q.eq('incident_id', id).order('id')),
      DS.q('escalation', q => q.eq('incident_id', id).order('id', { ascending: false }))]);
    const i = incs[0];
    if (!i) { view.innerHTML = '<div class="empty">Incident not found.</div>'; return; }
    if (route().tab !== 'incident' || route().id !== id) return;
    const diags = reps.length ? await DS.q('diagnosis', q => q.in('report_id', reps.map(r => r.id))) : [];
    S.curDiags = diags;
    const c = i.condition_id ? DS.cond(i.condition_id) : null;
    const syn = DS.syn(i.syndrome_id);
    const reached = s => { const order = STAGES.map(x => x[0]); const cur = i.status === 'dismissed' ? 'closed' : i.status; return order.indexOf(s) <= order.indexOf(cur); };
    const stageTime = st => { const f = STAGES.find(x => x[0] === st)[2]; if (f && i[f]) return DS.fmtDT(i[f]); const e = ev.slice().reverse().find(x => x.kind === 'status' && new RegExp(st === 'investigating' ? 'Investigation' : st === 'response' ? 'Response' : st === 'monitoring' ? 'monitoring' : st, 'i').test(x.text)); return e ? DS.fmtDT(e.at) : ''; };
    const req = c ? c.closure_days : 14;
    const since = (DS.now() - new Date(i.last_case_at)) / 864e5;
    const vills = {}; reps.forEach(r => { vills[r.village_id] = (vills[r.village_id] || 0) + 1; });
    const vmax = Math.max(1, ...Object.values(vills));
    const diagOf = rid => diags.filter(d => d.report_id === rid).sort((a, b) => b.id - a.id)[0];
    const caseEvents = ev.filter(e => e.kind === 'case').length;
    // keep a comment being typed, and the scroll position, when live updates redraw the page
    const keep = { t: (view.querySelector('#ctext') || {}).value || '', m: (view.querySelector('#cment') || {}).value || '', a: !!(view.querySelector('#cact') || {}).checked,
      f: document.activeElement && document.activeElement.id === 'ctext', y: view.scrollTop, same: view.dataset.inc === String(id) };
    view.dataset.inc = String(id);
    view.innerHTML = `<div class="no-print row" style="margin-bottom:8px"><button class="btn sm" onclick="history.back()">‹ Back</button></div>
      <div class="inc-head"><div class="grow"><div class="row wrap"><h1 class="mono">${E(i.code)}</h1>${DS.levelChip(i.level)}${DS.statusChip(i.status)}
        ${i.escalation ? `<span class="chip outbreak">Escalated</span>` : ''}</div>
        <div style="font-size:16px;font-weight:600;margin-top:4px">${E(c ? c.name + ' · ICD-10 ' + c.icd : syn.name_en + ' · syndrome ' + syn.icd)}</div>
        <div class="small muted">${E(DS.block(i.block_id).name)} block · ${(i.subcentre_ids || []).map(s => E(DS.sc(s).name)).join(', ')} · ${i.cases} cases in ${(i.village_ids || []).length} villages · first case ${DS.fmtDT(i.first_case_at)}, latest ${DS.fmtDT(i.last_case_at)}</div></div>
        <div class="no-print col" style="align-items:flex-end">${actionButtons(i)}</div></div>
      <div class="why ${i.level}"><div class="tiny b" style="text-transform:uppercase;letter-spacing:.05em;color:var(--text3)">Why this alert · rule: ${E({ threshold: 'cases above the alert level', cluster: 'cases close in place and time', baseline: 'above the usual level', unusual: 'unusual symptom combination' }[i.rule] || i.rule)}</div>
        <div style="font-size:15px;font-weight:600;margin-top:3px">${E(i.reason)}</div>${i.status === 'dismissed' ? `<div class="small" style="margin-top:4px">Dismissed: ${E(i.dismiss_reason)}</div>` : ''}</div>
      <div class="stages">${STAGES.map(s => `<div class="stage ${reached(s[0]) ? (s[0] === (i.status === 'dismissed' ? 'closed' : i.status) ? 'cur done' : 'done') : ''}"><i></i>${s[1]}<span class="tm">${reached(s[0]) ? stageTime(s[0]) : ''}</span></div>`).join('')}</div>
      <div class="grid2"><div class="col" style="gap:14px">
        <div class="card"><div class="hd"><h3>Tasks</h3><span class="chip">${tasks.length}</span>${canAct() && openInc(i) ? `<button class="btn sm primary right no-print" data-newtask>+ Assign task</button>` : ''}</div>
          ${tasks.length ? `<table class="t"><tbody>${tasks.map(t => taskRow(t)).join('')}</tbody></table>` : `<div class="empty small">No tasks yet.</div>`}</div>
        <div class="card"><div class="hd"><h3>Comments and instructions</h3></div><div class="bd">
          ${cmts.map(m => `<div class="cmt ${m.needs_action && !m.resolved ? 'act' : ''}"><div class="row"><div class="avatar" style="width:24px;height:24px;font-size:10px">${DS.initials(DS.who(m.author).name)}</div>
            <span class="who2">${E(DS.who(m.author).name)}</span><span class="tiny muted">${E(DS.who(m.author).title.split(',')[0])}</span><span class="right tiny muted">${DS.fmtDT(m.at)}</span></div>
            <div style="margin:5px 0 0 32px">${E(m.text)}</div>
            <div class="row tiny" style="margin:5px 0 0 32px">${(m.mentions || []).map(x => `<span class="chip">@${E(DS.who(x).name)}</span>`).join('')}
              ${m.needs_action ? (m.resolved ? `<span class="chip ok">Answered${m.task_from ? ' · became a task' : ''}</span>` : `<span class="chip warning">Needs action</span>`) : ''}
              ${m.needs_action && !m.resolved && ['dso', 'dho', 'admin'].includes(role()) ? `<button class="btn sm no-print" data-cres="${m.id}">Mark answered</button><button class="btn sm no-print" data-ctask="${m.id}">Make it a task</button>` : ''}</div></div>`).join('') || '<div class="small muted">No comments yet.</div>'}
          <div class="no-print" style="margin-top:10px"><textarea class="input" rows="2" id="ctext" placeholder="Write a comment or an instruction…"></textarea>
            <div class="row wrap" style="margin-top:6px"><select class="input" id="cment" style="width:auto"><option value="">Notify someone…</option>${DS.ref.persona.filter(p => p.id !== DS.persona.id && p.role !== 'admin').map(p => `<option value="${p.id}">${E(p.name)} · ${E(p.title.split(',')[0])}</option>`).join('')}</select>
            <label class="row small"><input type="checkbox" id="cact"> Needs action</label><button class="btn primary sm right" data-comment>Post</button></div></div></div></div>
        <div class="card"><div class="hd"><h3>Cases</h3><span class="chip">${reps.length}</span><span class="tiny muted right">names are not shown in the command centre</span></div>
          <div style="max-height:360px;overflow:auto"><table class="t"><thead><tr><th>Ref</th><th>Village</th><th>Age/sex</th><th>Symptoms (ICD-10)</th><th>Facility result</th><th>Reported</th></tr></thead><tbody>
          ${reps.map(r => { const d = diagOf(r.id); return `<tr><td class="mono">${E(r.ref_no)}</td><td>${E(DS.village(r.village_id).name)} <span class="tiny muted">${DS.villageCode(r.village_id)}</span></td>
            <td>${r.age != null ? r.age : '–'}${r.sex ? ' ' + r.sex : ''}</td><td class="small">${DS.icdList(r.icd)}</td>
            <td class="small">${d ? `<span class="chip ${d.kind === 'confirmed' ? 'outbreak' : d.kind === 'ruled_out' ? 'ok' : 'warning'}">${E({ presumptive: 'Presumptive', confirmed: 'Lab confirmed', ruled_out: 'Ruled out', pending: 'Pending' }[d.kind])}</span> ${E(DS.cond(d.condition_id) ? DS.cond(d.condition_id).icd : '')}` : '<span class="muted">–</span>'}</td>
            <td class="small">${DS.fmtDT(r.at)} <span class="chip">${E(r.source === 'sim' ? 'app' : r.source)}</span></td></tr>`; }).join('')}</tbody></table></div></div>
      </div><div class="col" style="gap:14px">
        <div class="card"><div class="hd"><h3>Closure</h3></div><div class="bd"><div class="closure">
          <div class="small">Closes after <b>${req} days</b> with no new cases${c ? ` (twice the longest incubation period of ${E(c.name)})` : ''}.</div>
          <div class="bar-track" style="margin:8px 0"><div class="bar-fill" style="width:${Math.min(100, since / req * 100)}%"></div></div>
          <div class="small">${since >= req ? '<b style="color:var(--ok)">Criterion met</b>' : `${since.toFixed(1)} of ${req} days without new cases`}</div></div>
          ${['closed'].includes(i.status) ? `<button class="btn sm" style="margin-top:10px" data-print>Closure report (PDF)</button>` : ''}</div></div>
        <div class="card"><div class="hd"><h3>Cases by village</h3></div><div class="bd">${Object.keys(vills).sort((a, b) => vills[b] - vills[a]).map(v => `<div class="row small" style="margin:4px 0"><span style="width:110px" class="ellip">${E(DS.village(v).name)}</span>
          <div class="grow bar-track"><div class="bar-fill" style="width:${vills[v] / vmax * 100}%;background:${syn.colour}"></div></div><b style="width:22px;text-align:right">${vills[v]}</b></div>`).join('')}</div></div>
        <div class="card"><div class="hd"><h3>Supplies</h3></div>${reqs.length ? reqs.map(q => reqRow(q)).join('') : `<div class="empty small">No supplies requested.</div>`}</div>
        ${escs.length ? `<div class="card"><div class="hd"><h3>Escalations</h3></div>${escs.map(e => `<div class="bd small" style="border-bottom:1px solid var(--line)"><div class="row"><span class="chip ${e.status === 'open' ? (e.level > 1 ? 'outbreak' : 'warning') : ''}">${e.status === 'open' ? 'Level ' + e.level : e.status.replace('_', ' ')}</span><b>${E(DS.who(e.to_persona).name)}</b><span class="right tiny muted">${DS.fmtDT(e.at)}</span></div><div style="margin-top:3px">${E(e.text)}</div>
          ${e.status === 'open' && ['dso', 'dho', 'state', 'admin'].includes(role()) ? `<button class="btn sm no-print" style="margin-top:6px" data-stepdown="${e.id}">Step down</button>` : ''}</div>`).join('')}</div>` : ''}
        <div class="card"><div class="hd"><h3>Timeline</h3><span class="tiny muted right">${caseEvents} case events</span></div><div class="bd"><ul class="tl">
          ${ev.filter(e => e.kind !== 'case').map(e => `<li><span class="t">${DS.fmtDT(e.at)}</span><span class="k" style="background:${{ raised: '#DD6B20', level: '#DD6B20', status: '#0F766E', task: '#2B6CB0', escalation: '#C53030', supplies: '#6B46C1', diagnosis: '#B7791F', instruction: '#B7791F' }[e.kind] || '#8896A8'}"></span><span>${E(e.text)}</span></li>`).join('')}
          ${caseEvents ? `<li><span class="t"></span><span class="k"></span><span class="muted">${caseEvents} more cases added since the alert (see Cases)</span></li>` : ''}</ul></div></div>
      </div></div>`;
    if (keep.same) {
      const ct = view.querySelector('#ctext'); if (ct) { ct.value = keep.t; if (keep.f) { ct.focus(); ct.setSelectionRange(ct.value.length, ct.value.length); } }
      if (view.querySelector('#cment')) view.querySelector('#cment').value = keep.m;
      if (view.querySelector('#cact')) view.querySelector('#cact').checked = keep.a;
      view.scrollTop = keep.y;
    }
    bindIncident(i, tasks, reps);
  }
  function actionButtons(i) {
    if (!canAct()) return `<span class="chip">${role() === 'exec' ? 'View and comment' : 'View'}</span>`;
    const b = (a, label, cls) => `<button class="btn ${cls || ''}" data-act="${a}">${label}</button>`;
    let h = '';
    if (i.status === 'raised') h = b('acknowledge', 'Acknowledge', 'primary') + b('investigate', 'Start investigation') + b('dismiss', 'Dismiss', 'ghost');
    else if (i.status === 'acknowledged') h = b('investigate', 'Start investigation', 'primary') + b('declare', 'Declare outbreak', 'danger') + b('dismiss', 'Dismiss', 'ghost');
    else if (i.status === 'investigating') h = b('declare', 'Declare outbreak', 'danger') + b('dismiss', 'Dismiss', 'ghost');
    else if (i.status === 'declared' || i.status === 'response') h = b('monitor', 'Move to monitoring') + b('close', 'Close');
    else if (i.status === 'monitoring') h = b('close', 'Close outbreak', 'primary');
    else if (i.status === 'closed') h = `<button class="btn" data-print>Closure report (PDF)</button>`;
    return `<div class="row wrap" style="justify-content:flex-end">${h}</div>`;
  }
  function taskRow(t) {
    const over = ['open', 'in_progress', 'blocked'].includes(t.status) && new Date(t.deadline) < DS.now();
    return `<tr><td class="mono b">${E(t.code)}</td><td><div class="b">${E(t.title)}</div><div class="tiny muted">${E(DS.who(t.assignee).name)} · due ${DS.fmtDT(t.deadline)}${over ? ' · <b style="color:var(--crit)">overdue</b>' : ''}${t.escalation ? ' · escalated' : ''}</div>
      ${t.proof && t.proof.photo_thumb ? `<img src="${t.proof.photo_thumb}" style="height:44px;border-radius:6px;margin-top:4px">` : ''}${t.note ? `<div class="tiny">${E(t.note)}</div>` : ''}</td>
      <td>${DS.taskChip(t.status)}</td><td class="no-print">${t.status === 'done' && canAct() ? `<button class="btn sm primary" data-verify="${t.id}">Verify</button>` : ''}
      ${['open', 'in_progress', 'blocked'].includes(t.status) && canAct() ? `<button class="btn sm" data-reassign="${t.id}">Reassign</button>` : ''}</td></tr>`;
  }
  function reqRow(q) {
    return `<div class="bd small" style="border-bottom:1px solid var(--line)"><div class="row"><b class="mono">${E(q.code)}</b><span class="chip ${{ requested: 'warning', approved: 'info', issued: 'brand', received: 'ok', rejected: '' }[q.status]}">${E(q.status)}</span>
      <span class="right tiny muted">${q.kind === 'transfer' ? 'transfer' : 'from store'}</span></div>
      <div style="margin-top:3px">${q.items.map(x => E(DS.item(x.item).name) + ' × ' + x.qty).join(', ')}</div>
      <div class="tiny muted">${E(DS.fac(q.from_facility).name)} → ${E(DS.fac(q.to_facility).name)}</div>
      <div class="row no-print" style="margin-top:5px">${q.status === 'requested' && canApprove() ? `<button class="btn sm primary" data-req="${q.id}:approve">Approve</button><button class="btn sm" data-req="${q.id}:reject">Reject</button>` : ''}
      ${q.status === 'approved' && canIssue() ? `<button class="btn sm primary" data-req="${q.id}:issue">Issue</button>` : ''}
      ${q.status === 'issued' && q.kind === 'transfer' && ['dso', 'dho', 'store', 'admin'].includes(role()) ? `<button class="btn sm" data-req="${q.id}:receive">Mark received</button>` : ''}</div></div>`;
  }
  function bindReq(root) {
    root.querySelectorAll('[data-req]').forEach(b => b.onclick = async () => {
      const [id, a] = b.dataset.req.split(':'); b.disabled = true;
      try { await DS.rpc('requisition_action', { p_id: +id, p_action: a }); DS.toast({ approve: 'Approved', issue: 'Issued from stock', receive: 'Received', reject: 'Rejected' }[a]); } catch (e) { b.disabled = false; }
    });
  }
  function bindIncident(i, tasks, reps) {
    view.querySelectorAll('[data-act]').forEach(b => b.onclick = () => incidentAction(i, b.dataset.act));
    const nt = view.querySelector('[data-newtask]'); if (nt) nt.onclick = () => newTask(i);
    view.querySelectorAll('[data-verify]').forEach(b => b.onclick = async () => { b.disabled = true; try { await DS.rpc('task_update', { p_id: +b.dataset.verify, p_action: 'verify' }); DS.toast('Task verified'); } catch (e) { b.disabled = false; } });
    view.querySelectorAll('[data-reassign]').forEach(b => b.onclick = () => reassign(+b.dataset.reassign));
    view.querySelectorAll('[data-print]').forEach(b => b.onclick = () => window.print());
    view.querySelectorAll('[data-stepdown]').forEach(b => b.onclick = async () => {
      await DS.modal({ title: 'Step down escalation', body: '<label class="lbl">Reason</label><input class="input" id="sr" placeholder="For example: team already on site">',
        actions: [{ label: 'Cancel' }, { label: 'Step down', cls: 'primary', onClick: m => DS.rpc('escalation_action', { p_id: +b.dataset.stepdown, p_action: 'step_down', p: { reason: m.querySelector('#sr').value } }) }] });
    });
    view.querySelectorAll('[data-cres]').forEach(b => b.onclick = async () => { await DS.rpc('comment_action', { p_id: +b.dataset.cres, p_action: 'resolve' }); renderIncident(); });
    view.querySelectorAll('[data-ctask]').forEach(b => b.onclick = async () => {
      const ok = await DS.modal({ title: 'Make the instruction a task', body: `<label class="lbl">Assign to</label>${assigneeSelect('rrt-khunti')}<label class="lbl">Due in (hours)</label><input class="input" id="th" type="number" value="24">`,
        actions: [{ label: 'Cancel' }, { label: 'Create task', cls: 'primary', onClick: m => DS.rpc('comment_action', { p_id: +b.dataset.ctask, p_action: 'to_task', p: { assignee: m.querySelector('#ta').value, hours: m.querySelector('#th').value } }) }] });
      if (ok) { DS.toast('Task created and sent'); renderIncident(); }
    });
    const pc = view.querySelector('[data-comment]');
    if (pc) pc.onclick = async () => {
      const text = view.querySelector('#ctext').value.trim(); if (!text) return;
      const m = view.querySelector('#cment').value;
      pc.disabled = true;
      try { await DS.rpc('comment_add', { p: { incident_id: i.id, text, mentions: m ? [m] : [], needs_action: view.querySelector('#cact').checked } }); DS.toast(m ? 'Posted; ' + DS.who(m).name + ' notified' : 'Posted');
        view.querySelector('#ctext').value = ''; view.querySelector('#cment').value = ''; view.querySelector('#cact').checked = false; renderIncident(); }
      catch (e) { pc.disabled = false; }
    };
    bindReq(view);
  }
  async function incidentAction(i, a) {
    if (a === 'dismiss') {
      return DS.modal({ title: 'Dismiss ' + i.code, body: '<label class="lbl">Reason (kept in the record)</label><input class="input" id="dr" placeholder="For example: duplicate reports from one household">',
        actions: [{ label: 'Cancel' }, { label: 'Dismiss alert', cls: 'danger', onClick: m => DS.rpc('incident_action', { p_id: i.id, p_action: 'dismiss', p: { reason: m.querySelector('#dr').value } }) }] }).then(renderIncident);
    }
    if (a === 'declare') {
      const list = DS.ref.condition.filter(c => c.syndrome_id === i.syndrome_id).concat(DS.ref.condition.filter(c => c.syndrome_id !== i.syndrome_id));
      // suggest what the facilities found: lab-confirmed first, then the most frequent presumptive diagnosis
      const ds = (S.curDiags || []).filter(d => d.kind === 'confirmed' || d.kind === 'presumptive');
      const tally = {}; ds.forEach(d => { tally[d.condition_id] = (tally[d.condition_id] || 0) + (d.kind === 'confirmed' ? 100 : 1); });
      const best = Object.keys(tally).sort((a, b) => tally[b] - tally[a])[0];
      const evid = best ? ds.filter(d => d.condition_id === best) : [];
      return DS.modal({ title: 'Declare outbreak · ' + i.code, body: `<div class="small muted">The suspected or confirmed condition, with its ICD-10 code. Only a district officer can declare an outbreak.</div>
        ${best ? `<div class="small" style="margin-top:8px;padding:8px 10px;background:var(--okL);border-radius:8px">Facilities report <b>${E(DS.cond(best).name)}</b>: ${evid.filter(d => d.kind === 'confirmed').length} lab confirmed, ${evid.filter(d => d.kind === 'presumptive').length} presumptive.</div>` : ''}
        <label class="lbl">Condition</label><select class="input" id="dc">${list.map(c => `<option value="${c.id}" ${c.id === best ? 'selected' : ''}>${E(c.name)} · ${E(c.icd)}</option>`).join('')}</select>`,
        actions: [{ label: 'Cancel' }, { label: 'Declare outbreak', cls: 'danger', onClick: m => DS.rpc('incident_action', { p_id: i.id, p_action: 'declare', p: { condition_id: m.querySelector('#dc').value } }) }] }).then(renderIncident);
    }
    if (a === 'close') {
      const c = i.condition_id ? DS.cond(i.condition_id) : null; const req = c ? c.closure_days : 14;
      const since = (DS.now() - new Date(i.last_case_at)) / 864e5;
      return DS.modal({ title: 'Close ' + i.code, body: since >= req ? `<div class="small">No new cases for ${Math.floor(since)} days. The closure report will be generated.</div><label class="lbl">Closing note</label><input class="input" id="cn">`
        : `<div class="small">The criterion is not met yet: ${since.toFixed(1)} of ${req} days without new cases. To close early, give a reason. It is kept in the record.</div><label class="lbl">Reason to close early</label><input class="input" id="cn" placeholder="For example: demo, closing early">`,
        actions: [{ label: 'Cancel' }, { label: 'Close', cls: 'primary', onClick: m => DS.rpc('incident_action', { p_id: i.id, p_action: 'close', p: since >= req ? { note: m.querySelector('#cn').value } : { override: m.querySelector('#cn').value } }) }] }).then(renderIncident);
    }
    try { await DS.rpc('incident_action', { p_id: i.id, p_action: a }); DS.toast({ acknowledge: 'Acknowledged', investigate: 'Investigation started: field visit sent to the rapid response team', monitor: 'Moved to monitoring', response: 'Response started' }[a] || 'Done'); } catch (e) {}
    renderIncident();
  }
  function assigneeSelect(sel) {
    return `<select class="input" id="ta">${DS.ref.persona.filter(p => ['rrt', 'asha', 'anm', 'mo', 'lab', 'store', 'dso'].includes(p.role)).map(p => `<option value="${p.id}" ${p.id === sel ? 'selected' : ''}>${E(p.name)} · ${E(p.title.split(',')[0])}</option>`).join('')}</select>`;
  }
  async function newTask(i) {
    const types = DS.ref.task_type.filter(t => t.id !== 'prevention');
    const ok = await DS.modal({ title: 'Assign a task · ' + i.code, body: `
      <label class="lbl">Task</label><select class="input" id="tt">${types.map(t => `<option value="${t.id}">${E(t.name)} (${t.hours} h)</option>`).join('')}</select>
      <label class="lbl">Assign to</label>${assigneeSelect('rrt-khunti')}
      <label class="lbl">Village</label><select class="input" id="tv">${(i.village_ids || []).map(v => `<option value="${v}">${E(DS.village(v).name)}</option>`).join('')}</select>
      <div class="row"><div class="grow"><label class="lbl">Priority</label><select class="input" id="tp"><option value="normal">Normal</option><option value="high" selected>High</option><option value="urgent">Urgent</option></select></div>
      <div class="grow"><label class="lbl">Due in (hours)</label><input class="input" id="th" type="number" placeholder="default"></div></div>
      <label class="lbl">Note</label><input class="input" id="tn">
      <div class="small" id="tsup" style="margin-top:10px"></div>`,
      onOpen: m => { const upd = () => { const t = DS.by.task_type[m.querySelector('#tt').value]; m.querySelector('#tsup').innerHTML = t.supplies.length ? `<label class="row"><input type="checkbox" id="tws" checked> Request supplies from the district store: ${t.supplies.map(x => E(DS.item(x.item).name) + ' × ' + x.qty).join(', ')}</label>` : ''; }; m.querySelector('#tt').onchange = upd; upd(); },
      actions: [{ label: 'Cancel' }, { label: 'Assign and send', cls: 'primary', onClick: m => DS.rpc('task_create', { p: { incident_id: i.id, type_id: m.querySelector('#tt').value, assignee: m.querySelector('#ta').value,
        village_id: m.querySelector('#tv').value, priority: m.querySelector('#tp').value, hours: m.querySelector('#th').value, note: m.querySelector('#tn').value,
        with_supplies: m.querySelector('#tws') ? m.querySelector('#tws').checked : false } }) }] });
    if (ok) { DS.toast('Task assigned; SMS sent to the assignee'); renderIncident(); }
  }
  async function reassign(id) {
    const ok = await DS.modal({ title: 'Reassign task', body: `<label class="lbl">Assign to</label>${assigneeSelect('anm-murhu')}`,
      actions: [{ label: 'Cancel' }, { label: 'Reassign', cls: 'primary', onClick: m => DS.rpc('task_update', { p_id: id, p_action: 'reassign', p: { assignee: m.querySelector('#ta').value } }) }] });
    if (ok) { DS.toast('Reassigned'); refresh(); }
  }

  /* ── Tasks ── */
  function renderTasks() {
    const f = S.taskFilter, now = DS.now();
    const live = t => ['open', 'in_progress', 'blocked'].includes(t.status);
    const rows = S.tasks.filter(t => f === 'all' || (f === 'open' && live(t)) || (f === 'overdue' && live(t) && new Date(t.deadline) < now) || (f === 'verify' && t.status === 'done'));
    view.innerHTML = `<div class="row" style="margin-bottom:12px"><h1>Tasks</h1><div class="seg right" style="width:420px">${[['open', 'Open'], ['overdue', 'Overdue'], ['verify', 'To verify'], ['all', 'All']].map(x => `<button data-tf="${x[0]}" class="${f === x[0] ? 'on' : ''}">${x[1]}</button>`).join('')}</div></div>
      <div class="card"><table class="t"><thead><tr><th>Task</th><th>Incident</th><th>Assigned to</th><th>Due</th><th>Status</th><th></th></tr></thead><tbody>
      ${rows.map(t => { const over = live(t) && new Date(t.deadline) < now; const inc = S.incidents.find(i => i.id === t.incident_id);
        return `<tr><td><b class="mono">${E(t.code)}</b> ${E(t.title)}${t.priority !== 'normal' ? ` <span class="chip warning">${E(t.priority)}</span>` : ''}</td><td>${inc ? `<a href="#/incident/${inc.id}" class="mono">${E(inc.code)}</a>` : '<span class="chip">plan</span>'}</td>
        <td>${E(DS.who(t.assignee).name)}<div class="tiny muted">${E(DS.who(t.assignee).title.split(',')[0])}</div></td><td class="small" style="${over ? 'color:var(--crit);font-weight:600' : ''}">${DS.fmtDT(t.deadline)}<div class="tiny">${DS.ago(t.deadline)}${t.escalation ? ' · escalated' : ''}</div></td>
        <td>${DS.taskChip(t.status)}</td><td>${t.status === 'done' && canAct() ? `<button class="btn sm primary" data-verify="${t.id}">Verify</button>` : ''}${live(t) && t.assignee === DS.persona.id ? `<button class="btn sm primary" data-mydone="${t.id}">Mark done</button>` : ''}${live(t) && canAct() ? `<button class="btn sm" data-reassign="${t.id}">Reassign</button>` : ''}</td></tr>`; }).join('') || `<tr><td colspan="6" class="empty">Nothing here.</td></tr>`}</tbody></table></div>`;
    view.querySelectorAll('[data-tf]').forEach(b => b.onclick = () => { S.taskFilter = b.dataset.tf; renderTasks(); });
    view.querySelectorAll('[data-verify]').forEach(b => b.onclick = async () => { b.disabled = true; try { await DS.rpc('task_update', { p_id: +b.dataset.verify, p_action: 'verify' }); DS.toast('Verified'); } catch (e) { b.disabled = false; } });
    view.querySelectorAll('[data-reassign]').forEach(b => b.onclick = () => reassign(+b.dataset.reassign));
    view.querySelectorAll('[data-mydone]').forEach(b => b.onclick = async () => { b.disabled = true; try { await DS.rpc('task_update', { p_id: +b.dataset.mydone, p_action: 'done', p: {} }); DS.toast('Marked done'); } catch (e) { b.disabled = false; } });
  }

  /* ── Supplies ── */
  function useRate(s) {
    const recent = S.moves.filter(m => m.from_facility === s.facility_id && m.item_id === s.item_id).reduce((a, m) => a + m.qty, 0) / 7;
    return Math.max(+s.daily_use, recent);
  }
  function daysLeft(s) { const u = useRate(s); return u > 0 ? s.qty / u : Infinity; }
  function renderSupplies() {
    const short = S.stock.filter(s => s.qty < s.min_qty && DS.fac(s.facility_id).kind !== 'STORE');
    const low = S.stock.filter(s => s.qty >= s.min_qty && daysLeft(s) < 10 && DS.fac(s.facility_id).kind !== 'STORE');
    const facs = DS.ref.facility;
    const rows = S.stock.filter(s => s.facility_id === S.stockFac).sort((a, b) => DS.item(a.item_id).name.localeCompare(DS.item(b.item_id).name));
    const demoDate = DS.now();
    view.innerHTML = `<div class="row" style="margin-bottom:12px"><h1>Supplies</h1><span class="small muted">medicines, tests, devices and protective equipment</span></div>
      <div class="grid2"><div class="col" style="gap:14px">
        <div class="card"><div class="hd"><h3>Below minimum</h3><span class="chip ${short.length ? 'outbreak' : 'ok'}">${short.length}</span></div>
          ${short.length ? `<table class="t"><tbody>${short.map(s => `<tr><td><b>${E(DS.item(s.item_id).name)}</b><div class="tiny muted">${E(DS.fac(s.facility_id).name)}</div></td>
            <td class="num"><b style="color:var(--crit)">${s.qty}</b> / min ${s.min_qty}</td><td class="num small">${isFinite(daysLeft(s)) ? daysLeft(s).toFixed(1) + ' days left' : ''}</td>
            <td>${['dso', 'dho', 'store', 'admin'].includes(role()) ? `<button class="btn sm primary" data-suggest="${s.facility_id}|${s.item_id}|${Math.max(s.min_qty * 2 - s.qty, 10)}">Suggest transfer</button>
            <button class="btn sm" data-fromstore="${s.facility_id}|${s.item_id}|${Math.max(s.min_qty * 2 - s.qty, 10)}">From store</button>` : ''}</td></tr>`).join('')}</tbody></table>` : `<div class="empty small">All facilities are above their minimum.</div>`}
          ${low.length ? `<div class="bd small muted">Running low (under 10 days at the current rate): ${low.slice(0, 6).map(s => E(DS.item(s.item_id).name) + ' at ' + E(DS.fac(s.facility_id).name)).join('; ')}</div>` : ''}</div>
        <div class="card"><div class="hd"><h3>Stock at</h3><select class="input" id="sf" style="width:auto">${facs.map(f => `<option value="${f.id}" ${f.id === S.stockFac ? 'selected' : ''}>${E(f.name)}</option>`).join('')}</select></div>
          <table class="t"><thead><tr><th>Item</th><th class="num">In stock</th><th class="num">Minimum</th><th class="num">Use a day</th><th class="num">Days left</th><th>Expiry</th></tr></thead><tbody>
          ${rows.map(s => { const d = daysLeft(s); const exp = s.expiry ? (new Date(s.expiry) - demoDate) / 864e5 : null; return `<tr><td>${E(DS.item(s.item_id).name)} <span class="tiny muted">${E(DS.item(s.item_id).kind)}</span></td>
            <td class="num b" style="${s.qty < s.min_qty ? 'color:var(--crit)' : ''}">${s.qty}</td><td class="num">${s.min_qty}</td><td class="num">${useRate(s).toFixed(1)}</td>
            <td class="num">${isFinite(d) ? `<span class="chip ${d < 5 ? 'outbreak' : d < 10 ? 'warning' : 'ok'}">${d.toFixed(0)}</span>` : '–'}</td>
            <td class="small" style="${exp != null && exp < 120 ? 'color:var(--warn);font-weight:600' : ''}">${s.expiry ? DS.fmtDate(s.expiry) + ' ' + new Date(s.expiry).getFullYear() : ''}${exp != null && exp < 120 ? ' · expires soon' : ''}</td></tr>`; }).join('')}</tbody></table></div>
      </div><div class="col" style="gap:14px"><div class="card"><div class="hd"><h3>Requests and transfers</h3></div>${S.reqs.length ? S.reqs.slice(0, 30).map(q => reqRow(q)).join('') : `<div class="empty small">No requests yet.</div>`}</div></div></div>`;
    view.querySelector('#sf').onchange = e => { S.stockFac = e.target.value; renderSupplies(); };
    bindReq(view);
    view.querySelectorAll('[data-suggest]').forEach(b => b.onclick = async () => {
      const [fac, item, need] = b.dataset.suggest.split('|');
      const sug = await DS.rpc('suggest_transfer', { p_facility: fac, p_item: item, p_need: +need });
      if (!sug) return DS.toast('No nearby facility can spare ' + need + ' without going below its own minimum. Request from the store instead.', 'err');
      const ok = await DS.modal({ title: 'Transfer ' + DS.item(item).name, body: `<div class="small"><b>${E(sug.name)}</b> is the nearest facility with spare stock (${sug.km} km away, ${sug.spare} above its minimum).</div>
        <label class="lbl">Quantity</label><input class="input" id="tq" type="number" value="${need}">`,
        actions: [{ label: 'Cancel' }, { label: 'Request transfer', cls: 'primary', onClick: m => DS.rpc('requisition_create', { p: { to_facility: fac, from_facility: sug.facility_id, kind: 'transfer', items: [{ item, qty: +m.querySelector('#tq').value }],
          incident_id: (S.incidents.find(i => openInc(i) && i.block_id === DS.fac(fac).block_id) || {}).id || null } }) }] });
      if (ok) DS.toast('Transfer requested; the district health officer approves it');
    });
    view.querySelectorAll('[data-fromstore]').forEach(b => b.onclick = async () => {
      const [fac, item, need] = b.dataset.fromstore.split('|');
      try { await DS.rpc('requisition_create', { p: { to_facility: fac, from_facility: 'STORE-KHU', items: [{ item, qty: +need }], incident_id: (S.incidents.find(i => openInc(i) && i.block_id === DS.fac(fac).block_id) || {}).id || null } }); DS.toast('Requested from the district store'); } catch (e) {}
    });
  }

  /* ── Forecast ── */
  async function renderForecast() {
    view.innerHTML = '<div class="empty">Loading history…</div>';
    if (!S.weekly) {
      const [w, r] = await Promise.all([DS.q('weekly', q => q.limit(10000)), DS.q('rain', q => q.limit(2000))]);
      S.weekly = w; S.rain = r;
    }
    const nowW = mondayOf(DS.now());
    const cur = S.rep72.filter(r => r.block_id === S.fc.block && r.syndrome_id === S.fc.syn && mondayOf(new Date(r.at)) === nowW).length;
    const models = DS.ref.block.map(b => DSForecast.model(S.weekly, S.rain, b.id, S.fc.syn, nowW, null, S.fc.scenario));
    const m = DSForecast.model(S.weekly, S.rain, S.fc.block, S.fc.syn, nowW, cur, S.fc.scenario);
    const RC = { high: '#E53E3E', medium: '#DD6B20', low: '#38A169' };
    const scen = S.fc.scenario == null ? (m ? m.anomaly : 1) : S.fc.scenario;
    const bl = DS.ref.block, lats = bl.map(b => +b.lat), lons = bl.map(b => +b.lon);
    const X = lo => 30 + (lo - Math.min(...lons)) / (Math.max(...lons) - Math.min(...lons)) * 280, Y = la => 175 - (la - Math.min(...lats)) / (Math.max(...lats) - Math.min(...lats)) * 145;
    view.innerHTML = `<div class="row" style="margin-bottom:6px"><h1>Forecast</h1><span class="chip synthetic">Synthetic data · illustrative forecast</span></div>
      <div class="small muted" style="margin-bottom:12px;max-width:900px">Expected cases for the next four weeks, from two years of synthetic weekly history and rainfall. No accuracy figures are shown: accuracy can be measured only after a pilot season with real data. The forecast never raises an alert by itself.</div>
      <div class="row wrap" style="margin-bottom:12px"><div class="seg" style="width:520px">${DSForecast.SYN.map(s => `<button data-fs="${s}" class="${S.fc.syn === s ? 'on' : ''}">${{ FR: 'Dengue-like', FE: 'Malaria-like fever', AD: 'Watery diarrhoea' }[s]}</button>`).join('')}</div>
        <label class="row small right">Rainfall in the coming weeks: <b id="scv">${scen >= 1 ? '+' : ''}${Math.round((scen - 1) * 100)}% vs normal</b>
        <input type="range" id="sc" min="0.5" max="2" step="0.05" value="${scen.toFixed(2)}" style="width:180px"><button class="btn sm ghost" data-screset>as recent weeks</button></label></div>
      <div class="grid2"><div class="card"><div class="hd"><h3>${E(DS.block(S.fc.block).name)} block · ${E(DSForecast.LABEL[S.fc.syn])}</h3>
        ${m ? `<span class="chip ${m.risk === 'high' ? 'outbreak' : m.risk === 'medium' ? 'warning' : 'ok'} right">${m.risk} risk</span>` : ''}</div>
        <div class="bd">${m ? DSForecast.chart(m) + `<table class="t" style="margin-top:8px"><thead><tr><th>Week starting</th><th class="num">Expected cases</th><th class="num">Range</th><th class="num">Same week last year</th></tr></thead><tbody>
          ${m.fc.map(f => `<tr><td>${DS.fmtDate(f.week)}</td><td class="num b">${Math.round(f.mean)}</td><td class="num">${Math.round(f.lo)}–${Math.round(f.hi)}</td><td class="num">${f.ly}</td></tr>`).join('')}</tbody></table>` : '<div class="empty">Not enough history.</div>'}</div></div>
      <div class="col" style="gap:14px"><div class="card"><div class="hd"><h3>Risk map: next four weeks</h3></div><div class="bd">
        <svg viewBox="0 0 340 200" style="width:100%">${bl.map((b, k) => { const mm = models[k]; const r = mm ? mm.risk : 'low'; return `<g data-fb="${b.id}" style="cursor:pointer"><circle cx="${X(+b.lon)}" cy="${Y(+b.lat)}" r="${b.id === S.fc.block ? 25 : 21}" fill="${RC[r]}" fill-opacity=".22" stroke="${RC[r]}" stroke-width="${b.id === S.fc.block ? 3 : 1.5}"/>
          <text x="${X(+b.lon)}" y="${Y(+b.lat) + 4}" text-anchor="middle" font-size="11" font-weight="700" fill="#1C2B40">${E(b.name)}</text></g>`; }).join('')}</svg>
        <div class="row small" style="gap:14px"><span class="row"><span class="dot" style="background:${RC.high}"></span>High</span><span class="row"><span class="dot" style="background:${RC.medium}"></span>Medium</span><span class="row"><span class="dot" style="background:${RC.low}"></span>Low</span><span class="muted right">click a block</span></div></div></div>
        <div class="card"><div class="hd"><h3>Why</h3></div><div class="bd"><ul style="padding-left:18px" class="small col">${m ? m.reasons.map(r => `<li>${E(r)}</li>`).join('') : ''}</ul></div></div>
        ${canAct() ? `<div class="card"><div class="hd"><h3>Act before the outbreak</h3></div><div class="bd small">Creates prevention tasks for ${E(DS.block(S.fc.block).name)} block: stock-up of tests and medicines at the CHC, and vector control or water safety in the villages.
          <div style="margin-top:10px"><button class="btn primary" data-prevent>Create prevention tasks</button></div></div></div>` : ''}</div></div>`;
    view.querySelectorAll('[data-fs]').forEach(b => b.onclick = () => { S.fc.syn = b.dataset.fs; renderForecast(); });
    view.querySelectorAll('[data-fb]').forEach(b => b.onclick = () => { S.fc.block = b.dataset.fb; renderForecast(); });
    const sc = view.querySelector('#sc');
    sc.oninput = () => { view.querySelector('#scv').textContent = (sc.value >= 1 ? '+' : '') + Math.round((sc.value - 1) * 100) + '% vs normal'; };
    sc.onchange = () => { S.fc.scenario = +sc.value; renderForecast(); };
    view.querySelector('[data-screset]').onclick = () => { S.fc.scenario = null; renderForecast(); };
    const pv = view.querySelector('[data-prevent]');
    if (pv) pv.onclick = async () => {
      pv.disabled = true;
      const b = S.fc.block, chc = DS.ref.facility.find(f => f.block_id === b && f.kind === 'CHC') || DS.fac('DH-KHU');
      const label = { FR: 'dengue', FE: 'malaria', AD: 'diarrhoea' }[S.fc.syn];
      try {
        await DS.rpc('task_create', { p: { type_id: 'prevention', title: `Pre-position ${label} tests and medicines at ${chc.name}`, assignee: 'store-khunti', block_id: b, priority: 'high', with_supplies: false, source: 'forecast', note: 'From the forecast view' } });
        await DS.rpc('task_create', { p: { type_id: S.fc.syn === 'AD' ? 'water' : 'vector', title: `${S.fc.syn === 'AD' ? 'Water safety and chlorination' : 'Vector control and larviciding'} in ${DS.block(b).name} block (prevention)`, assignee: 'rrt-khunti', block_id: b, priority: 'normal', with_supplies: true, source: 'forecast', note: 'From the forecast view' } });
        await DS.rpc('requisition_create', { p: { to_facility: chc.id, from_facility: 'STORE-KHU', items: S.fc.syn === 'FR' ? [{ item: 'ns1', qty: 40 }, { item: 'pcm', qty: 60 }] : S.fc.syn === 'FE' ? [{ item: 'mrdt', qty: 80 }, { item: 'act', qty: 30 }] : [{ item: 'ors', qty: 200 }, { item: 'cholrdt', qty: 10 }] } });
        DS.toast('Prevention tasks created and stock requested for ' + chc.name);
      } catch (e) {}
      pv.disabled = false;
    };
  }
  function mondayOf(d) { const x = new Date(new Date(d).toLocaleDateString('en-CA', { timeZone: 'Asia/Kolkata' })); const day = (x.getUTCDay() + 6) % 7; return new Date(x - day * 864e5).toISOString().slice(0, 10); }

  /* ── Reports: weekly S, P and L summaries ── */
  async function renderReports() {
    const nowW = mondayOf(DS.now());
    const weeks = [0, 1, 2, 3].map(k => new Date(Date.parse(nowW) - k * 7 * 864e5).toISOString().slice(0, 10));
    const wk = S.rpt.week || weeks[1];
    view.innerHTML = '<div class="empty">Loading…</div>';
    const from = new Date(Date.parse(wk + 'T00:00:00+05:30')), to = new Date(from.getTime() + 7 * 864e5);
    let reps = await DS.q('report', q => q.gte('at', from.toISOString()).lt('at', to.toISOString()).select('id,block_id,subcentre_id,syndrome_id').limit(5000));
    let source = 'reports';
    if (!reps.length) {
      const w = await DS.q('weekly', q => q.eq('week', wk));
      reps = []; w.forEach(r => { for (let k = 0; k < r.cases; k++) reps.push({ block_id: r.block_id, syndrome_id: r.syndrome_id }); });
      source = 'weekly history';
    }
    const diags = await DS.q('diagnosis', q => q.gte('at', from.toISOString()).lt('at', to.toISOString()).limit(2000));
    const rids = diags.map(d => d.report_id).filter(Boolean);
    const drep = rids.length ? await DS.q('report', q => q.in('id', rids).select('id,block_id')) : [];
    const blockOf = id => (drep.find(r => r.id === id) || {}).block_id;
    const B = DS.ref.block, SY = DS.ref.syndrome.filter(s => s.id !== 'OT');
    const cnt = (b, s) => reps.filter(r => r.block_id === b && r.syndrome_id === s).length;
    const conds = [...new Set(diags.map(d => d.condition_id))];
    const dc = (kind, c, b) => diags.filter(d => d.kind === kind && d.condition_id === c && blockOf(d.report_id) === b).length;
    view.innerHTML = `<div class="row no-print" style="margin-bottom:12px"><h1>Weekly district report</h1>
        <select class="input right" id="rw" style="width:auto">${weeks.map(w => `<option value="${w}" ${w === wk ? 'selected' : ''}>Week of ${DS.fmtDate(w)}${w === nowW ? ' (this week, so far)' : ''}</option>`).join('')}</select>
        <button class="btn" data-csv>Export for upload (CSV)</button><button class="btn" onclick="window.print()">Print or PDF</button></div>
      <div class="card bd" style="margin-bottom:14px"><div class="row"><b>Khunti district, Jharkhand · week of ${DS.fmtDate(wk)}</b><span class="chip synthetic right">Synthetic data</span></div>
        <div class="small muted">In the format of India's syndromic (S), presumptive (P) and lab-confirmed (L) reporting. Counts from ${source}.</div></div>
      <div class="card" style="margin-bottom:14px"><div class="hd"><h3>S · Syndromic, reported by health workers</h3></div><table class="t"><thead><tr><th>Syndrome</th><th>ICD-10</th>${B.map(b => `<th class="num">${E(b.name)}</th>`).join('')}<th class="num">Total</th></tr></thead><tbody>
        ${SY.map(s => { const row = B.map(b => cnt(b.id, s.id)); return `<tr><td>${E(s.name_en)}</td><td class="mono">${E(s.icd)}</td>${row.map(n => `<td class="num">${n || ''}</td>`).join('')}<td class="num b">${row.reduce((a, n) => a + n, 0)}</td></tr>`; }).join('')}</tbody></table></div>
      ${['presumptive', 'confirmed'].map(k => `<div class="card" style="margin-bottom:14px"><div class="hd"><h3>${k === 'presumptive' ? 'P · Presumptive, by medical officers' : 'L · Lab confirmed'}</h3></div>
        ${conds.filter(c => diags.some(d => d.kind === k && d.condition_id === c)).length ? `<table class="t"><thead><tr><th>Condition</th><th>ICD-10</th>${B.map(b => `<th class="num">${E(b.name)}</th>`).join('')}<th class="num">Total</th></tr></thead><tbody>
        ${conds.filter(c => diags.some(d => d.kind === k && d.condition_id === c)).map(c => { const row = B.map(b => dc(k, c, b.id)); return `<tr><td>${E(DS.cond(c).name)}</td><td class="mono">${E(DS.cond(c).icd)}</td>${row.map(n => `<td class="num">${n || ''}</td>`).join('')}<td class="num b">${row.reduce((a, n) => a + n, 0)}</td></tr>`; }).join('')}</tbody></table>`
        : `<div class="empty small">None this week.</div>`}</div>`).join('')}`;
    view.querySelector('#rw').onchange = e => { S.rpt.week = e.target.value; renderReports(); };
    view.querySelector('[data-csv]').onclick = () => {
      const lines = [['week_start', 'district', 'block', 'form', 'syndrome_or_condition', 'icd10', 'cases']];
      B.forEach(b => SY.forEach(s => { const n = cnt(b.id, s.id); if (n) lines.push([wk, 'Khunti', b.name, 'S', s.name_en, s.icd, n]); }));
      ['presumptive', 'confirmed'].forEach(k => conds.forEach(c => B.forEach(b => { const n = dc(k, c, b.id); if (n) lines.push([wk, 'Khunti', b.name, k === 'presumptive' ? 'P' : 'L', DS.cond(c).name, DS.cond(c).icd, n]); })));
      const csv = lines.map(l => l.map(x => /[",]/.test(String(x)) ? '"' + String(x).replace(/"/g, '""') + '"' : x).join(',')).join('\n');
      const a = document.createElement('a'); a.href = URL.createObjectURL(new Blob(['# SYNTHETIC DEMO DATA: illustrative upload format\n' + csv], { type: 'text/csv' }));
      a.download = `dsops_khunti_week_${wk}.csv`; a.click();
    };
  }

  start().catch(e => { view.innerHTML = `<div class="card bd">Could not start: ${E(DS.errText(e))}</div>`; console.error(e); });
})();
