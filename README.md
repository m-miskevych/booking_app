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

## Verification

```bash
bin/check          # full verification: database, lint, security, tests, asset build
bundle exec rspec  # tests only
```

## Testing on phones

The section "Testovanie na mobile" is completed in step 9 (see `DESIGN.md` section 3.4).
