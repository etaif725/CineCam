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
New-Item -ItemType Directory -Force -Path $dataDir | Out-Null
$newSettings = Join-Path $dataDir "cinecam.json"
foreach ($oldName in @("vicecam.json", "coilcam.json")) {
    $oldSettings = Join-Path $dataDir $oldName
    if ((Test-Path -LiteralPath $oldSettings) -and -not (Test-Path -LiteralPath $newSettings)) {
        Copy-Item -LiteralPath $oldSettings -Destination $newSettings
        Write-Host "Carried your earlier camera settings over to CineCam."
        break
    }
}

# VISE lists every entry script by file name. Drop the old ViceCam and CoilCam files
# so the menu shows cinecam.luau and the old scripts cannot load beside it.
Remove-Item -LiteralPath (Join-Path $Target "coilcam.luau") -Force -ErrorAction SilentlyContinue
Remove-Item -LiteralPath (Join-Path $Target "vicecam.luau") -Force -ErrorAction SilentlyContinue
Get-ChildItem -LiteralPath $libTarget -Filter "coilcam_*.luau" -ErrorAction SilentlyContinue | Remove-Item -Force
Get-ChildItem -LiteralPath $libTarget -Filter "vicecam_*.luau" -ErrorAction SilentlyContinue | Remove-Item -Force
Get-ChildItem -LiteralPath $Target -Filter "vicecam_*.luau" -ErrorAction SilentlyContinue | Remove-Item -Force
Remove-Item -LiteralPath (Join-Path $Target "coilcam_fonts") -Recurse -Force -ErrorAction SilentlyContinue
Remove-Item -LiteralPath (Join-Path $Target "vicecam_fonts") -Recurse -Force -ErrorAction SilentlyContinue
Remove-Item -LiteralPath (Join-Path $Target "vicecam_ui") -Recurse -Force -ErrorAction SilentlyContinue

Copy-Item -LiteralPath (Join-Path $source "cinecam.luau") -Destination $Target -Force
$shippedLibs = @{}
Get-ChildItem -LiteralPath (Join-Path $source "lib") -Filter "cinecam_*.luau" | ForEach-Object {
    Copy-Item -LiteralPath $_.FullName -Destination $libTarget -Force
    $shippedLibs[$_.Name] = $true
}
# Drop library files this release no longer ships, including modules retired after 1.3.
Get-ChildItem -LiteralPath $libTarget -Filter "cinecam_*.luau" -ErrorAction SilentlyContinue | ForEach-Object {
    if (-not $shippedLibs.ContainsKey($_.Name)) {
        Remove-Item -LiteralPath $_.FullName -Force
    }
}
# VISE loads every .luau in the scripts folder. A leftover module beside the entry script would run twice.
Get-ChildItem -LiteralPath $Target -Filter "cinecam_*.luau" -ErrorAction SilentlyContinue | Remove-Item -Force

$uiSource = Join-Path $source "cinecam_ui"
$uiTarget = Join-Path $Target "cinecam_ui"
$docsUi = Join-Path $PSScriptRoot "docs\screenshots"
if (Test-Path -LiteralPath $uiSource) {
    New-Item -ItemType Directory -Force -Path $uiTarget | Out-Null
    # New CineCam logos live in docs/screenshots. Copy them into the UI folder so a
    # later install cannot ship the old ViceCam art if those files were left behind.
    $logoMap = @{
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
    # Keep the original banner and logo files. VISE picture_load allows 2048 px
    # a side, so the UI kit also gets a *_fit.png copy when the original is larger.
    Add-Type -AssemblyName System.Drawing
    Get-ChildItem -LiteralPath $uiSource -Filter "CineCam_*.png" | Where-Object { $_.Name -notlike "*_fit.png" } | ForEach-Object {
        $img = [System.Drawing.Image]::FromFile($_.FullName)
        try {
            $w = $img.Width
            $h = $img.Height
            if ([Math]::Max($w, $h) -gt 2048) {
                $scale = 2048.0 / [Math]::Max($w, $h)
                $nw = [Math]::Max(1, [int][Math]::Round($w * $scale))
                $nh = [Math]::Max(1, [int][Math]::Round($h * $scale))
                $bmp = New-Object System.Drawing.Bitmap $nw, $nh
                $g = [System.Drawing.Graphics]::FromImage($bmp)
                $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
                $g.DrawImage($img, 0, 0, $nw, $nh)
                $g.Dispose()
                $fitName = [System.IO.Path]::GetFileNameWithoutExtension($_.Name) + "_fit.png"
                $fitPath = Join-Path $uiSource $fitName
                $bmp.Save($fitPath, [System.Drawing.Imaging.ImageFormat]::Png)
                $bmp.Dispose()
            }
        } finally {
            $img.Dispose()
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
$fontTarget = Join-Path $Target "cinecam_fonts"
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
