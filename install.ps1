<#
.SYNOPSIS
    Installs the CineCam Luau mod into the VISE scripts folder beside vodka.exe.

.PARAMETER Target
    The VISE scripts folder. Defaults to %LOCALAPPDATA%\VODKA\scripts.

.EXAMPLE
    .\install.ps1
    .\install.ps1 -Target "D:\Portable\VODKA\scripts"
#>
param(
    [string]$Target = (Join-Path $env:LOCALAPPDATA "VODKA\scripts")
)

$ErrorActionPreference = "Stop"

$source = Join-Path $PSScriptRoot "src\scripts"
if (-not (Test-Path -LiteralPath $source)) {
    throw "Source folder not found: $source"
}

$runnerDir = Split-Path -Parent $Target
if (-not (Test-Path -LiteralPath (Join-Path $runnerDir "vodka.exe"))) {
    Write-Warning "vodka.exe was not found in $runnerDir. Pass -Target with the scripts folder beside vodka.exe."
}
if (-not (Test-Path -LiteralPath (Join-Path $runnerDir "vise_core.dll"))) {
    Write-Warning "VISE is not installed in $runnerDir. Install it from the VODKA launcher (Mods > VISE) first, or the scripts will not load."
}
if (-not (Test-Path -LiteralPath (Join-Path $runnerDir "plugins\vise-luau.asi"))) {
    Write-Warning "plugins\vise-luau.asi is missing. Luau scripts need it; enable it in Mods > VISE."
}

$libTarget = Join-Path $Target "lib"
New-Item -ItemType Directory -Force -Path $libTarget | Out-Null

$dataDir = Join-Path $Target ".data"
$oldSettings = Join-Path $dataDir "coilcam.json"
$newSettings = Join-Path $dataDir "vicecam.json"
if ((Test-Path -LiteralPath $oldSettings) -and -not (Test-Path -LiteralPath $newSettings)) {
    Copy-Item -LiteralPath $oldSettings -Destination $newSettings
    Write-Host "Carried your CoilCam settings over to CineCam."
}
Remove-Item -LiteralPath (Join-Path $Target "coilcam.luau") -Force -ErrorAction SilentlyContinue
Get-ChildItem -LiteralPath $libTarget -Filter "coilcam_*.luau" -ErrorAction SilentlyContinue | Remove-Item -Force
Remove-Item -LiteralPath (Join-Path $Target "coilcam_fonts") -Recurse -Force -ErrorAction SilentlyContinue

Copy-Item -LiteralPath (Join-Path $source "vicecam.luau") -Destination $Target -Force
$shippedLibs = @{}
Get-ChildItem -LiteralPath (Join-Path $source "lib") -Filter "vicecam_*.luau" | ForEach-Object {
    Copy-Item -LiteralPath $_.FullName -Destination $libTarget -Force
    $shippedLibs[$_.Name] = $true
}
# Drop library files this release no longer ships, including modules retired after 1.3.
Get-ChildItem -LiteralPath $libTarget -Filter "vicecam_*.luau" -ErrorAction SilentlyContinue | ForEach-Object {
    if (-not $shippedLibs.ContainsKey($_.Name)) {
        Remove-Item -LiteralPath $_.FullName -Force
    }
}
# VISE loads every .luau in the scripts folder. A leftover module beside the entry script would run twice.
Get-ChildItem -LiteralPath $Target -Filter "vicecam_*.luau" -ErrorAction SilentlyContinue | Remove-Item -Force

$uiSource = Join-Path $source "vicecam_ui"
$uiTarget = Join-Path $Target "vicecam_ui"
$docsUi = Join-Path $PSScriptRoot "docs\screenshots"
if (Test-Path -LiteralPath $uiSource) {
    New-Item -ItemType Directory -Force -Path $uiTarget | Out-Null
    # New CineCam logos live in docs/screenshots. Copy them into the UI folder so a
    # later install cannot ship the old ViceCam art if those files were left behind.
    $logoMap = @{
        "ViceCam_logo.png" = "CineCam_logo.png"
        "ViceCam_xmas_logo.png" = "CineCam_xmas_logo.png"
        "CineCam_logo.png" = "CineCam_logo.png"
        "CineCam_xmas_logo.png" = "CineCam_xmas_logo.png"
    }
    foreach ($pair in $logoMap.GetEnumerator()) {
        $fromDocs = Join-Path $docsUi $pair.Key
        if (Test-Path -LiteralPath $fromDocs) {
            Copy-Item -LiteralPath $fromDocs -Destination (Join-Path $uiSource $pair.Value) -Force
        }
    }
    $wwwMedia = Join-Path $docsUi "CineCam-www\media"
    $wwwMap = @{
        "logo.png" = "CineCam_logo.png"
        "xlogo.png" = "CineCam_xmas_logo.png"
        "ny-logo.png" = "CineCam_ny_logo.png"
        "ny-banner.png" = "CineCam_ny_banner.png"
        "banner.png" = "CineCam_banner.png"
        "holiday-banner.png" = "CineCam_xmas_banner.png"
    }
    foreach ($pair in $wwwMap.GetEnumerator()) {
        $fromWww = Join-Path $wwwMedia $pair.Key
        if (Test-Path -LiteralPath $fromWww) {
            Copy-Item -LiteralPath $fromWww -Destination (Join-Path $uiSource $pair.Value) -Force
        }
    }
    $shippedUi = @{}
    Get-ChildItem -LiteralPath $uiSource -Filter "*.png" | ForEach-Object {
        # Old ViceCam art must not be copied back in if it was left in the source folder.
        if ($_.Name -like "ViceCam_*") {
            return
        }
        $dest = Join-Path $uiTarget $_.Name
        # Write a fresh file so a live VISE session cannot keep the old texture bytes.
        if (Test-Path -LiteralPath $dest) {
            Remove-Item -LiteralPath $dest -Force
        }
        Copy-Item -LiteralPath $_.FullName -Destination $dest -Force
        $shippedUi[$_.Name] = $true
    }
    # The menu now draws CineCam_*.png. Remove ViceCam_*.png and any other leftover art.
    Get-ChildItem -LiteralPath $uiTarget -File -ErrorAction SilentlyContinue | ForEach-Object {
        if (-not $shippedUi.ContainsKey($_.Name)) {
            Remove-Item -LiteralPath $_.FullName -Force
        }
    }
}

# The overlay menu uses Segoe UI like VISE Menu. VISE only loads fonts from under scripts\,
# so copy this PC's own copy there. Without it the menu uses the overlay's default font.
$fontTarget = Join-Path $Target "vicecam_fonts"
New-Item -ItemType Directory -Force -Path $fontTarget | Out-Null
foreach ($font in @("segoeui.ttf", "segoeuib.ttf")) {
    $fontSource = Join-Path $env:WINDIR "Fonts\$font"
    if (Test-Path -LiteralPath $fontSource) {
        Copy-Item -LiteralPath $fontSource -Destination $fontTarget -Force
    } else {
        Write-Warning "$font not found in $env:WINDIR\Fonts; the CineCam menu will use the default font."
    }
}

Write-Host "CineCam installed to $Target"
Write-Host "In game: F2 opens the menu, F3 toggles CineCam while in a vehicle."
