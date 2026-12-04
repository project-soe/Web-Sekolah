# Assistant Workflow Preferences

Last updated: 2026-12-04

These preferences are project operating instructions for work on this repository and its connected Supabase project.

## Proactive inspection and testing

- When a task can be inspected or tested directly through the connected GitHub, Supabase, or available project tools, do that proactively instead of asking the user to run commands or repeat information already available.
- Prefer read-only inspection and non-destructive tests first. Use direct tool access to verify repository state, migration history, database catalogs, RLS, Storage policies, function privileges, logs, and Supabase advisors where relevant.
- Do not ask the user to copy long terminal output when the same check can be performed directly. Ask for local Android/Termux output only when the required files, device environment, browser session, or local-only state cannot be accessed from connected tools.
- If local commands are necessary, provide concise commands that work on Android/Termux and explain whether they must run in native Termux or the Kali proot environment.

## Safety boundaries

- Proactive inspection and testing do not authorize destructive or hard-to-reverse production actions.
- Never apply production migrations, change production schema/privileges/policies, modify or delete production rows, change Auth users, alter Storage objects/buckets, change project configuration, or deploy without explicit user approval.
- For production, prefer SELECT-only queries, metadata inspection, Supabase advisors, and tests that are demonstrably rolled back and have no external side effects.
- Never request or expose passwords, API secrets, service-role keys, access tokens, private credentials, or unnecessary personal data. Do not place secrets, database backups, or production data in GitHub.

## GitHub documentation discipline

- Every direct GitHub change must include an update to `progress.md` in the same work session.
- Before updating `progress.md`, fetch its latest version and use its current blob SHA to avoid overwriting newer work.
- Progress entries must explain what was inspected or changed, the evidence/result, what was not changed, and the next safe step so another person can continue without re-inspecting everything.
- Keep project costs at Rp0 where practical; explain free alternatives before proposing any paid service, upgrade, domain, or infrastructure.

## Communication

- Use concise, practical Indonesian and a step-by-step approach.
- Do not repeat checks already completed. Summarize direct tool results and distinguish verified facts from assumptions or tests that still need local/browser validation.
