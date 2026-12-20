/* DSOPS field app: Sahiya (ASHA), ANM and rapid response team. Hindi and English, works offline. */
(function () {
  const E = DS.esc;
  const T = {
    en: {
      home: 'Home', report: 'Report', tasks: 'Tasks', messages: 'Messages', online: 'Online', offline: 'Offline',
      hello: 'Hello', your_area: 'Your area', report_case: 'Report a case', report_sub: 'Symptoms of a person in your village',
      my_tasks: 'My tasks', open_tasks: 'open', sms_mode: 'Report by SMS', sms_sub: 'When there is no internet',
      queued: 'waiting to send', send_now: 'Send now', alerts_area: 'Alerts in your area', no_alerts: 'No alerts in your area.',
      today_sent: 'Reports today', choose_village: 'Village', search: 'Search name or household', household: 'Household',
      new_person: '+ New person', name: 'Name', age: 'Age', sex: 'Sex', female: 'Female', male: 'Male', health_id: 'ABHA number (optional)',
      consent_id: 'The person agrees to link their ABHA number', next: 'Next', back: 'Back', symptoms: 'Symptoms',
      choose_sym: 'Tap every symptom the person has', onset: 'When did it start?', today: 'Today', yesterday: 'Yesterday',
      days2: '2–3 days', week: 'More', photo: 'Photo (optional)', photo_consent: 'The person agrees to a photo',
      take_photo: 'Take photo', location: 'Location', gps_ok: 'Location added', gps_village: 'Village location used',
      review: 'Check and send', submit: 'Send report', sending: 'Sending…', sent: 'Report sent', saved_offline: 'Saved on this phone',
      saved_offline_sub: 'No internet. It will send by itself when the phone is back online.', ref: 'Reference',
      syndrome: 'Recorded as', codes: 'ICD-10 codes', alert_raised: 'This case is part of alert', another: 'Report another case',
      go_home: 'Home', no_tasks: 'No tasks for you right now.', due: 'Due', overdue: 'Overdue', checklist: 'Checklist',
      supplies: 'Supplies for this task', confirm_receipt: 'Confirm receipt', start: 'Start task', mark_done: 'Mark done',
      problem: 'Report a problem', problem_q: 'What is stopping you?', done_title: 'Mark task done', done_note: 'Note (optional)',
      task_done: 'Task marked done. Your supervisor will verify it.', receipt_ok: 'Receipt confirmed', person: 'Person',
      demo: 'Demo · synthetic data', switch: 'Switch role', sms_help: 'Type symptoms, number of cases and village code. Example: FEVER 3 RASH 2 V117',
      codes_list: 'Codes', village_codes: 'Your village codes', status_open: 'Open', status_in_progress: 'In progress',
      status_blocked: 'Blocked', status_done: 'Done', status_verified: 'Verified', all_villages: 'All villages', cases: 'cases',
      req_requested: 'Requested', req_approved: 'Approved', req_issued: 'Sent to you', req_received: 'Received', req_rejected: 'Rejected',
      sending_queue: 'Sending saved reports…', new_sms: 'New message', unknown: 'Without registry entry'
    },
    hi: {
      home: 'होम', report: 'रिपोर्ट', tasks: 'काम', messages: 'संदेश', online: 'ऑनलाइन', offline: 'ऑफ़लाइन',
      hello: 'नमस्ते', your_area: 'आपका क्षेत्र', report_case: 'केस रिपोर्ट करें', report_sub: 'आपके गांव में किसी व्यक्ति के लक्षण',
      my_tasks: 'मेरे काम', open_tasks: 'बाकी', sms_mode: 'SMS से रिपोर्ट', sms_sub: 'जब इंटरनेट न हो',
      queued: 'भेजना बाकी', send_now: 'अभी भेजें', alerts_area: 'आपके क्षेत्र में अलर्ट', no_alerts: 'आपके क्षेत्र में कोई अलर्ट नहीं।',
      today_sent: 'आज की रिपोर्ट', choose_village: 'गांव', search: 'नाम या परिवार खोजें', household: 'परिवार',
      new_person: '+ नया व्यक्ति', name: 'नाम', age: 'उम्र', sex: 'लिंग', female: 'महिला', male: 'पुरुष', health_id: 'ABHA नंबर (वैकल्पिक)',
      consent_id: 'व्यक्ति ABHA नंबर जोड़ने के लिए सहमत है', next: 'आगे', back: 'पीछे', symptoms: 'लक्षण',
      choose_sym: 'व्यक्ति के सभी लक्षण चुनें', onset: 'कब से शुरू हुआ?', today: 'आज', yesterday: 'कल',
      days2: '2–3 दिन', week: 'ज़्यादा', photo: 'फ़ोटो (वैकल्पिक)', photo_consent: 'व्यक्ति फ़ोटो के लिए सहमत है',
      take_photo: 'फ़ोटो लें', location: 'स्थान', gps_ok: 'स्थान जुड़ गया', gps_village: 'गांव का स्थान लिया गया',
      review: 'जांचें और भेजें', submit: 'रिपोर्ट भेजें', sending: 'भेज रहे हैं…', sent: 'रिपोर्ट भेज दी गई', saved_offline: 'फ़ोन में सेव हो गई',
      saved_offline_sub: 'इंटरनेट नहीं है। नेटवर्क आने पर अपने आप भेज दी जाएगी।', ref: 'रेफ़रेंस',
      syndrome: 'दर्ज हुआ', codes: 'ICD-10 कोड', alert_raised: 'यह केस इस अलर्ट का हिस्सा है', another: 'एक और केस',
      go_home: 'होम', no_tasks: 'अभी आपके लिए कोई काम नहीं।', due: 'समय सीमा', overdue: 'समय निकल गया', checklist: 'जांच सूची',
      supplies: 'इस काम की सामग्री', confirm_receipt: 'मिलने की पुष्टि करें', start: 'काम शुरू करें', mark_done: 'काम पूरा',
      problem: 'समस्या बताएं', problem_q: 'क्या रुकावट है?', done_title: 'काम पूरा करें', done_note: 'टिप्पणी (वैकल्पिक)',
      task_done: 'काम पूरा दर्ज हुआ। आपके सुपरवाइज़र जांच करेंगे।', receipt_ok: 'मिलने की पुष्टि हो गई', person: 'व्यक्ति',
      demo: 'डेमो · काल्पनिक डेटा', switch: 'भूमिका बदलें', sms_help: 'लक्षण, केस की संख्या और गांव कोड लिखें। उदाहरण: FEVER 3 RASH 2 V117',
      codes_list: 'कोड', village_codes: 'आपके गांव कोड', status_open: 'बाकी', status_in_progress: 'चल रहा है',
      status_blocked: 'रुका हुआ', status_done: 'पूरा', status_verified: 'जांचा गया', all_villages: 'सभी गांव', cases: 'केस',
      req_requested: 'मांगा गया', req_approved: 'मंज़ूर', req_issued: 'आपको भेजा गया', req_received: 'मिल गया', req_rejected: 'नामंज़ूर',
      sending_queue: 'सेव की गई रिपोर्ट भेज रहे हैं…', new_sms: 'नया संदेश', unknown: 'रजिस्टर में नहीं'
    }
  };
  const S = { tab: 'home', lang: 'en', villages: [], persons: [], tasks: [], reqs: [], incidents: [], r: null, taskId: null, myToday: 0 };
  const t = k => (T[S.lang] && T[S.lang][k]) || T.en[k] || k;
  const symName = s => S.lang === 'hi' ? s.name_hi : s.name_en;
  const synName = s => s ? (S.lang === 'hi' ? s.name_hi : s.name_en) : '';
  const app = document.getElementById('app');
  const outbox = () => DS.LS.get('outbox', []);

  async function start() {
    const p = await DS.requirePersona(['field']);
    if (!p) return;
    S.lang = DS.LS.get('lang', p.lang || 'hi');
    const subs = p.subcentre_ids || [];
    S.villages = subs.length ? DS.ref.village.filter(v => subs.includes(v.subcentre_id)) : DS.ref.village.slice();
    S.persons = DS.LS.get('persons_' + p.id, []);
    render();
    await DS.syncClock();
    DS.live(['task', 'requisition', 'message', 'incident', 'clock', 'state', 'report']);
    DS.on('db:task', loadTasks); DS.on('db:requisition', loadTasks);
    DS.on('db:incident', loadIncidents);
    DS.on('db:message', pl => { if (pl.new && pl.new.persona_id === p.id && pl.new.direction === 'out' && S.tab !== 'messages') DS.toast(t('new_sms') + ': ' + pl.new.text.slice(0, 90)); });
    DS.on('reset', () => { loadTasks(); loadIncidents(); });
    window.addEventListener('online', () => { render(); flush(); });
    window.addEventListener('offline', render);
    loadPersons(); loadTasks(); loadIncidents(); flush();
    setInterval(() => { if (navigator.onLine) flush(); }, 20000);
    DS.startTick(15000);
  }

  async function loadPersons() {
    if (!navigator.onLine || !S.villages.length || !(DS.persona.subcentre_ids || []).length) return;
    const ids = S.villages.map(v => v.id);
    const rows = await DS.q('person', q => q.in('village_id', ids).order('village_id').order('household').limit(5000));
    if (rows.length) { S.persons = rows; DS.LS.set('persons_' + DS.persona.id, rows.map(r => ({ id: r.id, uid: r.uid, village_id: r.village_id, household: r.household, name: r.name, sex: r.sex, age: r.age, health_id: r.health_id }))); }
  }
  async function loadTasks() {
    if (!navigator.onLine) return;
    S.tasks = await DS.q('task', q => q.eq('assignee', DS.persona.id).order('id', { ascending: false }).limit(50));
    const ids = S.tasks.map(x => x.id);
    S.reqs = ids.length ? await DS.q('requisition', q => q.in('task_id', ids)) : [];
    if (S.tab !== 'report') render();
  }
  async function loadIncidents() {
    if (!navigator.onLine) return;
    const rows = await DS.q('incident', q => q.not('status', 'in', '(closed,dismissed)').order('id', { ascending: false }).limit(30));
    const subs = DS.persona.subcentre_ids || [];
    S.incidents = rows.filter(i => !subs.length || (i.subcentre_ids || []).some(s => subs.includes(s)) || DS.persona.role === 'rrt');
    const today = DS.dayKey(DS.now());
    const mine = await DS.q('report', q => q.eq('reporter', DS.persona.id).gte('at', new Date(Date.now() - 864e5 * 3).toISOString()).limit(500));
    S.myToday = mine.filter(r => DS.dayKey(r.at) === today).length;
    if (S.tab === 'home') render();
  }

  /* ── Offline outbox ── */
  let flushing = false;
  async function flush() {
    const box = outbox();
    if (!box.length || flushing || !navigator.onLine) return;
    flushing = true;
    const left = [];
    for (const item of box) {
      try { await DS.rpc('submit_report', { p: Object.assign({}, item, { queued: true }) }, { quiet: true }); }
      catch (e) { left.push(item); }
    }
    DS.LS.set('outbox', left);
    flushing = false;
    if (left.length < box.length) { DS.toast((box.length - left.length) + ' ✓ ' + t('sent')); loadIncidents(); }
    render();
  }

  /* ── Rendering ── */
  function header() {
    const p = DS.persona, on = navigator.onLine, n = outbox().length;
    return `<div class="fhead"><div class="top">
      <div class="brand"><img src="assets/img/ehealthflex-logo.png" alt="eHealthFlex"><span class="name">DSOPS</span></div>
      <span class="right net ${on ? '' : 'off'}">${on ? t('online') : t('offline')}</span>
      <button class="lang" data-lang>${S.lang === 'hi' ? 'EN' : 'हिं'}</button></div>
      <div class="row" style="margin-top:10px"><div class="avatar">${DS.initials(p.name)}</div>
      <div class="grow"><div class="b">${E(p.name)}</div><div class="tiny" style="opacity:.75">${E(p.title)}</div></div>
      <button class="tiny" data-switch style="color:#fff;opacity:.75;text-decoration:underline">${t('switch')}</button></div>
      ${n ? `<div class="row small" style="margin-top:10px;background:rgba(255,255,255,.1);padding:7px 10px;border-radius:9px">⏳ ${n} ${t('queued')}<button class="right btn sm" data-flush ${on ? '' : 'disabled'}>${t('send_now')}</button></div>` : ''}
      <div class="tiny synthetic" style="margin-top:10px;display:inline-block;padding:2px 8px;border-radius:999px">${t('demo')}</div></div>`;
  }
  function tabs() {
    const open = S.tasks.filter(x => ['open', 'in_progress', 'blocked'].includes(x.status)).length;
    const b = (id, ic, label, badge) => `<button data-tab="${id}" class="${S.tab === id ? 'on' : ''}"><span class="ic">${ic}</span>${label}${badge ? `<span class="badge">${badge}</span>` : ''}</button>`;
    return `<nav class="tabs">${b('home', '⌂', t('home'))}${b('report', '＋', t('report'))}${b('tasks', '✓', t('tasks'), open)}${b('messages', '✉', t('messages'))}</nav>`;
  }
  function render() {
    let body = '';
    if (S.tab === 'home') body = homeView();
    else if (S.tab === 'report') body = reportView();
    else if (S.tab === 'tasks') body = S.taskId ? taskView() : tasksView();
    else if (S.tab === 'messages') body = `<div class="card" style="overflow:hidden;display:flex;flex-direction:column;height:calc(100vh - 250px);min-height:380px" id="phone"></div>
      <div class="card bd small"><b>${t('sms_help')}</b><div class="muted" style="margin-top:6px">${t('codes_list')}: FEVER RASH BLEED JOINT HEAD COUGH BREATH DIARR BLOOD VOMIT JAUND FIT · DONE T12<br>
      ${t('village_codes')}: ${S.villages.slice(0, 12).map(v => `V${v.code} ${E(v.name)}`).join(' · ')}</div></div>`;
    app.innerHTML = header() + `<main class="fbody">${body}</main>` + tabs();
    if (S.tab === 'messages') DS.Phone(document.getElementById('phone'), { persona: DS.persona.id, compose: true, placeholder: 'FEVER 3 RASH 2 V' + (S.villages[0] ? S.villages[0].code : '117') });
    bind();
  }

  function homeView() {
    const open = S.tasks.filter(x => ['open', 'in_progress', 'blocked'].includes(x.status));
    const blocks = [...new Set(S.villages.map(v => v.block_id))].map(b => DS.block(b).name).join(', ');
    return `<div class="small muted">${t('your_area')}: <b style="color:var(--text)">${(DS.persona.subcentre_ids || []).map(s => E(DS.sc(s).name)).join(', ') || t('all_villages')}</b> · ${E(blocks)}</div>
      <button class="big main" data-go="report"><span class="ic">＋</span><span><b style="font-size:16px">${t('report_case')}</b><br><span class="small" style="opacity:.85">${t('report_sub')}</span></span></button>
      <button class="big" data-go="tasks"><span class="ic" style="background:var(--brandL)">✓</span><span class="grow"><b>${t('my_tasks')}</b><br><span class="small muted">${open.length} ${t('open_tasks')}</span></span>${open.length ? `<span class="badge">${open.length}</span>` : ''}</button>
      <button class="big" data-go="messages"><span class="ic" style="background:#FEF3C7">✉</span><span><b>${t('sms_mode')}</b><br><span class="small muted">${t('sms_sub')}</span></span></button>
      <div class="row"><div class="card bd grow center"><div style="font-size:24px;font-weight:700">${S.myToday}</div><div class="tiny muted">${t('today_sent')}</div></div>
        <div class="card bd grow center"><div style="font-size:24px;font-weight:700">${outbox().length}</div><div class="tiny muted">${t('queued')}</div></div></div>
      <div class="card"><div class="hd"><h3>${t('alerts_area')}</h3></div>${S.incidents.length ? S.incidents.map(i => `<div class="bd" style="border-bottom:1px solid var(--line)">
        <div class="row">${DS.levelChip(i.level)}<b>${E(i.code)}</b><span class="right tiny muted">${i.cases} ${t('cases')}</span></div>
        <div class="small" style="margin-top:4px">${E(synName(DS.syn(i.syndrome_id)))}</div><div class="tiny muted">${E(i.reason || '')}</div></div>`).join('') : `<div class="empty small">${t('no_alerts')}</div>`}</div>`;
  }

  /* Report flow: 1 person, 2 symptoms, 3 photo and location, 4 sent */
  function newReport() {
    S.r = { step: 1, village: S.villages[0] && S.villages[0].id, q: '', person: null, np: null, symptoms: [], onset: 0, photo: null, photoConsent: false, gps: null, result: null };
  }
  function reportView() {
    if (!S.r) newReport();
    const r = S.r;
    const steps = `<div class="steps">${[1, 2, 3].map(i => `<i class="${r.step >= i ? 'on' : ''}"></i>`).join('')}</div>`;
    if (r.step === 1) {
      const people = S.persons.filter(p => p.village_id === r.village && (!r.q || (p.name + ' ' + p.household).toLowerCase().includes(r.q.toLowerCase()))).slice(0, r.q ? 40 : 30);
      const hh = {}; people.forEach(p => { (hh[p.household] = hh[p.household] || []).push(p); });
      const canList = (DS.persona.subcentre_ids || []).length > 0;
      return steps + `<h2>${t('person')}</h2>
        <label class="lbl">${t('choose_village')}</label><select class="input" data-village>${S.villages.map(v => `<option value="${v.id}" ${v.id === r.village ? 'selected' : ''}>V${v.code} · ${E(v.name)}</option>`).join('')}</select>
        ${canList ? `<input class="input" data-q placeholder="${t('search')}" value="${E(r.q)}">` : ''}
        <button class="btn" data-new>${t('new_person')}</button>
        ${r.np ? newPersonForm() : ''}
        ${canList ? Object.keys(hh).slice(0, r.q ? 12 : 6).map(h => `<div class="card"><div class="hd small b">${t('household')} ${h}</div>${hh[h].map(p => `<button class="list-item" style="border:0;border-radius:0;border-bottom:1px solid var(--line)" data-person="${p.id}">
          <div class="avatar" style="background:${p.sex === 'F' ? '#B83280' : '#2B6CB0'}">${DS.initials(p.name)}</div><div class="grow"><b>${E(p.name)}</b><div class="tiny muted">${p.age} · ${p.sex === 'F' ? t('female') : t('male')}${p.health_id ? ' · ABHA ' + E(p.health_id) + ' (test)' : ''}</div></div>›</button>`).join('')}</div>`).join('') : ''}`;
    }
    if (r.step === 2) {
      const who = r.person ? S.persons.find(p => p.id === r.person) : r.np;
      return steps + `<div class="row"><button class="btn sm" data-back>‹ ${t('back')}</button><span class="small muted grow ellip">${E(who ? who.name : t('unknown'))} · ${E(DS.village(r.village).name)}</span></div>
        <h2>${t('symptoms')}</h2><div class="small muted">${t('choose_sym')}</div>
        <div class="sym">${DS.ref.symptom.map(s => `<button data-sym="${s.id}" class="${r.symptoms.includes(s.id) ? 'on' : ''}">${E(symName(s))}<small>${S.lang === 'hi' ? E(s.name_en) : ''} <span class="mono">${E(s.icd)}</span></small></button>`).join('')}</div>
        <label class="lbl">${t('onset')}</label><div class="seg">${[t('today'), t('yesterday'), t('days2'), t('week')].map((x, i) => `<button data-onset="${i}" class="${r.onset === i ? 'on' : ''}">${x}</button>`).join('')}</div>
        <button class="btn primary lg" data-next ${r.symptoms.length ? '' : 'disabled'}>${t('next')} ›</button>`;
    }
    if (r.step === 3) {
      const syn = DS.syn(synOf(r.symptoms));
      return steps + `<div class="row"><button class="btn sm" data-back>‹ ${t('back')}</button></div><h2>${t('review')}</h2>
        <div class="card bd"><div class="small muted">${t('syndrome')}</div><div class="b" style="color:${syn.colour}">${E(synName(syn))}</div>
          <div class="small" style="margin-top:6px">${r.symptoms.map(id => E(symName(DS.by.symptom[id]))).join(', ')}</div>
          <div class="tiny muted" style="margin-top:4px">${t('codes')}: ${DS.icdList(r.symptoms.map(id => DS.by.symptom[id].icd))}</div></div>
        <div class="card bd"><b>${t('photo')}</b>
          <label class="row small" style="margin:8px 0"><input type="checkbox" data-pconsent ${r.photoConsent ? 'checked' : ''}> ${t('photo_consent')}</label>
          <label class="btn ${r.photoConsent ? '' : 'disabled'}" style="${r.photoConsent ? '' : 'opacity:.45;pointer-events:none'}">📷 ${t('take_photo')}<input type="file" accept="image/*" capture="environment" data-photo hidden></label>
          ${r.photo ? `<img src="${r.photo}" style="margin-top:8px;border-radius:10px;max-height:140px">` : ''}</div>
        <div class="card bd small">📍 ${t('location')}: ${r.gps ? t('gps_ok') : t('gps_village')}</div>
        <button class="btn primary lg" data-submit>${t('submit')}</button>`;
    }
    const res = r.result || {};
    if (res.offline) return `<div class="okbox" style="background:#FFFBEB;border-color:#FCD34D"><h2>⏳ ${t('saved_offline')}</h2><p class="small" style="margin-top:6px">${t('saved_offline_sub')}</p></div>
      <button class="btn primary lg" data-again>${t('another')}</button><button class="btn" data-go="home">${t('go_home')}</button>`;
    const syn = DS.syn(res.syndrome);
    return `<div class="okbox"><h2>✓ ${t('sent')}</h2><div class="small" style="margin-top:8px">${t('ref')}: <b class="mono">${E(res.ref_no)}</b></div>
        <div class="small">${t('syndrome')}: <b>${E(synName(syn))}</b></div><div class="small">${t('codes')}: ${DS.icdList(res.icd)}</div></div>
      ${res.incident ? `<div class="card bd" style="border-color:var(--warn)"><div class="small b" style="color:var(--warn)">⚠ ${t('alert_raised')} ${E(res.incident)}</div></div>` : ''}
      <button class="btn primary lg" data-again>${t('another')}</button><button class="btn" data-go="home">${t('go_home')}</button>`;
  }
  function newPersonForm() {
    const n = S.r.np;
    return `<div class="card bd"><label class="lbl">${t('name')}</label><input class="input" data-np="name" value="${E(n.name || '')}">
      <div class="row"><div class="grow"><label class="lbl">${t('age')}</label><input class="input" data-np="age" type="number" min="0" max="110" value="${E(n.age || '')}"></div>
      <div class="grow"><label class="lbl">${t('sex')}</label><div class="seg"><button data-sex="F" class="${n.sex === 'F' ? 'on' : ''}">${t('female')}</button><button data-sex="M" class="${n.sex === 'M' ? 'on' : ''}">${t('male')}</button></div></div></div>
      <label class="lbl">${t('health_id')}</label><input class="input" data-np="health_id" placeholder="00-0000-0000-0000" value="${E(n.health_id || '')}">
      <label class="row small" style="margin-top:6px"><input type="checkbox" data-npconsent ${n.consent ? 'checked' : ''}> ${t('consent_id')}</label>
      <button class="btn primary" style="margin-top:10px" data-npnext>${t('next')} ›</button></div>`;
  }
  // same rule as the database, so the review screen shows the right syndrome offline
  function synOf(s) {
    const h = x => s.includes(x);
    if (h('fever') && h('fits')) return 'AES'; if (h('rash') && h('jaundice')) return 'UN'; if (h('jaundice')) return 'JA';
    if (h('blood_stool')) return 'BD'; if (h('diarrhoea')) return 'AD'; if (h('fever') && h('breath')) return 'SARI';
    if (h('fever') && h('cough')) return 'ILI'; if (h('fever') && (h('rash') || h('bleeding') || h('joint'))) return 'FR'; if (h('fever')) return 'FE'; return 'OT';
  }
  async function submit() {
    const r = S.r;
    const onsetDays = [0, 1, 2, 5][r.onset];
    const on = new Date(DS.now().getTime() - onsetDays * 864e5).toLocaleDateString('en-CA', { timeZone: 'Asia/Kolkata' });
    const v = DS.village(r.village);
    const payload = { village_id: r.village, person_id: r.person || null, symptoms: r.symptoms, onset: on, photo: !!r.photo,
      lat: r.gps ? r.gps.lat : v.lat, lon: r.gps ? r.gps.lon : v.lon };
    if (!r.person && r.np) payload.new_person = { name: r.np.name, age: r.np.age, sex: r.np.sex, health_id: r.np.health_id, consent: !!r.np.consent };
    if (!r.person && !r.np) { payload.age = null; }
    const btn = app.querySelector('[data-submit]'); if (btn) { btn.disabled = true; btn.textContent = t('sending'); }
    if (!navigator.onLine) { queue(payload); return; }
    try {
      const res = await DS.rpc('submit_report', { p: payload }, { quiet: true });
      r.result = res; r.step = 4; render(); loadIncidents();
    } catch (e) {
      if (/fetch|network/i.test(DS.errText(e)) || /No connection/.test(DS.errText(e))) queue(payload);
      else { DS.toast(DS.errText(e), 'err'); if (btn) { btn.disabled = false; btn.textContent = t('submit'); } }
    }
  }
  function queue(payload) {
    const box = outbox(); box.push(Object.assign(payload, { saved_at: Date.now() })); DS.LS.set('outbox', box);
    S.r.result = { offline: true }; S.r.step = 4; render();
  }

  /* Tasks */
  function tasksView() {
    if (!S.tasks.length) return `<h2>${t('my_tasks')}</h2><div class="card empty">${t('no_tasks')}</div>`;
    const order = { open: 0, in_progress: 0, blocked: 0, done: 1, verified: 2 };
    return `<h2>${t('my_tasks')}</h2>` + S.tasks.slice().sort((a, b) => order[a.status] - order[b.status] || new Date(a.deadline) - new Date(b.deadline)).map(x => {
      const over = ['open', 'in_progress', 'blocked'].includes(x.status) && new Date(x.deadline) < DS.now();
      return `<button class="list-item" data-task="${x.id}"><div class="grow"><div class="row"><b class="mono small">${E(x.code)}</b>${taskChip(x.status)}${x.priority !== 'normal' ? `<span class="chip warning">${E(x.priority)}</span>` : ''}</div>
        <div class="b" style="margin-top:4px">${E(x.title)}</div><div class="tiny ${over ? '' : 'muted'}" style="${over ? 'color:var(--crit);font-weight:600' : ''}">${over ? t('overdue') : t('due')}: ${DS.fmtDT(x.deadline)} (${DS.ago(x.deadline)})</div></div>›</button>`;
    }).join('');
  }
  function taskChip(s) { return `<span class="chip ${{ open: '', in_progress: 'info', blocked: 'warning', done: 'brand', verified: 'ok' }[s]}">${t('status_' + s)}</span>`; }
  function taskView() {
    const x = S.tasks.find(k => k.id === S.taskId);
    if (!x) { S.taskId = null; return tasksView(); }
    const reqs = S.reqs.filter(q => q.task_id === x.id);
    const live = ['open', 'in_progress', 'blocked'].includes(x.status);
    return `<div class="row"><button class="btn sm" data-tasks>‹ ${t('back')}</button><b class="mono">${E(x.code)}</b>${taskChip(x.status)}</div>
      <h2>${E(x.title)}</h2><div class="small muted">${t('due')}: ${DS.fmtDT(x.deadline)} (${DS.ago(x.deadline)})${x.village_id ? ' · ' + E(DS.village(x.village_id).name) : ''}</div>
      ${x.note ? `<div class="card bd small">${E(x.note)}</div>` : ''}
      <div class="card bd"><b>${t('checklist')}</b>${(x.checklist || []).map((c, i) => `<label class="check"><input type="checkbox" data-check="${i}" ${c.done ? 'checked' : ''} ${live ? '' : 'disabled'}><span>${E(c.text)}</span></label>`).join('') || '<div class="small muted">—</div>'}</div>
      ${reqs.length ? `<div class="card bd"><b>${t('supplies')}</b>${reqs.map(q => `<div style="margin-top:8px"><div class="row small"><b class="mono">${E(q.code)}</b><span class="chip ${q.status === 'issued' ? 'warning' : q.status === 'received' ? 'ok' : ''}">${t('req_' + q.status)}</span></div>
        <div class="small muted">${q.items.map(i => E(DS.item(i.item).name) + ' × ' + i.qty).join(', ')}</div>
        ${q.status === 'issued' ? `<button class="btn primary sm" style="margin-top:6px" data-receive="${q.id}">${t('confirm_receipt')}</button>` : ''}</div>`).join('')}</div>` : ''}
      ${live ? `<div class="col">${x.status === 'open' ? `<button class="btn lg" data-tact="start">${t('start')}</button>` : ''}
        <button class="btn primary lg" data-tact="done">✓ ${t('mark_done')}</button><button class="btn" data-tact="block">${t('problem')}</button></div>` : ''}`;
  }

  async function taskDone(x) {
    let photo = null, gps = null;
    getGps().then(g => { gps = g; });
    const ok = await DS.modal({
      title: t('done_title') + ' · ' + x.code,
      body: `<label class="lbl">${t('done_note')}</label><textarea class="input" rows="3" id="dn"></textarea>
        <label class="btn" style="margin-top:10px">📷 ${t('take_photo')}<input type="file" accept="image/*" capture="environment" id="dp" hidden></label><div id="dpv"></div>`,
      onOpen: m => { m.querySelector('#dp').onchange = async e => { photo = await shrink(e.target.files[0]); m.querySelector('#dpv').innerHTML = `<img src="${photo}" style="margin-top:8px;max-height:120px;border-radius:8px">`; }; },
      actions: [{ label: t('back') }, { label: t('mark_done'), cls: 'primary', onClick: async m => {
        const v = DS.village(x.village_id);
        await DS.rpc('task_update', { p_id: x.id, p_action: 'done', p: { note: m.querySelector('#dn').value, photo: !!photo, photo_thumb: photo, lat: gps ? gps.lat : v.lat, lon: gps ? gps.lon : v.lon, gps: !!gps } });
      } }]
    });
    if (ok) { DS.toast(t('task_done')); loadTasks(); }
  }
  function getGps() {
    return new Promise(res => {
      if (!navigator.geolocation) return res(null);
      navigator.geolocation.getCurrentPosition(p => res({ lat: +p.coords.latitude.toFixed(5), lon: +p.coords.longitude.toFixed(5) }), () => res(null), { timeout: 6000, maximumAge: 60000 });
    });
  }
  function shrink(file) {
    return new Promise(res => {
      if (!file) return res(null);
      const img = new Image(); const url = URL.createObjectURL(file);
      img.onload = () => { const k = Math.min(1, 320 / Math.max(img.width, img.height)); const c = document.createElement('canvas');
        c.width = img.width * k; c.height = img.height * k; c.getContext('2d').drawImage(img, 0, 0, c.width, c.height); URL.revokeObjectURL(url); res(c.toDataURL('image/jpeg', 0.6)); };
      img.onerror = () => res(null); img.src = url;
    });
  }

  /* ── Events ── */
  function bind() {
    app.querySelectorAll('[data-tab]').forEach(b => b.onclick = () => { S.tab = b.dataset.tab; S.taskId = null; if (S.tab === 'report' && (!S.r || S.r.step === 4)) newReport(); render(); window.scrollTo(0, 0); });
    app.querySelectorAll('[data-go]').forEach(b => b.onclick = () => { S.tab = b.dataset.go; if (S.tab === 'report') newReport(); render(); window.scrollTo(0, 0); });
    const q = s => app.querySelector(s);
    if (q('[data-lang]')) q('[data-lang]').onclick = () => { S.lang = S.lang === 'hi' ? 'en' : 'hi'; DS.LS.set('lang', S.lang); render(); };
    if (q('[data-switch]')) q('[data-switch]').onclick = DS.switchRole;
    if (q('[data-flush]')) q('[data-flush]').onclick = flush;
    const r = S.r;
    if (q('[data-village]')) q('[data-village]').onchange = e => { r.village = e.target.value; r.q = ''; render(); };
    if (q('[data-q]')) { const i = q('[data-q]'); i.oninput = () => { r.q = i.value; const pos = i.selectionStart; render(); const j = q('[data-q]'); j.focus(); j.setSelectionRange(pos, pos); }; }
    if (q('[data-new]')) q('[data-new]').onclick = () => { r.np = r.np || { sex: 'F' }; r.person = null; render(); };
    app.querySelectorAll('[data-np]').forEach(i => i.oninput = () => { r.np[i.dataset.np] = i.value; });
    app.querySelectorAll('[data-sex]').forEach(b => b.onclick = () => { r.np.sex = b.dataset.sex; render(); });
    if (q('[data-npconsent]')) q('[data-npconsent]').onchange = e => { r.np.consent = e.target.checked; };
    if (q('[data-npnext]')) q('[data-npnext]').onclick = () => { if (!r.np.name) { r.np.name = ''; } r.person = null; r.step = 2; render(); };
    app.querySelectorAll('[data-person]').forEach(b => b.onclick = () => { r.person = +b.dataset.person; r.np = null; r.step = 2; render(); window.scrollTo(0, 0); });
    app.querySelectorAll('[data-sym]').forEach(b => b.onclick = () => { const id = b.dataset.sym; r.symptoms = r.symptoms.includes(id) ? r.symptoms.filter(x => x !== id) : r.symptoms.concat(id); render(); });
    app.querySelectorAll('[data-onset]').forEach(b => b.onclick = () => { r.onset = +b.dataset.onset; render(); });
    if (q('[data-back]')) q('[data-back]').onclick = () => { r.step--; render(); };
    if (q('[data-next]')) q('[data-next]').onclick = () => { r.step = 3; render(); getGps().then(g => { r.gps = g; if (r.step === 3) render(); }); };
    if (q('[data-pconsent]')) q('[data-pconsent]').onchange = e => { r.photoConsent = e.target.checked; render(); };
    if (q('[data-photo]')) q('[data-photo]').onchange = async e => { r.photo = await shrink(e.target.files[0]); render(); };
    if (q('[data-submit]')) q('[data-submit]').onclick = submit;
    if (q('[data-again]')) q('[data-again]').onclick = () => { newReport(); render(); window.scrollTo(0, 0); };
    app.querySelectorAll('[data-task]').forEach(b => b.onclick = () => { S.taskId = +b.dataset.task; render(); window.scrollTo(0, 0); });
    if (q('[data-tasks]')) q('[data-tasks]').onclick = () => { S.taskId = null; render(); };
    app.querySelectorAll('[data-check]').forEach(c => c.onchange = async () => { try { await DS.rpc('task_update', { p_id: S.taskId, p_action: 'check', p: { index: +c.dataset.check } }); } catch (e) {} loadTasks(); });
    app.querySelectorAll('[data-receive]').forEach(b => b.onclick = async () => { b.disabled = true; try { await DS.rpc('requisition_action', { p_id: +b.dataset.receive, p_action: 'receive' }); DS.toast(t('receipt_ok')); } catch (e) {} loadTasks(); });
    app.querySelectorAll('[data-tact]').forEach(b => b.onclick = async () => {
      const x = S.tasks.find(k => k.id === S.taskId); const a = b.dataset.tact;
      if (a === 'done') return taskDone(x);
      if (a === 'block') {
        const ok = await DS.modal({ title: t('problem'), body: `<label class="lbl">${t('problem_q')}</label><textarea class="input" rows="3" id="bn"></textarea>`,
          actions: [{ label: t('back') }, { label: t('problem'), cls: 'warn', onClick: m => DS.rpc('task_update', { p_id: x.id, p_action: 'block', p: { note: m.querySelector('#bn').value } }) }] });
        if (ok) loadTasks(); return;
      }
      try { await DS.rpc('task_update', { p_id: x.id, p_action: a }); loadTasks(); } catch (e) {}
    });
  }

  start().catch(e => { app.innerHTML = `<div class="fbody"><div class="card bd">Could not start: ${E(DS.errText(e))}</div></div>`; });
})();
