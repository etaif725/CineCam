$ErrorActionPreference = "Stop"
# Exercise the actual file-copy functions without starting installer UI, posting
# setup answers, starting a watcher, or touching the player's VISE installation.
$root = Split-Path $PSScriptRoot
$tokens = $null
$errors = $null
$ast = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $root "install.ps1"), [ref]$tokens, [ref]$errors)
if ($errors.Count) { throw $errors[0] }
foreach ($fn in $ast.FindAll({ param($n)
    $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and
        $n.Name -in "Install-CineCamFiles", "Read-SettingsMap", "Write-SettingsMap"
}, $true)) {
    . ([scriptblock]::Create($fn.Extent.Text))
}
function Install-ReportWatch { param($Scripts) }
$temp = Join-Path ([IO.Path]::GetTempPath()) ("cinecam-install-" + [guid]::NewGuid())
try {
    $here = Join-Path $temp "package"
    $target = Join-Path $temp "scripts"
    New-Item -ItemType Directory -Path (Join-Path $here "src") -Force | Out-Null
    Copy-Item -LiteralPath (Join-Path $root "src\scripts") -Destination (Join-Path $here "src") -Recurse
    $setup = @{ lang="en"; input="controller"; cars="auto"; preset="b:cinematic" }
    Install-CineCamFiles -Scripts $target -Setup $setup -AskSetup $false -HadSettings $false
    $settings = Join-Path $target ".data\cinecam.json"
    $prefs = Read-SettingsMap $settings
    if ($prefs.camera_preset -ne "b:cinematic") { throw "Clean setup did not seed the requested camera" }
    $prefs.ui_theme = "xmas"
    $prefs.camera_presets = @(@{ id=1; name="Ride"; values=@{ cam_height=2.3 } })
    Write-SettingsMap $settings $prefs
    $before = [IO.File]::ReadAllText($settings)
    Install-CineCamFiles -Scripts $target -Setup @{} -AskSetup $false -HadSettings $true
    if ($before -cne [IO.File]::ReadAllText($settings)) { throw "Upgrade modified saved settings" }
    foreach ($folder in "cinecam_ui\studio", "cinecam_fonts\studio") {
        $src = Join-Path $here "src\scripts\$folder"
        $dst = Join-Path $target $folder
        foreach ($file in Get-ChildItem -LiteralPath $src -Recurse -File) {
            $name = $file.FullName.Substring($src.Length + 1)
            $installed = Get-Item -LiteralPath (Join-Path $dst $name)
            if ($installed.Length -ne $file.Length) { throw "Wrong size: $name" }
        }
        if (Test-Path (Join-Path $dst "studio")) { throw "Nested Studio install" }
    }
    Write-Output "Studio clean install and preserved-settings upgrade passed"
} finally {
    if (Test-Path -LiteralPath $temp) { Remove-Item -LiteralPath $temp -Recurse -Force }
}
