# Builds File Syncer and installs it for the current Windows user. The
# counterpart of install_mac.sh. No administrator rights are needed.
#
#   powershell -ExecutionPolicy Bypass -File tool\install_windows.ps1
#
# Where Flutter is not on the PATH, say where it is:
#   ... -File tool\install_windows.ps1 -Flutter C:\path\to\flutter\bin\flutter.bat
#
# Run it at the computer itself. Over SSH it builds and copies, but it
# cannot ask a running copy to quit politely and does not start the app:
# a program started from SSH has no screen, and Windows could not ask its
# firewall question.
#
# This file is plain ASCII on purpose: Windows PowerShell 5 reads anything
# else in the wrong alphabet.

param([string]$Flutter = 'flutter')

$ErrorActionPreference = 'Stop'

$name = 'File Syncer'
$root = Split-Path -Parent $PSScriptRoot
$app = Join-Path $root 'app'
$built = Join-Path $app 'build\windows\x64\runner\Release'
$dest = Join-Path $env:LOCALAPPDATA "Programs\$name"
$exe = Join-Path $dest 'screensync.exe'
$atTheScreen = (Get-Process -Id $PID).SessionId -ne 0

function Running { Get-Process -Name screensync -ErrorAction SilentlyContinue }

if (-not (Test-Path (Join-Path $root 'protocol\lib\token.dart'))) {
    throw ('protocol\lib\token.dart is missing. Copy it by hand from the ' +
        'computer the other devices were built on (see AGENTS.md). A new ' +
        'one would cut this computer off from them.')
}

if (-not (Get-Command $Flutter -ErrorAction SilentlyContinue)) {
    throw "Flutter was not found as '$Flutter'. Give its place with -Flutter."
}

Push-Location $app
try {
    & $Flutter build windows --release
    if ($LASTEXITCODE -ne 0) { throw 'The build failed.' }
}
finally {
    Pop-Location
}

# A running copy is asked to quit, so that it stops announcing itself to
# the other devices first; it is ended by force only if it does not go.
if (Running) {
    if ($atTheScreen -and (Test-Path $exe)) {
        & $exe --quit
        for ($i = 0; $i -lt 20 -and (Running); $i++) {
            Start-Sleep -Milliseconds 500
        }
    }
    Running | Stop-Process -Force
    Start-Sleep -Seconds 1
}

# The program's folder is made the same as what was built. robocopy
# answers 8 or more when something went wrong.
& robocopy $built $dest /MIR /NFL /NDL /NJH /NJS /NP | Out-Null
if ($LASTEXITCODE -ge 8) { throw "Copying to $dest failed." }

# In the Start menu, and under "Send to" of the right-click menu in
# Explorer: files sent there open in the app.
foreach ($place in 'Programs', 'SendTo') {
    $shortcut = Join-Path ([Environment]::GetFolderPath($place)) "$name.lnk"
    $link = (New-Object -ComObject WScript.Shell).CreateShortcut($shortcut)
    $link.TargetPath = $exe
    $link.WorkingDirectory = $dest
    $link.Description = $name
    $link.Save()
}

Write-Host ''
Write-Host "Installed: $dest"
if ($atTheScreen) {
    Start-Process -FilePath $exe -WorkingDirectory $dest
    Write-Host "$name is starting."
}
else {
    Write-Host "Not started: this is not a session at the screen. Start"
    Write-Host "$name from the Start menu."
}
Write-Host 'First run: Windows asks whether File Syncer may be reached from'
Write-Host 'the network. Choose "Allow access" with the box for the kind of'
Write-Host 'network this Wi-Fi is ticked: Windows calls many home networks'
Write-Host '"Public". Without it the other devices list this computer and'
Write-Host 'can send nothing to it.'
Write-Host 'Closing the window only minimises it. Quit is at the bottom of'
Write-Host 'the window.'
Write-Host "Received files go to the folder shown in the app (at first:"
Write-Host "$env:USERPROFILE\Downloads\$name)."
Write-Host "Log: $env:LOCALAPPDATA\$name\file-syncer.log"
