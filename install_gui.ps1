function Get-CineCamLanguages {
    return @(
        @{ code = "en"; name = "English" },
        @{ code = "es"; name = "Español" },
        @{ code = "ru"; name = "Русский" },
        @{ code = "uk"; name = "Українська" },
        @{ code = "fr"; name = "Français" },
        @{ code = "de"; name = "Deutsch" },
        @{ code = "pt"; name = "Português" },
        @{ code = "he"; name = "עברית" },
        @{ code = "ar"; name = "العربية" },
        @{ code = "fa"; name = "فارسی" },
        @{ code = "ur"; name = "اردو" },
        @{ code = "ja"; name = "日本語" },
        @{ code = "ko"; name = "한국어" },
        @{ code = "zh"; name = "繁體中文" }
    )
}

$script:DefaultCameraPreset = "b:vanilla_close"

# These installer controls have a previous default in cinecam_config.luau.
# Studio distinguishes an intentional selection from that old default by value.
$script:SetupOldDefaults = @{
    cam_mode = 'hotkey'
    passenger_cam = $false
    drive_hud_enabled = $false
    arrows_enabled = $false
    drunk_enabled = $false
    brake_fov = $false
    speed_rumble = $true
}

function Get-GuiDefaults {
    $defaults = @{
        cam_enabled = $true
        cam_mode = "auto"
        garage_off = $true
        passenger_cam = $true
        override_enabled = $false
        override_preset = "b:fly_drone_dyn"
        drone_autozoom = $true
        drone_fov_min = 55.0
        drone_fov_max = 70.0
        cam_framing_only = $false
        cam_input = "controller"
        cam_autocenter = "console"
        burnout_zoom = "auto"
        burnout_zoom_close = "close"
        burnout_zoom_mid = "mid"
        burnout_zoom_far = "far"
        cam_collision = $true
        cam_probe_foliage = $true
        drunk_enabled = $true
        drunk_intensity = 0.6
        drunk_speed = 1.0
        crash_slowmo = $true
        crash_strength = 0.65
        crash_seconds = 1
        speed_fov = 3.0
        brake_fov = $true
        speed_rumble = $false
        nos_enabled = $true
        nos_fov = 2.0
        nos_kick = $true
        nos_rumble = $true
        nos_streaks = $true
        nos_streak_style = "pulse"
        nos_wind = $true
        nos_wind_style = "pulse"
        nos_tint = $true
        nos_palette = "street"
        drift_enabled = $true
        spin_roof = $false
        drift_trails = "off"
        tire_smoke = "off"
        smoke_left_color = "#3E6AE1"
        smoke_right_color = "#A4FF3C"
        smoke_mix = 0
        drive_profile = "hurry"
        drive_arrival = $true
        arrows_enabled = $true
        mission_color = "#FF69B4"
        waypoint_color = "#5AC8FA"
        arrow_count = 1
        arrow_opacity = 1.0
        show_distance = 201.168
        fade_distance = 3.048
        hide_distance = 9.144
        glow = 1.5
        road_enabled = $true
        signals_enabled = $true
        hazards_enabled = $true
        drive_hud_enabled = $true
        drive_hud_size = "normal"
        drive_hud_height = "low"
        hud_override_enabled = $false
        hud_override_preset = "b:Sedan-ABS"
        hud_rpm = $true
        hud_fuel = $true
        hud_nos = $true
        road_opacity = 0.75
        units = "auto"
        combat_handoff = $true
        combat_hide_arrows = $true
        blend_seconds = 0.6
        return_delay = 0.8
        aim_key_enabled = $true
        aim_key = @{ kind = "key"; code = 2 }
        menu_key = @{ kind = "key"; code = 113 }
        cam_key = @{ kind = "key"; code = 114 }
        override_key = @{ kind = "key"; code = 36 }
        picture_key = @{ kind = "key"; code = 35 }
        profile_autoload = $true
        ui_layout = "sidepanel"
        ui_theme = "newyear"
        ui_text_size = "small"
        ui_reduce_motion = $false
        ui_welcome = $true
        ui_button_style = "auto"
        ui_lang = "en"
        picture_enabled = $false
        picture_temp = 6500
        picture_sat = 1.0
        picture_exposure = 0.0
        picture_contrast = 1.0
        picture_filmmaker = $false
        picture_compare = $false
    }
    $camera = Get-GuiCameraPresets | Where-Object { $_.key -eq $script:DefaultCameraPreset }
    return $defaults + $camera.values
}

function Get-GuiCameraPresets([switch]$BuiltInOnly) {
    $ft = 3.28084
    $list = @(
        @{ key = "b:coil_v15"; name = "Coil V15"; values = @{ cam_distance = 9.0; cam_height = 5.5; cam_side = 0.0; cam_pitch = -18; cam_fov = 62; cam_smoothing = 4.0; corner_strength = 0.65; cam_reverse_flip = $true; cam_look = $true; fx_strength = 0.7; drift_freedom = 0.35 } },
        @{ key = "b:street_chase"; name = "Street chase"; values = @{ cam_distance = 4.0; cam_height = 6 / $ft; cam_side = 0.0; cam_pitch = -13; cam_fov = 80; cam_smoothing = 4.0; corner_strength = 0.65; cam_reverse_flip = $true; cam_look = $true; fx_strength = 1.0; drift_freedom = 0.6 } },
        @{ key = "b:rider_close"; name = "Rider close"; values = @{ cam_distance = 9 / $ft; cam_height = 4 / $ft; cam_side = -0.2 / $ft; cam_pitch = -10; cam_fov = 45; cam_smoothing = 8.0; corner_strength = 0.65; cam_reverse_flip = $true; cam_look = $true; fx_strength = 1.0; drift_freedom = 0.3 } },
        @{ key = "b:rider_far"; name = "Rider far"; values = @{ cam_distance = 18 / $ft; cam_height = 4.5 / $ft; cam_side = 0.0; cam_pitch = 0; cam_fov = 55; cam_smoothing = 8.0; corner_strength = 0.65; cam_reverse_flip = $true; cam_look = $true; fx_strength = 1.0; drift_freedom = 0.3 } },
        @{ key = "b:scooter"; name = "Scooter"; values = @{ cam_distance = 7 / $ft; cam_height = 5 / $ft; cam_side = 0.0; cam_pitch = -4; cam_fov = 62; cam_smoothing = 7.0; corner_strength = 0.65; cam_reverse_flip = $true; cam_look = $true; fx_strength = 1.0; drift_freedom = 0.3 } },
        @{ key = "b:cinematic"; name = "Cinematic chase"; values = @{ cam_distance = 7.5; cam_height = 1.9; cam_side = 0.0; cam_pitch = -6; cam_fov = 50; cam_smoothing = 2.5; corner_strength = 0.65; cam_reverse_flip = $true; cam_look = $true; fx_strength = 1.5; drift_freedom = 0.85 } },
        @{ key = "b:fly_drone"; name = "Flying drone"; values = @{ cam_distance = 6.5; cam_height = 2.5; cam_side = 0.0; cam_pitch = -12; cam_fov = 64; cam_smoothing = 3.5; corner_strength = 0.65; cam_reverse_flip = $true; cam_look = $true; fx_strength = 0.45; drift_freedom = 0.35 } },
        @{ key = "b:fly_drone_dyn"; name = "Dynamic drone"; values = @{ cam_distance = 6.5; cam_height = 2.5; cam_side = 0.0; cam_pitch = -12; cam_fov = 64; cam_smoothing = 3.5; corner_strength = 0.65; cam_reverse_flip = $true; cam_look = $true; fx_strength = 0.45; drift_freedom = 0.35 } },
        @{ key = "b:chopper_chase"; name = "Chopper chase"; values = @{ cam_distance = 16.0; cam_height = 100 / $ft; cam_side = 0.0; cam_pitch = -38; cam_fov = 62; cam_smoothing = 2.2; corner_strength = 0.65; cam_reverse_flip = $true; cam_look = $true; fx_strength = 0.4; drift_freedom = 0.3 } },
        @{ key = "b:vanilla_close"; name = "Vanilla close"; values = @{ cam_distance = 17 / $ft; cam_height = 6 / $ft; cam_side = 0.0; cam_pitch = -12; cam_fov = 50; cam_smoothing = 6; corner_strength = 0; cam_reverse_flip = $true; cam_look = $true; fx_strength = 0; drift_freedom = 0 } },
        @{ key = "b:vanilla_normal"; name = "Vanilla normal"; values = @{ cam_distance = 19 / $ft; cam_height = 7.5 / $ft; cam_side = 0.0; cam_pitch = -10; cam_fov = 58; cam_smoothing = 6; corner_strength = 0; cam_reverse_flip = $true; cam_look = $true; fx_strength = 0; drift_freedom = 0 } },
        @{ key = "b:vanilla_far"; name = "Vanilla far"; values = @{ cam_distance = 22 / $ft; cam_height = 8.5 / $ft; cam_side = 0.0; cam_pitch = -13; cam_fov = 64; cam_smoothing = 6; corner_strength = 0; cam_reverse_flip = $true; cam_look = $true; fx_strength = 0; drift_freedom = 0 } }
    )
    if (!$BuiltInOnly) {
        foreach ($custom in $script:Gui.customCameras) { $list += $custom }
    }
    return $list
}

function Get-GuiPicturePresets($Saved) {
    # Match cinecam_picture_presets.luau. The game reapplies the named look
    # at startup, so Original is the off choice, not just a disabled flag.
    $looks = @(
        @{ key='b:original'; name='Original (Off)'; values=@{ picture_enabled=$false; picture_temp=6500; picture_sat=1.0; picture_exposure=0.0; picture_contrast=1.0; picture_tint=0; picture_shadows=0; picture_highlights=0; picture_hdr=0; picture_filmmaker=$false } }
        @{ key='b:vanilla_enhanced'; name='Vanilla Enhanced'; values=@{ picture_enabled=$true; picture_temp=5500; picture_sat=1.25; picture_exposure=-0.3; picture_contrast=1.1; picture_tint=0; picture_shadows=0; picture_highlights=0; picture_hdr=0; picture_filmmaker=$false } }
        @{ key='b:night_drive'; name='Night drive'; values=@{ picture_enabled=$true; picture_temp=7800; picture_sat=1.05; picture_exposure=0.8; picture_contrast=0.92; picture_tint=0; picture_shadows=0; picture_highlights=0; picture_hdr=0; picture_filmmaker=$false } }
        @{ key='b:the_one'; name='The One'; values=@{ picture_enabled=$true; picture_temp=6500; picture_sat=0.80; picture_exposure=-0.20; picture_contrast=1.22; picture_tint=-1.0; picture_shadows=0; picture_highlights=0; picture_hdr=0; picture_filmmaker=$false } }
        @{ key='b:saturday_hue'; name='Saturday Hue'; values=@{ picture_enabled=$true; picture_temp=5200; picture_sat=1.90; picture_exposure=0.3; picture_contrast=1.05; picture_tint=0.20; picture_shadows=-0.20; picture_highlights=0.30; picture_hdr=0.5; picture_filmmaker=$false } }
        @{ key='b:quarter_mile'; name='Quarter Mile'; values=@{ picture_enabled=$true; picture_temp=5900; picture_sat=1.35; picture_exposure=-0.2; picture_contrast=1.45; picture_tint=-0.10; picture_shadows=-0.95; picture_highlights=0.90; picture_hdr=0.25; picture_filmmaker=$false } }
        @{ key='b:cape_hour'; name='Cape Hour'; values=@{ picture_enabled=$true; picture_temp=6600; picture_sat=1.65; picture_exposure=0.1; picture_contrast=1.35; picture_tint=0.15; picture_shadows=-0.50; picture_highlights=0.60; picture_hdr=0.45; picture_filmmaker=$false } }
        @{ key='b:neon_after_dark'; name='Neon After Dark'; values=@{ picture_enabled=$true; picture_temp=8900; picture_sat=1.60; picture_exposure=0.4; picture_contrast=1.25; picture_tint=0.65; picture_shadows=-0.80; picture_highlights=-0.10; picture_hdr=0.60; picture_filmmaker=$false } }
    )
    $fallback = $looks[0].values.Clone()
    foreach ($custom in @($Saved.picture_presets)) {
        if ($custom.id -gt 0 -and $custom.name -and $custom.values) {
            $looks += @{ key="u:$($custom.id)"; name=$custom.name; values=$fallback.Clone(); saved=$custom.values }
        }
    }
    foreach ($look in $looks) {
        $raw = $look.saved
        if (!$raw -and $Saved.picture_builtin_overrides) {
            $raw = $Saved.picture_builtin_overrides.($look.key)
            if ($raw.values) { $raw = $raw.values }
        }
        if (!$raw) { continue }
        foreach ($key in $fallback.Keys) {
            if ($null -ne $raw.$key) { $look.values[$key] = $raw.$key }
        }
        if ($look.key -eq 'b:original' -and $look.values.picture_enabled) { $look.name = 'Original' }
    }
    return $looks
}

# Only installer rows belong on the wire. Never derive this list from a save,
# preset contents, or the currently visible rows (the HUD can hide its gauges).
$script:SetupSwitches = @(
    'cam_enabled','passenger_cam','garage_off','drive_hud_enabled','hud_rpm','hud_fuel','hud_nos',
    'arrows_enabled','road_enabled','signals_enabled','hazards_enabled','crash_slowmo','drunk_enabled',
    'nos_enabled','drift_enabled','speed_rumble','brake_fov','drone_autozoom'
)
$script:SetupOptions = @{
    ui_lang = @((Get-CineCamLanguages).code)
    cam_input = @('controller','mkb')
    cam_mode = @('auto','hotkey')
    camera_preset = @((Get-GuiCameraPresets -BuiltInOnly).key)
    picture_preset = @((Get-GuiPicturePresets $null).key)
}
$script:SetupOptions.override_preset = @('off') + $script:SetupOptions.camera_preset

function Get-SetupControlValue($Key, $Value) {
    if ($Key -in $script:SetupSwitches) {
        if ($Value -is [bool]) { return $Value }
    } elseif ($Value -is [string] -and $script:SetupOptions.ContainsKey($Key)) {
        if ([array]::IndexOf($script:SetupOptions[$Key], $Value) -ge 0) { return $Value }
        if ($Key -in 'camera_preset','picture_preset','override_preset' -and $Value.StartsWith('u:')) {
            return 'custom'
        }
    }
}

function Get-SetupBaseline([hashtable]$Saved) {
    $values = Get-SetupDefaults
    $inherited = @{}
    foreach ($key in @($values.Keys)) {
        $value = $Saved[$key]
        if ($null -eq $value) { continue }
        if ($script:SetupOldDefaults.ContainsKey($key) -and $value -eq $script:SetupOldDefaults[$key] -and
            $Saved.studio_choices.$key -ne $value) { continue }
        if ($key -in $script:SetupSwitches -or $script:SetupOptions.ContainsKey($key)) {
            if ($null -eq (Get-SetupControlValue $key $value)) { continue }
            $inherited[$key] = $true
        }
        $values[$key] = $value
    }
    # Off is a choice on the same row. An inactive preset alone doesn't select it.
    if (!$values.override_enabled) {
        $inherited.override_preset = $Saved.override_enabled -is [bool]
    }
    return @{ values=$values; inherited=$inherited }
}

function Get-SetupAnswers($Mode, $Lang, $Inherited, $Edits) {
    $kept = $Mode -in 'keep','quiet_keep'
    $sources = @{}
    $choices = @{}
    foreach ($key in ($script:SetupSwitches + $script:SetupOptions.Keys)) {
        $sources[$key] = if ($Inherited[$key]) { 'inherited' } else { 'default' }
        if ($kept -or !$Edits.ContainsKey($key)) { continue }
        $value = Get-SetupControlValue $key $Edits[$key]
        if ($null -eq $value) { continue }
        $sources[$key] = 'explicit'
        $choices[$key] = $value
    }
    $language = Get-SetupControlValue 'ui_lang' $Lang
    if (!$language) { $language = 'en' }
    return @{
        version = $script:UiVersion; lang = $language
        input = [string]$choices.cam_input; cars = [string]$choices.cam_mode; preset = [string]$choices.camera_preset
        kept_settings = $kept; answered_setup = $choices.Count -gt 0
        setup = @{ schema=3; mode=$Mode; sources=$sources; choices=$choices }
    }
}

# Windows PowerShell 5.1, STA. The window owns all visual state. Worker
# runspaces only receive snapshots and publish progress through one mailbox.
function Start-SetupTask($Body, $Data) {
    $shell = [PowerShell]::Create()
    [void]$shell.AddScript($Body.ToString()).AddArgument($script:Gui.root).AddArgument($Data)
    return @{ shell = $shell; handle = $shell.BeginInvoke() }
}

function Receive-SetupTask($Task) {
    try {
        $result = $Task.shell.EndInvoke($Task.handle)
        if ($Task.shell.Streams.Error.Count) { throw $Task.shell.Streams.Error[0] }
        return $result
    } finally { $Task.shell.Dispose() }
}

function Start-Detection {
    $script:Gui.scan = Start-SetupTask {
        param($root, $specified)
        $ErrorActionPreference = 'Stop'
        . (Join-Path $root 'install.ps1') -Quiet
        if ($specified) {
            $resolved = Resolve-ScriptsPath $specified
            if ($resolved) { return $resolved }
            return
        }
        $known = foreach ($name in 'VODKA','VISE') {
            $path = Resolve-ScriptsPath (Join-Path $env:LOCALAPPDATA $name)
            if ($path) { $path }
        }
        if ($known) { return $known }
        Find-ViseScripts
    } $script:Gui.startTarget
}

function Get-DetectedFolders($Results) {
    # Resolve-ScriptsPath can emit an explicit null for a missing location.
    # A missing path must never count as another installation.
    $seen = @{}
    foreach ($path in $Results) {
        if ([string]::IsNullOrWhiteSpace($path)) { continue }
        $folder = $path.TrimEnd('\','/')
        if (!$seen.ContainsKey($folder)) {
            $seen[$folder] = $true
            $folder
        }
    }
}

function Set-SetupTarget([string]$Path) {
    $g = $script:Gui
    if ($g.review -or $g.phase -ne 'edit') { return }
    try {
        $resolved = Resolve-ScriptsPath $Path
        if (!$resolved) { throw (T 'bad_folder') }
        if ($g.uninstall) {
            # Removal must still work with a corrupt settings file or missing Luau plugin.
            $plan = Get-CineCamRemoval $resolved
            $g.target = $resolved
            $g.keep = $true
            $g.hadSettings = $plan.saves.Count -gt 0
            $g.installed = $plan.files.Count -gt 0
            $g.problem = ''
            Update-SetupPage
            return
        }
        if ($resolved -eq $g.target) { return }
        $saved = @{}
        $data = Join-Path $resolved '.data'
        $source = $null
        foreach ($name in 'cinecam.json','vicecam.json','coilcam.json') {
            $file = Join-Path $data $name
            if (Test-Path -LiteralPath $file -PathType Leaf) {
                $saved = Read-SettingsMap $file
                $source = $file
                break
            }
        }
        $g.customCameras = @()
        foreach ($custom in @($saved.camera_presets)) {
            if (!$custom.name) { continue }
            $look = @{}
            foreach ($p in $custom.values.PSObject.Properties) { $look[$p.Name] = $p.Value }
            $g.customCameras += @{ key = "u:$($custom.id)"; name = $custom.name; values = $look }
        }
        $g.cameras = @(Get-GuiCameraPresets)
        $g.pictures = @(Get-GuiPicturePresets $saved)
        $baseline = Get-SetupBaseline $saved
        $g.original = $baseline.values
        $g.inherited = $baseline.inherited
        # Edits made before detection are pending for the first target only.
        foreach ($key in @($g.edits.Keys)) {
            if (!$g.pending.ContainsKey($key)) { $g.edits.Remove($key) }
        }
        $g.target = $resolved
        $g.hadSettings = [bool]$source
        $g.keep = $g.hadSettings
        $g.values = $g.original.Clone()
        foreach ($key in $g.pending.Keys) { $g.values[$key] = $g.pending[$key]; $g.keep = $false }
        $g.pending = @{}
        $g.problem = ''
        $g.luau = Test-Path -LiteralPath (Join-Path (Split-Path -Parent $resolved) 'plugins\vise-luau.asi') -PathType Leaf
        $script:UiLang = $g.values.ui_lang
    } catch {
        $g.problem = $_.Exception.Message
        $g.target = ''
        if ($g.uninstall) { $g.hadSettings = $g.installed = $false }
    }
    Update-SetupPage
}

function Choose-SetupFolder {
    $dialog = [Windows.Forms.FolderBrowserDialog]::new()
    $dialog.Description = T 'folder_hint'
    $dialog.ShowNewFolderButton = $false
    if ($script:Gui.target) { $dialog.SelectedPath = $script:Gui.target }
    try {
        if ($dialog.ShowDialog() -eq 'OK') {
            $script:Gui.manual = $true
            Set-SetupTarget $dialog.SelectedPath
        }
    } finally { $dialog.Dispose() }
}

function Get-SetupDefaults {
    $values = Get-GuiDefaults
    $values.camera_preset = $script:DefaultCameraPreset
    $values.picture_preset = 'b:original'
    $values.hud_preset = 'b:Sedan-ABS'
    return $values
}

function Get-SetupSnapshot {
    $g = $script:Gui
    $values = $g.values.Clone()
    # Preserve unrelated settings (including custom presets) on upgrades.
    if ($g.hadSettings) {
        foreach ($key in @($values.Keys)) {
            if ($values[$key] -eq $g.original[$key]) { $values.Remove($key) }
        }
    }
    $values.ui_lang = $g.values.ui_lang
    $explicit = @{}
    foreach ($key in $script:SetupOldDefaults.Keys) {
        if ($values.ContainsKey($key) -and $values[$key] -eq $script:SetupOldDefaults[$key]) {
            $explicit[$key] = $values[$key]
        }
    }
    $mode = if ($g.keep) { 'keep' } elseif ($g.hadSettings) { 'upgrade' } else { 'fresh' }
    return @{
        folder = $g.target; existing = $g.hadSettings; keep = $g.keep
        setup = @{ lang = $g.values.ui_lang; values = $values; explicit = $explicit }
        answers = Get-SetupAnswers $mode $g.values.ui_lang $g.inherited $g.edits
        progress = [hashtable]::Synchronized(@{ current = @(0,'Preparing CineCam') })
    }
}

function Start-SetupCopy {
    $g = $script:Gui
    if ($g.phase -ne 'edit') { return }
    if ($g.uninstall) {
        if (!$g.review -or !$g.target -or (!$g.installed -and (!$g.hadSettings -or $g.keep))) { return }
        $g.request = @{
            folder=$g.target; keep=$g.keep
            progress=[hashtable]::Synchronized(@{current=@(0,'Checking CineCam files')})
        }
    } else {
        if ($g.page -eq 0) { return }
        if (!(Test-ViseScripts $g.target)) {
            $g.target = ''
            $g.problem = T 'bad_folder'
            $script:View.Tabs.SelectedIndex = 0
            return
        }
        $plugin = Join-Path (Split-Path -Parent $g.target) 'plugins\vise-luau.asi'
        if (!(Test-Path -LiteralPath $plugin -PathType Leaf)) {
            $warning = (T 'luau_missing') + "`n`n" + (T 'continue_anyway')
            if ([Windows.MessageBox]::Show($script:View.Window,$warning,'CineCam','YesNo','Warning','No') -ne 'Yes') { return }
        }
        $g.request = Get-SetupSnapshot
    }
    $g.request.uninstall = $g.uninstall
    Show-SetupStatus 'copy'
    try {
        $g.copy = Start-SetupTask {
            param($root,$request)
            $ErrorActionPreference = 'Stop'
            . (Join-Path $root 'install.ps1') -Quiet
            if (!(Test-ViseScripts $request.folder)) { throw 'VISE folder is no longer available.' }
            $script:InstallProgress = {
                param($percent,$text)
                $request.progress.current = @($percent,$text)
            }
            if ($request.uninstall) {
                Uninstall-CineCamFiles -Scripts $request.folder -KeepSettings $request.keep
            } else {
                Install-CineCamFiles -Scripts $request.folder -Setup $request.setup -AskSetup (!$request.keep) -HadSettings $request.existing
            }
        } $g.request
    } catch { Show-SetupStatus 'error' $_.Exception.Message }
}

function Get-SetupImage($Key) {
    $g = $script:Gui
    if (!$g.images.ContainsKey($Key)) {
        $g.images[$Key] = Read-CineCamWebP (Join-Path $g.studio "$Key.webp")
    }
    return $g.images[$Key]
}

function New-SetupItem($Id,$Label,$Icon,$Help,$Kind='switch',$Options=@()) {
    $g = $script:Gui
    $value = $g.values[$Id]
    if ($Id -eq 'override_preset' -and !$g.values.override_enabled) { $value = 'off' }
    $dark = $light = $null
    if ($Kind -eq 'switch') {
        if ($Id -eq 'keep') { $value = $g.keep }
        $state = if ($value) { 'on' } else { 'off' }
        $reading = if ($value) { 'On' } else { 'Off' }
        $dark = Get-SetupImage "common/black_switch_$state"
        $light = Get-SetupImage "common/white_switch_$state"
    } elseif ($Kind -eq 'folder') {
        $reading = if ($g.target) { Split-Path -Leaf (Split-Path -Parent $g.target) }
                   elseif ($g.scan) { 'Searching...' } else { 'Choose folder' }
        if ($g.hits.Count -gt 1) {
            $index = [array]::IndexOf($g.hits,$g.target)
            if ($index -ge 0) { $reading = "$reading   $($index+1)/$($g.hits.Count)" }
        }
    } else {
        $reading = [string]$value
        foreach ($option in $Options) {
            if ($option.key -ne $value) { continue }
            $reading = $option.name
            break
        }
    }
    return [pscustomobject]@{
        Id=$Id; Label=$Label; Help=$Help; Kind=$Kind; Options=$Options; Reading=$reading; Value=$value
        BrowseOnly=($Kind -eq 'folder' -and $g.hits.Count -lt 2)
        Black=(Get-SetupImage "icons/black/$Icon"); White=(Get-SetupImage "icons/white/$Icon")
        DarkSwitch=$dark; LightSwitch=$light
    }
}

function Get-SetupRows {
    $g = $script:Gui
    if ($g.uninstall) {
        New-SetupItem folder 'VISE folder' pin 'Select the VISE installation you want to remove CineCam from.' folder
        if ($g.hadSettings) {
            New-SetupItem keep 'Keep settings and presets' save 'Leave your saved setup on this PC for the next time you install CineCam.'
        }
        return
    }
    switch ($g.page) {
        0 {
            $languages = foreach ($lang in Get-CineCamLanguages) { @{ key=$lang.code; name=$lang.name } }
            $inputs = @(@{key='controller';name=(T 'input_pad')},@{key='mkb';name=(T 'input_mkb')})
            $modes = @(@{key='auto';name='Automatic'},@{key='hotkey';name='Camera key'})
            New-SetupItem folder 'VISE folder' pin (T 'folder_hint') folder
            New-SetupItem ui_lang 'Language' settings (T 'lang_title') choice $languages
            if ($g.hadSettings) {
                New-SetupItem keep (T 'keep_yes') save 'Keep your saved choices. New features and untouched older defaults use the V3 defaults.'
            }
            New-SetupItem cam_input 'Controls' gamepad (T 'input_title') choice $inputs
            New-SetupItem cam_mode 'Start in every car' power (T 'cars_title') choice $modes
            New-SetupItem camera_preset 'Starting camera' camera (T 'view_title') choice $g.cameras
            New-SetupItem cam_enabled 'Camera' eye 'Enable the CineCam driving camera.'
        }
        1 {
            $overrides = @(@{key='off';name='Off'}) + $g.cameras
            New-SetupItem passenger_cam 'Passenger camera' camera 'Use the driving camera when you ride as a passenger.'
            New-SetupItem garage_off 'Off in garages and shops' home 'Hand control back to the game inside garages and shops.'
            New-SetupItem override_preset 'Override preset' presets 'Use one camera for every vehicle class. "Off" restores your usual vehicle cameras.' choice $overrides
            New-SetupItem picture_preset 'Picture preset' picture 'Choose a picture look. "Original" keeps the game colors.' choice $g.pictures
        }
        2 {
            New-SetupItem drive_hud_enabled 'Vehicle HUD' eye 'Show speed and instruments while driving. Turning this off keeps your gauge choices.'
            if ($g.values.drive_hud_enabled) {
                New-SetupItem hud_rpm 'Tachometer' settings 'Show engine speed on supported instrument clusters.'
                New-SetupItem hud_fuel 'Fuel gauge' settings 'Show fuel on supported instrument clusters.'
                New-SetupItem hud_nos 'Nitrous gauge' settings 'Show nitrous on supported instrument clusters.'
            }
        }
        3 {
            New-SetupItem arrows_enabled 'Turn arrows' navigation 'Show chevrons before the next turn on your GPS route.'
            New-SetupItem road_enabled 'Road line' pin 'Draw your GPS route on the road ahead.'
            New-SetupItem signals_enabled 'Auto turn signals' next 'Signal before turns on your GPS route.'
            New-SetupItem hazards_enabled 'Hazards on arrival' warning 'Switch on the hazard lights at your destination.'
        }
        4 {
            New-SetupItem crash_slowmo 'Crash slow-mo' warning 'Slow time on hard impacts and rollovers in free roam.'
            New-SetupItem drunk_enabled 'Drunk cam' eye 'Add camera sway when the driver is drunk.'
            New-SetupItem nos_enabled 'Nitro effects' power 'Apply camera and picture effects when nitro fires.'
            New-SetupItem drift_enabled 'Drift cam' camera 'Follow the direction of travel during a slide.'
            New-SetupItem speed_rumble 'Speed rumble' gamepad 'Add a light rumble at high speed.'
            New-SetupItem brake_fov 'Braking FOV' fov 'Reduce the extra field of view when you brake hard.'
            New-SetupItem drone_autozoom 'Drone auto-zoom' distance 'Adjust the drone camera zoom with speed.'
        }
    }
}

function Update-SetupDetail {
    $v = $script:View
    $g = $script:Gui
    $item = $v.Rows.SelectedItem
    if (!$item -or $g.phase -ne 'edit') { return }
    $v.DetailTitle.Text = $item.Label
    $v.Help.Text = $item.Help
    $v.Fact.Text = 'Selected'
    $v.FactValue.Text = $item.Reading
    if ($g.uninstall) {
        $v.Hint.Text = if ($item.Id -eq 'keep') { 'This also applies to any local bug report stored with your settings.' }
                       elseif ($g.target) { $g.target } else { T 'folder_hint' }
        if ($item.Id -eq 'folder') {
            $v.Fact.Text = 'CineCam'
            $v.FactValue.Text = if (!$g.target) { 'Unchecked' } elseif ($g.installed) { 'Detected' }
                                elseif ($g.hadSettings) { 'Settings only' } else { 'Not found' }
        }
        return
    }
    $v.Hint.Text = 'You can change this later in CineCam Studio with F2.'
    if ($item.Id -eq 'folder') {
        if ($g.hits.Count -gt 1) { $v.Help.Text = 'Use the arrows to switch between detected folders. Select Change folder to browse.' }
        $v.Fact.Text = 'Luau scripts'
        $v.FactValue.Text = if (!$g.target) { 'Unchecked' } elseif ($g.luau) { 'Enabled' } else { 'Missing' }
        $v.Hint.Text = if ($g.target) { $g.target } else { $v.Context.Text }
    } elseif ($item.Id -eq 'cam_input') {
        $v.Hint.Text = (T 'input_help') -f $script:UiVersion
    } elseif ($item.Id -eq 'cam_mode') {
        $v.Hint.Text = T 'cars_help'
    } elseif ($item.Id -eq 'keep') {
        $v.Hint.Text = 'Editing a setting turns this off. Turn it back on to undo your setup edits.'
    } elseif ($item.Id -eq 'ui_lang') {
        $v.Hint.Text = 'Setup installs the chosen menu language with English as a fallback.'
    }
}

function Update-RemovalPage {
    $g = $script:Gui
    $v = $script:View
    $v.Heading.Text = if ($g.review) { 'Confirm removal' } else { 'Uninstall CineCam' }
    $v.Removal.Visibility = 'Visible'
    $v.ChangeFolder.Visibility = if ($g.review) { 'Collapsed' } else { 'Visible' }
    $v.Back.Visibility = if ($g.review) { 'Visible' } else { 'Collapsed' }
    $v.Rows.IsHitTestVisible = !$g.review
    [Windows.Input.KeyboardNavigation]::SetTabNavigation($v.Rows, $(if ($g.review) { 'None' } else { 'Once' }))
    $v.Primary.IsEnabled = !$g.target -or $g.installed -or ($g.hadSettings -and !$g.keep)
    $v.Primary.Content = if (!$g.target) { T 'browse' } elseif (!$g.review) { 'Review' }
                         elseif ($g.installed) { 'Uninstall' } else { 'Delete settings' }
    $v.Primary.Background = if ($g.review) { '#A33819' } else { '#FFD26A' }
    $v.Primary.Foreground = if ($g.review) { 'White' } else { '#171A1D' }
    $v.Footer.Text = if ($g.review) { 'Select Back to change your choices.' } else { 'Close GTA VI before removing CineCam.' }
    $v.RemovalTitle.Text = if (!$g.target) { 'Choose your VISE folder' }
                           elseif ($g.installed) { 'What will be removed' }
                           elseif ($g.hadSettings) { 'Only saved data remains' } else { 'CineCam was not found' }
    $v.RemovalInfo.Text = if (!$g.target) { T 'folder_hint' }
                          elseif ($g.installed) { 'CineCam scripts, Studio artwork, fonts and the report helper for this folder. VISE and other mods stay installed.' }
                          elseif ($g.hadSettings) { 'CineCam is already uninstalled. Turn off Keep settings and presets to delete the remaining data.' }
                          else { 'Select Change folder to check another VISE installation.' }
    $v.RemovalSave.Text = if (!$g.hadSettings) { '' }
                          elseif ($g.keep) { 'Your settings, presets and local reports will stay on this PC.' }
                          else { 'Your CineCam settings, presets and local reports will be permanently deleted.' }
    $v.RemovalSave.Foreground = if ($g.keep) { '#16685A' } else { '#A33819' }
}

function Update-SetupPage([int]$Index=0) {
    $v = $script:View
    $g = $script:Gui
    if ($g.phase -ne 'edit') { return }
    $g.page = [Math]::Max(0,$v.Tabs.SelectedIndex)
    $v.Heading.Text = $v.Tabs.SelectedItem.Label
    $v.Context.Text = if ($g.problem) { $g.problem }
        elseif (!$g.target -and $g.scan) { T 'looking' }
        elseif (!$g.target) { T 'folder_pick' }
        elseif (!$g.uninstall -and !$g.luau) { T 'luau_missing' }
        else { $g.target }
    $v.Context.ToolTip = $v.Context.Text
    $v.Context.Foreground = if ($g.problem -or (!$g.uninstall -and $g.target -and !$g.luau)) { '#A33819' } else { '#484D51' }
    $v.Primary.Content = if (!$g.target) { T 'browse' } elseif (!$g.page) { 'Next' } else { 'Install' }
    $v.Primary.ToolTip = if ($g.page -and $g.target) { T 'privacy' } else { $null }
    $v.Back.Content = T 'back'
    $v.CancelLabel.Text = T 'close'
    $v.Help.FlowDirection = $v.Hint.FlowDirection = if ($script:UiLang -in 'he','ar','fa','ur') { 'RightToLeft' } else { 'LeftToRight' }
    $v.Back.Visibility = if ($g.page) { 'Visible' } else { 'Collapsed' }
    $v.Footer.Text = if ($g.page) { 'Setup shares anonymous installer answers.' }
                     elseif ($g.target) { "CineCam   /   V$script:UiVersion   /   Review features next" }
                     else { "CineCam   /   V$script:UiVersion" }
    $v.Footer.ToolTip = if (!$g.uninstall) { T 'privacy' }
    if ($g.uninstall) { Update-RemovalPage }
    $v.Rows.ItemsSource = @(Get-SetupRows)
    $v.Rows.SelectedIndex = $Index
    Update-SetupDetail
}

function Set-SetupChoice($Item,$Choice) {
    $g = $script:Gui
    if ($g.phase -ne 'edit') { return }
    $index = $script:View.Rows.SelectedIndex
    if ($Item.Id -eq 'keep') {
        $g.keep = !$g.keep
        if ($g.keep -and !$g.uninstall) {
            $g.values = $g.original.Clone()
            $g.edits = @{}
            $g.pending = @{}
        }
    } else {
        $g.keep = $false
        if ($Item.Kind -eq 'switch') {
            $g.values[$Item.Id] = !$g.values[$Item.Id]
        } elseif ($Item.Id -eq 'override_preset') {
            # Override is independent of the starting camera and its framing.
            $g.values.override_enabled = $Choice.key -ne 'off'
            if ($g.values.override_enabled) { $g.values.override_preset = $Choice.key }
            if (!$g.target) { $g.pending.override_enabled = $g.values.override_enabled }
        } else {
            $g.values[$Item.Id] = $Choice.key
            if ($Item.Id -in 'camera_preset','picture_preset') {
                foreach ($key in $Choice.values.Keys) {
                    $g.values[$key] = $Choice.values[$key]
                    if (!$g.target) { $g.pending[$key] = $Choice.values[$key] }
                }
            } elseif ($Item.Id -eq 'cam_input') {
                $g.values.cam_autocenter = if ($Choice.key -eq 'mkb') { 'off' } else { 'console' }
                if (!$g.target) { $g.pending.cam_autocenter = $g.values.cam_autocenter }
            }
        }
        # Record the row action, not a diff or the settings a preset also writes.
        $g.edits[$Item.Id] = if ($Item.Kind -eq 'switch') { $g.values[$Item.Id] } else { $Choice.key }
        if (!$g.target) { $g.pending[$Item.Id] = $g.values[$Item.Id] }
    }
    $script:UiLang = $g.values.ui_lang
    Update-SetupPage $index
}

function Invoke-SetupRow([int]$Direction=1) {
    $g = $script:Gui
    if ($g.review -or $g.phase -ne 'edit') { return }
    $item = $script:View.Rows.SelectedItem
    if (!$item) { return }
    if ($item.Kind -eq 'switch') { Set-SetupChoice $item; return }
    $step = if ($Direction -lt 0) { -1 } else { 1 }
    if ($item.Kind -eq 'folder') {
        if ($g.hits.Count -lt 2) { Choose-SetupFolder; return }
        $options = $g.hits
        $index = [array]::IndexOf($options,$g.target)
    } else {
        $options = $item.Options
        $index = [array]::IndexOf(@($options | ForEach-Object { $_.key }),$item.Value)
    }
    if (!$options.Count) { return }
    if ($index -lt 0 -and $step -lt 0) { $index = 0 }
    $choice = $options[($index + $step + $options.Count) % $options.Count]
    if ($item.Kind -eq 'folder') { Set-SetupTarget $choice }
    else { Set-SetupChoice $item $choice }
}

function Start-SetupAnimation($Object,$Property,$From,$To,$Seconds,[switch]$Repeat) {
    $animation = [Windows.Media.Animation.DoubleAnimation]::new($From,$To,[TimeSpan]::FromSeconds($Seconds))
    if ($Repeat) {
        $animation.AutoReverse = $true
        $animation.RepeatBehavior = [Windows.Media.Animation.RepeatBehavior]::Forever
    }
    $Object.BeginAnimation($Property,$animation)
}

function Show-SetupStatus($Phase,$Message='') {
    $g = $script:Gui
    $v = $script:View
    $g.phase = $Phase
    $v.Removal.Visibility = 'Collapsed'
    if ($g.uninstall) {
        $v.Primary.Background = '#FFD26A'
        $v.Primary.Foreground = '#171A1D'
    }
    $v.Status.Visibility = 'Visible'
    $v.ChangeFolder.Visibility = $v.Rows.Visibility = $v.Reader.Visibility = 'Collapsed'
    $v.Tabs.IsHitTestVisible = $false
    [Windows.Input.KeyboardNavigation]::SetTabNavigation($v.Tabs,'None')
    $v.Back.Visibility = $v.Cancel.Visibility = 'Collapsed'
    $v.Primary.Visibility = if ($Phase -eq 'copy') { 'Collapsed' } else { 'Visible' }
    $v.Primary.Content = T 'close'
    $v.Primary.ToolTip = $null
    $v.Destination.Text = $g.target
    $v.Context.Text = "CineCam   /   V$script:UiVersion"
    $v.Context.Foreground = '#484D51'
    $v.Footer.Text = ''
    if ($Phase -eq 'copy') {
        $v.Tabs.ItemsSource = $g.stages
        $v.Tabs.SelectedIndex = 0
        $v.Back.Content = T 'back'
        $v.Heading.Text = if ($g.uninstall) { 'Uninstalling CineCam' } else { T 'installing' }
        $v.Stage.FontSize = 28
        $v.Stage.Text = $g.request.progress.current[1]
        $v.Percent.Text = '0%'
        $v.Fill.Width = 0
        $v.Track.Visibility = 'Visible'
        if (!$g.values.ui_reduce_motion) {
            Start-SetupAnimation $v.Palm.RenderTransform ([Windows.Media.RotateTransform]::AngleProperty) -3 4 2.3 -Repeat
            Start-SetupAnimation $v.PalmRight.RenderTransform ([Windows.Media.RotateTransform]::AngleProperty) 3 -3 2.8 -Repeat
        }
    } elseif ($Phase -eq 'done') {
        $v.Tabs.SelectedIndex = 3
        if ($g.uninstall) {
            $v.Heading.Text = 'CineCam is uninstalled'
            $v.Stage.Text = if (!$g.hadSettings) { 'VISE and your other mods are unchanged.' }
                            elseif ($g.request.keep) { 'Your settings and presets are saved for next time.' }
                            else { 'Your settings, presets and local reports were removed.' }
        } else {
            $v.Heading.Text = T 'done'
            $v.Stage.Text = T 'play'
            $v.Stage.FontSize = 20
        }
        $v.Percent.Text = '100%'
        $v.Fill.Width = 1150
        $g.cancelled = $false
    } else {
        $v.Heading.Text = if ($g.uninstall) { 'Uninstall stopped' } else { 'Installation stopped' }
        $v.Stage.Text = $Message
        $v.Stage.ToolTip = $Message
        $v.Percent.Text = ''
        $v.Track.Visibility = 'Collapsed'
        $v.Back.Visibility = 'Visible'
    }
}

function Update-SetupJobs {
    $g = $script:Gui
    $v = $script:View
    if ($g.scan -and $g.scan.handle.IsCompleted) {
        try { $g.hits = @(Get-DetectedFolders (Receive-SetupTask $g.scan)) }
        catch { $g.hits = @() }
        $g.scan = $null
        if (!$g.target -and !$g.manual) {
            if ($g.hits.Count -eq 1) { Set-SetupTarget $g.hits[0] }
            else {
                $g.problem = if ($g.hits.Count) { T 'found_many' } elseif ($g.startTarget) { T 'bad_folder' } else { T 'drag' }
                Update-SetupPage
            }
        }
    }
    if ($g.copy) {
        $current = $g.request.progress.current
        $v.Stage.Text = $current[1]
        $v.Percent.Text = "$($current[0])%"
        $v.Fill.Width = 11.5 * $current[0]
        $v.Tabs.SelectedIndex = if ($current[0] -ge 88) { 2 } elseif ($current[0] -ge 22) { 1 } else { 0 }
        if ($g.copy.handle.IsCompleted) {
            try {
                [void](Receive-SetupTask $g.copy)
                Show-SetupStatus 'done'
            } catch { Show-SetupStatus 'error' $_.Exception.GetBaseException().Message }
            $g.copy = $null
            if ($g.phase -eq 'done' -and !$g.uninstall) {
                $g.share = Start-SetupTask {
                    param($root,$answers)
                    . (Join-Path $root 'install.ps1') -Quiet
                    [void](Send-InstallAnswers $answers)
                } $g.request.answers
            }
        }
    }
    if ($g.share -and $g.share.handle.IsCompleted) {
        try { [void](Receive-SetupTask $g.share) } catch {} finally { $g.share = $null }
    }
    if ($v.Splash.Visibility -eq 'Visible' -and $g.clock.Elapsed.TotalMilliseconds -ge 720) {
        $v.Splash.Visibility = 'Collapsed'
    }
}

function Move-SetupBack {
    $g = $script:Gui
    $v = $script:View
    if ($g.phase -eq 'error') {
        $v.Status.Visibility = 'Collapsed'
        $v.Rows.Visibility = $v.Reader.Visibility = $v.ChangeFolder.Visibility = $v.Cancel.Visibility = 'Visible'
        $v.Tabs.IsHitTestVisible = $true
        [Windows.Input.KeyboardNavigation]::SetTabNavigation($v.Tabs,'Once')
        $v.Tabs.ItemsSource = $g.tabs
        $v.Tabs.SelectedIndex = $g.page
        $g.phase = 'edit'
        if ($g.uninstall) {
            $g.review = $false
            Set-SetupTarget $g.target
            return
        }
        Update-SetupPage
    } elseif ($g.phase -eq 'edit' -and $g.review) {
        $g.review = $false
        Update-SetupPage
    } elseif ($g.phase -eq 'edit' -and $g.page) { $v.Tabs.SelectedIndex-- }
}

function Invoke-SetupPrimary {
    $g = $script:Gui
    $v = $script:View
    if ($g.phase -eq 'copy') { return }
    if ($g.phase -ne 'edit') { $v.Window.Close(); return }
    if (!$g.target) {
        $v.Tabs.SelectedIndex = 0
        $v.Rows.SelectedIndex = 0
        Invoke-SetupRow
    } elseif ($g.uninstall) {
        if (!$v.Primary.IsEnabled) { return }
        if ($g.review) { Start-SetupCopy }
        else {
            $g.review = $true
            Update-SetupPage
            [void]$v.Back.Focus()
        }
    } elseif (!$g.page) { $v.Tabs.SelectedIndex = 1 }
    else { Start-SetupCopy }
}

function Get-SetupTabs($Items) {
    foreach ($tab in $Items) {
        $label,$icon = $tab.Split(':')
        [pscustomobject]@{
            Label=$label; Tab=(Get-SetupImage 'themes/newyear/tab')
            Black=(Get-SetupImage "icons/black/$icon"); White=(Get-SetupImage "icons/white/$icon")
        }
    }
}

function New-SetupWindow($Root,$StartTarget,[switch]$Uninstall) {
    Add-Type -AssemblyName PresentationFramework,PresentationCore,WindowsBase,System.Windows.Forms
    $script:Gui = @{
        root=$Root; studio=(Join-Path $Root 'src\scripts\cinecam_ui\studio')
        startTarget=$StartTarget; target=''; hits=@(); pending=@{}; phase='edit'; page=0
        cancelled=$true; hadSettings=$false; keep=$false; images=@{}; edits=@{}; inherited=@{}
        uninstall=[bool]$Uninstall; review=$false; installed=$false
        customCameras=@(); clock=[Diagnostics.Stopwatch]::new()
    }
    $g = $script:Gui
    $g.cameras = @(Get-GuiCameraPresets)
    $g.pictures = @(Get-GuiPicturePresets)
    $g.values = Get-SetupDefaults
    $script:UiLang = 'en'
    $reader = [Xml.XmlReader]::Create((Join-Path $Root 'install_studio.xaml'))
    try { $window = [Windows.Markup.XamlReader]::Load($reader) } finally { $reader.Dispose() }
    $script:View = @{Window=$window}
    $v = $script:View
    foreach ($name in ('Surface Plate Logo Grip Heading Context ChangeFolder ChangeIcon Tabs Rows Removal RemovalTitle RemovalInfo RemovalSave Reader DetailTitle Help DiagramGrid DiagramCamera DiagramCar Fact FactValue Hint Status Skyline StatusLogo Palm PalmRight Percent Stage Track Fill Destination Cancel CancelLabel CloseIcon Footer Back Primary Splash Zoom WelcomeArt').Split(' ')) {
        $v[$name] = $window.FindName($name)
    }
    $work = [Windows.SystemParameters]::WorkArea
    $scale = [Math]::Min(.85,[Math]::Min(($work.Width-32)/1520,($work.Height-32)/860))
    $window.Width = 1520 * $scale
    $window.Height = 860 * $scale
    $fonts = [Uri]::new("$Root\src\scripts\cinecam_fonts\studio\")
    $window.FontFamily = [Windows.Media.FontFamily]::new($fonts,'./#Inter, Segoe UI')
    $v.Heading.FontFamily = [Windows.Media.FontFamily]::new($fonts,'./#Montserrat, Segoe UI')
    $v.Plate.Source = Get-SetupImage 'plates/sidepanel_newyear'
    $v.Logo.Source = $v.StatusLogo.Source = Get-SetupImage 'logo/newyear'
    $v.CloseIcon.Source = Get-SetupImage 'icons/white/close'
    $v.ChangeIcon.Source = Get-SetupImage 'icons/black/edit'
    $v.WelcomeArt.Source = Get-SetupImage 'welcome/newyear'
    $v.DiagramGrid.Source = Get-SetupImage 'diagram/black_grid'
    $v.DiagramCar.Source = Get-SetupImage 'diagram/black_car'
    $v.DiagramCamera.Source = Get-SetupImage 'diagram/black_camera'
    $v.Skyline.Source = Get-SetupImage 'layers/skyline'
    $mask = [Windows.Media.ImageBrush]::new((Get-SetupImage 'layers/palm'))
    $v.Palm.OpacityMask = $mask
    $mirror = $mask.Clone()
    $mirror.RelativeTransform = [Windows.Media.ScaleTransform]::new(-1,1,.5,.5)
    $v.PalmRight.OpacityMask = $mirror
    if ($g.uninstall) {
        $window.Title = 'Uninstall CineCam'
        # A double-click on Review must not also confirm the removal.
        $v.Primary.Add_PreviewMouseLeftButtonDown({
            param($sender,$event)
            if ($script:Gui.review -and $event.ClickCount -gt 1) { $event.Handled = $true }
        })
        $g.tabs = @(Get-SetupTabs @('Uninstall:settings'))
        $g.stages = @(Get-SetupTabs @('Checking:presets','Removing:picture','Finishing:settings','Removed:check'))
    } else {
        $g.tabs = @(Get-SetupTabs @('Setup:home','Driving:camera','HUD:eye','Navigation:navigation','Effects:picture'))
        $g.stages = @(Get-SetupTabs @('Scripts:presets','Studio:picture','Finishing:settings','Installed:check'))
    }
    $v.Tabs.ItemsSource = $g.tabs
    $v.Tabs.Add_SelectionChanged({ Update-SetupPage })
    $v.Rows.Add_SelectionChanged({ Update-SetupDetail })
    $v.Rows.Add_PreviewMouseLeftButtonUp({
        param($sender,$event)
        $container = [Windows.Controls.ItemsControl]::ContainerFromElement($sender,$event.OriginalSource)
        if (!$container) { return }
        $sender.SelectedItem = $container.Content
        $part = $event.OriginalSource
        $direction = if ($part.Name -eq 'Prev') { -1 } else { 1 }
        Invoke-SetupRow $direction
        $event.Handled = $true
    })
    $v.ChangeFolder.Add_Click({ Choose-SetupFolder })
    $v.Primary.Add_Click({ Invoke-SetupPrimary })
    $v.Back.Add_Click({ Move-SetupBack })
    $v.Cancel.Add_Click({ $script:View.Window.Close() })
    $v.Grip.Add_MouseLeftButtonDown({ $script:View.Window.DragMove() })
    $v.Splash.Add_MouseLeftButtonDown({ $this.Visibility = 'Collapsed'; $_.Handled = $true })
    $window.Add_Drop({
        if ($script:Gui.phase -ne 'edit' -or $script:Gui.review) { return }
        $paths = $_.Data.GetData([Windows.DataFormats]::FileDrop)
        if ($paths) { $script:Gui.manual = $true; Set-SetupTarget $paths[0] }
    })
    $window.Add_PreviewKeyDown({
        param($sender,$e)
        $v = $script:View
        if ($script:Gui.phase -eq 'copy') { return }
        if ($v.Splash.IsVisible) { $v.Splash.Visibility = 'Collapsed'; $e.Handled = $true; return }
        if ($e.Key -eq 'Escape') {
            if ($v.Back.IsVisible) { Move-SetupBack } else { $sender.Close() }
        } elseif ($e.OriginalSource -is [Windows.Controls.Button]) { return }
        elseif ($script:Gui.phase -ne 'edit' -or $script:Gui.review) { return }
        elseif ($v.Tabs.IsKeyboardFocusWithin) { return }
        elseif ($e.Key -eq 'Down') { $v.Rows.SelectedIndex = ($v.Rows.SelectedIndex+1) % $v.Rows.Items.Count }
        elseif ($e.Key -eq 'Up') { $v.Rows.SelectedIndex = ($v.Rows.SelectedIndex+$v.Rows.Items.Count-1) % $v.Rows.Items.Count }
        elseif ($e.Key -eq 'Right') { Invoke-SetupRow 1 }
        elseif ($e.Key -eq 'Left') { Invoke-SetupRow -1 }
        elseif ($e.Key -in @('Return','Space')) { Invoke-SetupRow }
        else { return }
        $e.Handled = $true
    })
    $window.Add_Closing({ if ($script:Gui.phase -eq 'copy') { $_.Cancel = $true } })
    $g.timer = [Windows.Threading.DispatcherTimer]::new()
    $g.timer.Interval = [TimeSpan]::FromMilliseconds(45)
    $g.timer.Add_Tick({ Update-SetupJobs })
    $window.Add_ContentRendered({
        $v = $script:View
        $g = $script:Gui
        $g.clock.Restart()
        Start-SetupAnimation $v.Zoom ([Windows.Media.ScaleTransform]::ScaleXProperty) 1.025 1 .65
        Start-SetupAnimation $v.Zoom ([Windows.Media.ScaleTransform]::ScaleYProperty) 1.025 1 .65
        Start-SetupAnimation $v.WelcomeArt ([Windows.UIElement]::OpacityProperty) .65 1 .23
        Start-Detection
        $v.Tabs.SelectedIndex = 0
        $g.timer.Start()
    })
}

function Show-CineCamInstaller([string]$StartTarget,[string]$Root,[switch]$Uninstall) {
    New-SetupWindow $Root $StartTarget -Uninstall:$Uninstall
    try { [void]$script:View.Window.ShowDialog() }
    finally {
        $script:Gui.timer.Stop()
        foreach ($name in 'scan','share') {
            $task = $script:Gui[$name]
            if (!$task) { continue }
            if ($task.handle.IsCompleted) { $task.shell.Dispose() }
            else { [void]$task.shell.BeginStop($null,$null) }
        }
    }
    return @{ cancelled=$script:Gui.cancelled }
}
