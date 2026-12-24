<#
.SYNOPSIS
    Installs the CineCam Luau mod into the VISE scripts folder.

.PARAMETER Target
    The VISE scripts folder. When omitted, the installer looks for VISE on this PC.

.PARAMETER Quiet
    Skip the menus. Used for updates and tests. Existing settings stay put.

.EXAMPLE
    .\install.ps1
    .\install.ps1 -Target "D:\VISE\scripts"
#>
param(
    [string]$Target = "",
    [switch]$Quiet
)

$ErrorActionPreference = "Stop"
try {
    [Console]::OutputEncoding = [System.Text.Encoding]::UTF8
    $OutputEncoding = [Console]::OutputEncoding
} catch { }
try {
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
} catch { }
$here = $PSScriptRoot
. (Join-Path $here "install_ui.ps1")

$script:UiVersion = Get-CineCamVersion $here
$interactive = -not $Quiet -and [Environment]::UserInteractive

function Test-ViseScripts([string]$Scripts) {
    if ([string]::IsNullOrWhiteSpace($Scripts)) { return $false }
    if (-not (Test-Path -LiteralPath $Scripts)) { return $false }
    $root = Split-Path -Parent $Scripts
    return (Test-Path -LiteralPath (Join-Path $root "vise_core.dll"))
}

function Resolve-ScriptsPath([string]$Path) {
    if ([string]::IsNullOrWhiteSpace($Path)) { return $null }
    $clean = $Path.Trim().Trim('"')
    if (Test-ViseScripts $clean) { return (Resolve-Path -LiteralPath $clean).Path }
    $nested = Join-Path $clean "scripts"
    if (Test-ViseScripts $nested) { return (Resolve-Path -LiteralPath $nested).Path }
    if ((Split-Path -Leaf $clean) -eq "scripts" -and (Test-Path -LiteralPath $clean)) {
        return (Resolve-Path -LiteralPath $clean).Path
    }
    return $null
}

function Find-ViseScripts {
    $found = New-Object System.Collections.Generic.List[string]
    $roots = New-Object System.Collections.Generic.List[string]
    if ($env:LOCALAPPDATA -and (Test-Path -LiteralPath $env:LOCALAPPDATA)) {
        $roots.Add(@{ path = $env:LOCALAPPDATA; depth = 4 })
    }
    Get-PSDrive -PSProvider FileSystem -ErrorAction SilentlyContinue | ForEach-Object {
        if ($_.Root -and (Test-Path -LiteralPath $_.Root)) {
            $roots.Add(@{ path = $_.Root; depth = 4 })
        }
    }
    $seenRoot = @{}
    foreach ($root in $roots) {
        $key = $root.path.TrimEnd('\')
        if ($seenRoot.ContainsKey($key)) { continue }
        $seenRoot[$key] = $true
        Get-ChildItem -LiteralPath $root.path -Filter "vise_core.dll" -Recurse -Depth $root.depth -File -ErrorAction SilentlyContinue |
            Where-Object { $_.FullName -notmatch '\\Windows\\' } |
            ForEach-Object {
                $scripts = Join-Path $_.DirectoryName "scripts"
                if (-not $found.Contains($scripts)) { $found.Add($scripts) }
            }
    }
    return @($found)
}

function Read-SettingsMap([string]$Path) {
    $map = @{}
    if (-not (Test-Path -LiteralPath $Path)) { return $map }
    $raw = Get-Content -LiteralPath $Path -Raw -Encoding UTF8
    if ([string]::IsNullOrWhiteSpace($raw)) { return $map }
    $obj = $raw | ConvertFrom-Json
    foreach ($prop in $obj.PSObject.Properties) {
        $map[$prop.Name] = $prop.Value
    }
    return $map
}

function Write-SettingsMap([string]$Path, [hashtable]$Map) {
    $ordered = [ordered]@{}
    foreach ($key in ($Map.Keys | Sort-Object)) {
        $ordered[$key] = $Map[$key]
    }
    $json = $ordered | ConvertTo-Json -Depth 8
    $utf8 = New-Object System.Text.UTF8Encoding $false
    [System.IO.File]::WriteAllText($Path, $json + "`n", $utf8)
}

function Read-ShareConfig {
    $path = Join-Path $here "install_share.json"
    if (-not (Test-Path -LiteralPath $path)) { return $null }
    try {
        $cfg = Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json
    } catch {
        return $null
    }
    if ([string]::IsNullOrWhiteSpace($cfg.share_url)) {
        return $null
    }
    return $cfg
}

function Get-Sha256Hex([string]$Text) {
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        $bytes = $sha.ComputeHash([System.Text.Encoding]::UTF8.GetBytes($Text))
        return ([System.BitConverter]::ToString($bytes) -replace "-", "").ToLowerInvariant()
    } finally {
        $sha.Dispose()
    }
}

function Get-CanonicalAnswers([hashtable]$Answers) {
    $kept = if ([bool]$Answers.kept) { "true" } else { "false" }
    $answered = if ([bool]$Answers.answered) { "true" } else { "false" }
    return '{"answered_setup":' + $answered +
        ',"cars":"' + [string]$Answers.cars +
        '","input":"' + [string]$Answers.input +
        '","kept_settings":' + $kept +
        ',"lang":"' + [string]$Answers.lang +
        '","preset":"' + [string]$Answers.preset +
        '","version":"' + [string]$Answers.version + '"}'
}

function Send-InstallAnswers([hashtable]$Answers) {
    $cfg = Read-ShareConfig
    if ($null -eq $cfg) { return $false }
    $base = $cfg.share_url.TrimEnd("/")
    $canonical = Get-CanonicalAnswers $Answers
    try {
        $ticket = Invoke-RestMethod -Method Post -Uri ($base + "/token") -ContentType "application/json" -Body "{}"
        if ([string]::IsNullOrWhiteSpace($ticket.token) -or -not $ticket.exp) { return $false }
        $exp = [int]$ticket.exp
        $hash = Get-Sha256Hex ($ticket.token + "`n" + $exp + "`n" + $canonical)
        $payload = '{"token":"' + $ticket.token + '","exp":' + $exp + ',"hash":"' + $hash + '","answers":' + $canonical + "}"
        Invoke-RestMethod -Method Post -Uri ($base + "/share") -ContentType "application/json" -Body $payload | Out-Null
        return $true
    } catch {
        return $false
    }
}

$legacyDefault = Join-Path $env:LOCALAPPDATA "VODKA\scripts"

if ($interactive) {
    Show-Splash -Animate
    Write-Ui (T "privacy") DarkGray
    Write-Host ""
    $langs = @(
        @{ code = "en"; name = "English" },
        @{ code = "es"; name = "Español" },
        @{ code = "ru"; name = "Русский" },
        @{ code = "uk"; name = "Українська" },
        @{ code = "fr"; name = "Français" },
        @{ code = "de"; name = "Deutsch" },
        @{ code = "pt"; name = "Português" }
    )
    Write-Ui "Language / Idioma / Langue / Sprache" Cyan
    for ($i = 0; $i -lt $langs.Count; $i++) {
        Write-Host ("  " + ($i + 1) + "  " + $langs[$i].name)
    }
    $langPick = Read-Choice "Type a number, then press Enter." 1 $langs.Count 1
    $script:UiLang = $langs[$langPick - 1].code
    $setupLang = $script:UiLang
}

if ([string]::IsNullOrWhiteSpace($Target)) {
    if ($interactive) { Write-Ui (T "looking") Cyan }
    $hits = @(Find-ViseScripts)
    if ($hits.Count -eq 0 -and (Test-ViseScripts $legacyDefault)) {
        $hits = @($legacyDefault)
    }
    if ($hits.Count -eq 1) {
        $Target = $hits[0]
        if ($interactive) {
            Write-Ui (T "found_one") Green
            Write-Host ("  " + $Target)
        }
    } elseif ($hits.Count -gt 1) {
        if (-not $interactive) {
            throw "More than one VISE scripts folder was found. Pass -Target."
        }
        Write-Ui (T "found_many") Cyan
        for ($i = 0; $i -lt $hits.Count; $i++) {
            Write-Host ("  " + ($i + 1) + "  " + $hits[$i])
        }
        $pick = Read-Choice (T "pick_folder") 1 $hits.Count 1
        $Target = $hits[$pick - 1]
    } else {
        if (-not $interactive) {
            throw "VISE scripts folder was not found. Pass -Target."
        }
        while ($true) {
            Write-Ui (T "drag") Yellow
            $typed = Read-Host
            $resolved = Resolve-ScriptsPath $typed
            if ($resolved) {
                $Target = $resolved
                break
            }
            Write-Ui (T "bad_folder") Red
        }
    }
} else {
    $resolved = Resolve-ScriptsPath $Target
    if ($resolved) { $Target = $resolved }
}

$source = Join-Path $here "src\scripts"
if (-not (Test-Path -LiteralPath $source)) {
    throw "Source folder not found: $source"
}

$runnerDir = Split-Path -Parent $Target
$viseOk = Test-Path -LiteralPath (Join-Path $runnerDir "vise_core.dll")
$luauOk = Test-Path -LiteralPath (Join-Path $runnerDir "plugins\vise-luau.asi")

if ($interactive) {
    Write-Host ""
    if ($viseOk) { Write-Ui (T "vise_ok") Green } else { Write-Ui (T "vise_missing") Red }
    if ($luauOk) { Write-Ui (T "luau_ok") Green } else { Write-Ui (T "luau_missing") Red }
    if (-not $viseOk -or -not $luauOk) {
        $go = Ask-YesNo (T "continue_anyway") (T "yes") (T "no") 2
        if (-not $go) {
            Write-Ui (T "cancelled") Yellow
            exit 1
        }
    }
} else {
    if (-not $viseOk) {
        Write-Warning "VISE is not installed in $runnerDir. Install VISE 0.9.8 first, or the scripts will not load. Pass -Target with the VISE scripts folder if this is not it."
    }
    if (-not $luauOk) {
        Write-Warning "plugins\vise-luau.asi is missing. Luau scripts need it; enable vise-luau.asi in VISE."
    }
}

$setup = @{
    lang = "en"
    input = "controller"
    cars = "auto"
    preset = "b:cinematic"
    kept = $false
}
if ($interactive) { $setup.lang = $setupLang }

$dataDir = Join-Path $Target ".data"
New-Item -ItemType Directory -Force -Path $dataDir | Out-Null
Remove-Item -LiteralPath (Join-Path $dataDir "cinecam-install.log") -Force -ErrorAction SilentlyContinue
$newSettings = Join-Path $dataDir "cinecam.json"
foreach ($oldName in @("vicecam.json", "coilcam.json")) {
    $oldSettings = Join-Path $dataDir $oldName
    if ((Test-Path -LiteralPath $oldSettings) -and -not (Test-Path -LiteralPath $newSettings)) {
        Copy-Item -LiteralPath $oldSettings -Destination $newSettings
        if ($interactive) { Write-Host "Carried your earlier camera settings over to CineCam." }
        break
    }
}

$hadSettings = Test-Path -LiteralPath $newSettings
$askSetup = $interactive -and -not $hadSettings
if ($interactive -and $hadSettings) {
    $keep = Ask-YesNo (T "keep_title") (T "keep_yes") (T "keep_no") 1
    $askSetup = -not $keep
    $setup.kept = $keep
}

if ($askSetup) {
    Write-Host ""
    Write-Ui (T "input_title") Cyan
    Write-Host ("  1  " + (T "input_pad"))
    Write-Host ("  2  " + (T "input_mkb"))
    Write-Ui ((T "mkb_warn") -f $script:UiVersion) Red
    Write-Ui (T "input_default") DarkGray
    $inputPick = Read-Choice (T "pick_folder") 1 2 1
    $setup.input = if ($inputPick -eq 2) { "mkb" } else { "controller" }

    $carsOn = Ask-YesNo (T "cars_title") (T "cars_yes") (T "cars_no") 1
    $setup.cars = if ($carsOn) { "auto" } else { "hotkey" }

    $views = @(
        @{ key = "b:cinematic"; name = "Cinematic chase" },
        @{ key = "b:street_chase"; name = "Street chase" },
        @{ key = "b:low_tight"; name = "Low and tight" },
        @{ key = "b:coil_v15"; name = "Coil V15" },
        @{ key = "b:rider_close"; name = "Rider close" },
        @{ key = "b:rider_far"; name = "Rider far" },
        @{ key = "b:scooter"; name = "Scooter" },
        @{ key = "b:fly_drone"; name = "Flying drone" },
        @{ key = "b:fly_drone_dyn"; name = "Dynamic drone" },
        @{ key = "b:chopper_chase"; name = "Chopper chase" }
    )
    Write-Host ""
    Write-Ui (T "view_title") Cyan
    Write-Ui (T "view_note") DarkGray
    for ($i = 0; $i -lt $views.Count; $i++) {
        Write-Host ("  " + ($i + 1) + "  " + $views[$i].name)
    }
    $viewPick = Read-Choice (T "pick_folder") 1 $views.Count 1
    $setup.preset = $views[$viewPick - 1].key
}

if ($interactive) {
    Write-Host ""
    Write-Ui (T "installing") Cyan
}

$libTarget = Join-Path $Target "lib"
New-Item -ItemType Directory -Force -Path $libTarget | Out-Null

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
$docsUi = Join-Path $here "docs\screenshots"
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

if ($askSetup -or (-not $hadSettings -and -not $interactive)) {
    $map = Read-SettingsMap $newSettings
    if (-not $hadSettings) {
        $map["ui_lang"] = $setup.lang
        $map["cam_input"] = $setup.input
        $map["cam_autocenter"] = if ($setup.input -eq "mkb") { "off" } else { "console" }
        $map["cam_mode"] = $setup.cars
        $map["cam_enabled"] = $true
        $map["camera_preset"] = $setup.preset
        Write-SettingsMap $newSettings $map
    } elseif ($askSetup) {
        $map["ui_lang"] = $setup.lang
        $map["cam_input"] = $setup.input
        $map["cam_autocenter"] = if ($setup.input -eq "mkb") { "off" } else { "console" }
        $map["cam_mode"] = $setup.cars
        $map["camera_preset"] = $setup.preset
        Write-SettingsMap $newSettings $map
    }
}

if ($interactive) {
    Write-Ui (T "done") Green
    Write-Host ("  " + $Target)
    Write-Ui (T "play") Gray
    Write-Host ""
    Write-Ui (T "share_help") DarkGray
    Write-Host ("  version: " + $script:UiVersion)
    Write-Host ("  lang: " + $setup.lang)
    if ($askSetup) {
        Write-Host ("  input: " + $setup.input)
        Write-Host ("  cars: " + $setup.cars)
        Write-Host ("  preset: " + $setup.preset)
    } else {
        Write-Host ("  " + (T "share_kept"))
    }
    $share = Ask-YesNo (T "share_title") (T "share_yes") (T "share_no") 2
    if ($share) {
        $sent = Send-InstallAnswers @{
            version = $script:UiVersion
            lang = $setup.lang
            input = $(if ($askSetup) { $setup.input } else { "" })
            cars = $(if ($askSetup) { $setup.cars } else { "" })
            preset = $(if ($askSetup) { $setup.preset } else { "" })
            kept = [bool]$setup.kept
            answered = [bool]$askSetup
        }
        if ($sent) { Write-Ui (T "share_sent") Green } else { Write-Ui (T "share_fail") Yellow }
    } else {
        Write-Ui (T "share_skip") DarkGray
    }
} else {
    Write-Host "CineCam installed to $Target"
    Write-Host "In game: F2 opens the menu, F3 toggles CineCam while in a vehicle."
}
