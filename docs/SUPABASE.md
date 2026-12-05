# Cloud pro Musicore: vlastní Supabase krok za krokem

Musicore funguje i bez cloudu: knihovna, playlisty a stahování běží lokálně.
Cloud slouží jen k synchronizaci **údajů** (názvy skladeb, interpreti, žánry, playlisty)
mezi tvými zařízeními. Hudební soubory se nikam nenahrávají.

Každý uživatel používá **svůj vlastní** Supabase projekt. Je zdarma a data v něm patří jen tobě.

## 1. Založ Supabase projekt
1. Jdi na <https://supabase.com> a zaregistruj se (stačí GitHub nebo e-mail).
2. Klikni na **New project**.
3. Vyplň název (např. `musicore`), heslo databáze (ulož si ho, appka ho nepotřebuje)
   a region co nejblíž tobě (např. *Central EU (Frankfurt)*).
4. Klikni na **Create new project** a počkej asi minutu, než se projekt připraví.

## 2. Vytvoř tabulky (SQL skript)
1. V levém menu otevři **SQL Editor** a klikni na **New query**.
2. Vlož celý obsah souboru [`supabase/setup.sql`](../supabase/setup.sql)
   (stejný skript najdeš i v appce: Nastavení → Účet a synchronizace → *Návod a SQL skript* → *Kopírovat SQL*).
3. Klikni na **Run**. Mělo by se objevit *Success. No rows returned*.

Skript vytvoří tabulky `library_tracks` a `playlists` se zapnutým Row Level Security:
každý přihlášený uživatel vidí a mění jen svoje řádky. Skript jde spustit znovu, nic nerozbije.

## 3. Najdi Project URL a veřejný klíč
1. Nahoře v projektu klikni na **Connect**, nebo otevři **Project Settings → API Keys** / **Data API**.
2. Zkopíruj:
   - **Project URL**, vypadá jako `https://abcdefghijklmnop.supabase.co`,
   - **Publishable key** (`sb_publishable_…`). Ve starších projektech je to **anon public** klíč (`eyJ…`).

> ⚠️ Nikdy do appky nevkládej **secret** ani **service_role** klíč. Ten obchází zabezpečení databáze.
> Publishable/anon klíč je veřejný a je v pořádku ho mít v appce, data chrání pravidla RLS.

## 4. (Doporučeno) Nastav přihlašování
V **Authentication → Sign In / Providers → Email**:
- Nech zapnuté **Enable Email provider**.
- **Confirm email** může zůstat zapnuté: po registraci ti přijde potvrzovací e-mail,
  klikni na odkaz (stránka po kliknutí se nemusí načíst, to nevadí) a pak se v appce přihlas.
  Pokud nechceš potvrzovat, vypni ho.
- Až si vytvoříš účet, můžeš v **Authentication → Sign In / Providers** vypnout
  **Allow new users to sign up**, aby si v tvém projektu nikdo další účet nezaložil.

## 5. Připoj appku
1. V Musicore otevři **Nastavení → Účet a synchronizace**.
2. Do **Project URL** vlož URL z kroku 3 (stačí i samotné ID projektu, např. `abcdefghijklmnop`).
3. Do **Veřejný klíč** vlož publishable/anon klíč.
4. Klikni na **Připojit**.
5. Zadej e-mail a heslo (aspoň 6 znaků) a klikni na **Vytvořit účet**, na dalších zařízeních už jen **Přihlásit**.

Hotovo. Knihovna a playlisty se synchronizují samy po každé změně, ručně přes *Synchronizovat teď*.
Na záložce **Cloud** uvidíš skladby z ostatních zařízení a jedním klikem si je stáhneš.

## Řešení problémů
| Hláška | Co s tím |
|---|---|
| *V tvém Supabase chybí tabulky Musicore* | Spusť znovu SQL skript z kroku 2. |
| *Špatný e-mail nebo heslo* | Zkontroluj údaje, případně si účet nejdřív vytvoř. |
| *Nejdřív potvrď e-mail* | Klikni na odkaz v e-mailu od Supabase, nebo vypni *Confirm email* (krok 4). |
| *Cloud není dostupný* | Zkontroluj Project URL a klíč, případně připojení k internetu. Bezplatný projekt se po týdnu nečinnosti uspí: v supabase.com ho obnov tlačítkem **Restore**. |

## Odpojení
Nastavení → Účet a synchronizace → **Odpojit**. Appka pak funguje jen lokálně, data v tvém Supabase zůstanou.
