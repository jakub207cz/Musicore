# Sestaví všechny instalační soubory Musicore do build\dist.
# Spuštění z kořene projektu:  powershell -ExecutionPolicy Bypass -File installer\build_release.ps1
$ErrorActionPreference = 'Stop'
$version = (Select-String -Path pubspec.yaml -Pattern '^version:\s*([0-9.]+)').Matches[0].Groups[1].Value
$dist = 'build\dist'
New-Item -ItemType Directory -Force $dist | Out-Null

flutter pub get
dart run flutter_launcher_icons

# Windows: instalátor (Inno Setup) + přenosné ZIP
flutter build windows --release
$iscc = @("$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe",
          "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe",
          "$env:ProgramFiles\Inno Setup 6\ISCC.exe") | Where-Object { Test-Path $_ } | Select-Object -First 1
if ($iscc) {
  & $iscc "/DAppVersion=$version" installer\windows\musicore.iss
  Copy-Item "build\installer\Musicore-Setup-$version.exe" $dist -Force
} else {
  Write-Warning 'Inno Setup nenalezen, instalátor .exe se přeskočí (winget install JRSoftware.InnoSetup).'
}
Compress-Archive -Path 'build\windows\x64\runner\Release\*' -DestinationPath "$dist\Musicore-$version-windows-portable.zip" -Force

# Android: APK pro moderní telefony (arm64) a starší (armv7)
flutter build apk --release --split-per-abi
Copy-Item 'build\app\outputs\flutter-apk\app-arm64-v8a-release.apk' "$dist\Musicore-$version-android-arm64.apk" -Force
Copy-Item 'build\app\outputs\flutter-apk\app-armeabi-v7a-release.apk' "$dist\Musicore-$version-android-armv7.apk" -Force

Get-ChildItem $dist | Select-Object Name, @{n='MB';e={[math]::Round($_.Length/1MB,1)}}
