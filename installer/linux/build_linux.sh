#!/usr/bin/env bash
# Sestaví Musicore pro Linux (spouštět na Linuxu nebo ve WSL s Flutterem).
# Potřebné balíčky (Debian/Ubuntu):
#   sudo apt install clang cmake ninja-build pkg-config libgtk-3-dev libmpv-dev
set -euo pipefail
cd "$(dirname "$0")/../.."
version=$(grep -E '^version:' pubspec.yaml | sed -E 's/version:\s*([0-9.]+).*/\1/')
flutter pub get
flutter build linux --release
bundle=build/linux/x64/release/bundle
mkdir -p build/dist
install -Dm644 assets/icon/icon.png "$bundle/musicore.png"
cat > "$bundle/musicore.desktop" <<DESK
[Desktop Entry]
Type=Application
Name=Musicore
Comment=Lehký hudební přehrávač
Exec=musicore
Icon=musicore
Categories=AudioVideo;Audio;Player;
DESK
cat > "$bundle/install.sh" <<'INST'
#!/usr/bin/env bash
# Nainstaluje Musicore pro aktuálního uživatele (~/.local).
set -e
here="$(cd "$(dirname "$0")" && pwd)"
dest="$HOME/.local/share/musicore"
mkdir -p "$dest" "$HOME/.local/bin" "$HOME/.local/share/applications" "$HOME/.local/share/icons/hicolor/512x512/apps"
cp -r "$here/." "$dest/"
ln -sf "$dest/musicore" "$HOME/.local/bin/musicore"
cp "$here/musicore.png" "$HOME/.local/share/icons/hicolor/512x512/apps/musicore.png"
sed "s|^Exec=.*|Exec=$dest/musicore|" "$here/musicore.desktop" > "$HOME/.local/share/applications/musicore.desktop"
echo "Musicore nainstalován. Najdeš ho v nabídce aplikací."
INST
chmod +x "$bundle/install.sh"
tar -C build/linux/x64/release -czf "build/dist/Musicore-$version-linux-x64.tar.gz" --transform 's/^bundle/musicore/' bundle
echo "Hotovo: build/dist/Musicore-$version-linux-x64.tar.gz"
