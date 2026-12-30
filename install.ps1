<#
.SYNOPSIS
    Installs the CineCam Luau mod into the VISE scripts folder.

.PARAMETER Target
    The VISE scripts folder. When omitted, the installer looks for VISE on this PC.

.PARAMETER Quiet
    Skip the menus. Used for updates and tests. Existing settings stay put.

.PARAMETER Uninstall
    Open the Studio removal screen. Removal always requires confirmation.

.EXAMPLE
    .\install.ps1
    .\install.ps1 -Target "D:\VISE\scripts"
#>
param(
    [string]$Target = "",
    [switch]$Quiet,
    [switch]$Uninstall
)

$ErrorActionPreference = "Stop"
if ($Quiet -and $Uninstall) { throw 'Uninstall requires the confirmation screen.' }

function Report-InstallProgress([int]$Percent, [string]$Text) {
    if ($script:InstallProgress) {
        & $script:InstallProgress $Percent $Text
    }
}

# install_launch.vbs already starts PowerShell hidden. Leave a caller's own console alone.
try {
    [Console]::OutputEncoding = [System.Text.Encoding]::UTF8
    $OutputEncoding = [Console]::OutputEncoding
} catch { }
try {
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
} catch { }
$here = $PSScriptRoot
$interactive = -not $Quiet
if ($interactive -and $MyInvocation.InvocationName -ne '.' -and [Threading.Thread]::CurrentThread.GetApartmentState() -ne "STA") {
    $relaunch = @(
        "-NoProfile", "-STA", "-WindowStyle", "Hidden",
        "-ExecutionPolicy", "Bypass",
        "-File", "`"$PSCommandPath`""
    )
    if (-not [string]::IsNullOrWhiteSpace($Target)) {
        $relaunch += @("-Target", "`"$Target`"")
    }
    if ($Uninstall) { $relaunch += '-Uninstall' }
    $proc = Start-Process -FilePath "powershell.exe" -ArgumentList $relaunch -WindowStyle Hidden -Wait -PassThru
    exit $proc.ExitCode
}

function Test-JunkVisePath([string]$Path) {
    if ([string]::IsNullOrWhiteSpace($Path)) { return $true }
    return [bool]($Path -match '(?i)(\\Temp\\|\\tmp\\|\\Windows\\|\\\$Recycle\.Bin\\|\\System Volume Information\\)')
}

function Test-ViseScripts([string]$Scripts) {
    if ([string]::IsNullOrWhiteSpace($Scripts)) { return $false }
    if (-not (Test-Path -LiteralPath $Scripts -PathType Container)) { return $false }
    if ((Split-Path -Leaf $Scripts.TrimEnd('\','/')) -ne 'scripts') { return $false }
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

function Merge-SetupChoices([hashtable]$Map, [hashtable]$Setup) {
    foreach ($key in $Setup.values.Keys) {
        $Map[$key] = $Setup.values[$key]
    }
    if (!$Setup.explicit.Count) { return }
    # Merge with the current save, not the copy read when the window opened.
    # Config.from_save uses these markers to preserve choices like HUD Off.
    $choices = $Map['studio_choices']
    if ($choices -isnot [PSCustomObject]) { $choices = [PSCustomObject]@{} }
    foreach ($key in $Setup.explicit.Keys) {
        $choices | Add-Member -NotePropertyName $key -NotePropertyValue $Setup.explicit[$key] -Force
    }
    $Map['studio_choices'] = $choices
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

# The share runspace loads only install.ps1. Sort every object by ordinal key,
# independent of Windows locale, and hash the exact bytes sent as answers.
function ConvertTo-OrderedAnswer($Value) {
    if ($Value -isnot [System.Collections.IDictionary]) { return $Value }
    $ordered = [ordered]@{}
    [string[]]$keys = @($Value.Keys)
    [array]::Sort($keys, [StringComparer]::Ordinal)
    foreach ($key in $keys) { $ordered[$key] = ConvertTo-OrderedAnswer $Value[$key] }
    return $ordered
}

function Get-CanonicalAnswers([hashtable]$Answers) {
    $json = ConvertTo-Json -InputObject (ConvertTo-OrderedAnswer $Answers) -Compress -Depth 6
    if ($json -match '[^\x20-\x7e]') { throw 'Invalid setup answer characters.' }
    return $json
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
    # watchReports already waits for the prior watch.lock to clear.
    $shell = New-Object -ComObject WScript.Shell
    [void]$shell.Run(('wscript.exe //B //Nologo "' + (Join-Path $helper "watch.vbs") + '"'), 0, $false)
}

function Send-InstallAnswers([hashtable]$Answers) {
    $cfg = Read-ShareConfig
    if ($null -eq $cfg) { return $false }
    $base = $cfg.share_url.TrimEnd("/")
    try {
        $canonical = Get-CanonicalAnswers $Answers
        $ticket = Invoke-RestMethod -TimeoutSec 4 -Method Post -Uri ($base + "/token") -ContentType "application/json" -Body "{}"
        if ([string]::IsNullOrWhiteSpace($ticket.token) -or -not $ticket.exp) { return $false }
        $exp = [int]$ticket.exp
        $hash = Get-Sha256Hex ($ticket.token + "`n" + $exp + "`n" + $canonical)
        $payload = '{"token":"' + $ticket.token + '","exp":' + $exp + ',"hash":"' + $hash + '","answers":' + $canonical + "}"
        Invoke-RestMethod -TimeoutSec 4 -Method Post -Uri ($base + "/share") -ContentType "application/json" -Body $payload | Out-Null
        return $true
    } catch {
        return $false
    }
}

function Remove-OtherCineCamLanguages([string]$Scripts, [string]$Lang) {
    if ([string]::IsNullOrWhiteSpace($Lang)) { $Lang = "en" }
    $keep = @("en")
    if ($Lang -ne "en" -and $keep -notcontains $Lang) { $keep += $Lang }
    $lib = Join-Path $Scripts "lib"
    if (Test-Path -LiteralPath $lib) {
        Get-ChildItem -LiteralPath $lib -Filter "cinecam_*.luau" | ForEach-Object {
            if ($_.Name -match '^cinecam_(lang|words|glyphs)_([a-z]{2})') {
                if ($keep -notcontains $Matches[2]) {
                    Remove-Item -LiteralPath $_.FullName -Force
                }
            }
        }
    }
    $ui = Join-Path $Scripts "cinecam_ui"
    if (Test-Path -LiteralPath $ui) {
        Get-ChildItem -LiteralPath $ui -Filter "*.png" | ForEach-Object {
            if ($_.Name -match '^cinecam_(words|text)_([a-z]{2})_') {
                if ($keep -notcontains $Matches[2]) {
                    Remove-Item -LiteralPath $_.FullName -Force
                }
            }
        }
    }
}

function Read-CineCamWebP([string]$Path) {
    $stream = [IO.File]::OpenRead($Path)
    try {
        $decoder = [Windows.Media.Imaging.BitmapDecoder]::Create(
            $stream, [Windows.Media.Imaging.BitmapCreateOptions]::PreservePixelFormat,
            [Windows.Media.Imaging.BitmapCacheOption]::OnLoad)
        $frame = $decoder.Frames[0]
        $frame.Freeze()
        return $frame
    } catch {
        throw "Cannot decode $([IO.Path]::GetFileName($Path)). Install or update WebP Image Extensions from Microsoft Store and retry."
    } finally { $stream.Dispose() }
}

function Install-CineCamArt([string]$Source, [string]$Destination, [string]$Lang) {
    # Only the package uses WebP. Keep the paths and pixel sizes referenced by
    # the shipped VISE sprite maps. Never write expanded images into the release.
    $files = @(Get-ChildItem -LiteralPath $Source -Recurse -File | Where-Object {
        $_.Name -notlike 'ViceCam_*' -and
        ($_.Name -notmatch '^cinecam_(words|text)_([a-z]{2})_' -or $Matches[2] -in @('en',$Lang))
    })
    $shipped = @{}
    $index = 0
    $last = 0
    foreach ($file in $files) {
        $relative = $file.FullName.Substring($Source.Length + 1)
        $path = [IO.Path]::Combine($Destination,$relative)
        [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($path))
        if ($file.Extension -eq '.webp') {
            $path = [IO.Path]::ChangeExtension($path,'png')
            $frame = Read-CineCamWebP $file.FullName
            $encoder = [Windows.Media.Imaging.PngBitmapEncoder]::new()
            $encoder.Frames.Add($frame)
            $stream = [IO.File]::Create($path)
            try { $encoder.Save($stream) } finally { $stream.Dispose() }
        } else {
            [IO.File]::Copy($file.FullName,$path,$true)
        }
        $shipped[$path] = $true
        $index++
        $percent = 22 + [int](58 * $index / $files.Count)
        if ($percent -ne $last) {
            Report-InstallProgress $percent "Preparing Studio artwork"
            $last = $percent
        }
    }
    foreach ($folder in $Destination, (Join-Path $Destination 'studio\hud_parts')) {
        if (!(Test-Path -LiteralPath $folder -PathType Container)) { continue }
        Get-ChildItem -LiteralPath $folder -File -Filter '*.png' | Where-Object {
            !$shipped.ContainsKey($_.FullName) -and $_.Name -match '^(cinecam_|vicecam_|hud_)'
        } | Remove-Item -Force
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
    Add-Type -AssemblyName PresentationCore
    $uiSource = Join-Path $source "cinecam_ui"
    # Check the Windows decoder before changing anything on a quiet update.
    [void](Read-CineCamWebP (Join-Path $uiSource 'studio\logo\newyear.webp'))
    Report-InstallProgress 4 "Preparing the VISE scripts folder"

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

    $map = Read-SettingsMap $newSettings
    $lang = [string]$Setup.lang
    if (!$AskSetup -and $HadSettings -and $map['ui_lang']) { $lang = $map['ui_lang'] }
    if ([string]::IsNullOrWhiteSpace($lang)) { $lang = "en" }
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

    Report-InstallProgress 12 "Copying CineCam modules"
    $shippedLibs = @{}
    Get-ChildItem -LiteralPath (Join-Path $source "lib") -Filter "cinecam_*.luau" | ForEach-Object {
        if ($_.Name -match '^cinecam_(lang|words|glyphs)_([a-z]{2})' -and $Matches[2] -notin @('en',$lang)) { return }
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

    $uiTarget = Join-Path $Scripts "cinecam_ui"
    Install-CineCamArt $uiSource $uiTarget $lang

    $fontTarget = Join-Path $Scripts "cinecam_fonts"
    New-Item -ItemType Directory -Force -Path $fontTarget | Out-Null
    Report-InstallProgress 82 "Copying Studio fonts"
    Copy-Item -LiteralPath (Join-Path $source 'cinecam_fonts\studio') -Destination $fontTarget -Recurse -Force
    $oldHud = Join-Path $Scripts "cinecam_ui\studio\instruments4"
    if (Test-Path -LiteralPath $oldHud) {
        Remove-Item -LiteralPath $oldHud -Recurse -Force
    }
    $oldDials = Join-Path $Scripts "lib\cinecam_drive_dials.luau"
    if (Test-Path -LiteralPath $oldDials) {
        Remove-Item -LiteralPath $oldDials -Force
    }
    foreach ($font in @("segoeui.ttf", "segoeuib.ttf")) {
        $fontSource = Join-Path $env:WINDIR "Fonts\$font"
        if (Test-Path -LiteralPath $fontSource) {
            Copy-Item -LiteralPath $fontSource -Destination $fontTarget -Force
        } else {
            Write-Warning "$font not found in $env:WINDIR\Fonts; the CineCam menu will use the default font."
        }
    }

    Report-InstallProgress 88 "Applying setup choices"
    if ($AskSetup -or (-not $HadSettings)) {
        $map["ui_lang"] = $lang
        if ($Setup.ContainsKey("values") -and $Setup.values) {
            Merge-SetupChoices $map $Setup
        } else {
            $map["cam_input"] = $Setup.input
            $map["cam_autocenter"] = if ($Setup.input -eq "mkb") { "off" } else { "console" }
            $map["cam_mode"] = $Setup.cars
            $map["cam_enabled"] = $true
            $map["camera_preset"] = $Setup.preset
        }
        if ($Setup.ContainsKey("camera_preset") -and $Setup.camera_preset) { $map["camera_preset"] = [string]$Setup.camera_preset }
        if ($Setup.ContainsKey("picture_preset") -and $Setup.picture_preset) { $map["picture_preset"] = [string]$Setup.picture_preset }
        if ($Setup.ContainsKey("hud_preset") -and $Setup.hud_preset) { $map["hud_preset"] = [string]$Setup.hud_preset }
        Write-SettingsMap $newSettings $map
    }

    Report-InstallProgress 92 "Preparing menu language"
    Remove-OtherCineCamLanguages $Scripts $lang
    Report-InstallProgress 95 "Setting up the report helper"
    Install-ReportWatch $Scripts
    # VISE reloads the entry when its timestamp changes. Publish it last.
    Report-InstallProgress 99 "Finishing CineCam"
    $entry = Join-Path $Scripts "cinecam.luau"
    Copy-Item -LiteralPath (Join-Path $source "cinecam.luau") -Destination $entry -Force
    (Get-Item -LiteralPath $entry).LastWriteTime = Get-Date
    Report-InstallProgress 100 "CineCam is installed"
}

# Both the window and its worker build a fresh list. Never take deletion paths
# from a settings file, and never recurse through a junction into another mod.
function Get-CineCamRemoval([string]$Scripts, [string]$Startup = [Environment]::GetFolderPath('Startup')) {
    if (!(Test-ViseScripts $Scripts)) { throw 'Select a valid VISE scripts folder.' }
    $scripts = (Get-Item -LiteralPath $Scripts -Force).FullName
    $source = Join-Path $here 'src\scripts'
    $files = [Collections.Generic.List[string]]::new()
    $dirs = [Collections.Generic.List[string]]::new()
    $helper = Join-Path $scripts '.data\cinecam_send'
    $settings = Join-Path $scripts '.data\cinecam.json'
    $sent = Join-Path $scripts '.data\cinecam_report_sent.txt'

    foreach ($path in $scripts, "$scripts\lib", "$scripts\.data", $helper) {
        if (Test-Path -LiteralPath $path) {
            $item = Get-Item -LiteralPath $path -Force
            if (!$item.PSIsContainer -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
                throw "Cannot safely remove files from $path. Select the original VISE folder."
            }
        }
    }

    # A second VISE install may now own the current user's Startup shortcut.
    if ($Startup) {
        $boot = Join-Path $Startup 'CineCam report helper.vbs'
        if ([IO.File]::Exists($boot) -and [IO.File]::ReadAllLines($boot) -contains ('watch = "' + $helper + '\watch.vbs"')) {
            $files.Add($boot)
        }
    }
    # Removing stamp.txt tells this installation's watcher to exit on its next poll.
    foreach ($name in 'stamp.txt','watch.vbs','send_report.js','install_share.json','watch.lock') {
        $path = Join-Path $helper $name
        if ([IO.File]::Exists($path)) { $files.Add($path) }
    }
    if ([IO.Directory]::Exists($helper)) { $dirs.Add($helper) }
    foreach ($path in "$scripts\cinecam.luau", "$scripts\.data\cinecam-install.log") {
        if ([IO.File]::Exists($path)) { $files.Add($path) }
    }
    if ([IO.Directory]::Exists("$scripts\lib")) {
        foreach ($path in [IO.Directory]::GetFiles("$scripts\lib", 'cinecam_*.luau')) {
            $name = [IO.Path]::GetFileName($path)
            if ([IO.File]::Exists("$source\lib\$name") -or $name -eq 'cinecam_drive_dials.luau') {
                $files.Add($path)
            }
        }
    }

    # Match the installed PNGs to their packaged WebPs. Leave personal files
    # and other scripts alone, even inside CineCam's own folders.
    $pending = [Collections.Generic.Stack[string]]::new()
    foreach ($folder in 'cinecam_ui','cinecam_fonts') {
        if ([IO.Directory]::Exists("$scripts\$folder")) { $pending.Push("$scripts\$folder") }
    }
    while ($pending.Count) {
        $dir = [IO.DirectoryInfo]::new($pending.Pop())
        if ($dir.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Cannot remove a linked folder: $dir" }
        $dirs.Add($dir.FullName)
        foreach ($item in $dir.GetFileSystemInfos()) {
            if ($item.Attributes -band [IO.FileAttributes]::Directory) {
                $pending.Push($item.FullName)
                continue
            }
            $relative = $item.FullName.Substring($scripts.Length + 1)
            $original = Join-Path $source $relative
            if ([IO.File]::Exists($original) -or
                ($item.Extension -eq '.png' -and [IO.File]::Exists([IO.Path]::ChangeExtension($original,'webp'))) -or
                $relative -in 'cinecam_fonts\segoeui.ttf','cinecam_fonts\segoeuib.ttf') {
                $files.Add($item.FullName)
            }
        }
    }
    $saveFiles = @($settings,$sent | Where-Object { [IO.File]::Exists($_) })
    foreach ($path in ($files.ToArray() + $saveFiles)) {
        if ([IO.File]::Exists($path) -and ([IO.File]::GetAttributes($path) -band [IO.FileAttributes]::ReparsePoint)) {
            throw "Cannot remove a linked file: $path"
        }
    }
    return @{ files=$files; dirs=$dirs; saves=$saveFiles }
}

function Uninstall-CineCamFiles([string]$Scripts, [bool]$KeepSettings = $true) {
    Report-InstallProgress 2 'Checking the selected VISE folder'
    $plan = Get-CineCamRemoval $Scripts
    if (!$plan.files.Count -and ($KeepSettings -or !$plan.saves.Count)) {
        throw 'No CineCam files to remove in this VISE folder.'
    }
    Report-InstallProgress 10 'Removing the report helper and scripts'
    $count = 0
    foreach ($path in $plan.files) {
        # A running helper can remove watch.lock itself.
        [IO.File]::Delete($path)
        $count++
        if ($count % 25 -eq 0) {
            Report-InstallProgress (20 + [int](65 * $count / $plan.files.Count)) 'Removing CineCam files'
        }
    }
    Report-InstallProgress 90 'Finishing cleanup'
    $plan.dirs.Reverse()
    foreach ($dir in $plan.dirs) {
        if ([IO.Directory]::Exists($dir) -and ![IO.Directory]::GetFileSystemEntries($dir).Length) {
            [IO.Directory]::Delete($dir, $false)
        }
    }
    # Keep the sent marker with retained reports so reinstalling won't resend them.
    if (!$KeepSettings) {
        foreach ($path in $plan.saves) { [IO.File]::Delete($path) }
    }
    Report-InstallProgress 100 'CineCam is uninstalled'
}

function Install-QuietCineCam([string]$Scripts) {
    $dataDir = Join-Path $Scripts ".data"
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
    $baseline = Get-SetupBaseline (Read-SettingsMap $newSettings)
    $setup = @{
        lang = $baseline.values.ui_lang
        input = "controller"
        cars = "auto"
        preset = $script:DefaultCameraPreset
    }
    Install-CineCamFiles -Scripts $Scripts -Setup $setup -AskSetup $false -HadSettings $hadSettings
    $mode = if ($hadSettings) { 'quiet_keep' } else { 'quiet_fresh' }
    [void](Send-InstallAnswers (Get-SetupAnswers $mode $setup.lang $baseline.inherited @{}))
}

# The UI workers dot-source just the installer functions. Never run a second installer.
if ($MyInvocation.InvocationName -eq '.') { return }
. (Join-Path $here "install_ui.ps1")
. (Join-Path $here "install_gui.ps1")
$script:UiVersion = Get-CineCamVersion $here
$legacyDefault = Join-Path $env:LOCALAPPDATA "VODKA\scripts"

if ($interactive) {
    try {
        $result = Show-CineCamInstaller -StartTarget $Target -Root $here -Uninstall:$Uninstall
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
    Write-Warning "VISE was not found in $runnerDir. Install the latest VISE release (1.x or later) or pass -Target with your VISE scripts folder."
}
if (-not $luauOk) {
    Write-Warning "plugins\vise-luau.asi is missing. Luau scripts need it; enable vise-luau.asi in VISE."
}

Install-QuietCineCam $Target
Write-Host "CineCam installed to $Target"
Write-Host "In game: F2 opens the menu, F3 toggles CineCam while in a vehicle."
Write-Host (T "privacy")

