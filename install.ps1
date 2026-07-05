<#
.SYNOPSIS
  LocalLLMBench client installer for Windows.

.DESCRIPTION
  Downloads the latest x86_64-pc-windows-msvc release of `llmbench` from GitHub,
  verifies its SHA-256, and installs it to %LOCALAPPDATA%\Programs\llmbench,
  adding that directory to the user PATH.

  Usage:
    irm https://raw.githubusercontent.com/bmhaskar/localllmbench/main/scripts/install.ps1 | iex
    # or, to also authenticate the client:
    & ([scriptblock]::Create((irm https://raw.githubusercontent.com/bmhaskar/localllmbench/main/scripts/install.ps1))) -Provision <token>

.PARAMETER Provision
  A one-time setup token; the client is logged in with it after install.
#>
[CmdletBinding()]
param(
  [string]$Provision = $env:LLMBENCH_PROVISION,
  [string]$Repo = $(if ($env:LLMBENCH_REPO) { $env:LLMBENCH_REPO } else { 'bmhaskar/localllmbench-dist' }),
  [string]$Version = $env:LLMBENCH_VERSION,
  [string]$InstallDir = $(if ($env:LLMBENCH_INSTALL_DIR) { $env:LLMBENCH_INSTALL_DIR } else { "$env:LOCALAPPDATA\Programs\llmbench" })
)

$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$target = 'x86_64-pc-windows-msvc'

# --- resolve version --------------------------------------------------------
if (-not $Version) {
  $rel = Invoke-RestMethod "https://api.github.com/repos/$Repo/releases/latest" `
    -Headers @{ 'User-Agent' = 'llmbench-installer' }
  $Version = $rel.tag_name
  if (-not $Version) { throw "could not resolve latest release for $Repo" }
}

$asset = "llmbench-$Version-$target.zip"
$base = "https://github.com/$Repo/releases/download/$Version"

Write-Host "Installing llmbench $Version ($target)"

# --- download + verify ------------------------------------------------------
$tmp = Join-Path $env:TEMP ("llmbench-" + [Guid]::NewGuid())
New-Item -ItemType Directory -Force -Path $tmp | Out-Null
try {
  $zip = Join-Path $tmp $asset
  Invoke-WebRequest "$base/$asset" -OutFile $zip

  try {
    $sumFile = "$zip.sha256"
    Invoke-WebRequest "$base/$asset.sha256" -OutFile $sumFile
    $expected = ((Get-Content $sumFile -Raw).Trim() -split '\s+')[0].ToLower()
    $actual = (Get-FileHash $zip -Algorithm SHA256).Hash.ToLower()
    if ($expected -ne $actual) {
      throw "checksum mismatch (expected $expected, got $actual)"
    }
  } catch [System.Net.WebException] {
    Write-Warning 'no published checksum; skipping verification'
  }

  # --- install --------------------------------------------------------------
  New-Item -ItemType Directory -Force -Path $InstallDir | Out-Null
  Expand-Archive -Path $zip -DestinationPath $tmp -Force
  $bin = Join-Path $tmp 'llmbench.exe'
  if (-not (Test-Path $bin)) { throw 'archive did not contain llmbench.exe' }
  Copy-Item $bin (Join-Path $InstallDir 'llmbench.exe') -Force
  Write-Host "Installed llmbench to $InstallDir\llmbench.exe"
} finally {
  Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue
}

# --- PATH (user scope) ------------------------------------------------------
$userPath = [Environment]::GetEnvironmentVariable('Path', 'User')
if (($userPath -split ';') -notcontains $InstallDir) {
  [Environment]::SetEnvironmentVariable('Path', "$userPath;$InstallDir", 'User')
  $env:Path = "$env:Path;$InstallDir"
  Write-Host "Added $InstallDir to your user PATH (restart your shell to pick it up)."
}

# --- optional provisioning --------------------------------------------------
if ($Provision) {
  Write-Host 'Authenticating client...'
  try {
    & (Join-Path $InstallDir 'llmbench.exe') login --api-key $Provision
  } catch {
    Write-Warning 'provisioning failed; run `llmbench login --api-key <key>` manually'
  }
}

Write-Host "`nRun ``llmbench --help`` to get started."
