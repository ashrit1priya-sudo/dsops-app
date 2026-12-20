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
-- Generated by build_geo.py: demo geography for Khunti district (positions approximate, populations synthetic)
insert into ref.district(id,country_id,name,state,lat,lon,zoom) values ('KHUNTI','IN','Khunti','Jharkhand',22.98,85.27,10);
insert into ref.block(id,district_id,name,lat,lon,population) values ('KHU','KHUNTI','Khunti',23.0717,85.2789,5847);
insert into ref.subcentre(id,block_id,name,lat,lon) values ('KHU-1','KHU','HSC Murhi',23.07170,85.27890);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V101',101,'KHU-1','KHU','Akta',23.07170,85.27890,350);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V102',102,'KHU-1','KHU','Anidih',23.06578,85.27190,394);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V103',103,'KHU-1','KHU','Bandhtoli',23.06086,85.27916,469);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V104',104,'KHU-1','KHU','Bara Banri',23.07861,85.26736,413);
insert into ref.subcentre(id,block_id,name,lat,lon) values ('KHU-2','KHU','HSC Siladon',23.09423,85.24637);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V105',105,'KHU-2','KHU','Alaundi',23.08954,85.23781,464);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V106',106,'KHU-2','KHU','Barudih',23.08314,85.24496,384);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V107',107,'KHU-2','KHU','Chitramu',23.08398,85.24922,375);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V108',108,'KHU-2','KHU','Chukru',23.09989,85.23690,459);
insert into ref.subcentre(id,block_id,name,lat,lon) values ('KHU-3','KHU','HSC Bhandra',23.05849,85.28529);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V109',109,'KHU-3','KHU','Barbanda',23.06281,85.28356,272);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V110',110,'KHU-3','KHU','Bhanrra',23.04754,85.28820,406);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V111',111,'KHU-3','KHU','Chamri',23.05191,85.28943,352);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V112',112,'KHU-3','KHU','Chikor',23.06577,85.28714,457);
insert into ref.subcentre(id,block_id,name,lat,lon) values ('KHU-4','KHU','HSC Maranghada',23.09980,85.30700);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V113',113,'KHU-4','KHU','Bhut',23.10850,85.30888,341);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V114',114,'KHU-4','KHU','Gargaon',23.10070,85.31938,428);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V115',115,'KHU-4','KHU','Maranghada',23.08795,85.30948,266);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V116',116,'KHU-4','KHU','Maranghatu',23.08552,85.30442,386);
insert into ref.block(id,district_id,name,lat,lon,population) values ('MUR','KHUNTI','Murhu',22.9763,85.2765,4018);
insert into ref.subcentre(id,block_id,name,lat,lon) values ('MUR-1','MUR','HSC Murhu',22.97630,85.27650);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V117',117,'MUR-1','MUR','Murhu',22.97630,85.27650,259);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V118',118,'MUR-1','MUR','Kitahatu',22.96411,85.28468,304);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V119',119,'MUR-1','MUR','Jiked',22.97238,85.26116,254);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V120',120,'MUR-1','MUR','Bhanjo',22.96990,85.28209,258);
insert into ref.subcentre(id,block_id,name,lat,lon) values ('MUR-2','MUR','HSC Saiko',22.97653,85.26986);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V121',121,'MUR-2','MUR','Saiko',22.98027,85.26379,311);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V122',122,'MUR-2','MUR','Kumhang',22.97483,85.25904,280);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V123',123,'MUR-2','MUR','Sirumdih',22.97936,85.28020,278);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V124',124,'MUR-2','MUR','Sarle',22.96890,85.26709,180);
insert into ref.subcentre(id,block_id,name,lat,lon) values ('MUR-3','MUR','HSC Gonra',22.91687,85.30417);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V125',125,'MUR-3','MUR','Gonra',22.91733,85.29714,275);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V126',126,'MUR-3','MUR','Bichna',22.91325,85.29952,203);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V127',127,'MUR-3','MUR','Hesel',22.90509,85.30354,287);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V128',128,'MUR-3','MUR','Kudar',22.92323,85.29167,182);
insert into ref.subcentre(id,block_id,name,lat,lon) values ('MUR-4','MUR','HSC Ganalor',22.95033,85.31823);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V129',129,'MUR-4','MUR','Ganalor',22.94129,85.32904,226);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V130',130,'MUR-4','MUR','Tubil',22.94730,85.33009,183);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V131',131,'MUR-4','MUR','Kewra',22.95350,85.30969,196);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V132',132,'MUR-4','MUR','Lupungdih',22.95243,85.32715,233);
insert into ref.block(id,district_id,name,lat,lon,population) values ('TOR','KHUNTI','Torpa',22.9323,85.0934,4371);
insert into ref.subcentre(id,block_id,name,lat,lon) values ('TOR-1','TOR','HSC Tapkara',22.93230,85.09340);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V133',133,'TOR-1','TOR','Tapkara',22.93230,85.09340,383);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V134',134,'TOR-1','TOR','Champabaha',22.93032,85.08718,358);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V135',135,'TOR-1','TOR','Kocha',22.92560,85.09198,280);
insert into ref.subcentre(id,block_id,name,lat,lon) values ('TOR-2','TOR','HSC Okra',22.91479,85.01942);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V136',136,'TOR-2','TOR','Okra',22.90192,85.02105,286);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V137',137,'TOR-2','TOR','Angarabari',22.92839,85.02272,236);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V138',138,'TOR-2','TOR','Japud',22.91935,85.02631,342);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V139',139,'TOR-2','TOR','Pandra',22.91009,85.01932,388);
insert into ref.subcentre(id,block_id,name,lat,lon) values ('TOR-3','TOR','HSC Marcha',22.89207,85.06676);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V140',140,'TOR-3','TOR','Marcha',22.87881,85.06095,326);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V141',141,'TOR-3','TOR','Banabira',22.89347,85.07661,376);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V142',142,'TOR-3','TOR','Turigara',22.89991,85.06401,262);
insert into ref.subcentre(id,block_id,name,lat,lon) values ('TOR-4','TOR','HSC Fatka',22.92386,85.10160);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V143',143,'TOR-4','TOR','Derang',22.93276,85.09320,290);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V144',144,'TOR-4','TOR','Dumangdiri',22.91944,85.09719,395);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V145',145,'TOR-4','TOR','Gutuhatu',22.92259,85.10855,222);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V146',146,'TOR-4','TOR','Kalet',22.93758,85.10584,403);
insert into ref.block(id,district_id,name,lat,lon,population) values ('KAR','KHUNTI','Karra',23.1304,85.1264,5127);
insert into ref.subcentre(id,block_id,name,lat,lon) values ('KAR-1','KAR','HSC Jurdag',23.13040,85.12640);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V147',147,'KAR-1','KAR','Amjora',23.13040,85.12640,246);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V148',148,'KAR-1','KAR','Bichagara',23.12934,85.13149,325);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V149',149,'KAR-1','KAR','Ganaloya',23.13549,85.12326,269);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V150',150,'KAR-1','KAR','Jaltanda',23.13394,85.13572,398);
insert into ref.subcentre(id,block_id,name,lat,lon) values ('KAR-2','KAR','HSC Karra',23.18083,85.07647);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V151',151,'KAR-2','KAR','Ganrke',23.19024,85.07687,357);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V152',152,'KAR-2','KAR','Hasibera',23.18450,85.06877,402);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V153',153,'KAR-2','KAR','Karra',23.18535,85.07052,311);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V154',154,'KAR-2','KAR','Kosambi',23.18578,85.06265,304);
insert into ref.subcentre(id,block_id,name,lat,lon) values ('KAR-3','KAR','HSC Gobindpur',23.11982,85.10420);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V155',155,'KAR-3','KAR','Gobindpur',23.11405,85.09223,380);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V156',156,'KAR-3','KAR','Gusa Toli',23.13127,85.10962,364);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V157',157,'KAR-3','KAR','Jalanga',23.11042,85.10194,340);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V158',158,'KAR-3','KAR','Rehargara',23.12359,85.10945,310);
insert into ref.subcentre(id,block_id,name,lat,lon) values ('KAR-4','KAR','HSC Limra',23.17579,85.12610);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V159',159,'KAR-4','KAR','Chanho',23.17239,85.12001,364);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V160',160,'KAR-4','KAR','Chiddi',23.16693,85.12622,292);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V161',161,'KAR-4','KAR','Deswali',23.17185,85.12108,244);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V162',162,'KAR-4','KAR','Dumari',23.18520,85.13613,391);
insert into ref.block(id,district_id,name,lat,lon,population) values ('RAN','KHUNTI','Rania',22.7793,85.1045,1850);
insert into ref.subcentre(id,block_id,name,lat,lon) values ('RAN-1','RAN','HSC Jaipur',22.77930,85.10450);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V163',163,'RAN-1','RAN','Balankel',22.77930,85.10450,182);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V164',164,'RAN-1','RAN','Bandapari',22.78531,85.09726,132);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V165',165,'RAN-1','RAN','Birhorchua',22.77523,85.10585,140);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V166',166,'RAN-1','RAN','Chengre',22.77445,85.09296,164);
insert into ref.subcentre(id,block_id,name,lat,lon) values ('RAN-2','RAN','HSC Banai',22.75270,85.08058);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V167',167,'RAN-2','RAN','Banai',22.74954,85.08803,164);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V168',168,'RAN-2','RAN','Dembukel',22.75208,85.09021,182);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V169',169,'RAN-2','RAN','Doengar',22.75581,85.06731,120);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V170',170,'RAN-2','RAN','Gondra',22.74463,85.07061,169);
insert into ref.subcentre(id,block_id,name,lat,lon) values ('RAN-3','RAN','HSC Khatanga',22.71021,85.11905);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V171',171,'RAN-3','RAN','Digri',22.70763,85.11303,166);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V172',172,'RAN-3','RAN','Garai',22.71252,85.12266,122);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V173',173,'RAN-3','RAN','Khatanga',22.70116,85.11215,178);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V174',174,'RAN-3','RAN','Korakel',22.71786,85.12861,148);
insert into ref.block(id,district_id,name,lat,lon,population) values ('ARK','KHUNTI','Arki',23.0076,85.5323,3788);
insert into ref.subcentre(id,block_id,name,lat,lon) values ('ARK-1','ARK','HSC Arki',23.00760,85.53230);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V175',175,'ARK-1','ARK','Arki',23.00760,85.53230,272);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V176',176,'ARK-1','ARK','Barubera',23.00065,85.52093,217);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V177',177,'ARK-1','ARK','Dhoba',23.01877,85.52524,295);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V178',178,'ARK-1','ARK','Gamharia',23.00564,85.52518,287);
insert into ref.subcentre(id,block_id,name,lat,lon) values ('ARK-2','ARK','HSC Birbanki',23.02460,85.54734);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V179',179,'ARK-2','ARK','Birbanki',23.01583,85.54318,236);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V180',180,'ARK-2','ARK','Chuklu',23.03100,85.55030,264);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V181',181,'ARK-2','ARK','Ghaghra',23.02966,85.55296,250);
insert into ref.subcentre(id,block_id,name,lat,lon) values ('ARK-3','ARK','HSC Tintila',22.96710,85.54075);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V182',182,'ARK-3','ARK','Bagri',22.97020,85.54901,235);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V183',183,'ARK-3','ARK','Baruhatu',22.96644,85.54844,177);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V184',184,'ARK-3','ARK','Chatamhutub',22.96232,85.54495,184);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V185',185,'ARK-3','ARK','Dolda',22.96586,85.53423,255);
insert into ref.subcentre(id,block_id,name,lat,lon) values ('ARK-4','ARK','HSC Kochang',23.02521,85.59605);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V186',186,'ARK-4','ARK','Kasmar',23.03979,85.59042,288);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V187',187,'ARK-4','ARK','Kochang',23.02112,85.58805,207);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V188',188,'ARK-4','ARK','Kuri',23.02420,85.60970,183);
insert into ref.village(id,code,subcentre_id,block_id,name,lat,lon,population) values ('V189',189,'ARK-4','ARK','Longa',23.01489,85.60343,180);
-- Reference data (ref schema). Places come from 02_geography.sql.


insert into ref.symptom(id,icd,name_en,name_hi,sms,sort) values
 ('fever','R50.9','Fever','बुखार','{FEVER,BUKHAR}',1),
 ('rash','R21','Rash','चकत्ते / दाने','{RASH,DANE}',2),
 ('bleeding','R58','Bleeding (gums, nose)','खून बहना (मसूड़े, नाक)','{BLEED,KHOON}',3),
 ('joint','M25.5','Joint pain','जोड़ों में दर्द','{JOINT,JOD}',4),
 ('headache','R51','Headache','सिरदर्द','{HEAD,SIR}',5),
 ('cough','R05','Cough','खांसी','{COUGH,KHANSI}',6),
 ('breath','R06.0','Breathlessness','सांस फूलना','{BREATH,SAANS}',7),
 ('diarrhoea','A09.9','Watery diarrhoea','पतले दस्त','{DIARR,DAST}',8),
 ('blood_stool','R19.5','Blood in stool','मल में खून','{BLOOD}',9),
 ('vomit','R11','Vomiting','उल्टी','{VOMIT,ULTI}',10),
 ('jaundice','R17','Jaundice (yellow eyes)','पीलिया (पीली आंखें)','{JAUND,PILIA}',11),
 ('fits','R56.8','Fits or unconsciousness','दौरे या बेहोशी','{FIT,BEHOSH}',12)
on conflict (id) do nothing;

insert into ref.syndrome(id,name_en,name_hi,icd,colour,threshold,window_hours,sort,note) values
 ('FE','Fever','बुखार','R50.9','#B7791F',12,72,1,'Fever without other signs; malaria, typhoid and others suspected'),
 ('FR','Fever with rash, bleeding or joint pain','बुखार के साथ दाने, खून या जोड़ों का दर्द','R50.9 R21','#C53030',5,72,2,'Dengue, chikungunya, measles suspected'),
 ('AD','Acute watery diarrhoea','तीव्र पतले दस्त','A09.9','#2B6CB0',6,48,3,'Cholera, gastroenteritis suspected'),
 ('BD','Bloody diarrhoea','खूनी दस्त','R19.5','#2C5282',4,72,4,'Dysentery suspected'),
 ('JA','Acute jaundice','तीव्र पीलिया','R17','#B7950B',3,168,5,'Hepatitis A or E suspected'),
 ('ILI','Influenza-like illness','फ्लू जैसी बीमारी','J11.1','#6B46C1',15,72,6,'Influenza, COVID-19 suspected'),
 ('SARI','Severe acute respiratory infection','गंभीर श्वसन संक्रमण','J22','#553C9A',3,72,7,'Needs hospital assessment'),
 ('AES','Acute encephalitis syndrome','तीव्र मस्तिष्क ज्वर','G04.9','#9B2C2C',1,24,8,'A single case is reported at once'),
 ('UN','Unusual illness (possible new syndrome)','असामान्य बीमारी','R69','#702459',3,168,9,'Symptoms match no known profile'),
 ('OT','Other illness','अन्य बीमारी','R69','#718096',99,72,10,'Not used for alerts')
on conflict (id) do nothing;

insert into ref.item(id,name,kind,unit) values
 ('ors','ORS packets','medicine','packets'),
 ('zinc','Zinc tablets','medicine','strips'),
 ('pcm','Paracetamol 500 mg','medicine','strips'),
 ('act','Artemether-lumefantrine (ACT)','medicine','courses'),
 ('cq','Chloroquine','medicine','courses'),
 ('doxy','Doxycycline','medicine','courses'),
 ('rl','Ringer lactate 500 ml','medicine','bottles'),
 ('ns1','Dengue NS1 rapid tests','test','tests'),
 ('mrdt','Malaria rapid tests','test','tests'),
 ('cholrdt','Cholera rapid tests','test','tests'),
 ('typhi','Typhoid rapid tests','test','tests'),
 ('h2s','Water-testing (H2S) kits','test','kits'),
 ('bleach','Bleaching powder','chemical','kg'),
 ('temephos','Larvicide (temephos)','chemical','litres'),
 ('fogger','Fogging machines','device','machines'),
 ('ppe','PPE kits','ppe','kits')
on conflict (id) do nothing;

insert into ref.condition(id,icd,name,syndrome_id,closure_days,test_item,treat_item,treat_qty,priority) values
 ('cholera','A00','Cholera','AD',10,'cholrdt','ors',4,true),
 ('typhoid','A01.0','Typhoid fever','FE',42,'typhi',null,1,true),
 ('gastro','A09','Infectious gastroenteritis','AD',10,null,'ors',2,true),
 ('dysentery','A03.9','Bacillary dysentery','BD',14,null,null,1,true),
 ('lepto','A27','Leptospirosis','FE',60,null,'doxy',1,true),
 ('scrub','A75.3','Scrub typhus','FE',42,null,'doxy',1,true),
 ('je','A83.0','Japanese encephalitis','AES',30,null,null,1,true),
 ('chik','A92.0','Chikungunya','FR',24,null,'pcm',1,true),
 ('dengue','A97','Dengue','FR',28,'ns1','pcm',1,true),
 ('measles','B05','Measles','FR',42,null,null,1,true),
 ('hepa','B15','Hepatitis A','JA',100,null,null,1,true),
 ('hepe','B17.2','Hepatitis E','JA',120,null,null,1,true),
 ('pf','B50','Malaria, falciparum','FE',28,'mrdt','act',1,true),
 ('pv','B51','Malaria, vivax','FE',28,'mrdt','cq',1,true),
 ('malaria','B54','Malaria, unspecified','FE',28,'mrdt','act',1,true),
 ('flu','J11','Influenza','ILI',8,null,null,1,true),
 ('covid','U07.1','COVID-19','ILI',28,null,null,1,true),
 ('unknown','R69','Unknown illness under investigation','UN',28,null,null,1,true)
on conflict (id) do nothing;

insert into ref.task_type(id,name,hours,checklist,supplies) values
 ('field_visit','Field investigation visit',24,'{"Visit the affected village","List all cases house to house","Check water sources and mosquito breeding","Collect samples if needed"}','[]'),
 ('sample','Collect and send samples',24,'{"Collect samples from suspected cases","Label each sample with the case ID","Send to the district lab with the form"}','[{"item":"ppe","qty":5}]'),
 ('case_search','Active case search',48,'{"Search house to house in the affected and nearby villages","Refer suspected cases to the CHC","Report each new case in the field app"}','[]'),
 ('treatment','Treatment camp',48,'{"Set up the camp at the school or panchayat building","Treat and record each patient","Refer severe cases"}','[{"item":"ors","qty":200},{"item":"zinc","qty":40},{"item":"pcm","qty":80}]'),
 ('vector','Vector control: fogging and larviciding',72,'{"Fog the affected villages","Treat breeding sites with larvicide","Remove standing water around houses"}','[{"item":"temephos","qty":5},{"item":"fogger","qty":1}]'),
 ('water','Water testing and chlorination',24,'{"Test the village water sources","Chlorinate wells and tanks","Close the source if contaminated"}','[{"item":"h2s","qty":20},{"item":"bleach","qty":25}]'),
 ('education','Health education',72,'{"Hold a meeting with the village","Explain symptoms to watch for and where to go","Share prevention advice"}','[]'),
 ('prevention','Prevention and stock-up',120,'{"Check stock at facilities in the block","Pre-position supplies","Brief Sahiyas on early signs"}','[]'),
 ('other','Other',48,'{}','[]')
on conflict (id) do nothing;

insert into ref.facility(id,district_id,block_id,name,kind,lat,lon) values
 ('DH-KHU','KHUNTI','KHU','Sadar Hospital Khunti','DH',23.0717,85.2789),
 ('LAB-KHU','KHUNTI','KHU','District Public Health Lab','LAB',23.0722,85.2801),
 ('STORE-KHU','KHUNTI','KHU','District Drug Store','STORE',23.0705,85.2770),
 ('CHC-MUR','KHUNTI','MUR','CHC Murhu','CHC',22.9763,85.2765),
 ('CHC-TOR','KHUNTI','TOR','CHC Torpa','CHC',22.9323,85.0934),
 ('CHC-KAR','KHUNTI','KAR','CHC Karra','CHC',23.1304,85.1264),
 ('CHC-RAN','KHUNTI','RAN','CHC Rania','CHC',22.7793,85.1045),
 ('CHC-ARK','KHUNTI','ARK','CHC Arki','CHC',23.0076,85.5323)
on conflict (id) do nothing;

-- Demo personas: every name is invented. Each presenter picks one at the demo sign-in screen.
insert into ref.persona(id,name,role,title,phone,facility_id,block_id,subcentre_ids,supervisor_id,lang,screen,sort) values
 ('sahiya-murhu','Sunita Munda','asha','Sahiya (ASHA), HSC Murhu','+91 90000 00101',null,'MUR','{MUR-1}','anm-murhu','hi','field',1),
 ('sahiya-saiko','Phulmani Kandulna','asha','Sahiya (ASHA), HSC Saiko','+91 90000 00102',null,'MUR','{MUR-2}','anm-murhu','hi','field',2),
 ('sahiya-tapkara','Basanti Oraon','asha','Sahiya (ASHA), HSC Tapkara','+91 90000 00103',null,'TOR','{TOR-1}','anm-murhu','hi','field',3),
 ('anm-murhu','Rekha Kumari','anm','ANM, Murhu block sub-centres','+91 90000 00111',null,'MUR','{MUR-1,MUR-2,MUR-3,MUR-4}','mo-murhu','hi','field',4),
 ('rrt-khunti','Manoj Horo','rrt','Rapid response team lead, Khunti','+91 90000 00121','DH-KHU','KHU','{}','dso-khunti','hi','field',5),
 ('mo-murhu','Dr Amit Toppo','mo','Medical officer, CHC Murhu','+91 90000 00131','CHC-MUR','MUR','{}','dho-khunti','en','facility',6),
 ('mo-torpa','Dr Seema Tirkey','mo','Medical officer, CHC Torpa','+91 90000 00132','CHC-TOR','TOR','{}','dho-khunti','en','facility',7),
 ('lab-khunti','Rajesh Mahto','lab','Laboratory technician, District Public Health Lab','+91 90000 00141','LAB-KHU',null,'{}','dso-khunti','en','facility',8),
 ('dso-khunti','Dr Neha Sinha','dso','District surveillance officer (IDSP), Khunti','+91 90000 00151',null,null,'{}','dho-khunti','en','cc',9),
 ('dho-khunti','Dr Prakash Lakra','dho','Civil Surgeon (district health officer), Khunti','+91 90000 00161',null,null,'{}','state-jh','en','cc',10),
 ('store-khunti','Anil Bhengra','store','Pharmacist, District Drug Store','+91 90000 00171','STORE-KHU',null,'{}','dho-khunti','en','cc',11),
 ('dc-khunti','Ravi Verma','exec','Deputy Commissioner, Khunti (view and comment)','+91 90000 00181',null,null,'{}',null,'en','cc',12),
 ('state-jh','Dr Kavita Singh','state','State surveillance officer, Jharkhand','+91 90000 00191',null,null,'{}',null,'en','cc',13),
 ('md-nhm','Anjali Rao','exec','Mission Director, NHM Jharkhand (view and comment)','+91 90000 00192',null,null,'{}',null,'en','cc',14),
 ('admin','eHealthFlex administrator','admin','Sets up the demo; sees no personal data',null,null,null,'{}',null,'en','admin',15)
on conflict (id) do nothing;

insert into ref.setting(key,value,label) values
 ('ack_minutes','120','Minutes to acknowledge an alert before it goes to the district health officer'),
 ('task_grace_minutes','60','Minutes after a task deadline before it goes to the district health officer'),
 ('spread_blocks','2','Blocks affected before an outbreak goes to the state'),
 ('spread_cases','25','Cases before an outbreak goes to the state'),
 ('stock_state_hours','12','Hours a stock shortage can stay open before it goes to the state'),
 ('fast_speed','120','Fast clock: demo minutes per real minute')
on conflict (key) do nothing;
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
-- Row-level access: each demo role sees only its own area. Tables are read-only to the app;
-- every change goes through the functions in 04 and 05, which check the role.

do $$ declare t record; begin
  for t in select schemaname, tablename from pg_tables where schemaname in ('ref','surv') loop
    execute format('alter table %I.%I enable row level security', t.schemaname, t.tablename);
  end loop;
end $$;

-- reference data: readable by everyone, including the sign-in screen
do $$ declare t record; begin
  for t in select tablename from pg_tables where schemaname = 'ref' loop
    execute format('drop policy if exists read_all on ref.%I', t.tablename);
    execute format('create policy read_all on ref.%I for select to anon, authenticated using (true)', t.tablename);
  end loop;
end $$;

drop policy if exists r on surv.person;
create policy r on surv.person for select to authenticated using (
  ((select surv.my_role()) in ('asha','anm') and village_id in (select id from ref.village where subcentre_id = any(coalesce((select surv.my_subcentres()), array[]::text[]))))
  or ((select surv.my_role()) = 'mo' and village_id in (select id from ref.village where block_id = (select surv.my_block())))
  or (select surv.my_role()) = 'lab');

drop policy if exists r on surv.report;
create policy r on surv.report for select to authenticated using (
  (select surv.my_role()) in ('dso','dho','store','exec','state','admin','rrt','lab')
  or ((select surv.my_role()) in ('asha','anm') and subcentre_id = any(coalesce((select surv.my_subcentres()), array[]::text[])))
  or ((select surv.my_role()) = 'mo' and block_id = (select surv.my_block())));

drop policy if exists r on surv.task;
create policy r on surv.task for select to authenticated using (
  (select surv.my_role()) in ('dso','dho','store','exec','state','admin') or assignee = (select surv.my_persona()));

drop policy if exists r on surv.message;
create policy r on surv.message for select to authenticated using (
  persona_id = (select surv.my_persona()) or (select surv.my_role()) in ('dso','dho','admin','state'));

drop policy if exists r on surv.audit;
create policy r on surv.audit for select to authenticated using ((select surv.my_role()) in ('admin','dso','dho','state'));

drop policy if exists r on surv.sim_queue;
create policy r on surv.sim_queue for select to authenticated using ((select surv.my_role()) in ('admin','dso','dho'));

drop policy if exists r on surv.profile;
create policy r on surv.profile for select to authenticated using (user_id = auth.uid());

do $$ declare t text; begin
  foreach t in array array['incident','incident_event','escalation','comment','requisition','stock','stock_move','weekly','rain','diagnosis'] loop
    execute format('drop policy if exists r on surv.%I', t);
    execute format('create policy r on surv.%I for select to authenticated using ((select surv.my_role()) is not null)', t);
  end loop;
  foreach t in array array['clock','state'] loop
    execute format('drop policy if exists r on surv.%I', t);
    execute format('create policy r on surv.%I for select to anon, authenticated using (true)', t);
  end loop;
end $$;

grant usage on schema ref, surv to anon, authenticated;
grant select on all tables in schema ref to anon, authenticated;
grant select on all tables in schema surv to authenticated;
grant select on surv.clock, surv.state to anon;
revoke insert, update, delete, truncate on all tables in schema ref, surv from anon, authenticated;

revoke execute on all functions in schema surv from public, anon, authenticated;
grant execute on function surv.now(), surv.week_of(timestamptz), surv.fmt(timestamptz), surv.my_persona(), surv.my_role(), surv.my_subcentres(), surv.my_block(),
  surv.syndrome_of(text[]) to anon, authenticated;
grant execute on function surv.set_persona(text), surv.submit_report(jsonb), surv.sms_in(text, text),
  surv.incident_action(bigint, text, jsonb), surv.task_create(jsonb), surv.task_update(bigint, text, jsonb),
  surv.comment_add(jsonb), surv.comment_action(bigint, text, jsonb), surv.requisition_create(jsonb),
  surv.requisition_action(bigint, text, jsonb), surv.suggest_transfer(text, text, int), surv.diagnosis_add(jsonb),
  surv.escalation_action(bigint, text, jsonb), surv.tick(), surv.sim_start(text), surv.sim_stop(), surv.set_background(boolean),
  surv.set_clock(numeric, timestamptz), surv.reset_demo(), surv.set_threshold(text, int, int) to authenticated;

-- live updates to every open screen
do $$ begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    begin
      alter publication supabase_realtime add table surv.report, surv.incident, surv.incident_event, surv.task, surv.comment,
        surv.message, surv.stock, surv.requisition, surv.escalation, surv.state, surv.clock, surv.diagnosis;
    exception when duplicate_object then null;
    end;
  end if;
end $$;
-- One-time seed: synthetic people, two years of weekly history and rainfall, stock, then a clean demo state.
insert into surv.clock(id) values (1) on conflict (id) do nothing;
insert into surv.state(id) values (1) on conflict (id) do nothing;
select surv._seed_people() as people;
select surv._seed_history(surv.week_of('2026-08-20 10:00+05:30')) as weekly_rows;
select surv._reset() as reset;
