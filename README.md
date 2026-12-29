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
