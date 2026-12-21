# Сборка APK для Android. Запуск из корня репозитория:
#   powershell -ExecutionPolicy Bypass -File tools/build-android.ps1
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
# версия — из csproj (единый источник истины)
$csproj = Get-Content (Join-Path $root 'src/TimeTool/TimeTool.csproj') -Raw
if ($csproj -notmatch '<ApplicationDisplayVersion>([^<]+)</ApplicationDisplayVersion>') { throw "Не найдена ApplicationDisplayVersion в csproj" }
$ver = $Matches[1].Trim()

# Ключи (не хранятся в репозитории пользователя)
$env:JAVA_HOME = 'D:\android-tools\jdk-17'
$env:ANDROID_SDK_ROOT = 'D:\Android\Sdk'
$env:NUGET_PACKAGES = 'D:\nuget-packages'

Write-Host "Сборка APK (net10.0-android, Debug, автономный)..."
dotnet build (Join-Path $root 'src/TimeTool/TimeTool.csproj') -f net10.0-android -c Debug | Out-Null

$apk = Join-Path $root 'src/TimeTool/bin/Debug/net10.0-android/com.timetool.app-Signed.apk'
if (-not (Test-Path $apk)) { throw "APK не найден: $apk" }

Copy-Item $apk (Join-Path $root "release/TimeTool-android-v$ver.apk") -Force
Write-Host "Готово: release/TimeTool-android-v$ver.apk"
