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
