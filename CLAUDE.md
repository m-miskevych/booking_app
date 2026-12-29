# CLAUDE.md

Booking app for a personal trainer and their invited clients: trainers manage clients and availability, clients book 60-minute sessions that are confirmed immediately. Ruby on Rails 8.1 + PostgreSQL 18, server-rendered HAML with Turbo and Stimulus, mobile-first, PWA.

## Source of Truth

Read these before any implementation or verification:

1. `project.md` — problem, users, MVP scope and non-goals, OKR, epics and user stories.
2. `SPEC.MD` — authoritative for product behavior and acceptance criteria.
3. `DESIGN.md` — authoritative for technical decisions and the implementation steps (§9).

`SPEC.MD` wins for behavior, `DESIGN.md` wins for technical decisions. If they conflict, or something is not decided, do not guess: record it under "Open questions" in your report (`DESIGN.md` §11).

## Workflow

- Implementation runs through the pipeline: `/implement DESIGN.md <step-number>`.
- One step per run. Earlier steps are already in the code; do not start later steps.
- Start only from a clean, committed working tree.
- Never merge or push unless the user asks for it explicitly.

## Commands

These are created in step 1 and do not exist before it, except `bin/rails demo:seed` (step 10) and testing on phones (step 9).

| Purpose | Command |
|---|---|
| First setup | `cp .env.example .env` (only if missing), then `bin/setup` |
| Development | `bin/dev`, then `http://localhost:3000` |
| Full verification (required before handing off a step) | `bin/check` |
| Tests only | `bundle exec rspec` |
| Demo data | `bin/rails demo:seed` |
| Testing on phones over HTTPS | see `DESIGN.md` §3.4 |

## Rules That Always Apply

- All user-facing text is Slovak and lives in `config/locales/`; no hard-coded strings (`DESIGN.md` §2.4).
- Times are stored in UTC and shown and entered in `Europe/Bratislava`; 6 h and 12 h limits use real elapsed time (§7.1).
- Business rules live in `app/services/`, authorization in `app/policies/` with scoped queries. Controllers only handle HTTP (§6.1).
- The actor always comes from `current_user`; form input never sets role, owner, status, marker, or timestamps (§5.5).
- Never disable CSRF protection, log tokens, or weaken the rules in §5.7.
- Emails are sent synchronously; do not add background jobs (D4). The MVP is not deployed (D12).
- Never disable, skip, or delete a failing test to make a check pass.
- Do not add anything listed as out of scope in `project.md`, `SPEC.MD`, or `DESIGN.md` §1.2.
- Do not change unrelated code, formatting, or dependencies.

## Commit Messages

Use `type: description`: `docs: …`, `feat: …`, `fix: …`, `test: …`, `chore: …`.

## Lessons Learned

Add a short rule here whenever a pipeline run fails for a reason a rule could have prevented.

- In system tests, after a click that changes the page, first wait for the new page (e.g. `have_current_path`), and only then fill in fields.
- In a system test with several Capybara sessions, log in every session after the first through the login form (`log_in_through_form`), not with `sign_in`: the Warden helper logs in whichever request comes next, and a request from the other browser (e.g. a Turbo prefetch) can take it.
