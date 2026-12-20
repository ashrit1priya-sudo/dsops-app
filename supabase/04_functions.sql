-- DSOPS functions. Every write goes through these functions, which check the caller's demo role;
-- the tables themselves are read-only to the app (see 05_security.sql).

-- ───────────── Time: the demo runs on its own clock, which can be sped up ─────────────
create or replace function surv.now() returns timestamptz language sql stable set search_path = '' as $$
  select c.demo_base + (pg_catalog.now() - c.real_base) * c.speed::float8 from surv.clock c where c.id = 1
$$;
create or replace function surv.week_of(t timestamptz) returns date language sql immutable set search_path = '' as $$
  select date_trunc('week', t at time zone 'Asia/Kolkata')::date
$$;
create or replace function surv.fmt(t timestamptz) returns text language sql stable set search_path = '' as $$
  select to_char(t at time zone 'Asia/Kolkata', 'DD Mon HH24:MI')
$$;

-- ───────────── Who is calling ─────────────
create or replace function surv.my_persona() returns text language sql stable security definer set search_path = '' as $$
  select persona_id from surv.profile where user_id = auth.uid()
$$;
create or replace function surv.my_role() returns text language sql stable security definer set search_path = '' as $$
  select p.role from surv.profile pr join ref.persona p on p.id = pr.persona_id where pr.user_id = auth.uid()
$$;
create or replace function surv.my_subcentres() returns text[] language sql stable security definer set search_path = '' as $$
  select coalesce(p.subcentre_ids, '{}') from surv.profile pr join ref.persona p on p.id = pr.persona_id where pr.user_id = auth.uid()
$$;
create or replace function surv.my_block() returns text language sql stable security definer set search_path = '' as $$
  select p.block_id from surv.profile pr join ref.persona p on p.id = pr.persona_id where pr.user_id = auth.uid()
$$;
create or replace function surv._need(roles text[]) returns text language plpgsql stable security definer set search_path = '' as $$
declare r text;
begin
  r := surv.my_role();
  if r is null then raise exception 'Choose a demo role first' using errcode = '28000'; end if;
  if not (r = any(roles)) then raise exception 'Your role (%) cannot do this', r using errcode = '42501'; end if;
  return r;
end $$;

create or replace function surv._log(p_action text, p_entity text, p_detail jsonb default '{}') returns void
language sql security definer set search_path = '' as $$
  insert into surv.audit(demo_at, user_id, persona_id, action, entity, detail)
  values (surv.now(), auth.uid(), surv.my_persona(), p_action, p_entity, p_detail)
$$;

create or replace function surv._msg(p_persona text, p_dir text, p_text text, p_incident bigint default null, p_task bigint default null, p_ok boolean default true)
returns void language sql security definer set search_path = '' as $$
  insert into surv.message(at, persona_id, direction, text, incident_id, task_id, ok)
  select surv.now(), p_persona, p_dir, p_text, p_incident, p_task, p_ok where p_persona is not null
$$;
create or replace function surv._event(p_incident bigint, p_kind text, p_text text) returns void
language sql security definer set search_path = '' as $$
  insert into surv.incident_event(incident_id, at, kind, text, persona_id) values (p_incident, surv.now(), p_kind, p_text, surv.my_persona())
$$;
create or replace function surv._role_persona(p_role text) returns text language sql stable set search_path = '' as $$
  select id from ref.persona where role = p_role order by sort limit 1
$$;

create or replace function surv.set_persona(p_persona text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare p ref.persona;
begin
  if auth.uid() is null then raise exception 'Not signed in' using errcode = '28000'; end if;
  select * into p from ref.persona where id = p_persona;
  if p.id is null then raise exception 'Unknown role'; end if;
  insert into surv.profile(user_id, persona_id, updated_at) values (auth.uid(), p_persona, pg_catalog.now())
  on conflict (user_id) do update set persona_id = excluded.persona_id, updated_at = excluded.updated_at;
  perform surv._log('sign_in', 'persona:' || p_persona);
  return to_jsonb(p);
end $$;

-- ───────────── Symptoms → ICD-10 codes and syndrome ─────────────
create or replace function surv.syndrome_of(s text[]) returns text language sql immutable set search_path = '' as $$
  select case
    when 'fever' = any(s) and 'fits' = any(s) then 'AES'
    when 'rash' = any(s) and 'jaundice' = any(s) then 'UN'
    when 'jaundice' = any(s) then 'JA'
    when 'blood_stool' = any(s) then 'BD'
    when 'diarrhoea' = any(s) then 'AD'
    when 'fever' = any(s) and 'breath' = any(s) then 'SARI'
    when 'fever' = any(s) and 'cough' = any(s) then 'ILI'
    when 'fever' = any(s) and ('rash' = any(s) or 'bleeding' = any(s) or 'joint' = any(s)) then 'FR'
    when 'fever' = any(s) then 'FE'
    else 'OT' end
$$;
create or replace function surv.icd_of(s text[]) returns text[] language sql stable set search_path = '' as $$
  select coalesce(array_agg(icd order by sort), '{}') from ref.symptom where id = any(s)
$$;

-- ───────────── Detection: turns reports into explained alerts ─────────────
create or replace function surv._rank(l text) returns int language sql immutable as $$
  select case l when 'watch' then 1 when 'warning' then 2 when 'outbreak' then 3 else 0 end
$$;

create or replace function surv._usual72(p_block text, p_syn text, t timestamptz) returns numeric
language sql stable set search_path = '' as $$
  -- the usual 72-hour count for this block and syndrome: the last four complete weeks of history
  select round(coalesce(avg(cases), 0) * 3 / 7.0, 1) from surv.weekly
  where block_id = p_block and syndrome_id = p_syn
    and week >= surv.week_of(t) - 28 and week < surv.week_of(t)
$$;

create or replace function surv._detect(p_report bigint) returns bigint language plpgsql security definer set search_path = '' as $$
declare
  r surv.report; s ref.syndrome; inc surv.incident; t timestamptz; sc_name text; blk_name text;
  n_sc int; n_blk int; n_scs int; today int; mu numeric; sd numeric;
  lvl text; v_rule text; v_reason text; v_obs int; v_usual numeric; v_win int; v_id bigint; v_code text;
  syn text;
begin
  select * into r from surv.report where id = p_report;
  if r.id is null or r.syndrome_id is null or r.syndrome_id = 'OT' then return null; end if;
  select * into s from ref.syndrome where id = r.syndrome_id;
  syn := lower(s.name_en);
  t := r.at;
  select name into sc_name from ref.subcentre where id = r.subcentre_id;
  select name into blk_name from ref.block where id = r.block_id;

  -- 1. Threshold: similar cases at one sub-centre within the window (block-wide for unusual illness)
  if s.id = 'UN' then
    select count(*) into n_sc from surv.report where block_id = r.block_id and syndrome_id = s.id
      and at > t - make_interval(hours => s.window_hours) and at <= t;
  else
    select count(*) into n_sc from surv.report where subcentre_id = r.subcentre_id and syndrome_id = s.id
      and at > t - make_interval(hours => s.window_hours) and at <= t;
  end if;
  if n_sc >= s.threshold then
    lvl := 'warning'; v_obs := n_sc; v_win := s.window_hours;
    if s.id = 'UN' then
      v_rule := 'unusual';
      v_reason := format('%s cases in %s block within %s days with symptoms that match no known condition (rash with jaundice); possible new syndrome',
        n_sc, blk_name, s.window_hours / 24);
    elsif s.threshold = 1 then
      v_rule := 'threshold';
      v_reason := format('%s at %s: a single case is reported at once', s.name_en, sc_name);
    else
      v_rule := 'threshold';
      v_reason := format('%s cases of %s at %s within %s hours; alert level is %s', n_sc, syn, sc_name, s.window_hours, s.threshold);
    end if;
  end if;

  -- 2. Cluster: matching cases spread over neighbouring sub-centres of one block within 72 hours
  select count(*), count(distinct subcentre_id) into n_blk, n_scs from surv.report
    where block_id = r.block_id and syndrome_id = s.id and at > t - interval '72 hours' and at <= t;
  v_usual := surv._usual72(r.block_id, s.id, t);
  if lvl is null and s.id <> 'UN' and n_scs >= 2
     and n_blk >= 3 and n_blk >= ceil(v_usual + 3 * sqrt(v_usual) + 2) then
    lvl := 'warning'; v_rule := 'cluster'; v_obs := n_blk; v_win := 72;
    v_reason := format('%s cases of %s in %s sub-centres of %s block within 72 hours; usual level %s',
      n_blk, syn, n_scs, blk_name, trim(to_char(v_usual, 'FM9990.0')));
  end if;

  -- 3. Above the usual level (EARS C2 style): today against days 3 to 9 before
  if lvl is null then
    select count(*) into today from surv.report where subcentre_id = r.subcentre_id and syndrome_id = s.id and at > t - interval '24 hours' and at <= t;
    select coalesce(avg(c), 0), coalesce(stddev_samp(c), 0) into mu, sd from (
      select d, (select count(*) from surv.report x where x.subcentre_id = r.subcentre_id and x.syndrome_id = s.id
                 and x.at > t - (d + 1) * interval '1 day' and x.at <= t - d * interval '1 day') c
      from generate_series(3, 9) d) q;
    if today >= 5 and today > mu + 3 * greatest(sd, 1) then
      lvl := 'watch'; v_rule := 'baseline'; v_obs := today; v_win := 24; v_usual := round(mu, 1);
      v_reason := format('%s cases of %s at %s in the last 24 hours; usual level %s a day', today, syn, sc_name, trim(to_char(mu, 'FM9990.0')));
    end if;
  end if;

  -- Attach to an open incident for the same syndrome in the same block, if there is one
  -- (sub-centre alerts only gather cases from their own sub-centres; block-wide alerts gather the whole block)
  select * into inc from surv.incident where syndrome_id = s.id and block_id = r.block_id
    and status not in ('closed','dismissed') and last_case_at > t - interval '7 days'
    and (rule in ('cluster','unusual') or r.subcentre_id = any(subcentre_ids) or level = 'outbreak')
  order by id desc limit 1;

  if inc.id is not null then
    update surv.report set incident_id = inc.id where id = r.id;
    update surv.incident set
      cases = (select count(*) from surv.report where incident_id = inc.id),
      subcentre_ids = (select array_agg(distinct x) from unnest(subcentre_ids || r.subcentre_id) x),
      village_ids = (select array_agg(distinct x) from unnest(village_ids || r.village_id) x),
      last_case_at = greatest(last_case_at, t)
    where id = inc.id;
    insert into surv.incident_event(incident_id, at, kind, text, persona_id)
      values (inc.id, surv.now(), 'case', format('New case %s at %s (%s)', r.ref_no,
        (select name from ref.village where id = r.village_id), array_to_string(r.icd, ', ')), r.reporter);
    if lvl is not null and inc.level <> 'outbreak' and (surv._rank(lvl) > surv._rank(inc.level) or v_rule = inc.rule) then
      update surv.incident set level = lvl, rule = v_rule, reason = v_reason, observed = v_obs, usual = v_usual, window_hours = v_win where id = inc.id;
      if surv._rank(lvl) > surv._rank(inc.level) then
        insert into surv.incident_event(incident_id, at, kind, text) values (inc.id, surv.now(), 'level', 'Raised to ' || lvl || ': ' || v_reason);
        perform surv._msg(coalesce(inc.owner_persona, surv._role_persona('dso')), 'out',
          format('DSOPS %s now %s: %s', inc.code, upper(lvl), v_reason), inc.id);
      end if;
    end if;
    return inc.id;
  end if;

  if lvl is null then return null; end if;

  insert into surv.incident(syndrome_id, level, status, block_id, subcentre_ids, village_ids, cases, first_case_at, last_case_at,
    rule, reason, observed, usual, window_hours, owner_persona, raised_at)
  values (s.id, lvl, 'raised', r.block_id, array[r.subcentre_id], array[r.village_id], 0, t, t,
    v_rule, v_reason, v_obs, v_usual, v_win, surv._role_persona('dso'), surv.now())
  returning id into v_id;
  v_code := 'INC-' || lpad(v_id::text, 4, '0');
  update surv.incident set code = v_code where id = v_id;
  -- the reports that formed the signal become the incident's first cases
  update surv.report set incident_id = v_id
   where incident_id is null and syndrome_id = s.id and block_id = r.block_id
     and (v_rule in ('cluster','unusual') or subcentre_id = r.subcentre_id)
     and at > t - make_interval(hours => greatest(coalesce(v_win, 72), 72)) and at <= t;
  update surv.incident i set
    cases = (select count(*) from surv.report where incident_id = v_id),
    subcentre_ids = (select array_agg(distinct subcentre_id) from surv.report where incident_id = v_id),
    village_ids = (select array_agg(distinct village_id) from surv.report where incident_id = v_id),
    first_case_at = (select min(at) from surv.report where incident_id = v_id)
  where i.id = v_id;
  insert into surv.incident_event(incident_id, at, kind, text) values (v_id, surv.now(), 'raised', initcap(lvl) || ' raised: ' || v_reason);
  perform surv._msg(surv._role_persona('dso'), 'out',
    format('DSOPS ALERT %s (%s): %s. Open the command centre to acknowledge.', v_code, upper(lvl), v_reason), v_id);
  return v_id;
end $$;

-- ───────────── Reports ─────────────
create or replace function surv._add_report(p_village text, p_person bigint, p_age int, p_sex text, p_symptoms text[], p_onset date,
  p_source text, p_reporter text, p_lat numeric default null, p_lon numeric default null, p_photo boolean default false,
  p_queued boolean default false, p_at timestamptz default null, p_detect boolean default true)
returns surv.report language plpgsql security definer set search_path = '' as $$
declare v ref.village; r surv.report; t timestamptz;
begin
  select * into v from ref.village where id = p_village;
  if v.id is null then raise exception 'Unknown village %', p_village; end if;
  if coalesce(array_length(p_symptoms, 1), 0) = 0 then raise exception 'Choose at least one symptom'; end if;
  t := coalesce(p_at, surv.now());
  insert into surv.report(at, onset, village_id, subcentre_id, block_id, person_id, age, sex, symptoms, icd, syndrome_id, source,
    reporter, lat, lon, photo, queued_offline)
  values (t, coalesce(p_onset, (t at time zone 'Asia/Kolkata')::date), v.id, v.subcentre_id, v.block_id, p_person, p_age, p_sex,
    p_symptoms, surv.icd_of(p_symptoms), surv.syndrome_of(p_symptoms), p_source, p_reporter,
    coalesce(p_lat, v.lat), coalesce(p_lon, v.lon), coalesce(p_photo, false), coalesce(p_queued, false))
  returning * into r;
  update surv.report set ref_no = 'R-' || lpad(r.id::text, 5, '0') where id = r.id returning * into r;
  if p_detect then perform surv._detect(r.id); select * into r from surv.report where id = r.id; end if;
  return r;
end $$;

create or replace function surv.submit_report(p jsonb) returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_role text; v_person bigint; v_village text; r surv.report; v_age int; v_sex text; per surv.person; hh int;
begin
  v_role := surv._need('{asha,anm,rrt,mo,admin}');
  v_village := p->>'village_id';
  if v_role in ('asha','anm') and not exists (select 1 from ref.village where id = v_village and subcentre_id = any(surv.my_subcentres())) then
    raise exception 'This village is outside your area';
  end if;
  v_person := nullif(p->>'person_id', '')::bigint;
  if v_person is null and p ? 'new_person' and coalesce(p->'new_person'->>'name', '') <> '' then
    select coalesce(max(household), 0) + 1 into hh from surv.person where village_id = v_village;
    insert into surv.person(uid, village_id, household, name, sex, age, health_id, consent_id)
    values ('P-' || upper(substr(md5(random()::text), 1, 6)), v_village, coalesce(nullif(p->'new_person'->>'household','')::int, hh),
      p->'new_person'->>'name', nullif(p->'new_person'->>'sex',''), nullif(p->'new_person'->>'age','')::int,
      nullif(p->'new_person'->>'health_id',''), coalesce((p->'new_person'->>'consent')::boolean, false))
    returning id into v_person;
  end if;
  if v_person is not null then select * into per from surv.person where id = v_person; v_age := per.age; v_sex := per.sex; end if;
  r := surv._add_report(v_village, v_person, coalesce(v_age, nullif(p->>'age','')::int), coalesce(v_sex, nullif(p->>'sex','')),
    array(select jsonb_array_elements_text(p->'symptoms')), nullif(p->>'onset','')::date, 'app', surv.my_persona(),
    nullif(p->>'lat','')::numeric, nullif(p->>'lon','')::numeric, coalesce((p->>'photo')::boolean, false),
    coalesce((p->>'queued')::boolean, false));
  perform surv._log('report', r.ref_no, jsonb_build_object('village', v_village, 'syndrome', r.syndrome_id, 'offline', r.queued_offline));
  return jsonb_build_object('ref_no', r.ref_no, 'syndrome', r.syndrome_id, 'icd', r.icd, 'incident_id', r.incident_id,
    'incident', (select code from surv.incident where id = r.incident_id));
end $$;

-- ───────────── Simulated SMS: coded reports in, replies out ─────────────
create or replace function surv._sms_in(p_persona text, p_text text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  up text; tok text[]; i int; w text; n int; sym text; counts jsonb := '{}'; maxn int := 0; v ref.village; vcode int;
  per ref.persona; k int; s text[]; tcode text; tk surv.task; refs text[] := '{}'; r surv.report; incs text[] := '{}';
begin
  select * into per from ref.persona where id = p_persona;
  perform surv._msg(p_persona, 'in', p_text);
  up := upper(trim(regexp_replace(p_text, '[,;:.]+', ' ', 'g')));
  tok := regexp_split_to_array(up, '\s+');

  -- DONE T12: closes a task from the phone
  if tok[1] in ('DONE','HO GAYA','HOGAYA') then
    tcode := 'T-' || regexp_replace(coalesce(tok[2], ''), '[^0-9]', '', 'g');
    select * into tk from surv.task where code = tcode or code = 'T-' || lpad(regexp_replace(coalesce(tok[2], ''), '[^0-9]', '', 'g'), 3, '0');
    if tk.id is null then
      perform surv._msg(p_persona, 'out', 'DSOPS: task not found. Send DONE and the task number, for example DONE T12.', null, null, false);
      return jsonb_build_object('ok', false);
    end if;
    update surv.task set status = 'done', done_at = surv.now() where id = tk.id and status not in ('done','verified');
    if tk.incident_id is not null then
      insert into surv.incident_event(incident_id, at, kind, text, persona_id) values (tk.incident_id, surv.now(), 'task', format('%s marked done by SMS: %s', tk.code, tk.title), p_persona);
    end if;
    perform surv._msg(p_persona, 'out', format('DSOPS: %s marked done. Thank you. Your supervisor will verify it.', tk.code), tk.incident_id, tk.id);
    perform surv._msg((select supervisor_id from ref.persona where id = tk.assignee), 'out', format('DSOPS: %s done (%s). Please verify.', tk.code, tk.title), tk.incident_id, tk.id);
    return jsonb_build_object('ok', true, 'task', tk.code);
  end if;

  if tok[1] = 'HELP' or tok[1] = 'MADAD' then
    perform surv._msg(p_persona, 'out', 'DSOPS: send symptoms, number of cases and village code, e.g. FEVER 3 RASH 2 V117. Codes: FEVER RASH BLEED JOINT HEAD COUGH BREATH DIARR BLOOD VOMIT JAUND FIT. To close a task: DONE T12.');
    return jsonb_build_object('ok', true);
  end if;

  -- Symptom tokens, each optionally followed by a number of cases
  i := 1;
  while i <= coalesce(array_length(tok, 1), 0) loop
    w := tok[i];
    if w ~ '^V[0-9]+$' then vcode := substr(w, 2)::int;
    else
      select id into sym from ref.symptom where exists (select 1 from unnest(sms) m where w like m || '%') limit 1;
      if sym is not null then
        n := null;
        if i < array_length(tok, 1) and tok[i + 1] ~ '^[0-9]{1,2}$' then n := tok[i + 1]::int; i := i + 1; end if;
        counts := counts || jsonb_build_object(sym, coalesce(n, -1));
        if coalesce(n, 0) > maxn then maxn := n; end if;
        sym := null;
      end if;
    end if;
    i := i + 1;
  end loop;
  if maxn = 0 and counts <> '{}' then maxn := 1; end if;

  if vcode is null and array_length(per.subcentre_ids, 1) = 1 and (select count(*) from ref.village where subcentre_id = per.subcentre_ids[1]) = 1 then
    select code into vcode from ref.village where subcentre_id = per.subcentre_ids[1];
  end if;
  select * into v from ref.village where code = vcode;
  if counts = '{}' or v.id is null or maxn > 50 then
    perform surv._msg(p_persona, 'out', 'DSOPS: message not understood. Send symptoms, number of cases and village code, e.g. FEVER 3 RASH 2 V117. Send HELP for codes.', null, null, false);
    return jsonb_build_object('ok', false);
  end if;
  if per.role in ('asha','anm') and not (v.subcentre_id = any(per.subcentre_ids)) then
    perform surv._msg(p_persona, 'out', format('DSOPS: village V%s (%s) is outside your area. Please check the code.', v.code, v.name), null, null, false);
    return jsonb_build_object('ok', false);
  end if;

  for k in 1..maxn loop
    s := array(select key from jsonb_each_text(counts) where value::int = -1 or value::int >= k);
    r := surv._add_report(v.id, null, null, null, s, null, 'sms', p_persona);
    refs := refs || r.ref_no;
    if r.incident_id is not null then incs := incs || (select code from surv.incident where id = r.incident_id); end if;
  end loop;
  perform surv._msg(p_persona, 'out', format('DSOPS: received %s case%s at %s (V%s): %s. Ref %s. Thank you.',
    maxn, case when maxn > 1 then 's' else '' end, v.name, v.code,
    (select string_agg(lower(name_en), ', ' order by sort) from ref.symptom where id in (select key from jsonb_each_text(counts))),
    array_to_string(refs, ', ')));
  return jsonb_build_object('ok', true, 'reports', to_jsonb(refs), 'incidents', to_jsonb(incs));
end $$;

create or replace function surv.sms_in(p_text text, p_as text default null) returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_role text; v_from text;
begin
  v_role := surv._need('{asha,anm,rrt,dso,dho,admin}');
  v_from := surv.my_persona();
  -- the command-centre simulator may send as a field worker
  if p_as is not null and v_role in ('dso','dho','admin') then v_from := p_as; end if;
  perform surv._log('sms_in', v_from, jsonb_build_object('text', p_text));
  return surv._sms_in(v_from, p_text);
end $$;

-- ───────────── Incidents ─────────────
create or replace function surv.incident_action(p_id bigint, p_action text, p jsonb default '{}') returns jsonb
language plpgsql security definer set search_path = '' as $$
declare v_role text; inc surv.incident; c ref.condition; me text; days_since numeric; req int; v_task jsonb;
begin
  v_role := surv._need('{dso,dho,admin,state}');
  me := surv.my_persona();
  select * into inc from surv.incident where id = p_id for update;
  if inc.id is null then raise exception 'Incident not found'; end if;
  if p_action = 'acknowledge' then
    update surv.incident set status = 'acknowledged', acknowledged_at = surv.now(), owner_persona = me where id = p_id and status = 'raised';
    perform surv._event(p_id, 'status', 'Acknowledged by ' || (select name from ref.persona where id = me));
    update surv.escalation set status = 'resolved' where incident_id = p_id and rule = 'ack' and status = 'open';
  elsif p_action = 'investigate' then
    update surv.incident set status = 'investigating', acknowledged_at = coalesce(acknowledged_at, surv.now()), owner_persona = coalesce(owner_persona, me) where id = p_id;
    perform surv._event(p_id, 'status', 'Investigation started');
    update surv.escalation set status = 'resolved' where incident_id = p_id and rule = 'ack' and status = 'open';
    if coalesce((p->>'with_task')::boolean, true) then
      v_task := surv.task_create(jsonb_build_object('incident_id', p_id, 'type_id', 'field_visit', 'assignee', 'rrt-khunti',
        'village_id', inc.village_ids[1], 'priority', 'high'));
    end if;
  elsif p_action = 'declare' then
    select * into c from ref.condition where id = p->>'condition_id';
    if c.id is null then raise exception 'Choose the suspected condition'; end if;
    update surv.incident set status = 'declared', level = 'outbreak', condition_id = c.id, declared_at = surv.now(),
      acknowledged_at = coalesce(acknowledged_at, surv.now()) where id = p_id;
    perform surv._event(p_id, 'status', format('Outbreak declared: %s (%s)', c.name, c.icd));
    perform surv._msg(surv._role_persona('dho'), 'out', format('DSOPS %s: outbreak of %s (%s) declared in %s block. %s cases so far.',
      inc.code, c.name, c.icd, (select name from ref.block where id = inc.block_id), inc.cases), p_id);
    perform surv._msg('dc-khunti', 'out', format('DSOPS %s: %s outbreak declared in %s block, %s cases. Response under way.',
      inc.code, c.name, (select name from ref.block where id = inc.block_id), inc.cases), p_id);
    update surv.escalation set status = 'resolved' where incident_id = p_id and rule = 'ack' and status = 'open';
  elsif p_action = 'dismiss' then
    if coalesce(p->>'reason', '') = '' then raise exception 'Give a reason for dismissing the alert'; end if;
    update surv.incident set status = 'dismissed', dismiss_reason = p->>'reason', closed_at = surv.now() where id = p_id;
    perform surv._event(p_id, 'status', 'Alert dismissed: ' || (p->>'reason'));
    update surv.escalation set status = 'resolved' where incident_id = p_id and status = 'open';
  elsif p_action = 'response' then
    update surv.incident set status = 'response' where id = p_id;
    perform surv._event(p_id, 'status', 'Response started');
  elsif p_action = 'monitor' then
    update surv.incident set status = 'monitoring' where id = p_id;
    perform surv._event(p_id, 'status', 'Moved to monitoring: daily counts tracked until closure');
  elsif p_action = 'close' then
    select * into c from ref.condition where id = inc.condition_id;
    req := coalesce(c.closure_days, 14);
    days_since := extract(epoch from (surv.now() - inc.last_case_at)) / 86400;
    if days_since < req and coalesce(p->>'override', '') = '' then
      raise exception 'Closure needs % days without new cases (now %). Give a reason to close early.', req, round(days_since, 1);
    end if;
    update surv.incident set status = 'closed', closed_at = surv.now(), close_note = coalesce(p->>'note', p->>'override') where id = p_id;
    perform surv._event(p_id, 'status', case when days_since < req then 'Closed early: ' || (p->>'override')
      else format('Closed: no new cases for %s days', floor(days_since)) end);
    update surv.escalation set status = 'resolved' where incident_id = p_id and status = 'open';
    perform surv._msg(surv._role_persona('dho'), 'out', format('DSOPS %s closed. Closure report is ready in the command centre.', inc.code), p_id);
  else
    raise exception 'Unknown action %', p_action;
  end if;
  perform surv._log('incident_' || p_action, inc.code, p);
  return (select to_jsonb(i) from surv.incident i where id = p_id);
end $$;

-- ───────────── Tasks ─────────────
create or replace function surv.task_create(p jsonb) returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_role text; tt ref.task_type; v_id bigint; v_code text; t surv.task; inc surv.incident; v_title text; v_vill text; v_hours int;
  v_req jsonb; v_fac text;
begin
  v_role := surv._need('{dso,dho,admin,state}');
  select * into tt from ref.task_type where id = coalesce(p->>'type_id', 'other');
  if tt.id is null then raise exception 'Unknown task type'; end if;
  if p->>'incident_id' is not null then select * into inc from surv.incident where id = (p->>'incident_id')::bigint; end if;
  v_vill := coalesce(nullif(p->>'village_id', ''), inc.village_ids[1]);
  v_title := coalesce(nullif(p->>'title', ''), tt.name || coalesce(' at ' || (select name from ref.village where id = v_vill), ''));
  v_hours := coalesce(nullif(p->>'hours', '')::int, tt.hours);
  insert into surv.task(incident_id, type_id, title, assignee, priority, deadline, checklist, block_id, village_id, created_by, created_at, note, source)
  values (inc.id, tt.id, v_title, coalesce(nullif(p->>'assignee', ''), 'rrt-khunti'), coalesce(nullif(p->>'priority', ''), 'normal'),
    surv.now() + make_interval(hours => v_hours),
    (select coalesce(jsonb_agg(jsonb_build_object('text', x, 'done', false)), '[]') from unnest(tt.checklist) x),
    coalesce(nullif(p->>'block_id', ''), inc.block_id, (select block_id from ref.village where id = v_vill)), v_vill,
    surv.my_persona(), surv.now(), nullif(p->>'note', ''), coalesce(nullif(p->>'source', ''), case when inc.id is null then 'plan' else 'incident' end))
  returning id into v_id;
  v_code := 'T-' || lpad(v_id::text, 3, '0');
  update surv.task set code = v_code where id = v_id returning * into t;
  if inc.id is not null then
    perform surv._event(inc.id, 'task', format('%s assigned to %s: %s (due %s)', v_code, (select name from ref.persona where id = t.assignee), t.title, surv.fmt(t.deadline)));
    if inc.status in ('declared') then update surv.incident set status = 'response' where id = inc.id; perform surv._event(inc.id, 'status', 'Response started'); end if;
  end if;
  perform surv._msg(t.assignee, 'out', format('DSOPS TASK %s: %s. Due %s. Reply DONE %s when finished.', v_code, t.title, surv.fmt(t.deadline), replace(v_code, '-', '')), inc.id, v_id);
  -- supplies the task type needs
  if coalesce((p->>'with_supplies')::boolean, true) and jsonb_array_length(tt.supplies) > 0 then
    v_fac := coalesce((select id from ref.facility where block_id = t.block_id and kind = 'CHC' limit 1), 'DH-KHU');
    v_req := surv._requisition(v_id, inc.id, v_fac, 'STORE-KHU', tt.supplies, 'request', surv.my_persona());
  end if;
  perform surv._log('task_create', v_code, p);
  return to_jsonb(t);
end $$;

create or replace function surv.task_update(p_id bigint, p_action text, p jsonb default '{}') returns jsonb
language plpgsql security definer set search_path = '' as $$
declare v_role text; t surv.task; me text; i int; cl jsonb;
begin
  v_role := surv._need('{asha,anm,rrt,mo,lab,store,dso,dho,admin,state}');
  me := surv.my_persona();
  select * into t from surv.task where id = p_id for update;
  if t.id is null then raise exception 'Task not found'; end if;
  if v_role not in ('dso','dho','admin','state') and t.assignee <> me then raise exception 'This task is assigned to someone else'; end if;
  if p_action = 'start' then
    update surv.task set status = 'in_progress' where id = p_id;
  elsif p_action = 'check' then
    i := (p->>'index')::int;
    cl := t.checklist;
    cl := jsonb_set(cl, array[i::text, 'done'], to_jsonb(not coalesce((cl->i->>'done')::boolean, false)));
    update surv.task set checklist = cl, status = case when status = 'open' then 'in_progress' else status end where id = p_id;
  elsif p_action = 'block' then
    update surv.task set status = 'blocked', note = p->>'note' where id = p_id;
    perform surv._msg((select supervisor_id from ref.persona where id = t.assignee), 'out', format('DSOPS: %s is blocked: %s', t.code, coalesce(p->>'note', 'no reason given')), t.incident_id, t.id);
  elsif p_action = 'done' then
    update surv.task set status = 'done', done_at = surv.now(), proof = p - 'note', note = coalesce(p->>'note', note) where id = p_id;
    perform surv._msg((select supervisor_id from ref.persona where id = t.assignee), 'out', format('DSOPS: %s done (%s). Please verify.', t.code, t.title), t.incident_id, t.id);
  elsif p_action = 'verify' then
    if v_role not in ('dso','dho','admin','state') then raise exception 'Only a supervisor can verify'; end if;
    update surv.task set status = 'verified', verified_at = surv.now() where id = p_id;
    update surv.escalation set status = 'resolved' where task_id = p_id and status = 'open';
  elsif p_action = 'reassign' then
    if v_role not in ('dso','dho','admin','state') then raise exception 'Only a supervisor can reassign'; end if;
    update surv.task set assignee = p->>'assignee', escalation = 0, deadline = greatest(deadline, surv.now() + interval '12 hours') where id = p_id;
    perform surv._msg(p->>'assignee', 'out', format('DSOPS TASK %s reassigned to you: %s. Due %s.', t.code, t.title,
      surv.fmt(greatest(t.deadline, surv.now() + interval '12 hours'))), t.incident_id, t.id);
  else
    raise exception 'Unknown action %', p_action;
  end if;
  if t.incident_id is not null and p_action in ('done','verify','block','reassign') then
    perform surv._event(t.incident_id, 'task', format('%s %s: %s', t.code,
      case p_action when 'done' then 'done' when 'verify' then 'verified' when 'block' then 'blocked' else 'reassigned' end, t.title));
  end if;
  perform surv._log('task_' || p_action, t.code, p);
  return (select to_jsonb(x) from surv.task x where id = p_id);
end $$;

-- ───────────── Comments and instructions ─────────────
create or replace function surv.comment_add(p jsonb) returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_role text; c surv.comment; m text; code text; me text;
begin
  v_role := surv._need('{dso,dho,state,exec,store,admin,rrt,mo}');
  me := surv.my_persona();
  if coalesce(p->>'text', '') = '' then raise exception 'Write a comment'; end if;
  insert into surv.comment(at, incident_id, task_id, author, text, mentions, needs_action)
  values (surv.now(), nullif(p->>'incident_id', '')::bigint, nullif(p->>'task_id', '')::bigint, me, p->>'text',
    coalesce(array(select jsonb_array_elements_text(p->'mentions')), '{}'), coalesce((p->>'needs_action')::boolean, false))
  returning * into c;
  code := coalesce((select i.code from surv.incident i where i.id = c.incident_id), (select t.code from surv.task t where t.id = c.task_id), '');
  if c.incident_id is not null then
    perform surv._event(c.incident_id, case when c.needs_action then 'instruction' else 'comment' end,
      format('%s%s: %s', (select name from ref.persona where id = me), case when c.needs_action then ' (needs action)' else '' end, c.text));
  end if;
  foreach m in array c.mentions loop
    perform surv._msg(m, 'out', format('DSOPS %s: %s %s: %s', code, (select name from ref.persona where id = me),
      case when c.needs_action then 'asks you to act' else 'mentioned you' end, c.text), c.incident_id, c.task_id);
  end loop;
  perform surv._log('comment', code, p);
  return to_jsonb(c);
end $$;

create or replace function surv.comment_action(p_id bigint, p_action text, p jsonb default '{}') returns jsonb
language plpgsql security definer set search_path = '' as $$
declare c surv.comment; t jsonb;
begin
  perform surv._need('{dso,dho,admin,state,exec}');
  select * into c from surv.comment where id = p_id;
  if p_action = 'resolve' then
    update surv.comment set resolved = true, resolved_at = surv.now() where id = p_id;
    if c.incident_id is not null then perform surv._event(c.incident_id, 'comment', 'Instruction answered: ' || left(c.text, 80)); end if;
  elsif p_action = 'to_task' then
    t := surv.task_create(jsonb_build_object('incident_id', c.incident_id, 'type_id', 'other', 'title', left(c.text, 120),
      'assignee', coalesce(p->>'assignee', 'rrt-khunti'), 'priority', 'high', 'hours', coalesce(p->>'hours', '24')));
    update surv.comment set resolved = true, resolved_at = surv.now(), task_from = (t->>'id')::bigint where id = p_id;
    return t;
  end if;
  perform surv._log('comment_' || p_action, p_id::text, p);
  return (select to_jsonb(x) from surv.comment x where id = p_id);
end $$;

-- ───────────── Supplies ─────────────
create or replace function surv._requisition(p_task bigint, p_incident bigint, p_to text, p_from text, p_items jsonb, p_kind text, p_by text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_id bigint; q surv.requisition;
begin
  insert into surv.requisition(at, task_id, incident_id, to_facility, from_facility, items, kind, requested_by)
  values (surv.now(), p_task, p_incident, p_to, p_from, p_items, p_kind, p_by) returning id into v_id;
  update surv.requisition set code = 'REQ-' || lpad(v_id::text, 3, '0') where id = v_id returning * into q;
  if p_incident is not null then
    perform surv._event(p_incident, 'supplies', format('%s: %s requested for %s from %s', q.code,
      (select string_agg(i.name || ' × ' || (x->>'qty'), ', ') from jsonb_array_elements(p_items) x join ref.item i on i.id = x->>'item'),
      (select name from ref.facility where id = p_to), (select name from ref.facility where id = p_from)));
  end if;
  perform surv._msg(surv._role_persona('dho'), 'out', format('DSOPS %s: supplies requested for %s. Approve in the command centre.', q.code,
    (select name from ref.facility where id = p_to)), p_incident, p_task);
  return to_jsonb(q);
end $$;

create or replace function surv.requisition_create(p jsonb) returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_role text; q jsonb;
begin
  v_role := surv._need('{rrt,mo,lab,dso,dho,store,admin}');
  q := surv._requisition(nullif(p->>'task_id', '')::bigint, nullif(p->>'incident_id', '')::bigint, p->>'to_facility',
    coalesce(nullif(p->>'from_facility', ''), 'STORE-KHU'), p->'items', coalesce(nullif(p->>'kind', ''), 'request'), surv.my_persona());
  perform surv._log('requisition', q->>'code', p);
  return q;
end $$;

create or replace function surv.requisition_action(p_id bigint, p_action text, p jsonb default '{}') returns jsonb
language plpgsql security definer set search_path = '' as $$
declare v_role text; q surv.requisition; x jsonb; have int; assignee text; me text;
begin
  v_role := surv._need('{rrt,mo,lab,dso,dho,store,admin}');
  me := surv.my_persona();
  select * into q from surv.requisition where id = p_id for update;
  if q.id is null then raise exception 'Request not found'; end if;
  if q.task_id is not null then select t.assignee into assignee from surv.task t where t.id = q.task_id; end if;
  if p_action = 'approve' then
    if v_role not in ('dho','admin') then raise exception 'Only the district health officer approves supplies'; end if;
    update surv.requisition set status = 'approved', approved_by = me, approved_at = surv.now() where id = p_id and status = 'requested';
    perform surv._msg(coalesce((select id from ref.persona where facility_id = q.from_facility and role = 'store' limit 1), surv._role_persona('store')), 'out',
      format('DSOPS %s approved: issue to %s.', q.code, (select name from ref.facility where id = q.to_facility)), q.incident_id, q.task_id);
  elsif p_action = 'issue' then
    if v_role not in ('store','dho','admin') then raise exception 'Only the store or the district health officer issues supplies'; end if;
    if q.status not in ('approved') then raise exception 'Approve the request first'; end if;
    for x in select * from jsonb_array_elements(q.items) loop
      select qty into have from surv.stock where facility_id = q.from_facility and item_id = x->>'item' for update;
      if coalesce(have, 0) < (x->>'qty')::int then
        raise exception 'Not enough % at % (% available)', (select name from ref.item where id = x->>'item'), (select name from ref.facility where id = q.from_facility), coalesce(have, 0);
      end if;
      update surv.stock set qty = qty - (x->>'qty')::int where facility_id = q.from_facility and item_id = x->>'item';
      insert into surv.stock_move(at, item_id, from_facility, to_facility, qty, kind, requisition_id, by_persona)
        values (surv.now(), x->>'item', q.from_facility, q.to_facility, (x->>'qty')::int, 'issue', q.id, me);
    end loop;
    update surv.requisition set status = 'issued', issued_at = surv.now() where id = p_id;
    perform surv._msg(coalesce(assignee, (select id from ref.persona where facility_id = q.to_facility limit 1)), 'out',
      format('DSOPS %s: supplies issued to %s. Confirm receipt in the app.', q.code, (select name from ref.facility where id = q.to_facility)), q.incident_id, q.task_id);
  elsif p_action = 'receive' then
    if q.status <> 'issued' then raise exception 'Supplies have not been issued yet'; end if;
    for x in select * from jsonb_array_elements(q.items) loop
      insert into surv.stock(facility_id, item_id, qty, min_qty, daily_use) values (q.to_facility, x->>'item', (x->>'qty')::int, 0, 0)
      on conflict (facility_id, item_id) do update set qty = surv.stock.qty + excluded.qty;
      insert into surv.stock_move(at, item_id, from_facility, to_facility, qty, kind, requisition_id, by_persona)
        values (surv.now(), x->>'item', q.from_facility, q.to_facility, (x->>'qty')::int, 'receipt', q.id, me);
    end loop;
    update surv.requisition set status = 'received', received_at = surv.now() where id = p_id;
    update surv.escalation e set status = 'resolved' where e.rule = 'stock' and e.status = 'open' and e.facility_id = q.to_facility
      and exists (select 1 from surv.stock s where s.facility_id = e.facility_id and s.item_id = e.item_id and s.qty >= s.min_qty);
  elsif p_action = 'reject' then
    if v_role not in ('dho','admin') then raise exception 'Only the district health officer rejects requests'; end if;
    update surv.requisition set status = 'rejected', note = p->>'note' where id = p_id;
  else
    raise exception 'Unknown action %', p_action;
  end if;
  if q.incident_id is not null then
    perform surv._event(q.incident_id, 'supplies', format('%s %s', q.code,
      case p_action when 'approve' then 'approved' when 'issue' then 'issued' when 'receive' then 'received' else 'rejected' end));
  end if;
  perform surv._log('requisition_' || p_action, q.code, p);
  return (select to_jsonb(r) from surv.requisition r where id = p_id);
end $$;

-- The nearest facility that can spare an item without dropping below its own minimum
create or replace function surv.suggest_transfer(p_facility text, p_item text, p_need int) returns jsonb
language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('facility_id', f.id, 'name', f.name, 'spare', s.qty - s.min_qty,
    'km', round((111 * sqrt(power(f.lat - t.lat, 2) + power((f.lon - t.lon) * cos(radians(t.lat)), 2)))::numeric, 1))
  from surv.stock s join ref.facility f on f.id = s.facility_id, ref.facility t
  where t.id = p_facility and s.item_id = p_item and f.id <> p_facility and f.kind <> 'STORE' and s.qty - s.min_qty >= p_need
  order by power(f.lat - t.lat, 2) + power(f.lon - t.lon, 2) limit 1
$$;

-- ───────────── Facility: diagnoses and lab results (they use stock) ─────────────
create or replace function surv.diagnosis_add(p jsonb) returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_role text; d surv.diagnosis; c ref.condition; r surv.report; fac text; me text; inc surv.incident; used text := '';
begin
  v_role := surv._need('{mo,lab,admin}');
  me := surv.my_persona();
  fac := coalesce((select facility_id from ref.persona where id = me), 'DH-KHU');
  select * into c from ref.condition where id = p->>'condition_id';
  select * into r from surv.report where id = nullif(p->>'report_id', '')::bigint;
  insert into surv.diagnosis(at, report_id, person_id, facility_id, kind, condition_id, icd, test, by_persona)
  values (surv.now(), r.id, r.person_id, fac, p->>'kind', c.id, c.icd, nullif(p->>'test', ''), me) returning * into d;
  -- a rapid test uses one kit; a presumptive diagnosis starts treatment from the facility's stock
  if coalesce((p->>'test_used')::boolean, false) and c.test_item is not null then
    update surv.stock set qty = greatest(qty - 1, 0) where facility_id = fac and item_id = c.test_item;
    insert into surv.stock_move(at, item_id, from_facility, qty, kind, by_persona, note) values (surv.now(), c.test_item, fac, 1, 'use', me, d.kind || ' ' || c.name);
    used := used || ' 1 from stock (' || (select name from ref.item where id = c.test_item) || ')';
  end if;
  if d.kind in ('presumptive','confirmed') and c.treat_item is not null and coalesce((p->>'treat')::boolean, true) then
    update surv.stock set qty = greatest(qty - c.treat_qty, 0) where facility_id = fac and item_id = c.treat_item;
    insert into surv.stock_move(at, item_id, from_facility, qty, kind, by_persona, note) values (surv.now(), c.treat_item, fac, c.treat_qty, 'use', me, 'treatment ' || c.name);
  end if;
  if r.incident_id is not null then
    select * into inc from surv.incident where id = r.incident_id;
    perform surv._event(inc.id, 'diagnosis', format('%s for %s: %s (%s)%s', initcap(replace(d.kind, '_', ' ')), r.ref_no, c.name, c.icd,
      case when used <> '' then ', used' || used else '' end));
    if d.kind = 'confirmed' then
      perform surv._msg(coalesce(inc.owner_persona, surv._role_persona('dso')), 'out', format('DSOPS %s: lab confirms %s (%s) for case %s.', inc.code, c.name, c.icd, r.ref_no), inc.id);
    end if;
  end if;
  perform surv._log('diagnosis', coalesce(r.ref_no, ''), p);
  return to_jsonb(d);
end $$;

-- ───────────── Escalation rules (run by tick) ─────────────
create or replace function surv._escalate(p_rule text, p_level int, p_to text, p_text text, p_incident bigint, p_task bigint, p_fac text, p_item text)
returns void language plpgsql security definer set search_path = '' as $$
begin
  insert into surv.escalation(at, rule, level, incident_id, task_id, facility_id, item_id, to_persona, text)
  values (surv.now(), p_rule, p_level, p_incident, p_task, p_fac, p_item, p_to, p_text);
  if p_incident is not null then
    insert into surv.incident_event(incident_id, at, kind, text) values (p_incident, surv.now(), 'escalation',
      format('Escalated to %s: %s', (select name || ', ' || split_part(title, ',', 1) from ref.persona where id = p_to), p_text));
  end if;
  perform surv._msg(p_to, 'out', 'DSOPS ESCALATION: ' || p_text, p_incident, p_task);
end $$;

create or replace function surv._run_escalations() returns int language plpgsql security definer set search_path = '' as $$
declare n int := 0; x record; ack int; grace int; sb int; scases int; ssh int; nb int;
begin
  ack := (select value::text::int from ref.setting where key = 'ack_minutes');
  grace := (select value::text::int from ref.setting where key = 'task_grace_minutes');
  sb := (select value::text::int from ref.setting where key = 'spread_blocks');
  scases := (select value::text::int from ref.setting where key = 'spread_cases');
  ssh := (select value::text::int from ref.setting where key = 'stock_state_hours');

  -- Alert not acknowledged in time → district health officer
  for x in select * from surv.incident where status = 'raised' and escalation = 0 and raised_at < surv.now() - make_interval(mins => ack) loop
    update surv.incident set escalation = 1 where id = x.id;
    perform surv._escalate('ack', 1, surv._role_persona('dho'), format('%s not acknowledged within %s hours: %s', x.code, ack / 60, x.reason), x.id, null, null, null);
    n := n + 1;
  end loop;
  -- Task overdue → supervisor; still overdue after the grace period → district health officer
  for x in select t.*, p.supervisor_id from surv.task t join ref.persona p on p.id = t.assignee
           where t.status in ('open','in_progress','blocked') and t.deadline < surv.now() and t.escalation < 2 loop
    if x.escalation = 0 then
      update surv.task set escalation = 1 where id = x.id;
      perform surv._escalate('task_overdue', 1, coalesce(x.supervisor_id, surv._role_persona('dso')),
        format('%s overdue: %s (assigned to %s, due %s)', x.code, x.title, (select name from ref.persona where id = x.assignee), surv.fmt(x.deadline)), x.incident_id, x.id, null, null);
      n := n + 1;
    elsif x.deadline < surv.now() - make_interval(mins => grace) and coalesce(x.supervisor_id, '') <> surv._role_persona('dho') then
      update surv.task set escalation = 2 where id = x.id;
      perform surv._escalate('task_overdue', 2, surv._role_persona('dho'),
        format('%s still overdue %s minutes after its deadline: %s', x.code, grace, x.title), x.incident_id, x.id, null, null);
      n := n + 1;
    end if;
  end loop;
  -- Outbreak spreading → state surveillance officer
  for x in select * from surv.incident where status in ('declared','response','monitoring') and escalation < 2 loop
    select count(distinct block_id) into nb from surv.incident where syndrome_id = x.syndrome_id and status not in ('closed','dismissed');
    if nb >= sb or x.cases >= scases then
      update surv.incident set escalation = 2 where id = x.id;
      perform surv._escalate('spread', 2, surv._role_persona('state'), format('%s has %s cases%s; state support may be needed', x.code, x.cases,
        case when nb >= sb then format(' and has spread to %s blocks', nb) else '' end), x.id, null, null, null);
      perform surv._msg('md-nhm', 'out', format('DSOPS %s escalated to state: %s cases in Khunti district.', x.code, x.cases), x.id);
      n := n + 1;
    end if;
  end loop;
  -- Stock below its minimum where an incident is open → district store; still open after some hours → state
  for x in select s.*, f.name fname, f.block_id fblock, i.name iname from surv.stock s join ref.facility f on f.id = s.facility_id join ref.item i on i.id = s.item_id
           where s.qty < s.min_qty and f.kind <> 'STORE'
             and exists (select 1 from surv.incident inc where inc.status not in ('closed','dismissed') and (inc.block_id = f.block_id or f.kind in ('DH','LAB')))
             and not exists (select 1 from surv.escalation e where e.rule = 'stock' and e.facility_id = s.facility_id and e.item_id = s.item_id and e.status = 'open') loop
    perform surv._escalate('stock', 1, surv._role_persona('store'), format('%s at %s below minimum: %s left, minimum %s', x.iname, x.fname, x.qty, x.min_qty),
      (select id from surv.incident inc where inc.status not in ('closed','dismissed') and (inc.block_id = x.fblock) order by id desc limit 1), null, x.facility_id, x.item_id);
    n := n + 1;
  end loop;
  for x in select e.* from surv.escalation e where e.rule = 'stock' and e.status = 'open' and e.level = 1 and e.at < surv.now() - make_interval(hours => ssh)
           and not exists (select 1 from surv.escalation e2 where e2.rule = 'stock' and e2.level = 2 and e2.facility_id = e.facility_id and e2.item_id = e.item_id and e2.status = 'open') loop
    perform surv._escalate('stock', 2, surv._role_persona('state'), format('Shortage unresolved for %s hours: %s', ssh, x.text), x.incident_id, null, x.facility_id, x.item_id);
    n := n + 1;
  end loop;
  -- shortages that have been fixed close themselves
  update surv.escalation e set status = 'resolved' where e.rule = 'stock' and e.status = 'open'
    and exists (select 1 from surv.stock s where s.facility_id = e.facility_id and s.item_id = e.item_id and s.qty >= s.min_qty);
  return n;
end $$;

create or replace function surv.escalation_action(p_id bigint, p_action text, p jsonb default '{}') returns jsonb
language plpgsql security definer set search_path = '' as $$
declare e surv.escalation;
begin
  perform surv._need('{dso,dho,state,store,admin}');
  select * into e from surv.escalation where id = p_id;
  if p_action = 'step_down' then
    if coalesce(p->>'reason', '') = '' then raise exception 'Give a reason to step down an escalation'; end if;
    update surv.escalation set status = 'stepped_down', reason = p->>'reason' where id = p_id;
    if e.incident_id is not null then perform surv._event(e.incident_id, 'escalation', 'Escalation stepped down: ' || (p->>'reason')); end if;
  elsif p_action = 'resolve' then
    update surv.escalation set status = 'resolved' where id = p_id;
  end if;
  perform surv._log('escalation_' || p_action, p_id::text, p);
  return (select to_jsonb(x) from surv.escalation x where id = p_id);
end $$;
