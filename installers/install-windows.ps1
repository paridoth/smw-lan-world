# =============================================================================
# SMW LAN World — Windows installer (PowerShell)
#
# Run via the companion batch wrapper:  install-windows.bat
# or directly:  powershell -ExecutionPolicy Bypass -File install-windows.ps1
#
# Options:
#   -InstallDir <path>   Install directory (default: $env:LOCALAPPDATA\SMW-LAN-World)
#   -Uninstall           Remove install dir + Desktop/Start Menu shortcuts
#   -DryRun              Print every action without downloading or writing
# =============================================================================
[CmdletBinding()]
param(
    [string]$InstallDir = (Join-Path $env:LOCALAPPDATA "SMW-LAN-World"),
    [switch]$Uninstall,
    [switch]$DryRun
)

$ErrorActionPreference = "Stop"
$RepoSlug   = "paridoth/smw-lan-world"
$RepoBranch = "master"
$GodotVer   = "4.8-stable"
$ZipAsset   = "smw-lan-world-windows-x86_64.zip"
$ReleaseApi = "https://api.github.com/repos/$RepoSlug/releases/latest"
$GameExe    = "smw-lan-world.exe"

function Write-Step([string]$msg) { Write-Host "[smw-lan-world] $msg" }

function Invoke-OrDryRun {
    param([string]$Description, [scriptblock]$Action)
    if ($DryRun) { Write-Host "[dry-run] $Description" } else { & $Action | Out-Null }
}

# --- Uninstall ---------------------------------------------------------------
if ($Uninstall) {
    Write-Step "Uninstalling SMW LAN World…"
    Invoke-OrDryRun "remove Desktop shortcut 'SMW LAN World.lnk'" {
        Remove-Item -Force (Join-Path ([Environment]::GetFolderPath("Desktop")) "SMW LAN World.lnk") -ErrorAction SilentlyContinue
    }
    Invoke-OrDryRun "remove Start Menu shortcut" {
        $startMenu = Join-Path $env:APPDATA "Microsoft\Windows\Start Menu\Programs"
        Remove-Item -Force (Join-Path $startMenu "SMW LAN World.lnk") -ErrorAction SilentlyContinue
    }
    Invoke-OrDryRun "remove install dir '$InstallDir'" {
        Remove-Item -Recurse -Force $InstallDir -ErrorAction SilentlyContinue
    }
    Write-Step "Uninstall complete."
    exit 0
}

# --- Install -------------------------------------------------------------------
Write-Step "Installing SMW LAN World to: $InstallDir"
Invoke-OrDryRun "create install dir '$InstallDir'" { New-Item -ItemType Directory -Force -Path $InstallDir | Out-Null }

# 1) Try the latest release zip asset.
$gotRelease = $false
try {
    Write-Step "Querying GitHub for latest release asset '$ZipAsset'…"
    if (-not $DryRun) {
        $release = Invoke-RestMethod -Uri $ReleaseApi -UseBasicParsing
        $asset   = $release.assets | Where-Object { $_.name -eq $ZipAsset } | Select-Object -First 1
        if ($asset) {
            Write-Step "Downloading $($asset.browser_download_url)"
            $tmp = Join-Path $env:TEMP "smw-lan-world-release.zip"
            Invoke-WebRequest -Uri $asset.browser_download_url -OutFile $tmp -UseBasicParsing
            Expand-Archive -LiteralPath $tmp -DestinationPath $InstallDir -Force
            Remove-Item $tmp -Force
            $gotRelease = $true
            Write-Step "Installed from GitHub release."
        }
    } else {
        throw "dry-run"   # fall through so the fallback path is shown
    }
} catch {
    if (-not $gotRelease) {
        # 2) Fallback: repo zip + official Godot 4.8-stable Win64 runtime.
        Write-Step "No release zip yet — using repo source + Godot ${GodotVer} runtime."
        Invoke-OrDryRun "download repo zip https://github.com/$RepoSlug/archive/refs/heads/$RepoBranch.zip -> extract game to '$InstallDir\game'" {
            $tmpZip = Join-Path $env:TEMP "smw-lan-world-src.zip"
            Invoke-WebRequest -Uri "https://github.com/$RepoSlug/archive/refs/heads/$RepoBranch.zip" -OutFile $tmpZip -UseBasicParsing
            Expand-Archive -LiteralPath $tmpZip -DestinationPath $env:TEMP -Force
            Move-Item (Join-Path $env:TEMP "smw-lan-world-$RepoBranch") (Join-Path $InstallDir "game") -Force
            Remove-Item $tmpZip -Force
        }
        Invoke-OrDryRun "download Godot ${GodotVer} win64 -> '$InstallDir\godot'" {
            New-Item -ItemType Directory -Force -Path (Join-Path $InstallDir "godot") | Out-Null
            $tmpZip = Join-Path $env:TEMP "godot-win64.zip"
            Invoke-WebRequest -Uri "https://github.com/godotengine/godot/releases/download/$GodotVer/Godot_v${GodotVer}_win64.exe.zip" -OutFile $tmpZip -UseBasicParsing
            Expand-Archive -LiteralPath $tmpZip -DestinationPath (Join-Path $InstallDir "godot") -Force
            Remove-Item $tmpZip -Force
        }
    }
}

# --- Shortcuts via WScript.Shell COM ---------------------------------------------
function New-LaunchShortcut([string]$LinkPath) {
    if ($DryRun) { Write-Host "[dry-run] create shortcut '$LinkPath'"; return }
    $ws = New-Object -ComObject WScript.Shell
    $lnk = $ws.CreateShortcut($LinkPath)
    if (Test-Path (Join-Path $InstallDir $GameExe)) {
        $lnk.TargetPath = Join-Path $InstallDir $GameExe
    } else {
        $godot = Get-ChildItem (Join-Path $InstallDir "godot") -Filter "Godot_v*_win64.exe" | Select-Object -First 1
        $lnk.TargetPath       = $godot.FullName
        $lnk.Arguments        = "--path `"$InstallDir\game`""
    }
    $lnk.WorkingDirectory = $InstallDir
    $lnk.IconLocation     = "$($lnk.TargetPath),0"
    $lnk.Description      = "SMW LAN World — co-op LAN platformer"
    $lnk.Save()
}

$desktopPath   = [Environment]::GetFolderPath("Desktop")
$startMenuPath = Join-Path $env:APPDATA "Microsoft\Windows\Start Menu\Programs"
New-LaunchShortcut (Join-Path $desktopPath "SMW LAN World.lnk")
Invoke-OrDryRun "ensure Start Menu Programs dir exists" { New-Item -ItemType Directory -Force -Path $startMenuPath | Out-Null }
New-LaunchShortcut (Join-Path $startMenuPath "SMW LAN World.lnk")

if ($DryRun) { Write-Host "[dry-run] done — nothing was written or downloaded." }
else { Write-Step "Installed! Find 'SMW LAN World' on your Desktop / Start Menu." }