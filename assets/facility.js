/* DSOPS facility screen: medical officers record presumptive diagnoses, the lab records results. Both use stock. */
(function () {
  const E = DS.esc;
  const view = document.getElementById('view');
  const S = { reps: [], diags: [], persons: {}, stock: [], filter: 'all', q: '', found: null };
  const isLab = () => DS.persona.role === 'lab';
  const myFac = () => DS.persona.facility_id;

  async function start() {
    const p = await DS.requirePersona(['facility']);
    if (!p) return;
    document.getElementById('who').innerHTML = `<div class="avatar">${DS.initials(p.name)}</div><div><div class="b">${E(p.name)}</div><div class="tiny" style="opacity:.7">${E(p.title)}</div></div>`;
    document.getElementById('who').onclick = DS.switchRole;
    document.getElementById('district').textContent = DS.fac(myFac()).name;
    await DS.syncClock();
    const tick = () => { const n = DS.now(); document.getElementById('clock').innerHTML = `<span>${n.toLocaleDateString('en-GB', { day: 'numeric', month: 'short', year: 'numeric', timeZone: 'Asia/Kolkata' })}</span><b>${n.toLocaleTimeString('en-GB', { hour: '2-digit', minute: '2-digit', timeZone: 'Asia/Kolkata' })}</b>${DS.speed() > 1 ? `<span class="speed">FAST ×${DS.speed()}</span>` : ''}`; };
    setInterval(tick, 1000); tick();
    await load();
    DS.live(['report', 'diagnosis', 'stock', 'clock', 'state']);
    let t; const again = () => { clearTimeout(t); t = setTimeout(load, 500); };
    DS.on('db:report', p => { if (p.eventType === 'INSERT' && p.new && (isLab() || p.new.block_id === DS.persona.block_id)) DS.toast('New case reported: ' + (p.new.ref_no || '') + ' ' + DS.village(p.new.village_id).name); again(); });
    DS.on('db:diagnosis', again); DS.on('db:stock', again); DS.on('reset', again);
    DS.startTick(8000);
  }

  async function load() {
    const since = new Date(DS.now() - 7 * 864e5).toISOString();
    S.reps = await DS.q('report', q => { q = q.gte('at', since).neq('syndrome_id', 'OT').order('at', { ascending: false }).limit(400); return isLab() ? q.in('source', ['app', 'sms', 'sim']) : q.eq('block_id', DS.persona.block_id); });
    const ids = S.reps.map(r => r.id);
    S.diags = ids.length ? await DS.q('diagnosis', q => q.in('report_id', ids)) : [];
    const pids = [...new Set(S.reps.map(r => r.person_id).filter(Boolean))];
    if (pids.length) (await DS.q('person', q => q.in('id', pids).select('id,name,uid,health_id,age,sex'))).forEach(p => { S.persons[p.id] = p; });
    S.stock = await DS.q('stock', q => q.eq('facility_id', myFac()));
    render();
  }
  const lastDiag = rid => S.diags.filter(d => d.report_id === rid).sort((a, b) => b.id - a.id)[0];

  function render() {
    let rows = S.reps;
    if (isLab()) rows = rows.filter(r => { const d = lastDiag(r.id); return d && (d.kind === 'presumptive' || d.kind === 'pending'); });
    if (S.filter === 'todo') rows = rows.filter(r => !lastDiag(r.id));
    if (S.filter === 'incident') rows = rows.filter(r => r.incident_id);
    const st = S.stock.slice().sort((a, b) => (a.qty < a.min_qty ? 0 : 1) - (b.qty < b.min_qty ? 0 : 1) || DS.item(a.item_id).name.localeCompare(DS.item(b.item_id).name));
    view.innerHTML = `<div class="row" style="margin-bottom:12px"><h1>${isLab() ? 'Samples waiting for a result' : 'Cases to assess'}</h1><span class="chip synthetic">Synthetic data</span>
      ${isLab() ? '' : `<div class="seg right" style="width:380px">${[['all', 'Last 7 days'], ['todo', 'Not assessed'], ['incident', 'In an alert']].map(x => `<button data-f="${x[0]}" class="${S.filter === x[0] ? 'on' : ''}">${x[1]}</button>`).join('')}</div>`}</div>
      <div class="grid2"><div class="card"><table class="t"><thead><tr><th>Ref</th><th>Person</th><th>Village</th><th>Symptoms (ICD-10)</th><th>Result</th><th></th></tr></thead><tbody>
        ${rows.slice(0, 120).map(r => { const p = S.persons[r.person_id]; const d = lastDiag(r.id); return `<tr><td class="mono small">${E(r.ref_no)}<div class="tiny muted">${DS.fmtDT(r.at)}</div></td>
          <td>${p ? `<b>${E(p.name)}</b><div class="tiny muted">${p.age} ${p.sex}${p.health_id ? ' · ABHA ' + E(p.health_id) + ' (test)' : ''}</div>` : `<span class="muted">${r.age != null ? r.age + ' ' + (r.sex || '') : 'From SMS count'}</span>`}</td>
          <td>${E(DS.village(r.village_id).name)}${r.incident_id ? ' <span class="chip warning">alert</span>' : ''}</td><td class="small">${E(DS.syn(r.syndrome_id).name_en)}<div>${DS.icdList(r.icd)}</div></td>
          <td class="small">${d ? `<span class="chip ${d.kind === 'confirmed' ? 'outbreak' : d.kind === 'ruled_out' ? 'ok' : 'warning'}">${E({ presumptive: 'Presumptive', confirmed: 'Lab confirmed', ruled_out: 'Ruled out', pending: 'Pending' }[d.kind])}</span> ${d.condition_id ? E(DS.cond(d.condition_id).name) + ' <span class="mono">' + E(DS.cond(d.condition_id).icd) + '</span>' : ''}` : '<span class="muted">–</span>'}</td>
          <td><button class="btn sm ${d ? '' : 'primary'}" data-assess="${r.id}">${isLab() ? 'Record result' : d ? 'Update' : 'Assess'}</button></td></tr>`; }).join('') || `<tr><td colspan="6" class="empty">Nothing waiting. New cases from the field appear here as they are reported.</td></tr>`}
      </tbody></table></div>
      <div class="col" style="gap:14px"><div class="card"><div class="hd"><h3>Stock at ${E(DS.fac(myFac()).name)}</h3><button class="btn sm right" data-request>Request supplies</button></div>
        <table class="t"><tbody>${st.map(s => `<tr><td>${E(DS.item(s.item_id).name)}</td><td class="num b" style="${s.qty < s.min_qty ? 'color:var(--crit)' : ''}">${s.qty}</td><td class="num tiny muted">min ${s.min_qty}</td>
          <td>${s.qty < s.min_qty ? '<span class="chip outbreak">below minimum</span>' : ''}</td></tr>`).join('')}</tbody></table></div>
        <div class="card"><div class="hd"><h3>Patient history</h3></div><div class="bd"><div class="row"><input class="input" id="ph" placeholder="Name or ABHA number" value="${E(S.q)}"><button class="btn" data-find>Find</button></div>
          <div id="hist" style="margin-top:8px">${S.found ? S.found : '<div class="tiny muted">Searches people in your area by name or health ID.</div>'}</div></div></div></div></div>`;
    view.querySelectorAll('[data-f]').forEach(b => b.onclick = () => { S.filter = b.dataset.f; render(); });
    view.querySelectorAll('[data-assess]').forEach(b => b.onclick = () => assess(S.reps.find(r => r.id === +b.dataset.assess)));
    view.querySelector('[data-request]').onclick = request;
    view.querySelector('[data-find]').onclick = find;
    view.querySelector('#ph').onkeydown = e => { if (e.key === 'Enter') find(); };
  }

  async function assess(r) {
    const conds = DS.ref.condition.filter(c => c.syndrome_id === r.syndrome_id).concat(DS.ref.condition.filter(c => c.syndrome_id !== r.syndrome_id));
    const prev = lastDiag(r.id);
    const kinds = isLab() ? [['confirmed', 'Lab confirmed'], ['ruled_out', 'Ruled out']] : [['presumptive', 'Presumptive'], ['pending', 'Sample sent, pending'], ['ruled_out', 'Ruled out']];
    let kind = kinds[0][0];
    const ok = await DS.modal({ title: (isLab() ? 'Lab result · ' : 'Assess · ') + r.ref_no, body: `
      <div class="small">${E(DS.syn(r.syndrome_id).name_en)} · ${DS.icdList(r.icd)} · ${E(DS.village(r.village_id).name)}</div>
      <label class="lbl">Result</label><div class="seg" id="kd">${kinds.map((k, i) => `<button data-k="${k[0]}" class="${i === 0 ? 'on' : ''}">${k[1]}</button>`).join('')}</div>
      <label class="lbl">Condition and ICD-10 code</label><select class="input" id="cd">${conds.map(c => `<option value="${c.id}" ${prev && prev.condition_id === c.id ? 'selected' : ''}>${E(c.name)} · ${E(c.icd)}</option>`).join('')}</select>
      <div id="tu" style="margin-top:10px"></div>`,
      onOpen: m => {
        const upd = () => { const c = DS.cond(m.querySelector('#cd').value); const s = c && c.test_item ? S.stock.find(x => x.item_id === c.test_item) : null;
          m.querySelector('#tu').innerHTML = c && c.test_item ? `<label class="row small"><input type="checkbox" id="tk" checked> Rapid test used: 1 ${E(DS.item(c.test_item).name)} from stock${s ? ` (${s.qty} left)` : ' (none in stock here)'}</label>` : '<div class="tiny muted">No rapid test for this condition in the demo list.</div>'; };
        m.querySelector('#cd').onchange = upd; upd();
        m.querySelectorAll('[data-k]').forEach(b => b.onclick = () => { kind = b.dataset.k; m.querySelectorAll('[data-k]').forEach(x => x.classList.toggle('on', x === b)); });
      },
      actions: [{ label: 'Cancel' }, { label: 'Save', cls: 'primary', onClick: m => DS.rpc('diagnosis_add', { p: { report_id: r.id, kind, condition_id: m.querySelector('#cd').value, test_used: !!(m.querySelector('#tk') && m.querySelector('#tk').checked) } }) }]
    });
    if (ok) { DS.toast('Saved' + (r.incident_id ? '; the alert timeline is updated' : '')); load(); }
  }
  async function request() {
    const ok = await DS.modal({ title: 'Request supplies for ' + DS.fac(myFac()).name, body: `<label class="lbl">Item</label><select class="input" id="ri">${DS.ref.item.map(i => `<option value="${i.id}">${E(i.name)}</option>`).join('')}</select>
      <label class="lbl">Quantity</label><input class="input" id="rq" type="number" value="20">`,
      actions: [{ label: 'Cancel' }, { label: 'Send request', cls: 'primary', onClick: m => DS.rpc('requisition_create', { p: { to_facility: myFac(), from_facility: 'STORE-KHU', items: [{ item: m.querySelector('#ri').value, qty: +m.querySelector('#rq').value }] } }) }] });
    if (ok) DS.toast('Request sent to the district health officer');
  }
  async function find() {
    S.q = view.querySelector('#ph').value.trim(); if (!S.q) return;
    const people = await DS.q('person', q => q.or(`name.ilike.%${S.q.replace(/[%,()]/g, '')}%,health_id.eq.${S.q.replace(/[%,()]/g, '')}`).limit(8));
    if (!people.length) { S.found = '<div class="small muted">No one found in your area.</div>'; return render(); }
    const reps = await DS.q('report', q => q.in('person_id', people.map(p => p.id)).order('at', { ascending: false }));
    const ds = reps.length ? await DS.q('diagnosis', q => q.in('report_id', reps.map(r => r.id))) : [];
    S.found = people.map(p => `<div style="padding:8px 0;border-bottom:1px solid var(--line)"><b>${E(p.name)}</b> <span class="tiny muted">${p.age} ${p.sex} · ${E(DS.village(p.village_id).name)} · ${E(p.uid)}${p.health_id ? ' · ABHA ' + E(p.health_id) + ' (test)' : ''}</span>
      ${reps.filter(r => r.person_id === p.id).map(r => { const d = ds.filter(x => x.report_id === r.id).sort((a, b) => b.id - a.id)[0]; return `<div class="tiny" style="margin-top:3px">${DS.fmtDT(r.at)} · ${E(DS.syn(r.syndrome_id).name_en)} ${DS.icdList(r.icd)}${d ? ' → ' + E(d.kind) + ' ' + E(DS.cond(d.condition_id).name) : ''}</div>`; }).join('') || '<div class="tiny muted">No visits recorded.</div>'}</div>`).join('');
    render();
  }

  start().catch(e => { view.innerHTML = `<div class="card bd">Could not start: ${E(DS.errText(e))}</div>`; console.error(e); });
})();
