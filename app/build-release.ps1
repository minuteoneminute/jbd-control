param(
    [string]$Flutter = 'C:/flutter/flutter/bin/flutter.bat',
    [string]$Jdk = $env:JAVA_HOME,
    [string]$AndroidSdk = 'C:/androidSDK'
)
$ErrorActionPreference = 'Stop'
Set-Location -LiteralPath $PSScriptRoot
foreach ($required in @($Flutter, "$Jdk/bin/java.exe", "$AndroidSdk/platforms/android-35/android.jar")) {
    if (-not (Test-Path -LiteralPath $required)) { throw "Lipsește: $required" }
}
$env:JAVA_HOME = $Jdk
$env:ANDROID_HOME = $AndroidSdk
$flutterRoot = Split-Path -Parent (Split-Path -Parent $Flutter)
$localProperties = @("flutter.sdk=$($flutterRoot.Replace('\','/'))", "sdk.dir=$($AndroidSdk.Replace('\','/'))")
[System.IO.File]::WriteAllLines((Join-Path $PSScriptRoot 'android/local.properties'), $localProperties, (New-Object System.Text.UTF8Encoding($false)))
if (-not (Test-Path -LiteralPath 'android/key.properties')) {
    throw 'Lipsește android/key.properties. Restaurează cheia originală pentru actualizări sau urmează instrucțiunile din README pentru prima semnare.'
}
& $Flutter pub get
if ($LASTEXITCODE -ne 0) { throw 'Rezolvarea dependențelor a eșuat.' }
& $Flutter analyze
if ($LASTEXITCODE -ne 0) { throw 'Analiza statică a eșuat.' }
& $Flutter test
if ($LASTEXITCODE -ne 0) { throw 'Testele au eșuat.' }
& $Flutter build apk --release
if ($LASTEXITCODE -ne 0) { throw 'Compilarea APK a eșuat.' }
$versionLine = (Get-Content -LiteralPath 'pubspec.yaml' | Where-Object { $_ -match '^version:' })
$versionName = (($versionLine -replace '^version:\s*','') -split '\+')[0]
$destination = Join-Path (Split-Path -Parent $PSScriptRoot) "Ronic-Smart-Manager-$versionName.apk"
Copy-Item -LiteralPath 'build/app/outputs/flutter-apk/app-release.apk' -Destination $destination -Force
Get-FileHash -LiteralPath $destination -Algorithm SHA256
