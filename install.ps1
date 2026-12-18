<#
.SYNOPSIS
    Installs the ViceCam Luau mod into the VISE scripts folder beside vodka.exe.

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
    Write-Host "Carried your CoilCam settings over to ViceCam."
}
Remove-Item -LiteralPath (Join-Path $Target "coilcam.luau") -Force -ErrorAction SilentlyContinue
Get-ChildItem -LiteralPath $libTarget -Filter "coilcam_*.luau" -ErrorAction SilentlyContinue | Remove-Item -Force
Remove-Item -LiteralPath (Join-Path $Target "coilcam_fonts") -Recurse -Force -ErrorAction SilentlyContinue

Copy-Item -LiteralPath (Join-Path $source "vicecam.luau") -Destination $Target -Force
Get-ChildItem -LiteralPath (Join-Path $source "lib") -Filter "vicecam_*.luau" | ForEach-Object {
    Copy-Item -LiteralPath $_.FullName -Destination $libTarget -Force
}
Remove-Item -LiteralPath (Join-Path $libTarget "vicecam_arrival.luau") -Force -ErrorAction SilentlyContinue

# The overlay menu uses Segoe UI like VISE Menu. VISE only loads fonts from under scripts\,
# so copy this PC's own copy there. Without it the menu uses the overlay's default font.
$fontTarget = Join-Path $Target "vicecam_fonts"
New-Item -ItemType Directory -Force -Path $fontTarget | Out-Null
foreach ($font in @("segoeui.ttf", "segoeuib.ttf")) {
    $fontSource = Join-Path $env:WINDIR "Fonts\$font"
    if (Test-Path -LiteralPath $fontSource) {
        Copy-Item -LiteralPath $fontSource -Destination $fontTarget -Force
    } else {
        Write-Warning "$font not found in $env:WINDIR\Fonts; the ViceCam menu will use the default font."
    }
}

Write-Host "ViceCam installed to $Target"
Write-Host "In game: Page Up opens the menu, Page Down toggles ViceCam while in a vehicle."
