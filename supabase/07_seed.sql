-- One-time seed: synthetic people, two years of weekly history and rainfall, stock, then a clean demo state.
insert into surv.clock(id) values (1) on conflict (id) do nothing;
insert into surv.state(id) values (1) on conflict (id) do nothing;
select surv._seed_people() as people;
select surv._seed_history(surv.week_of('2026-08-20 10:00+05:30')) as weekly_rows;
select surv._reset() as reset;
