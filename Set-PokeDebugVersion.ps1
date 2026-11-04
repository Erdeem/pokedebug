#Requires -Version 5.1
[CmdletBinding()]
param(
    [Parameter(Position = 0)]
    [string]$NewVersion,
    [switch]$NoBuild
)

$ErrorActionPreference = "Stop"
Set-Location $PSScriptRoot

# 1. Determine Current Version
$headerPath = Join-Path $PSScriptRoot "Source Code\00_header.rb"
if (-not (Test-Path -LiteralPath $headerPath -PathType Leaf)) {
    throw "Source Code\00_header.rb not found."
}

$headerContent = [System.IO.File]::ReadAllText($headerPath, [System.Text.Encoding]::UTF8)
if ($headerContent -match "VERSION\s*=\s*['""]([^'""]+)['""]") {
    $currentVersion = $matches[1]
} else {
    throw "Could not determine current version from 00_header.rb."
}

# 2. Prompt for New Version if not provided
if ([string]::IsNullOrWhiteSpace($NewVersion)) {
    Write-Host ("Current PokeDebug Version: {0}" -f $currentVersion) -ForegroundColor Cyan
    $prompt = Read-Host "Enter new version (e.g. 3.5.2)"
    $NewVersion = $prompt.Trim()
} else {
    $NewVersion = $NewVersion.Trim()
}

if ([string]::IsNullOrWhiteSpace($NewVersion)) {
    Write-Host "No version entered. Aborting." -ForegroundColor Yellow
    exit 1
}

if ($NewVersion -notmatch '^\d+\.\d+\.\d+') {
    throw "Invalid version format: '$NewVersion'. Expected format like '3.5.2'."
}

if ($NewVersion -eq $currentVersion) {
    Write-Host ("Version is already {0}. No changes needed." -f $NewVersion) -ForegroundColor Yellow
    exit 0
}

Write-Host ("Bumping PokeDebug version: {0} -> {1}" -f $currentVersion, $NewVersion) -ForegroundColor Green

# 3. Update Source Code\00_header.rb
$headerContent = [regex]::Replace($headerContent, "VERSION\s*=\s*['""][^'""]+['""]", "VERSION = '$NewVersion'")
[System.IO.File]::WriteAllText($headerPath, $headerContent, [System.Text.Encoding]::UTF8)
Write-Host "  [OK] Updated Source Code\00_header.rb" -ForegroundColor Gray

# 4. Update Source Code\preload_menu.rb
$preloadPath = Join-Path $PSScriptRoot "Source Code\preload_menu.rb"
if (Test-Path -LiteralPath $preloadPath -PathType Leaf) {
    $preloadContent = [System.IO.File]::ReadAllText($preloadPath, [System.Text.Encoding]::UTF8)
    $preloadContent = [regex]::Replace($preloadContent, 'VERSION\s*=\s*"[^"]+"\.', ('VERSION = "{0}".' -f $NewVersion))
    [System.IO.File]::WriteAllText($preloadPath, $preloadContent, [System.Text.Encoding]::UTF8)
    Write-Host "  [OK] Updated Source Code\preload_menu.rb" -ForegroundColor Gray
}

# 5. Update Source Code\Install.ps1
$installPath = Join-Path $PSScriptRoot "Source Code\Install.ps1"
if (Test-Path -LiteralPath $installPath -PathType Leaf) {
    $installContent = [System.IO.File]::ReadAllText($installPath, [System.Text.Encoding]::UTF8)
    $installContent = [regex]::Replace($installContent, '\$PokeDebugInstallerVersion\s*=\s*"[^"]+"', ('$PokeDebugInstallerVersion = "{0}"' -f $NewVersion))
    $installContent = [regex]::Replace($installContent, '\$installedVer\s*=\s*"[^"]+"', ('$installedVer = "{0}"' -f $NewVersion))
    [System.IO.File]::WriteAllText($installPath, $installContent, [System.Text.Encoding]::UTF8)
    Write-Host "  [OK] Updated Source Code\Install.ps1" -ForegroundColor Gray
}

# 6. Update Build-Master.ps1 (Window title)
$buildMasterPath = Join-Path $PSScriptRoot "Build-Master.ps1"
if (Test-Path -LiteralPath $buildMasterPath -PathType Leaf) {
    $buildMasterContent = [System.IO.File]::ReadAllText($buildMasterPath, [System.Text.Encoding]::UTF8)
    $buildMasterContent = [regex]::Replace($buildMasterContent, "title\s+PokeDebug Installer\s+[0-9a-zA-Z\.\-]+", ('title  PokeDebug Installer {0}' -f $NewVersion))
    [System.IO.File]::WriteAllText($buildMasterPath, $buildMasterContent, [System.Text.Encoding]::UTF8)
    Write-Host "  [OK] Updated Build-Master.ps1" -ForegroundColor Gray
}

# 7. Update README.md
$readmePath = Join-Path $PSScriptRoot "README.md"
if (Test-Path -LiteralPath $readmePath -PathType Leaf) {
    $readmeContent = [System.IO.File]::ReadAllText($readmePath, [System.Text.Encoding]::UTF8)
    $escapedCurrent = [regex]::Escape($currentVersion)
    $readmeContent = [regex]::Replace($readmeContent, ('# PokeDebug\s+' + $escapedCurrent), ('# PokeDebug ' + $NewVersion))
    $readmeContent = [regex]::Replace($readmeContent, ('PokeDebug\s+' + $escapedCurrent), ('PokeDebug ' + $NewVersion))
    [System.IO.File]::WriteAllText($readmePath, $readmeContent, [System.Text.Encoding]::UTF8)
    Write-Host "  [OK] Updated README.md" -ForegroundColor Gray
}

# 8. Regenerate Source Code\pokedebug_menu.rb
$generatorPath = Join-Path $PSScriptRoot "Generate-PokeDebugMenu.ps1"
if (Test-Path -LiteralPath $generatorPath -PathType Leaf) {
    Write-Host "Regenerating monolithic menu..." -ForegroundColor Cyan
    & $generatorPath
}

# 9. Build Master & Public release bundles unless -NoBuild requested
if (-not $NoBuild) {
    Write-Host "Building PokeDebug_Installer.cmd..." -ForegroundColor Cyan
    & (Join-Path $PSScriptRoot "Build-Master.ps1") -SkipMenuGeneration

    $build2Path = Join-Path $PSScriptRoot "Build-Master-2.ps1"
    if (Test-Path -LiteralPath $build2Path -PathType Leaf) {
        Write-Host "Building PokeDebug_Installer_Release.cmd..." -ForegroundColor Cyan
        & $build2Path
    }
}

Write-Host ("Successfully set PokeDebug version to {0}." -f $NewVersion) -ForegroundColor Green
