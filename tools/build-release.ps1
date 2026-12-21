# Сборка артефактов релиза. Запуск из корня репозитория:
#   powershell -ExecutionPolicy Bypass -File tools/build-release.ps1
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent

# Версия берётся из csproj; константа в sfxstub обязана совпадать (иначе новая версия
# молча запустит старую сборку из %LOCALAPPDATA%\TimeTool\App по старому version.txt).
$csproj = Get-Content (Join-Path $root 'src/TimeTool/TimeTool.csproj') -Raw
if ($csproj -notmatch '<ApplicationDisplayVersion>([^<]+)</ApplicationDisplayVersion>') { throw "Не найдена ApplicationDisplayVersion в csproj" }
$ver = $Matches[1].Trim()
$stub = Get-Content (Join-Path $root 'tools/sfxstub/Program.cs') -Raw
if ($stub -notmatch 'private const string Version = "([^"]+)"') { throw "Не найдена Version в tools/sfxstub/Program.cs" }
$stubVer = $Matches[1]
if ($stubVer -ne $ver) { throw "Версия в sfxstub ($stubVer) не совпадает с csproj ($ver)" }
Write-Host "Версия: $ver"

# NuGet-кэш для MAUI-сборок
if (-not $env:NUGET_PACKAGES) { $env:NUGET_PACKAGES = 'D:\nuget-packages' }

Write-Host "1/4 Публикация приложения для Windows (MAUI)..."
Remove-Item -Recurse -Force (Join-Path $root 'build/TimeTool-app') -ErrorAction SilentlyContinue
dotnet publish (Join-Path $root 'src/TimeTool/TimeTool.csproj') -f net10.0-windows10.0.19041.0 -c Release -o (Join-Path $root 'build/TimeTool-app') | Out-Null
if (-not (Test-Path (Join-Path $root 'build/TimeTool-app/TimeTool.exe'))) { throw "Публикация не создала TimeTool.exe" }

Write-Host "2/4 Сборка одного exe (SFX-лаунчер)..."
$sfx = Join-Path $root 'build/sfx'
Remove-Item -Recurse -Force $sfx -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Force $sfx | Out-Null
Copy-Item (Join-Path $root 'tools/sfxstub/*') $sfx -Recurse -Force
Push-Location (Join-Path $root 'build/TimeTool-app')
& 'D:\android-tools\7za.exe' a -tzip -mx=5 (Join-Path $sfx 'app.zip') '*' -r '-x!*.pdb' | Out-Null
$zipCode = $LASTEXITCODE
Pop-Location
if ($zipCode -gt 1) { throw "7za завершился с ошибкой $zipCode" }
dotnet build (Join-Path $sfx 'sfxstub.csproj') -c Release | Out-Null
Copy-Item (Join-Path $sfx 'bin/Release/net472/TimeTool.exe') (Join-Path $root "release/TimeTool-app-windows-x64-v$ver.exe") -Force

Write-Host "3/4 Архив APK в release/..."
$apk = Join-Path $root 'src/TimeTool/bin/Debug/net10.0-android/com.timetool.app-Signed.apk'
$srcTime = (Get-Item (Join-Path $root 'src/TimeTool/TimeTool.csproj')).LastWriteTime
if (-not (Test-Path $apk)) {
    Write-Host "APK не найден (пропуск — сборка только для Windows)"
} elseif ((Get-Item $apk).LastWriteTime -lt $srcTime) {
    # не выдаём старый APK за новую версию: сначала tools/build-android.ps1
    Write-Host "APK старше исходников (пропуск — соберите APK: tools/build-android.ps1)"
} else {
    Copy-Item $apk (Join-Path $root "release/TimeTool-android-v$ver.apk") -Force
}

Write-Host "4/4 Архив скинов Rainmeter в release/..."
Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
$rmDir = Join-Path $root 'integrations/Rainmeter'
$rmZip = Join-Path $root "release/TimeTool-rainmeter-skins-v$ver.zip"
if (Test-Path $rmDir) {
    if (Test-Path $rmZip) { Remove-Item $rmZip -Force }
    $zip = [IO.Compression.ZipFile]::Open($rmZip, [IO.Compression.ZipArchiveMode]::Create)
    try {
        Get-ChildItem $rmDir -Recurse -File | ForEach-Object {
            $rel = 'integrations/Rainmeter/' + $_.FullName.Substring($rmDir.Length + 1).Replace('\', '/')
            [IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip, $_.FullName, $rel, [IO.Compression.CompressionLevel]::Optimal) | Out-Null
        }
    } finally { $zip.Dispose() }
} else {
    Write-Host "Папка integrations/Rainmeter не найдена (пропуск)"
}

Write-Host "Готово:"
Write-Host "  release/TimeTool-app-windows-x64-v$ver.exe"
Write-Host "  release/TimeTool-rainmeter-skins-v$ver.zip"
