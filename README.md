# Musicore

Lehký hudební přehrávač pro Windows, Android a Linux (Flutter + media_kit/mpv).

## Ke stažení
Hotové instalátory jsou v [Releases](../../releases): Windows (instalátor .exe), Android (.apk) a Linux (.tar.gz).
Sestavuje je GitHub Actions (`.github/workflows/release.yml`): push tagu `v1.2.3` vytvoří nový Release,
ruční spuštění workflow jen sestaví soubory jako artefakty běhu.
Pro stálý podpis APK (aktualizace přes sebe) nastav secrets `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`,
`ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`; bez nich se APK podepisuje debug klíčem.

## Cloud (volitelný, vlastní Supabase)
Musicore funguje bez účtu jen lokálně. Pro synchronizaci knihovny a playlistů mezi zařízeními si každý
připojí **vlastní** Supabase projekt (zdarma): spusť [`supabase/setup.sql`](supabase/setup.sql) v SQL Editoru,
pak v appce Nastavení → Účet a synchronizace vlož Project URL a veřejný (publishable/anon) klíč, připoj
a přihlas se e-mailem a heslem. **Podrobný návod krok za krokem: [docs/SUPABASE.md](docs/SUPABASE.md).**
Zkrácený návod i SQL jsou také přímo v appce (tlačítko „Návod a SQL skript“).

## Funkce
- Záložky Objevovat, Knihovna, Playlisty, Cloud, Nastavení.
- Vlastní playlisty (ruční i automatické názvy), playlisty z YouTube, časovač spánku, rádio.
- Účet a synchronizace knihovny a playlistů (jen údaje, ne soubory) přes vlastní Supabase.
- Záložka Objevovat: hledání na YouTube, přehrávání online bez reklam (jen audio stopa), stahování.
- Kvalita: nízká = Opus ~50–70 kb/s, střední = AAC 128 kb/s, vysoká = Opus ~160 kb/s. Nic se nepřekódovává.
- Stažené skladby jdou do `složka/Interpret/Interpret - Název.webm|m4a`, údaje v `.musicore/downloads.json`.
- Už stažené skladby se přehrávají ze souboru i při online hledání.

- Offline knihovna ze složky s hudbou (výchozí `Hudba\Musicore` v domovské složce, na Androidu složka aplikace).
- Řazení podle skladeb, interpretů a žánrů, vyhledávání.
- Přehrávač: play/pauza, další/předchozí, posun v skladbě.
- Nastavení: volba složky a kvality stahování.
- Formáty: mp3, m4a, aac, flac, ogg, opus, wav, webm, aiff.

## Spuštění na Windows
1. Nainstaluj Flutter: https://docs.flutter.dev/get-started/install/windows/desktop
2. Nainstaluj Visual Studio 2022 s balíčkem „Vývoj desktopových aplikací v C++“.
3. V této složce spusť:
   ```
   flutter pub get
   flutter run -d windows
   ```
   Hotová appka: `flutter build windows --release` → `build\windows\x64\runner\Release\`.

## Android
`flutter run -d <zařízení>` nebo `flutter build apk --release`.

## Linux
Potřebuje `libmpv-dev` a `libgtk-3-dev`, pak `flutter run -d linux`.

## Testy
`flutter test`
