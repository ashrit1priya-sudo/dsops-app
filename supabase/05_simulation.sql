-- Synthetic data, background activity, demo scripts, the demo clock and reset.

create or replace function surv._poisson(lam numeric) returns int language plpgsql volatile set search_path = '' as $$
declare l float8; k int := 0; p float8 := 1;
begin
  if lam <= 0 then return 0; end if;
  if lam > 30 then return greatest(0, round(lam + sqrt(lam) * sqrt(-2 * ln(greatest(random(), 1e-9))) * cos(2 * pi() * random()))::int); end if;
  l := exp(-lam);
  loop
    k := k + 1; p := p * random();
    exit when p <= l;
  end loop;
  return k - 1;
end $$;

create or replace function surv._template(p_syn text) returns text[] language sql volatile set search_path = '' as $$
  select (case p_syn
    when 'FE' then array['{fever}','{fever,headache}','{fever}']
    when 'FR' then array['{fever,rash}','{fever,joint,headache}','{fever,rash,joint}','{fever,bleeding}']
    when 'AD' then array['{diarrhoea}','{diarrhoea,vomit}','{diarrhoea,vomit}']
    when 'BD' then array['{blood_stool,fever}','{blood_stool}']
    when 'JA' then array['{jaundice}','{jaundice,vomit}','{jaundice,fever}']
    when 'ILI' then array['{fever,cough}','{fever,cough,headache}']
    when 'SARI' then array['{fever,cough,breath}']
    else array['{fever}'] end)[1 + floor(random() * (case p_syn when 'FR' then 4 when 'FE' then 3 when 'AD' then 3 when 'JA' then 3 when 'BD' then 2 when 'ILI' then 2 else 1 end))::int]::text[]
$$;

-- Weekly rainfall: monsoon from mid-June to September; this year's late monsoon runs above normal
create or replace function surv._rain_normal(d date) returns numeric language sql immutable as $$
  select round((4 + 92 * exp(-power((extract(doy from d) - 205) / 38.0, 2)))::numeric, 1)
$$;

create or replace function surv._seed_people() returns int language plpgsql security definer set search_path = '' as $$
declare n int;
begin
  perform setseed(0.2026);
  delete from surv.person where uid like 'S-%';
  insert into surv.person(uid, village_id, household, name, sex, age, health_id, health_id_type, consent_id)
  select 'S-' || lpad(row_number() over (order by x.code, x.g)::text, 5, '0'), x.vid, 1 + (x.g - 1) / 5,
    case when x.sx = 'F' then (array['Sunita','Anita','Basanti','Phulmani','Sushila','Kiran','Manju','Rita','Sarita','Pushpa','Mary','Agnes','Sabina','Lalita','Jyoti','Sangita','Kalawati','Budhni','Somari','Mangri','Sukhmani','Pinky','Priya','Asha','Seema'])[1 + floor(random() * 25)::int]
         else (array['Ramesh','Suresh','Birsa','Somra','Mangra','Budhu','Sukra','Etwa','Bandhan','John','Paul','Prakash','Anil','Manoj','Raju','Vijay','Sanjay','Amit','Rohit','Ajay','Bijay','Lakhan','Dukhan','Karma','Jitu'])[1 + floor(random() * 25)::int] end
      || ' ' || (array['Munda','Oraon','Horo','Kandulna','Purti','Topno','Kongari','Lakra','Tirkey','Toppo','Barla','Bhengra','Guria','Hemrom','Mahto','Sahu','Lohra','Nag','Soy','Hassa'])[1 + floor(random() * 20)::int],
    x.sx, x.age,
    case when x.has_id then '00-' || lpad(floor(random() * 10000)::text, 4, '0') || '-' || lpad(floor(random() * 10000)::text, 4, '0') || '-' || lpad(floor(random() * 10000)::text, 4, '0') end,
    'ABHA', x.has_id
  from (
    select v.id vid, v.code, g,
      case when random() < 0.5 then 'F' else 'M' end sx,
      (case when r < 0.12 then floor(random() * 5) when r < 0.35 then 5 + floor(random() * 13) else 18 + floor(random() * 62) end)::int age,
      random() < 0.62 has_id
    from ref.village v cross join lateral generate_series(1, v.population) g cross join lateral (select random() + g * 0 r) rr
  ) x;
  get diagnostics n = row_count;
  return n;
end $$;

create or replace function surv._seed_history(p_end date) returns int language plpgsql security definer set search_path = '' as $$
declare b record; w date; d int; rf numeric; lam numeric; s text; r1 numeric; r2 numeric; r3 numeric; n2 numeric; pop numeric; n int := 0;
begin
  perform setseed(0.0820);
  delete from surv.weekly where true; delete from surv.rain where true;
  for b in select * from ref.block loop
    for w in select generate_series(p_end - 7 * 107, p_end - 7, interval '7 days')::date loop
      rf := case when w >= p_end - 7 * 6 then 1.45 else 0.45 + 1.1 * random() end;
      insert into surv.rain(block_id, week, mm, normal_mm) values (b.id, w, round(surv._rain_normal(w) * rf, 1), surv._rain_normal(w));
    end loop;
  end loop;
  for b in select * from ref.block loop
    pop := b.population / 1000.0;
    for w in select generate_series(p_end - 7 * 104, p_end - 7, interval '7 days')::date loop
      d := extract(doy from w);
      select mm into r1 from surv.rain where block_id = b.id and week = w - 7;
      select mm, normal_mm into r2, n2 from surv.rain where block_id = b.id and week = w - 14;
      select mm into r3 from surv.rain where block_id = b.id and week = w - 21;
      foreach s in array array['FE','FR','AD','BD','JA','ILI','SARI'] loop
        lam := pop * case s
          when 'FE' then 2.2 * (1 + 1.6 * r3 / 90)
          when 'FR' then 0.3 * (1 + 4.5 * exp(-power((d - 265) / 28.0, 2))) * (0.6 + 0.8 * r2 / greatest(n2, 5))
          when 'AD' then 1.4 * (1 + 1.0 * r1 / 90)
          when 'BD' then 0.25 * (1 + 0.5 * r1 / 90)
          when 'JA' then 0.12 * (1 + 1.5 * exp(-power((d - 225) / 35.0, 2)))
          when 'ILI' then 1.8 * (1 + 0.6 * exp(-power((d - 30) / 25.0, 2)) + 0.4 * exp(-power((d - 215) / 30.0, 2)))
          when 'SARI' then 0.08 * (1 + 0.6 * exp(-power((d - 30) / 25.0, 2)))
        end;
        insert into surv.weekly(block_id, syndrome_id, week, cases) values (b.id, s, w, surv._poisson(lam));
        n := n + 1;
      end loop;
    end loop;
  end loop;
  return n;
end $$;

create or replace function surv._seed_stock() returns void language plpgsql security definer set search_path = '' as $$
declare f record;
begin
  delete from surv.stock where true;
  for f in select * from ref.facility loop
    insert into surv.stock(facility_id, item_id, qty, min_qty, daily_use, expiry)
    select f.id, x.item, (x.q * m)::int, (x.mn * m)::int, x.u * m, (date '2027-03-31' + (x.e || ' days')::interval)::date
    from (values ('ors',400,150,6,90), ('zinc',120,40,2,200), ('pcm',300,100,5,300), ('act',60,20,1,120), ('cq',60,20,1,240),
                 ('doxy',40,15,0.5,180), ('rl',80,30,1,365), ('ns1',60,20,1,-150), ('mrdt',200,60,4,60), ('cholrdt',20,8,0.2,-120),
                 ('typhi',30,10,0.5,90), ('h2s',20,8,0.3,200), ('bleach',50,20,1,400), ('temephos',10,4,0.1,300), ('fogger',2,1,0,900), ('ppe',30,10,0.5,500))
         as x(item, q, mn, u, e),
         lateral (select case f.kind when 'STORE' then 5 when 'DH' then 2 when 'LAB' then 1 else 1 end m) mm
    where f.kind <> 'LAB' or x.item in ('ns1','mrdt','cholrdt','typhi','ppe');
  end loop;
  -- the dengue script's shortage: CHC Murhu starts just above its minimum of dengue tests
  update surv.stock set qty = 22 where facility_id = 'CHC-MUR' and item_id = 'ns1';
  update surv.stock set qty = 9 where facility_id = 'CHC-TOR' and item_id = 'cholrdt';
end $$;

-- Background reports at the usual rate for the season (recent weeks of history)
create or replace function surv._background(p_from timestamptz, p_to timestamptz, p_detect boolean, p_max int default 200)
returns int language plpgsql security definer set search_path = '' as $$
declare b record; s text; lam numeric; k int; i int; n int := 0; hrs numeric; v ref.village; per surv.person; t timestamptz; rows int;
  reporter text;
begin
  if p_to <= p_from then return 0; end if;
  if p_to - p_from > interval '15 days' then p_from := p_to - interval '15 days'; end if;
  hrs := extract(epoch from (p_to - p_from)) / 3600;
  for b in select * from ref.block loop
    foreach s in array array['FE','FR','AD','BD','JA','ILI'] loop
      select coalesce(avg(cases), 0) into lam from surv.weekly where block_id = b.id and syndrome_id = s
        and week >= surv.week_of(p_to) - 21 and week < surv.week_of(p_to);
      k := surv._poisson(lam * hrs / 168.0);
      for i in 1..k loop
        exit when n >= p_max;
        select * into v from ref.village where block_id = b.id order by random() * population desc limit 1;
        select count(*) into rows from surv.person where village_id = v.id;
        select * into per from surv.person where village_id = v.id offset floor(random() * greatest(rows, 1)) limit 1;
        t := p_from + (p_to - p_from) * random();
        select id into reporter from ref.persona where role = 'asha' and v.subcentre_id = any(subcentre_ids) limit 1;
        perform surv._add_report(v.id, per.id, per.age, per.sex, surv._template(s), (t at time zone 'Asia/Kolkata')::date - floor(random() * 3)::int,
          'background', reporter, null, null, false, false, t, p_detect);
        n := n + 1;
      end loop;
    end loop;
  end loop;
  return n;
end $$;

-- A facility diagnosis without a signed-in user (used by the demo scripts)
create or replace function surv._diagnose(p_report bigint, p_kind text, p_condition text, p_test_used boolean, p_facility text, p_persona text)
returns surv.diagnosis language plpgsql security definer set search_path = '' as $$
declare d surv.diagnosis; c ref.condition; r surv.report; inc surv.incident; used text := '';
begin
  select * into c from ref.condition where id = p_condition;
  select * into r from surv.report where id = p_report;
  insert into surv.diagnosis(at, report_id, person_id, facility_id, kind, condition_id, icd, test, by_persona)
  values (surv.now(), r.id, r.person_id, p_facility, p_kind, c.id, c.icd, case when p_test_used then c.test_item end, p_persona) returning * into d;
  if p_test_used and c.test_item is not null then
    update surv.stock set qty = greatest(qty - 1, 0) where facility_id = p_facility and item_id = c.test_item;
    insert into surv.stock_move(at, item_id, from_facility, qty, kind, by_persona, note) values (surv.now(), c.test_item, p_facility, 1, 'use', p_persona, p_kind || ' ' || c.name);
    used := ', used 1 from stock (' || (select name from ref.item where id = c.test_item) || ')';
  end if;
  if p_kind in ('presumptive','confirmed') and c.treat_item is not null then
    update surv.stock set qty = greatest(qty - c.treat_qty, 0) where facility_id = p_facility and item_id = c.treat_item;
    insert into surv.stock_move(at, item_id, from_facility, qty, kind, by_persona, note) values (surv.now(), c.treat_item, p_facility, c.treat_qty, 'use', p_persona, 'treatment ' || c.name);
  end if;
  if r.incident_id is not null then
    select * into inc from surv.incident where id = r.incident_id;
    insert into surv.incident_event(incident_id, at, kind, text, persona_id) values (inc.id, surv.now(), 'diagnosis',
      format('%s for %s at %s: %s (%s)%s', initcap(replace(p_kind, '_', ' ')), r.ref_no, (select name from ref.facility where id = p_facility), c.name, c.icd, used), p_persona);
    if p_kind = 'confirmed' then
      perform surv._msg(coalesce(inc.owner_persona, surv._role_persona('dso')), 'out', format('DSOPS %s: lab confirms %s (%s) for case %s.', inc.code, c.name, c.icd, r.ref_no), inc.id);
    end if;
  end if;
  return d;
end $$;

create or replace function surv.diagnosis_add(p jsonb) returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_role text; me text; fac text; d surv.diagnosis; r surv.report;
begin
  v_role := surv._need('{mo,lab,admin}');
  me := surv.my_persona();
  fac := coalesce((select facility_id from ref.persona where id = me), 'DH-KHU');
  if p->>'condition_id' is null then raise exception 'Choose a condition'; end if;
  d := surv._diagnose(nullif(p->>'report_id', '')::bigint, p->>'kind', p->>'condition_id', coalesce((p->>'test_used')::boolean, false), fac, me);
  select * into r from surv.report where id = d.report_id;
  perform surv._log('diagnosis', coalesce(r.ref_no, ''), p);
  return to_jsonb(d);
end $$;

-- ───────────── Demo scripts ─────────────
create or replace function surv._q(p_script text, p_sec int, p_kind text, p jsonb) returns void language sql security definer set search_path = '' as $$
  insert into surv.sim_queue(due_at, script, kind, payload) values (pg_catalog.now() + make_interval(secs => p_sec), p_script, p_kind, p)
$$;
create or replace function surv._v(p_name text) returns text language sql stable set search_path = '' as $$
  select id from ref.village where name = p_name limit 1
$$;

create or replace function surv.sim_start(p_script text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_role text; v_code text;
begin
  v_role := surv._need('{dso,dho,admin}');
  delete from surv.sim_queue where not done;
  if p_script = 'dengue' then
    perform surv._q('dengue', 0, 'report', jsonb_build_object('village', surv._v('Murhu'), 'symptoms', '{fever,rash}', 'reporter', 'sahiya-murhu'));
    perform surv._q('dengue', 10, 'report', jsonb_build_object('village', surv._v('Kitahatu'), 'symptoms', '{fever,joint,headache}', 'reporter', 'sahiya-murhu'));
    select code::text into v_code from ref.village where name = 'Saiko';
    perform surv._q('dengue', 20, 'sms', jsonb_build_object('persona', 'sahiya-saiko', 'text', 'FEVER 2 RASH 2 V' || v_code));
    perform surv._q('dengue', 30, 'report', jsonb_build_object('village', surv._v('Kumhang'), 'symptoms', '{fever,bleeding}', 'reporter', 'sahiya-saiko'));
    perform surv._q('dengue', 40, 'report', jsonb_build_object('village', surv._v('Gonra'), 'symptoms', '{fever,rash,joint}', 'reporter', 'anm-murhu'));
    perform surv._q('dengue', 50, 'report', jsonb_build_object('village', surv._v('Jiked'), 'symptoms', '{fever,rash,headache}', 'reporter', 'sahiya-murhu'));
    perform surv._q('dengue', 75, 'diag', jsonb_build_object('block', 'MUR', 'syndrome', 'FR', 'condition', 'dengue', 'kind', 'presumptive', 'facility', 'CHC-MUR', 'persona', 'mo-murhu'));
    perform surv._q('dengue', 95, 'report', jsonb_build_object('village', surv._v('Bichna'), 'symptoms', '{fever,bleeding,joint}', 'reporter', 'anm-murhu'));
    perform surv._q('dengue', 110, 'diag', jsonb_build_object('block', 'MUR', 'syndrome', 'FR', 'condition', 'dengue', 'kind', 'presumptive', 'facility', 'CHC-MUR', 'persona', 'mo-murhu'));
    perform surv._q('dengue', 130, 'report', jsonb_build_object('village', surv._v('Sarle'), 'symptoms', '{fever,rash}', 'reporter', 'sahiya-saiko'));
    perform surv._q('dengue', 145, 'diag', jsonb_build_object('block', 'MUR', 'syndrome', 'FR', 'condition', 'dengue', 'kind', 'presumptive', 'facility', 'CHC-MUR', 'persona', 'mo-murhu'));
    perform surv._q('dengue', 165, 'diag', jsonb_build_object('block', 'MUR', 'syndrome', 'FR', 'condition', 'dengue', 'kind', 'presumptive', 'facility', 'CHC-MUR', 'persona', 'mo-murhu'));
    perform surv._q('dengue', 185, 'diag', jsonb_build_object('block', 'MUR', 'syndrome', 'FR', 'condition', 'dengue', 'kind', 'confirmed', 'facility', 'LAB-KHU', 'persona', 'lab-khunti'));
  elsif p_script = 'cholera' then
    select code::text into v_code from ref.village where name = 'Tapkara';
    perform surv._q('cholera', 0, 'sms', jsonb_build_object('persona', 'sahiya-tapkara', 'text', 'DIARR 3 VOMIT 3 V' || v_code));
    perform surv._q('cholera', 20, 'report', jsonb_build_object('village', surv._v('Tapkara'), 'symptoms', '{diarrhoea,vomit}', 'reporter', 'sahiya-tapkara'));
    perform surv._q('cholera', 35, 'report', jsonb_build_object('village', surv._v('Tapkara'), 'symptoms', '{diarrhoea}', 'reporter', 'sahiya-tapkara'));
    perform surv._q('cholera', 50, 'report', jsonb_build_object('village', surv._v('Champabaha'), 'symptoms', '{diarrhoea,vomit}', 'reporter', 'sahiya-tapkara'));
    perform surv._q('cholera', 70, 'report', jsonb_build_object('village', surv._v('Tapkara'), 'symptoms', '{diarrhoea,vomit}', 'reporter', 'sahiya-tapkara'));
    perform surv._q('cholera', 85, 'diag', jsonb_build_object('block', 'TOR', 'syndrome', 'AD', 'condition', 'cholera', 'kind', 'presumptive', 'facility', 'CHC-TOR', 'persona', 'mo-torpa', 'test', true));
    perform surv._q('cholera', 100, 'report', jsonb_build_object('village', surv._v('Kocha'), 'symptoms', '{diarrhoea,vomit}', 'reporter', 'sahiya-tapkara'));
    perform surv._q('cholera', 115, 'diag', jsonb_build_object('block', 'TOR', 'syndrome', 'AD', 'condition', 'cholera', 'kind', 'presumptive', 'facility', 'CHC-TOR', 'persona', 'mo-torpa', 'test', true));
    perform surv._q('cholera', 140, 'diag', jsonb_build_object('block', 'TOR', 'syndrome', 'AD', 'condition', 'cholera', 'kind', 'confirmed', 'facility', 'LAB-KHU', 'persona', 'lab-khunti', 'test', true));
  elsif p_script = 'unknown' then
    perform surv._q('unknown', 0, 'report', jsonb_build_object('village', surv._v('Birbanki'), 'symptoms', '{fever,rash,jaundice,breath}'));
    perform surv._q('unknown', 25, 'report', jsonb_build_object('village', surv._v('Chuklu'), 'symptoms', '{fever,rash,jaundice}'));
    perform surv._q('unknown', 50, 'report', jsonb_build_object('village', surv._v('Baruhatu'), 'symptoms', '{fever,rash,jaundice,vomit}'));
    perform surv._q('unknown', 80, 'report', jsonb_build_object('village', surv._v('Ghaghra'), 'symptoms', '{rash,jaundice,breath}'));
  else
    raise exception 'Unknown script %', p_script;
  end if;
  update surv.state set script = p_script, script_started = pg_catalog.now() where id = 1;
  perform surv._log('sim_start', p_script);
  return jsonb_build_object('script', p_script, 'steps', (select count(*) from surv.sim_queue where not done));
end $$;

create or replace function surv.sim_stop() returns jsonb language plpgsql security definer set search_path = '' as $$
begin
  perform surv._need('{dso,dho,admin}');
  delete from surv.sim_queue where not done;
  update surv.state set script = null where id = 1;
  perform surv._log('sim_stop', null);
  return '{"stopped":true}';
end $$;

create or replace function surv.set_background(p_on boolean) returns jsonb language plpgsql security definer set search_path = '' as $$
begin
  perform surv._need('{dso,dho,admin}');
  update surv.state set background = p_on, last_bg = surv.now() where id = 1;
  perform surv._log('background', p_on::text);
  return jsonb_build_object('background', p_on);
end $$;

create or replace function surv.set_clock(p_speed numeric, p_date timestamptz default null) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare cur timestamptz;
begin
  perform surv._need('{dso,dho,admin}');
  if p_speed < 1 or p_speed > 1440 then raise exception 'Speed must be between 1 and 1440'; end if;
  cur := coalesce(p_date, surv.now());
  update surv.clock set demo_base = cur, real_base = pg_catalog.now(), speed = p_speed where id = 1;
  -- jumping the date forward fills the gap with usual background activity
  update surv.state set last_bg = least(coalesce(last_bg, cur), cur) where id = 1;
  perform surv._log('clock', null, jsonb_build_object('speed', p_speed, 'date', cur));
  return (select to_jsonb(c) from surv.clock c);
end $$;

create or replace function surv._reset() returns jsonb language plpgsql security definer set search_path = '' as $$
declare n int;
begin
  -- wait for any running tick to finish, and keep new ticks out, so the reset cannot deadlock with them
  perform pg_advisory_xact_lock(424242);
  truncate surv.sim_queue, surv.escalation, surv.comment, surv.message, surv.stock_move, surv.requisition, surv.diagnosis,
    surv.incident_event, surv.task, surv.report, surv.incident restart identity;
  delete from surv.person where uid not like 'S-%';
  update surv.clock set demo_base = '2026-08-20 10:00+05:30', real_base = pg_catalog.now(), speed = 1 where id = 1;
  perform surv._seed_stock();
  n := surv._background(surv.now() - interval '14 days', surv.now() - interval '5 minutes', false, 5000);
  update surv.state set background = true, last_bg = surv.now(), last_tick = null, script = null, script_started = pg_catalog.now() where id = 1;
  return jsonb_build_object('background_reports', n, 'demo_time', surv.now());
end $$;

create or replace function surv.reset_demo() returns jsonb language plpgsql security definer set search_path = '' as $$
declare r jsonb;
begin
  perform surv._need('{dso,dho,admin}');
  r := surv._reset();
  perform surv._log('reset', null, r);
  return r;
end $$;

-- ───────────── Tick: runs the scripts, background reports and escalation rules ─────────────
create or replace function surv.tick() returns jsonb language plpgsql security definer set search_path = '' as $$
declare st surv.state; per surv.person; q record; nq int := 0; nb int := 0; ne int := 0; now_d timestamptz; rid bigint; res jsonb;
begin
  perform surv._need('{asha,anm,rrt,mo,lab,dso,dho,store,exec,state,admin}');
  if not pg_try_advisory_xact_lock(424242) then return '{"skipped":true}'; end if;
  select * into st from surv.state where id = 1 for update;
  if st.last_tick is not null and st.last_tick > pg_catalog.now() - interval '2 seconds' then return '{"skipped":true}'; end if;
  now_d := surv.now();
  for q in select * from surv.sim_queue where not done and due_at <= pg_catalog.now() order by due_at, id loop
    update surv.sim_queue set done = true where id = q.id;
    if q.kind = 'report' then
      select * into per from surv.person where village_id = q.payload->>'village' order by random() limit 1;
      perform surv._add_report(q.payload->>'village', per.id, per.age, per.sex,
        case when jsonb_typeof(q.payload->'symptoms') = 'array' then array(select jsonb_array_elements_text(q.payload->'symptoms'))
             else (q.payload->>'symptoms')::text[] end, null, 'sim', q.payload->>'reporter');
    elsif q.kind = 'sms' then
      perform surv._sms_in(q.payload->>'persona', q.payload->>'text');
    elsif q.kind = 'diag' then
      select r.id into rid from surv.report r where r.block_id = q.payload->>'block' and r.syndrome_id = q.payload->>'syndrome'
        and r.source in ('sim','sms','app') and r.at > now_d - interval '3 days'
        and not exists (select 1 from surv.diagnosis d where d.report_id = r.id and d.kind = q.payload->>'kind')
        and (q.payload->>'kind' <> 'confirmed' or exists (select 1 from surv.diagnosis d where d.report_id = r.id))
      order by r.id limit 1;
      if rid is not null then
        perform surv._diagnose(rid, q.payload->>'kind', q.payload->>'condition',
          coalesce((q.payload->>'test')::boolean, true), q.payload->>'facility', q.payload->>'persona');
      end if;
    end if;
    nq := nq + 1;
  end loop;
  if st.script is not null and not exists (select 1 from surv.sim_queue where not done) then
    update surv.state set script = null where id = 1;
  end if;
  if st.background then
    nb := surv._background(coalesce(st.last_bg, now_d - interval '10 minutes'), now_d, true, 40);
    update surv.state set last_bg = now_d where id = 1;
  end if;
  ne := surv._run_escalations();
  update surv.state set last_tick = pg_catalog.now() where id = 1;
  return jsonb_build_object('script_steps', nq, 'background', nb, 'escalations', ne, 'demo_time', now_d);
end $$;

-- The district epidemiologist can change alert levels; every change is in the audit log
create or replace function surv.set_threshold(p_syndrome text, p_threshold int, p_window int) returns jsonb
language plpgsql security definer set search_path = '' as $$
begin
  perform surv._need('{dso,admin}');
  if p_threshold < 1 or p_window < 1 then raise exception 'Use positive numbers'; end if;
  update ref.syndrome set threshold = p_threshold, window_hours = p_window where id = p_syndrome;
  perform surv._log('threshold', p_syndrome, jsonb_build_object('threshold', p_threshold, 'window_hours', p_window));
  return (select to_jsonb(s) from ref.syndrome s where id = p_syndrome);
end $$;
