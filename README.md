# Rezervácie tréningov

A booking app for a personal trainer and their invited clients. The trainer manages clients and availability; clients book 60-minute training sessions that are confirmed immediately. The app's user interface is in Slovak.

Ruby on Rails 8.1, PostgreSQL 18, HAML, Turbo, Stimulus, Tailwind CSS, PWA. Documents: `project.md` (brief), `SPEC.MD` (behavior), `DESIGN.md` (technical decisions and steps).

## Installation and Running

Run all commands from the repository root.

### 1. Prerequisites

**Ruby** in the version from `.ruby-version` (currently `4.0.10`). Example with [rbenv](https://github.com/rbenv/rbenv), which picks up the version from `.ruby-version` automatically:

```bash
rbenv install 4.0.10
```

If rbenv does not know version `4.0.10`, update ruby-build (for example `brew upgrade ruby-build`) and run the command again. You check the version in the project folder during installation (part 2).

**PostgreSQL 18**, running, with the `btree_gist` extension available (on some systems it is part of the `postgresql-contrib` package). Check the version, that the server is running, and the extension:

```bash
psql --version
pg_isready
psql -d postgres -c "SELECT name FROM pg_available_extensions WHERE name = 'btree_gist';"
```

`pg_isready` should print `accepting connections`, and the last command one row `btree_gist`.

**Google Chrome** – only for system tests (they run without a window, headless). It is not needed to run the app. Check:

```bash
# macOS
"/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" --version
# Linux
google-chrome --version
```

**`cloudflared`** – only for testing on phones, see [Testing on Phones](#testing-on-phones).

### 2. Installation

```bash
git clone https://github.com/m-miskevych/booking_app.git
cd booking_app
```

Check the Ruby version (it must print `4.0.10`):

```bash
ruby -v
```

```bash
cp .env.example .env
bin/setup
```

Run `cp .env.example .env` only if `.env` does not exist yet. `.env` is never committed.

`bin/setup`:

- checks that `.env` exists (stops if it is missing),
- installs gems (`bundle install`),
- prepares the development and test databases (`booking_app_development`, `booking_app_test`), including the `btree_gist` extension,
- builds Tailwind CSS.

It can be run repeatedly without data loss. It does not start servers, overwrite `.env`, delete data, or create demo accounts.

**Database connection.** `DB_HOST`, `DB_PORT`, `DB_USERNAME` and `DB_PASSWORD` in `.env` are empty by default. The app then connects through the local PostgreSQL socket as the operating system user (the one running the commands). If your PostgreSQL requires a username and password, fill them in `.env`, for example:

```bash
DB_HOST=localhost
DB_PORT=5432
DB_USERNAME=postgresql_user
DB_PASSWORD=password
```

Then run `bin/setup` again. The other values in `.env` do not need to change for local development (`APP_HOST=localhost:3000`, `APP_PROTOCOL=http`; the `SMTP_*` variables are for production only).

### 3. Demo data

```bash
bin/rails demo:seed
```

Works in development only, sends no email, and can be run repeatedly without duplicates (a repeated run keeps the existing data). It creates:

- a trainer and five clients (accounts in the table below),
- trainer availability 8:00 – 16:00 for the next 7 days,
- confirmed and cancelled bookings, one of them with the "Neskoré zrušenie" (late cancellation) marker.

### 4. Running

```bash
bin/dev
```

Then open <http://localhost:3000>. `bin/dev` starts the web server and continuous Tailwind CSS builds (`Procfile.dev`). Stop it with `Ctrl+C` in the terminal where it runs.

### 5. Demo accounts

Local demo accounts only, created by `bin/rails demo:seed`. Shared password: `Heslo-Demo-2026`

| Role | Name | Email | State | Can log in |
|---|---|---|---|---|
| Trainer | Demo Tréner | `trener@example.com` | active | yes |
| Client | Anna Nováková | `anna@example.com` | registration completed | yes |
| Client | Boris Horváth | `boris@example.com` | registration completed | yes |
| Client | Cyril Kováč | `cyril@example.com` | registration completed | yes |
| Client | Dana Nedokončená | `dana@example.com` | invitation not sent, no account | no |
| Client | Emil Neaktívny | `emil@example.com` | deactivated | no |

Tip: to try the trainer and a client at the same time, log one in in a normal browser window and the other in a private (incognito) window.

Tip: try the whole client registration with Dana. As the trainer, open the detail of Dana in "Klienti" (Clients) and click "Poslať pozvánku" (Send invitation). The invitation opens through `letter_opener` (part 6); open the link from it in a private window.

### 6. Emails in development

In development, emails (invitations, password resets) are not sent. `letter_opener` catches them and each email opens as a page in the browser.

### 7. Refreshing demo data

A repeated `bin/rails demo:seed` keeps the old data and their dates. To get demo data with fresh dates:

> **Warning:** `bin/rails db:reset` deletes **all** local data in the development database, not only the demo data. It cannot be undone.

1. Stop `bin/dev` (`Ctrl+C`).
2. Run:

```bash
bin/rails db:reset
bin/rails demo:seed
```

3. Start `bin/dev` again.

### 8. Common problems

**`Missing .env`** – `bin/setup` stops if `.env` is missing. Fix:

```bash
cp .env.example .env
bin/setup
```

**Wrong Ruby version** – `ruby -v` in the project folder does not print the version from `.ruby-version`. Install it (e.g. `rbenv install 4.0.10`), open a new terminal and check `ruby -v` again.

**PostgreSQL is not running** – `bin/setup` or `bin/dev` reports that it cannot connect to the database, and `pg_isready` prints `no response`. Start PostgreSQL (e.g. with Homebrew `brew services start postgresql@18`), check `pg_isready` and run `bin/setup` again. If it reports an authentication error, fill in `DB_*` in `.env` (part 2).

**Port 3000 is in use** – find out what uses it and stop it:

```bash
lsof -i :3000
```

If another copy of `bin/dev` is running, stop it with `Ctrl+C`. Alternatively, run the app on another port and open <http://localhost:3001>:

```bash
PORT=3001 bin/dev
```

So that links in emails point to the right port, also set `APP_HOST=localhost:3001` in `.env`.

## Verification

```bash
bin/check          # full verification: database, lint, security, tests, asset build
bundle exec rspec  # tests only
```

## Testing on Phones

A PWA can only be installed over HTTPS, so the local app is made available on phones through a temporary Cloudflare Tunnel (`cloudflared`, no account needed; `DESIGN.md` section 3.4).

1. Start the app: `bin/dev`.
2. In a second terminal: `cloudflared tunnel --url http://localhost:3000`. It prints an address such as `https://example-words.trycloudflare.com`.
3. In `.env`, set `APP_HOST` to this host (without `https://`) and `APP_PROTOCOL=https`, then restart `bin/dev` so links in invitations and password reset emails point to the tunnel.
4. Open the tunnel address on the phones. The app can be used and installed as a PWA.
5. Invitations open in `letter_opener` on the laptop; the moderator sends the link to the client.

Rules:

- The development environment allows only hosts ending in `.trycloudflare.com`.
- The tunnel address changes on every start; steps 2 – 3 are repeated.
- The tunnel runs only while the command runs. It is never used with production data or production credentials.

## Production deployment

The MVP is not deployed (`DESIGN.md` D12); the production configuration is prepared so a later deployment needs no code change. A host must provide:

- PostgreSQL 18 with the `btree_gist` extension available, and daily database backups made by the hosting provider (the app does not back up data).
- HTTPS. The app sets `force_ssl` and assumes SSL behind the proxy.
- One long-running Puma process (threads only; leave `WEB_CONCURRENCY` unset). Rate-limit counters live in process memory, so more than one process needs a shared store first (`DESIGN.md` D8, R10).
- These environment variables (`DESIGN.md` section 3.2):

  | Variable | Purpose |
  |---|---|
  | `DB_HOST`, `DB_PORT`, `DB_USERNAME`, `DB_PASSWORD` | PostgreSQL connection (database `booking_app_production`) |
  | `APP_HOST`, `APP_PROTOCOL` | Host and protocol (`https`) in email links; `APP_HOST` is required |
  | `MAIL_FROM` | Sender address |
  | `SMTP_ADDRESS`, `SMTP_PORT`, `SMTP_USERNAME`, `SMTP_PASSWORD` | Brevo SMTP (`smtp-relay.brevo.com`, port `587`, STARTTLS) |
  | `RAILS_MASTER_KEY` or `SECRET_KEY_BASE` | Rails secrets |

- Emails are sent synchronously; an SMTP failure is shown to the user. No background worker is needed.
- Errors go to the Rails log (level `info`, `RAILS_LOG_LEVEL` can change it); no error-tracking service is set up.

Before the first start run `bin/rails db:prepare`. Do not run `bin/rails demo:seed` in production (it refuses to).

## Acceptance criteria

`DESIGN.md` section 8.3 maps every `SPEC.MD` criterion to its spec files. Checks that cannot be automated are marked "Manual check": installing the PWA on at least one real device through the tunnel (a platform that was not tested is recorded as a limit), appearance on a real phone and switching a real device offline.
