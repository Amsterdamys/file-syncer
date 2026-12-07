# Builds File Syncer for Windows as it is published:
# dist\FileSyncer-windows-setup.exe, an installer made with Inno Setup 6.
# docs\releasing.md says what must be in place first.
#
#   powershell -ExecutionPolicy Bypass -File tool\package_windows.ps1
#
# Where Flutter or Inno Setup's compiler is not found, say where it is:
#   ... -Flutter C:\path\to\flutter.bat -Iscc "C:\path\to\ISCC.exe"
#
# To try the updater without publishing (docs\lessons.md), -TryArgs gives
# the build more arguments, in one string with spaces between them. Such
# an installer goes to dist\try, never to dist: it is not for publishing.
#
# This file is plain ASCII on purpose: Windows PowerShell 5 reads anything
# else in the wrong alphabet.

param([string]$Flutter = 'flutter', [string]$Iscc = '', [string]$TryArgs = '')

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot

# Every published app has the same hidden key and talks only to apps with
# that key. The mark is the first twelve letters of the key's SHA-256.
# The key is read whatever lines the file is broken into; a file no key
# can be read from is refused, never taken for the right one.
$tokenFile = Join-Path $root 'protocol\lib\token.dart'
if (-not (Test-Path $tokenFile)) {
    throw ('protocol\lib\token.dart is missing. Copy it by hand from the ' +
        'computer the published apps were built on (docs\releasing.md).')
}
$key = [regex]::Match((Get-Content $tokenFile -Raw), "kToken\s*=\s*'([0-9a-f]+)'").Groups[1].Value
if (-not $key) {
    throw ('No key can be read from protocol\lib\token.dart: it must hold ' +
        "const String kToken = '<letters a-f and digits>';")
}
$hash = [Security.Cryptography.SHA256]::Create().ComputeHash([Text.Encoding]::ASCII.GetBytes($key))
$have = (-join ($hash | ForEach-Object { $_.ToString('x2') })).Substring(0, 12)
$want = (Get-Content (Join-Path $root 'tool\release_key_mark.txt') -Raw).Trim()
if ($have -ne $want) {
    throw ('protocol\lib\token.dart on this computer is not the key of the ' +
        'published apps. An app built here would not talk to them ' +
        '(docs\releasing.md).')
}

if (-not (Get-Command $Flutter -ErrorAction SilentlyContinue)) {
    throw "Flutter was not found as '$Flutter'. Give its place with -Flutter."
}
if (-not $Iscc) {
    $Iscc = @(
        (Join-Path $env:LOCALAPPDATA 'Programs\Inno Setup 6\ISCC.exe'),
        (Join-Path ${env:ProgramFiles(x86)} 'Inno Setup 6\ISCC.exe'),
        (Join-Path $env:ProgramFiles 'Inno Setup 6\ISCC.exe')
    ) | Where-Object { Test-Path $_ } | Select-Object -First 1
}
if (-not $Iscc -or -not (Test-Path $Iscc)) {
    throw ('Inno Setup 6 was not found. Install it from jrsoftware.org, ' +
        'or give the place of ISCC.exe with -Iscc.')
}

# The C++ runtime files that travel with the app come from Visual Studio's
# own folder for handing them on.
$runtime = Get-ChildItem -Directory -ErrorAction SilentlyContinue -Path @(
    (Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\2022\*\VC\Redist\MSVC\*\x64\Microsoft.VC143.CRT'),
    (Join-Path $env:ProgramFiles 'Microsoft Visual Studio\2022\*\VC\Redist\MSVC\*\x64\Microsoft.VC143.CRT')
) | Sort-Object FullName | Select-Object -Last 1
if (-not $runtime) {
    throw ("Visual Studio's folder with the C++ runtime files " +
        '(VC\Redist\MSVC\...\x64\Microsoft.VC143.CRT) was not found.')
}

$version = [regex]::Match((Get-Content (Join-Path $root 'app\pubspec.yaml') -Raw), '(?m)^version:\s*([0-9]+\.[0-9]+\.[0-9]+)').Groups[1].Value
if (-not $version) { throw 'No version was found in app\pubspec.yaml.' }

Push-Location (Join-Path $root 'app')
try {
    $more = @($TryArgs -split ' ' | Where-Object { $_ })
    & $Flutter build windows --release @more
    if ($LASTEXITCODE -ne 0) { throw 'The build failed.' }
}
finally {
    Pop-Location
}

$where = 'dist'
$out = @()
if ($TryArgs) {
    $where = 'dist\try'
    $out = @('/O' + (Join-Path $root $where))
}
& $Iscc /Qp "/DAppVersion=$version" "/DRuntimeDir=$($runtime.FullName)" @out (Join-Path $root 'tool\windows\installer.iss')
if ($LASTEXITCODE -ne 0) { throw 'Inno Setup could not make the installer.' }

Write-Host ''
Write-Host "Made: $where\FileSyncer-windows-setup.exe (version $version)"
if ($TryArgs) { Write-Host 'A try-out build: NOT for publishing.' }
