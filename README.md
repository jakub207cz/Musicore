# Musicore

Lehký hudební přehrávač pro Windows, Android a Linux (Flutter + media_kit/mpv).

## Stav (krok 2 z 4)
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
