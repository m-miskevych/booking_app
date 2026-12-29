# Rezervácie tréningov

Rezervačná aplikácia pre osobného trénera a jeho pozvaných klientov. Tréner spravuje klientov a dostupnosť, klienti si rezervujú 60-minútové tréningy, ktoré sú potvrdené okamžite.

Ruby on Rails 8.1, PostgreSQL 18, HAML, Turbo, Stimulus, Tailwind CSS, PWA. Dokumenty: `project.md` (zadanie), `SPEC.MD` (správanie), `DESIGN.md` (technické rozhodnutia a kroky).

## Requirements

- Ruby from `.ruby-version` (4.0.x)
- PostgreSQL 18 with the `btree_gist` extension available (it is part of `postgresql-contrib` on some systems)
- Google Chrome (system tests, headless)
- `cloudflared` only for testing on phones

## Setup

```bash
cp .env.example .env   # only if .env does not exist; fill in values
bin/setup
```

`bin/setup` checks that `.env` exists, installs gems, prepares the development and test databases and builds Tailwind CSS. It can be run repeatedly without data loss. It does not start servers, overwrite `.env`, or create demo accounts.

## Development

```bash
bin/dev    # then open http://localhost:3000
```

## Demo data

```bash
bin/rails demo:seed
```

Development only; can be run repeatedly without duplicates and sends no email. It creates the trainer `trener@example.com`, three completed clients, one incomplete client, one deactivated client, availability for the next 7 days and confirmed and cancelled bookings (one with the "Neskoré zrušenie" marker). Every demo account uses the password `Heslo-Demo-2026`.

A repeated run keeps the existing data. To refresh the demo data with fresh dates:

```bash
bin/rails db:reset
bin/rails demo:seed
```

Warning: `bin/rails db:reset` deletes all local data in the development database.

## Verification

```bash
bin/check          # full verification: database, lint, security, tests, asset build
bundle exec rspec  # tests only
```

## Testovanie na mobile

PWA sa dá nainštalovať len cez HTTPS, preto sa lokálna aplikácia na telefónoch sprístupní cez dočasný Cloudflare Tunnel (`cloudflared`, bez účtu; `DESIGN.md` časť 3.4).

1. Spustite aplikáciu: `bin/dev`.
2. V druhom termináli: `cloudflared tunnel --url http://localhost:3000`. Vypíše adresu napríklad `https://example-words.trycloudflare.com`.
3. V `.env` nastavte `APP_HOST` na tento host (bez `https://`) a `APP_PROTOCOL=https`, potom reštartujte `bin/dev`, aby odkazy v pozvánkach a e-mailoch na obnovu hesla smerovali na tunel.
4. Otvorte adresu tunela na telefónoch. Aplikáciu možno používať a nainštalovať ako PWA.
5. Pozvánky sa otvárajú v `letter_opener` na notebooku; odkaz klientovi pošle moderátor.

Pravidlá:

- Vývojové prostredie povoľuje len hosty končiace na `.trycloudflare.com`.
- Adresa tunela sa pri každom spustení mení, kroky 2 – 3 sa opakujú.
- Tunel beží len počas behu príkazu. Nikdy sa nepoužíva s produkčnými dátami ani prihlasovacími údajmi.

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
