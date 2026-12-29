# Rezervácie tréningov

Rezervačná aplikácia pre osobného trénera a jeho pozvaných klientov. Tréner spravuje klientov a dostupnosť, klienti si rezervujú 60-minútové tréningy, ktoré sú potvrdené okamžite.

Ruby on Rails 8.1, PostgreSQL 18, HAML, Turbo, Stimulus, Tailwind CSS, PWA. Dokumenty: `project.md` (zadanie), `SPEC.MD` (správanie), `DESIGN.md` (technické rozhodnutia a kroky).

## Inštalácia a spustenie

Všetky príkazy sa spúšťajú v koreňovom priečinku projektu.

### 1. Čo treba mať nainštalované

**Ruby** vo verzii zo súboru `.ruby-version` (teraz `4.0.10`). Príklad cez [rbenv](https://github.com/rbenv/rbenv), ktorý verziu z `.ruby-version` použije automaticky:

```bash
rbenv install 4.0.10
```

Ak rbenv verziu `4.0.10` nepozná, aktualizujte ruby-build (napríklad `brew upgrade ruby-build`) a príkaz zopakujte. Verziu overíte v priečinku projektu počas inštalácie (časť 2).

**PostgreSQL 18**, ktorý beží, s dostupným rozšírením `btree_gist` (na niektorých systémoch je súčasťou balíka `postgresql-contrib`). Overenie verzie, behu servera a rozšírenia:

```bash
psql --version
pg_isready
psql -d postgres -c "SELECT name FROM pg_available_extensions WHERE name = 'btree_gist';"
```

`pg_isready` má vypísať `accepting connections` a posledný príkaz jeden riadok `btree_gist`.

**Google Chrome** – iba pre systémové testy (bežia bez okna, headless). Na spustenie aplikácie netreba. Overenie:

```bash
# macOS
"/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" --version
# Linux
google-chrome --version
```

**`cloudflared`** – iba na testovanie na telefónoch, pozri [Testovanie na mobile](#testovanie-na-mobile).

### 2. Inštalácia

```bash
git clone https://github.com/m-miskevych/booking_app.git
cd booking_app
```

Overte verziu Ruby (musí vypísať `4.0.10`):

```bash
ruby -v
```

```bash
cp .env.example .env
bin/setup
```

`cp .env.example .env` spúšťajte iba vtedy, ak `.env` ešte neexistuje. Súbor `.env` sa nikdy necommituje.

`bin/setup`:

- skontroluje, že existuje `.env` (ak chýba, skončí),
- nainštaluje gemy (`bundle install`),
- pripraví vývojovú a testovaciu databázu (`booking_app_development`, `booking_app_test`) vrátane rozšírenia `btree_gist`,
- zostaví Tailwind CSS.

Dá sa spúšťať opakovane bez straty dát. Nespúšťa servery, neprepíše `.env`, nemaže dáta a nevytvára ukážkové účty.

**Pripojenie k databáze.** V `.env` sú `DB_HOST`, `DB_PORT`, `DB_USERNAME` a `DB_PASSWORD` predvolene prázdne. Vtedy sa aplikácia pripojí cez lokálny socket PostgreSQL pod menom používateľa systému (toho, kto spúšťa príkazy). Ak váš PostgreSQL vyžaduje meno a heslo, vyplňte ich v `.env`, napríklad:

```bash
DB_HOST=localhost
DB_PORT=5432
DB_USERNAME=meno_v_postgresql
DB_PASSWORD=heslo
```

Potom znova spustite `bin/setup`. Ostatné hodnoty v `.env` pre lokálny vývoj netreba meniť (`APP_HOST=localhost:3000`, `APP_PROTOCOL=http`; premenné `SMTP_*` sú iba pre produkciu).

### 3. Ukážkové dáta

```bash
bin/rails demo:seed
```

Funguje iba vo vývojovom prostredí, neposiela e-maily a dá sa spustiť opakovane bez duplikátov (opakované spustenie ponechá existujúce dáta). Vytvorí:

- trénera a päť klientov (účty v tabuľke nižšie),
- dostupnosť trénera 8:00 – 16:00 na najbližších 7 dní,
- potvrdené a zrušené rezervácie, jedna z nich s označením „Neskoré zrušenie“.

### 4. Spustenie

```bash
bin/dev
```

Potom otvorte <http://localhost:3000>. `bin/dev` spustí webový server a priebežné zostavovanie Tailwind CSS (`Procfile.dev`). Vypína sa klávesmi `Ctrl+C` v termináli, kde beží.

### 5. Ukážkové účty

Iba lokálne ukážkové účty vytvorené príkazom `bin/rails demo:seed`. Spoločné heslo: `Heslo-Demo-2026`

| Rola | Meno | E-mail | Stav | Prihlásenie |
|---|---|---|---|---|
| Tréner | Demo Tréner | `trener@example.com` | aktívny | áno |
| Klient | Anna Nováková | `anna@example.com` | dokončená registrácia | áno |
| Klient | Boris Horváth | `boris@example.com` | dokončená registrácia | áno |
| Klient | Cyril Kováč | `cyril@example.com` | dokončená registrácia | áno |
| Klient | Dana Nedokončená | `dana@example.com` | pozvánka neodoslaná, nemá účet | nie |
| Klient | Emil Neaktívny | `emil@example.com` | deaktivovaný | nie |

Tip: trénera a klienta naraz vyskúšate tak, že jedného prihlásite v bežnom okne prehliadača a druhého v anonymnom (súkromnom) okne.

Tip: celú registráciu klienta vyskúšate s Danou. Ako tréner otvorte v časti Klienti jej detail a kliknite na „Poslať pozvánku“. Pozvánka sa otvorí cez `letter_opener` (časť 6); odkaz z nej otvorte v anonymnom okne.

### 6. E-maily pri vývoji

Pri vývoji sa e-maily (pozvánky, obnova hesla) neposielajú. Zachytí ich `letter_opener` a každý e-mail sa otvorí ako stránka v prehliadači.

### 7. Obnovenie ukážkových dát

Opakovaný `bin/rails demo:seed` ponechá staré dáta aj ich dátumy. Ak chcete ukážkové dáta s novými dátumami:

> **Pozor:** `bin/rails db:reset` zmaže **všetky** lokálne dáta vo vývojovej databáze, nielen ukážkové. Nedá sa to vrátiť.

1. Vypnite `bin/dev` (`Ctrl+C`).
2. Spustite:

```bash
bin/rails db:reset
bin/rails demo:seed
```

3. Znova spustite `bin/dev`.

### 8. Časté problémy

**`Missing .env`** – `bin/setup` skončí, ak chýba `.env`. Riešenie:

```bash
cp .env.example .env
bin/setup
```

**Nesprávna verzia Ruby** – `ruby -v` v priečinku projektu nevypíše verziu z `.ruby-version`. Nainštalujte ju (napr. `rbenv install 4.0.10`), otvorte nový terminál a overte znova `ruby -v`.

**PostgreSQL nebeží** – `bin/setup` alebo `bin/dev` hlási, že sa nevie pripojiť k databáze, a `pg_isready` vypíše `no response`. Spustite PostgreSQL (napr. cez Homebrew `brew services start postgresql@18`), overte `pg_isready` a spustite znova `bin/setup`. Ak hlási chybu prihlásenia, vyplňte `DB_*` v `.env` (časť 2).

**Port 3000 je obsadený** – zistite, čo ho používa, a ukončite to:

```bash
lsof -i :3000
```

Ak beží iná kópia `bin/dev`, ukončite ju `Ctrl+C`. Prípadne spustite aplikáciu na inom porte a otvorte <http://localhost:3001>:

```bash
PORT=3001 bin/dev
```

Aby odkazy v e-mailoch smerovali na správny port, nastavte v `.env` aj `APP_HOST=localhost:3001`.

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
