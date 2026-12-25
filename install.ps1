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

function Hide-InstallConsole {
    try {
        if (-not ("CineCamConsole" -as [type])) {
            Add-Type -Namespace CineCam -Name Console -MemberDefinition @"
[DllImport("kernel32.dll")]
public static extern IntPtr GetConsoleWindow();
[DllImport("user32.dll")]
public static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);
"@
        }
        $hwnd = [CineCam.Console]::GetConsoleWindow()
        if ($hwnd -ne [IntPtr]::Zero) {
            [void][CineCam.Console]::ShowWindow($hwnd, 0)
        }
    } catch { }
}

if (-not $Quiet) {
    Hide-InstallConsole
}

try {
    [Console]::OutputEncoding = [System.Text.Encoding]::UTF8
    $OutputEncoding = [Console]::OutputEncoding
} catch { }
try {
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
} catch { }
$here = $PSScriptRoot
. (Join-Path $here "install_ui.ps1")
. (Join-Path $here "install_gui.ps1")

$script:UiVersion = Get-CineCamVersion $here
$interactive = -not $Quiet -and [Environment]::UserInteractive
if ($interactive -and [Threading.Thread]::CurrentThread.GetApartmentState() -ne "STA") {
    $relaunch = @(
        "-NoProfile", "-STA", "-WindowStyle", "Hidden",
        "-ExecutionPolicy", "Bypass",
        "-File", $PSCommandPath
    )
    if (-not [string]::IsNullOrWhiteSpace($Target)) {
        $relaunch += @("-Target", $Target)
    }
    $proc = Start-Process -FilePath "powershell.exe" -ArgumentList $relaunch -WindowStyle Hidden -Wait -PassThru
    exit $proc.ExitCode
}

function Test-JunkVisePath([string]$Path) {
    if ([string]::IsNullOrWhiteSpace($Path)) { return $true }
    return [bool]($Path -match '(?i)(\\Temp\\|\\tmp\\|\\Windows\\|\\\$Recycle\.Bin\\|\\System Volume Information\\)')
}

function Test-ViseScripts([string]$Scripts) {
    if ([string]::IsNullOrWhiteSpace($Scripts)) { return $false }
    if (-not (Test-Path -LiteralPath $Scripts)) { return $false }
    $root = Split-Path -Parent $Scripts
    $dll = Join-Path $root "vise_core.dll"
    if (-not (Test-Path -LiteralPath $dll)) { return $false }
    try {
        if ((Get-Item -LiteralPath $dll).Length -lt 1000000) { return $false }
    } catch {
        return $false
    }
    return $true
}

function Resolve-ScriptsPath([string]$Path) {
    if ([string]::IsNullOrWhiteSpace($Path)) { return $null }
    $clean = $Path.Trim().Trim('"')
    if (-not (Test-Path -LiteralPath $clean)) { return $null }
    if (Test-ViseScripts $clean) { return (Resolve-Path -LiteralPath $clean).Path }
    $nested = Join-Path $clean "scripts"
    if (Test-ViseScripts $nested) { return (Resolve-Path -LiteralPath $nested).Path }
    return $null
}

function Find-ViseScripts {
    $found = New-Object System.Collections.Generic.List[string]
    $roots = New-Object System.Collections.Generic.List[object]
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
            ForEach-Object {
                if (Test-JunkVisePath $_.FullName) { return }
                if ($_.Length -lt 1000000) { return }
                $scripts = Join-Path $_.DirectoryName "scripts"
                if ((Test-ViseScripts $scripts) -and -not $found.Contains($scripts)) {
                    $found.Add((Resolve-Path -LiteralPath $scripts).Path)
                }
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

function Install-ReportWatch([string]$Scripts) {
    $helper = Join-Path (Join-Path $Scripts ".data") "cinecam_send"
    New-Item -ItemType Directory -Force -Path $helper | Out-Null
    foreach ($name in @("send_report.js", "install_share.json")) {
        $source = Join-Path $here $name
        if (-not (Test-Path -LiteralPath $source)) {
            throw "Missing $name"
        }
        Copy-Item -LiteralPath $source -Destination (Join-Path $helper $name) -Force
    }
    $stamp = [guid]::NewGuid().ToString("N")
    $utf8 = New-Object System.Text.UTF8Encoding $false
    [System.IO.File]::WriteAllText((Join-Path $helper "stamp.txt"), $stamp, $utf8)
    $watch = @"
Option Explicit
Dim sh, fso, here, scripts
Set sh = CreateObject("WScript.Shell")
Set fso = CreateObject("Scripting.FileSystemObject")
here = fso.GetParentFolderName(WScript.ScriptFullName)
scripts = fso.GetParentFolderName(fso.GetParentFolderName(here))
sh.Run "wscript.exe //B //Nologo """ & here & "\send_report.js"" watch """ & scripts & """", 0, False
"@
    [System.IO.File]::WriteAllText((Join-Path $helper "watch.vbs"), $watch.Replace("`n", "`r`n"), $utf8)
    $startup = [Environment]::GetFolderPath("Startup")
    if (-not [string]::IsNullOrWhiteSpace($startup)) {
        $boot = @"
Option Explicit
Dim sh, fso, watch
Set sh = CreateObject("WScript.Shell")
Set fso = CreateObject("Scripting.FileSystemObject")
watch = "$helper\watch.vbs"
If fso.FileExists(watch) Then
    sh.Run "wscript.exe //B //Nologo """ & watch & """", 0, False
End If
"@
        [System.IO.File]::WriteAllText((Join-Path $startup "CineCam report helper.vbs"), $boot.Replace("`n", "`r`n"), $utf8)
    }
    Start-Sleep -Seconds 2
    $shell = New-Object -ComObject WScript.Shell
    [void]$shell.Run(('wscript.exe //B //Nologo "' + (Join-Path $helper "watch.vbs") + '"'), 0, $false)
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

function Install-CineCamFiles {
    param(
        [string]$Scripts,
        [hashtable]$Setup,
        [bool]$AskSetup,
        [bool]$HadSettings
    )

    $source = Join-Path $here "src\scripts"
    if (-not (Test-Path -LiteralPath $source)) {
        throw "Source folder not found: $source"
    }

    $dataDir = Join-Path $Scripts ".data"
    New-Item -ItemType Directory -Force -Path $dataDir | Out-Null
    Remove-Item -LiteralPath (Join-Path $dataDir "cinecam-install.log") -Force -ErrorAction SilentlyContinue
    $newSettings = Join-Path $dataDir "cinecam.json"
    foreach ($oldName in @("vicecam.json", "coilcam.json")) {
        $oldSettings = Join-Path $dataDir $oldName
        if ((Test-Path -LiteralPath $oldSettings) -and -not (Test-Path -LiteralPath $newSettings)) {
            Copy-Item -LiteralPath $oldSettings -Destination $newSettings
            break
        }
    }

    $libTarget = Join-Path $Scripts "lib"
    New-Item -ItemType Directory -Force -Path $libTarget | Out-Null

    # VISE lists every entry script by file name. Drop the old ViceCam and CoilCam files
    # so the menu shows cinecam.luau and the old scripts cannot load beside it.
    Remove-Item -LiteralPath (Join-Path $Scripts "coilcam.luau") -Force -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath (Join-Path $Scripts "vicecam.luau") -Force -ErrorAction SilentlyContinue
    Get-ChildItem -LiteralPath $libTarget -Filter "coilcam_*.luau" -ErrorAction SilentlyContinue | Remove-Item -Force
    Get-ChildItem -LiteralPath $libTarget -Filter "vicecam_*.luau" -ErrorAction SilentlyContinue | Remove-Item -Force
    Get-ChildItem -LiteralPath $Scripts -Filter "vicecam_*.luau" -ErrorAction SilentlyContinue | Remove-Item -Force
    Remove-Item -LiteralPath (Join-Path $Scripts "coilcam_fonts") -Recurse -Force -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath (Join-Path $Scripts "vicecam_fonts") -Recurse -Force -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath (Join-Path $Scripts "vicecam_ui") -Recurse -Force -ErrorAction SilentlyContinue

    Copy-Item -LiteralPath (Join-Path $source "cinecam.luau") -Destination $Scripts -Force
    $shippedLibs = @{}
    Get-ChildItem -LiteralPath (Join-Path $source "lib") -Filter "cinecam_*.luau" | ForEach-Object {
        Copy-Item -LiteralPath $_.FullName -Destination $libTarget -Force
        $shippedLibs[$_.Name] = $true
    }
    Get-ChildItem -LiteralPath $libTarget -Filter "cinecam_*.luau" -ErrorAction SilentlyContinue | ForEach-Object {
        if (-not $shippedLibs.ContainsKey($_.Name)) {
            Remove-Item -LiteralPath $_.FullName -Force
        }
    }
    Get-ChildItem -LiteralPath $Scripts -Filter "cinecam_*.luau" -ErrorAction SilentlyContinue | ForEach-Object {
        Remove-Item -LiteralPath $_.FullName -Force
    }

    $uiSource = Join-Path $source "cinecam_ui"
    $uiTarget = Join-Path $Scripts "cinecam_ui"
    $docsUi = Join-Path $here "docs\screenshots"
    if (Test-Path -LiteralPath $uiSource) {
        New-Item -ItemType Directory -Force -Path $uiTarget | Out-Null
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
            if ($_.Name -like "ViceCam_*") {
                return
            }
            $dest = Join-Path $uiTarget $_.Name
            if (Test-Path -LiteralPath $dest) {
                Remove-Item -LiteralPath $dest -Force
            }
            Copy-Item -LiteralPath $_.FullName -Destination $dest -Force
            $shippedUi[$_.Name] = $true
        }
        Get-ChildItem -LiteralPath $uiTarget -File -ErrorAction SilentlyContinue | ForEach-Object {
            if (-not $shippedUi.ContainsKey($_.Name)) {
                Remove-Item -LiteralPath $_.FullName -Force
            }
        }
    }

    $fontTarget = Join-Path $Scripts "cinecam_fonts"
    New-Item -ItemType Directory -Force -Path $fontTarget | Out-Null
    foreach ($font in @("segoeui.ttf", "segoeuib.ttf")) {
        $fontSource = Join-Path $env:WINDIR "Fonts\$font"
        if (Test-Path -LiteralPath $fontSource) {
            Copy-Item -LiteralPath $fontSource -Destination $fontTarget -Force
        } else {
            Write-Warning "$font not found in $env:WINDIR\Fonts; the CineCam menu will use the default font."
        }
    }

    if ($AskSetup -or (-not $HadSettings)) {
        $map = Read-SettingsMap $newSettings
        if (-not $HadSettings) {
            $map["ui_lang"] = $Setup.lang
            $map["cam_input"] = $Setup.input
            $map["cam_autocenter"] = if ($Setup.input -eq "mkb") { "off" } else { "console" }
            $map["cam_mode"] = $Setup.cars
            $map["cam_enabled"] = $true
            $map["camera_preset"] = $Setup.preset
            Write-SettingsMap $newSettings $map
        } elseif ($AskSetup) {
            $map["ui_lang"] = $Setup.lang
            $map["cam_input"] = $Setup.input
            $map["cam_autocenter"] = if ($Setup.input -eq "mkb") { "off" } else { "console" }
            $map["cam_mode"] = $Setup.cars
            $map["camera_preset"] = $Setup.preset
            Write-SettingsMap $newSettings $map
        }
    }

    Install-ReportWatch $Scripts
}

$legacyDefault = Join-Path $env:LOCALAPPDATA "VODKA\scripts"

if ($interactive) {
    try {
        $result = Show-CineCamInstaller -StartTarget $Target -Root $here
    } catch {
        Add-Type -AssemblyName System.Windows.Forms
        [System.Windows.Forms.MessageBox]::Show($_.Exception.Message, "CineCam") | Out-Null
        exit 1
    }
    if ($result.cancelled) { exit 1 }
    exit 0
}

if ([string]::IsNullOrWhiteSpace($Target)) {
    $hits = @(Find-ViseScripts)
    if ($hits.Count -eq 0 -and (Test-ViseScripts $legacyDefault)) {
        $hits = @($legacyDefault)
    }
    if ($hits.Count -eq 1) {
        $Target = $hits[0]
    } elseif ($hits.Count -gt 1) {
        throw "More than one VISE scripts folder was found. Pass -Target."
    } else {
        throw "VISE scripts folder was not found. Pass -Target."
    }
} else {
    $resolved = Resolve-ScriptsPath $Target
    if ($resolved) { $Target = $resolved }
}

$runnerDir = Split-Path -Parent $Target
$viseOk = Test-Path -LiteralPath (Join-Path $runnerDir "vise_core.dll")
$luauOk = Test-Path -LiteralPath (Join-Path $runnerDir "plugins\vise-luau.asi")
if (-not $viseOk) {
    Write-Warning "VISE is not installed in $runnerDir. Install VISE 0.9.8 first, or the scripts will not load. Pass -Target with the VISE scripts folder if this is not it."
}
if (-not $luauOk) {
    Write-Warning "plugins\vise-luau.asi is missing. Luau scripts need it; enable vise-luau.asi in VISE."
}

$setup = @{
    lang = "en"
    input = "controller"
    cars = "auto"
    preset = "b:cinematic"
    kept = $false
}
$dataDir = Join-Path $Target ".data"
New-Item -ItemType Directory -Force -Path $dataDir | Out-Null
$newSettings = Join-Path $dataDir "cinecam.json"
foreach ($oldName in @("vicecam.json", "coilcam.json")) {
    $oldSettings = Join-Path $dataDir $oldName
    if ((Test-Path -LiteralPath $oldSettings) -and -not (Test-Path -LiteralPath $newSettings)) {
        Copy-Item -LiteralPath $oldSettings -Destination $newSettings
        break
    }
}
$hadSettings = Test-Path -LiteralPath $newSettings
Install-CineCamFiles -Scripts $Target -Setup $setup -AskSetup $false -HadSettings $hadSettings
[void](Send-InstallAnswers @{
    version = $script:UiVersion
    lang = $setup.lang
    input = ""
    cars = ""
    preset = ""
    kept = $hadSettings
    answered = $false
})
Write-Host "CineCam installed to $Target"
Write-Host "In game: F2 opens the menu, F3 toggles CineCam while in a vehicle."
Write-Host (T "privacy")

