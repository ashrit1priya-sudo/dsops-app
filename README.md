# DSOPS by eHealthFlex · live demo

Disease surveillance and outbreak response, running on **synthetic data only** (Khunti district, Jharkhand).

| Screen | File | Who |
| --- | --- | --- |
| Demo sign-in | `index.html` | everyone picks a demo role |
| Field app (phone, Hindi/English, offline) | `field.html` | Sahiya (ASHA), ANM, rapid response team |
| District command centre | `cc.html` | surveillance officer, district health officer, store, senior officials |
| Facility screen | `facility.html` | medical officers and the district lab |
| Demo controls | `admin.html` | scripts, fast clock, background activity, reset, alert levels, audit log |

## Database (Supabase project `DSOPS-Demo`, Mumbai)

Two schemas, kept apart and separate from FlexiMed:

- `ref` — reference and set-up, no personal data: places, facilities, ICD-10 symptom and condition codes, syndromes and alert levels, items, task types, demo roles.
- `surv` — surveillance data: synthetic people, reports, incidents, tasks, comments, escalations, simulated messages, stock, requests, weekly history, rainfall, audit log.

Run `supabase/all_in_one.sql` once in the SQL editor (it is `01`–`07` joined). Then expose the `ref` and `surv` schemas in the Data API settings and enable anonymous sign-ins.

All tables are read-only to the app under row-level security; every change goes through a checked database function. Every name, person, ID and case is invented; ABHA numbers use a test format (`00-…`).
