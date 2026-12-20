-- DSOPS by eHealthFlex · live demo database
-- Two schemas, kept apart:
--   ref  = reference and set-up (no personal data): places, facilities, ICD-10 codes, rules, items, demo personas
--   surv = surveillance data: people, reports, incidents, tasks, comments, messages, stock, audit log
-- All data in this demo is synthetic.

create extension if not exists pgcrypto;
create schema if not exists ref;
create schema if not exists surv;

-- ───────────────────────── ref: reference and set-up ─────────────────────────
create table if not exists ref.country (
  id text primary key, name text not null, health_id_label text, health_id_example text,
  surveillance_system text, languages text[] default '{en}'
);
create table if not exists ref.district (
  id text primary key, country_id text references ref.country(id), name text not null, state text,
  lat numeric, lon numeric, zoom int default 10
);
create table if not exists ref.block (
  id text primary key, district_id text references ref.district(id), name text not null,
  lat numeric, lon numeric, population int
);
create table if not exists ref.subcentre (
  id text primary key, block_id text references ref.block(id), name text not null, lat numeric, lon numeric
);
create table if not exists ref.village (
  id text primary key, code int unique, subcentre_id text references ref.subcentre(id),
  block_id text references ref.block(id), name text not null, lat numeric, lon numeric, population int
);
create table if not exists ref.facility (
  id text primary key, district_id text references ref.district(id), block_id text references ref.block(id),
  name text not null, kind text not null check (kind in ('DH','CHC','PHC','STORE','LAB')),
  lat numeric, lon numeric
);
create table if not exists ref.symptom (
  id text primary key, icd text not null, name_en text not null, name_hi text not null, sms text[] not null, sort int
);
create table if not exists ref.syndrome (
  id text primary key, name_en text not null, name_hi text not null, icd text, colour text,
  threshold int not null, window_hours int not null, sort int, note text
);
create table if not exists ref.condition (
  id text primary key, icd text not null, name text not null, syndrome_id text references ref.syndrome(id),
  closure_days int not null default 14, test_item text, treat_item text, treat_qty int default 1, priority boolean default true
);
create table if not exists ref.item (
  id text primary key, name text not null, kind text not null, unit text not null
);
create table if not exists ref.task_type (
  id text primary key, name text not null, hours int not null, checklist text[] default '{}',
  supplies jsonb default '[]'
);
create table if not exists ref.persona (
  id text primary key, name text not null, role text not null, title text not null, phone text,
  facility_id text references ref.facility(id), block_id text references ref.block(id),
  subcentre_ids text[] default '{}', supervisor_id text, lang text default 'en', screen text not null, sort int
);
create table if not exists ref.setting (
  key text primary key, value jsonb not null, label text
);

-- ───────────────────────── surv: surveillance data ─────────────────────────
create table if not exists surv.clock (
  id int primary key default 1 check (id = 1),
  real_base timestamptz not null default now(),
  demo_base timestamptz not null default '2026-08-20 10:00+05:30',
  speed numeric not null default 1
);
create table if not exists surv.state (
  id int primary key default 1 check (id = 1),
  background boolean not null default true,
  last_tick timestamptz,
  last_bg timestamptz,
  bg_carry numeric not null default 0,
  script text, script_started timestamptz
);
create table if not exists surv.profile (
  user_id uuid primary key, persona_id text references ref.persona(id), updated_at timestamptz default now()
);
create table if not exists surv.person (
  id bigserial primary key, uid text unique not null, village_id text references ref.village(id),
  household int not null, name text not null, sex text check (sex in ('F','M')), age int,
  health_id text, health_id_type text default 'ABHA', consent_id boolean default false
);
create index if not exists person_village on surv.person(village_id, household);

create table if not exists surv.incident (
  id bigserial primary key, code text unique, syndrome_id text references ref.syndrome(id),
  level text not null default 'watch' check (level in ('watch','warning','outbreak')),
  status text not null default 'raised' check (status in ('raised','acknowledged','investigating','declared','dismissed','response','monitoring','closed')),
  block_id text references ref.block(id), subcentre_ids text[] default '{}', village_ids text[] default '{}',
  cases int not null default 0, first_case_at timestamptz, last_case_at timestamptz,
  rule text, reason text, observed int, usual numeric, window_hours int,
  condition_id text references ref.condition(id), owner_persona text references ref.persona(id),
  raised_at timestamptz, acknowledged_at timestamptz, declared_at timestamptz, closed_at timestamptz,
  dismiss_reason text, close_note text, escalation int not null default 0,
  created_real timestamptz default now()
);
create table if not exists surv.report (
  id bigserial primary key, ref_no text unique, at timestamptz not null, onset date,
  village_id text references ref.village(id), subcentre_id text references ref.subcentre(id), block_id text references ref.block(id),
  person_id bigint references surv.person(id), age int, sex text,
  symptoms text[] not null, icd text[] not null, syndrome_id text references ref.syndrome(id),
  source text not null default 'app' check (source in ('app','sms','sim','background','history')),
  reporter text references ref.persona(id), lat numeric, lon numeric, photo boolean default false,
  incident_id bigint references surv.incident(id), queued_offline boolean default false,
  created_real timestamptz default now()
);
create index if not exists report_at on surv.report(at);
create index if not exists report_sc on surv.report(subcentre_id, syndrome_id, at);
create index if not exists report_blk on surv.report(block_id, syndrome_id, at);

create table if not exists surv.diagnosis (
  id bigserial primary key, at timestamptz not null, report_id bigint references surv.report(id),
  person_id bigint references surv.person(id), facility_id text references ref.facility(id),
  kind text not null check (kind in ('presumptive','confirmed','ruled_out','pending')),
  condition_id text references ref.condition(id), icd text, test text, by_persona text references ref.persona(id)
);
create table if not exists surv.incident_event (
  id bigserial primary key, incident_id bigint references surv.incident(id) on delete cascade,
  at timestamptz not null, kind text not null, text text not null, persona_id text references ref.persona(id)
);
create table if not exists surv.task (
  id bigserial primary key, code text unique, incident_id bigint references surv.incident(id),
  type_id text references ref.task_type(id), title text not null, assignee text references ref.persona(id),
  priority text default 'normal' check (priority in ('normal','high','urgent')),
  deadline timestamptz, status text not null default 'open' check (status in ('open','in_progress','blocked','done','verified')),
  checklist jsonb default '[]', block_id text references ref.block(id), village_id text references ref.village(id),
  proof jsonb, note text, escalation int not null default 0, created_by text references ref.persona(id),
  created_at timestamptz, done_at timestamptz, verified_at timestamptz, source text default 'incident'
);
create table if not exists surv.comment (
  id bigserial primary key, at timestamptz not null, incident_id bigint references surv.incident(id), task_id bigint references surv.task(id),
  author text references ref.persona(id), text text not null, mentions text[] default '{}',
  needs_action boolean default false, resolved boolean default false, resolved_at timestamptz, task_from bigint
);
create table if not exists surv.escalation (
  id bigserial primary key, at timestamptz not null, rule text not null, level int not null default 1,
  incident_id bigint references surv.incident(id), task_id bigint references surv.task(id),
  facility_id text references ref.facility(id), item_id text references ref.item(id),
  to_persona text references ref.persona(id), text text not null,
  status text not null default 'open' check (status in ('open','resolved','stepped_down')), reason text
);
create table if not exists surv.message (
  id bigserial primary key, at timestamptz not null, persona_id text references ref.persona(id),
  direction text not null check (direction in ('in','out')), channel text default 'sms', text text not null,
  incident_id bigint, task_id bigint, ok boolean default true, created_real timestamptz default now()
);
create table if not exists surv.stock (
  facility_id text references ref.facility(id), item_id text references ref.item(id),
  qty int not null, min_qty int not null, daily_use numeric not null default 1, expiry date,
  primary key (facility_id, item_id)
);
create table if not exists surv.requisition (
  id bigserial primary key, code text unique, at timestamptz not null, task_id bigint references surv.task(id),
  incident_id bigint references surv.incident(id), to_facility text references ref.facility(id),
  from_facility text references ref.facility(id), items jsonb not null,
  status text not null default 'requested' check (status in ('requested','approved','issued','received','rejected')),
  kind text default 'request', requested_by text references ref.persona(id), approved_by text references ref.persona(id),
  approved_at timestamptz, issued_at timestamptz, received_at timestamptz, note text
);
create table if not exists surv.stock_move (
  id bigserial primary key, at timestamptz not null, item_id text references ref.item(id),
  from_facility text references ref.facility(id), to_facility text references ref.facility(id), qty int not null,
  kind text not null check (kind in ('issue','receipt','transfer','use','adjust')),
  requisition_id bigint references surv.requisition(id), by_persona text references ref.persona(id), note text
);
create table if not exists surv.weekly (
  block_id text references ref.block(id), syndrome_id text references ref.syndrome(id), week date not null, cases int not null,
  primary key (block_id, syndrome_id, week)
);
create table if not exists surv.rain (
  block_id text references ref.block(id), week date not null, mm numeric not null, normal_mm numeric not null,
  primary key (block_id, week)
);
create table if not exists surv.sim_queue (
  id bigserial primary key, due_at timestamptz not null, script text not null, kind text not null default 'report',
  payload jsonb not null, done boolean not null default false
);
create table if not exists surv.audit (
  id bigserial primary key, at timestamptz not null default now(), demo_at timestamptz, user_id uuid,
  persona_id text, action text not null, entity text, detail jsonb
);

-- Countries (needed before places)
insert into ref.country(id,name,health_id_label,health_id_example,surveillance_system,languages) values
 ('IN','India','ABHA number','00-1234-5678-9012 (test format)','IDSP through IHIP','{en,hi}'),
 ('KE','Kenya','Client registry ID','to confirm with the Ministry','KHIS (DHIS2)','{en,sw}')
on conflict (id) do nothing;
