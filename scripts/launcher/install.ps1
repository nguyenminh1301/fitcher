# Installs the `fitcher` command for Windows (PowerShell):
#   irm https://raw.githubusercontent.com/nguyenminh1301/fitcher/main/scripts/launcher/install.ps1 | iex
# It downloads one script into %LOCALAPPDATA%\fitcher and adds that folder to the user's PATH.
# FITCHER_REF picks the branch or tag to download from.
$ErrorActionPreference = 'Stop'

$ref = if ($env:FITCHER_REF) { $env:FITCHER_REF } else { 'main' }
$dir = Join-Path $env:LOCALAPPDATA 'fitcher'
$source = "https://raw.githubusercontent.com/nguyenminh1301/fitcher/$ref/scripts/launcher/fitcher.ps1"

New-Item -ItemType Directory -Force -Path $dir | Out-Null
Invoke-WebRequest -UseBasicParsing -Uri $source -OutFile (Join-Path $dir 'fitcher.ps1')

# A .cmd shim lets `fitcher` work from cmd.exe and PowerShell without changing the execution policy.
$shim = '@echo off' + "`r`n" + 'powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0fitcher.ps1" %*' + "`r`n"
Set-Content -Path (Join-Path $dir 'fitcher.cmd') -Value $shim -Encoding ASCII

$userPath = [Environment]::GetEnvironmentVariable('Path', 'User')
if (($userPath -split ';') -notcontains $dir) {
    [Environment]::SetEnvironmentVariable('Path', "$userPath;$dir", 'User')
    Write-Host "Added $dir to your PATH. Open a new terminal before using it."
}

Write-Host "Installed $dir"
Write-Host 'Next: fitcher start'
