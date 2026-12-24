# CineCam installer window. Dot-sourced by install.ps1.
# Segoe UI draws every installer language, including Russian and Ukrainian.

function Get-CineCamLanguages {
    return @(
        @{ code = "en"; name = "English" },
        @{ code = "es"; name = "Español" },
        @{ code = "ru"; name = "Русский" },
        @{ code = "uk"; name = "Українська" },
        @{ code = "fr"; name = "Français" },
        @{ code = "de"; name = "Deutsch" },
        @{ code = "pt"; name = "Português" }
    )
}

function Get-GuiThemes {
    return @(
        @{
            id = "xmas"; name = "Christmas"
            night = @(5, 19, 16); panel = @(16, 45, 37); pink = @(255, 98, 104)
            gold = @(255, 218, 153); aqua = @(150, 239, 197); ink = @(20, 9, 25)
            copy = @(213, 228, 220); sil = @(2, 8, 6); sky = @(4, 22, 18)
            glowA = @(255, 98, 104); glowB = @(255, 218, 153)
            logo = "CineCam_xmas_logo.png"
        },
        @{
            id = "newyear"; name = "New Year"
            night = @(7, 16, 24); panel = @(18, 36, 51); pink = @(255, 213, 106)
            gold = @(155, 231, 255); aqua = @(184, 243, 255); ink = @(8, 14, 22)
            copy = @(214, 230, 238); sil = @(4, 10, 16); sky = @(6, 18, 28)
            glowA = @(155, 231, 255); glowB = @(255, 213, 106)
            logo = "CineCam_ny_logo.png"
        },
        @{
            id = "cinecam"; name = "CineCam"
            night = @(10, 8, 20); panel = @(32, 23, 47); pink = @(255, 41, 149)
            gold = @(117, 239, 255); aqua = @(102, 245, 231); ink = @(18, 8, 28)
            copy = @(220, 210, 230); sil = @(8, 6, 18); sky = @(12, 8, 22)
            glowA = @(255, 41, 149); glowB = @(117, 239, 255)
            logo = "CineCam_logo.png"
        }
    )
}

function Get-GuiColor([int[]]$Rgb) {
    return [System.Drawing.Color]::FromArgb($Rgb[0], $Rgb[1], $Rgb[2])
}

function Draw-GuiGlow($Graphics, [int]$Cx, [int]$Cy, [int]$Width, [int]$Height, $Color, [int]$Alpha) {
    $path = New-Object System.Drawing.Drawing2D.GraphicsPath
    $path.AddEllipse(($Cx - [int]($Width / 2)), ($Cy - [int]($Height / 2)), $Width, $Height)
    $glow = New-Object System.Drawing.Drawing2D.PathGradientBrush $path
    $glow.CenterPoint = New-Object System.Drawing.PointF $Cx, $Cy
    $glow.CenterColor = [System.Drawing.Color]::FromArgb($Alpha, $Color.R, $Color.G, $Color.B)
    $glow.SurroundColors = [System.Drawing.Color[]]@([System.Drawing.Color]::FromArgb(0, $Color.R, $Color.G, $Color.B))
    $Graphics.FillPath($glow, $path)
    $glow.Dispose()
    $path.Dispose()
}

function Get-GuiTheme {
    foreach ($theme in (Get-GuiThemes)) {
        if ($theme.id -eq $script:Gui.theme) { return $theme }
    }
    return (Get-GuiThemes)[0]
}

function Set-GuiDarkTitle($Form) {
    try {
        if (-not ("CineCamDwm" -as [type])) {
            Add-Type -Namespace CineCam -Name Dwm -MemberDefinition @"
[DllImport("dwmapi.dll")]
public static extern int DwmSetWindowAttribute(IntPtr hwnd, int attr, ref int attrValue, int attrSize);
"@
        }
        $on = 1
        [void][CineCam.Dwm]::DwmSetWindowAttribute($Form.Handle, 20, [ref]$on, 4)
    } catch { }
}

function Add-GuiArtType {
    if ("CineCamArt" -as [type]) { return }
    Add-Type -ReferencedAssemblies System.Drawing -TypeDefinition @"
using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Runtime.InteropServices;

public static class CineCamArt {
    static Bitmap To32(string path) {
        using (Bitmap src = new Bitmap(path)) {
            Bitmap dst = new Bitmap(src.Width, src.Height, PixelFormat.Format32bppArgb);
            using (Graphics g = Graphics.FromImage(dst)) {
                g.DrawImage(src, 0, 0, src.Width, src.Height);
            }
            return dst;
        }
    }

    public static Bitmap Mask(string path, Color tint) {
        using (Bitmap src = To32(path)) {
            Bitmap dst = new Bitmap(src.Width, src.Height, PixelFormat.Format32bppArgb);
            Rectangle rect = new Rectangle(0, 0, src.Width, src.Height);
            BitmapData sd = src.LockBits(rect, ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb);
            BitmapData dd = dst.LockBits(rect, ImageLockMode.WriteOnly, PixelFormat.Format32bppArgb);
            int bytes = Math.Abs(sd.Stride) * src.Height;
            byte[] sp = new byte[bytes];
            byte[] dp = new byte[bytes];
            Marshal.Copy(sd.Scan0, sp, 0, bytes);
            for (int i = 0; i < bytes; i += 4) {
                int b = sp[i], gch = sp[i + 1], r = sp[i + 2], a = sp[i + 3];
                int bright = (r * 3 + gch * 6 + b) / 10;
                int alpha = 0;
                if (a > 12 && bright > 16) {
                    alpha = Math.Min(255, (bright - 16) * 255 / 170);
                    if (alpha > a) alpha = a;
                }
                dp[i] = tint.B;
                dp[i + 1] = tint.G;
                dp[i + 2] = tint.R;
                dp[i + 3] = (byte)alpha;
            }
            Marshal.Copy(dp, 0, dd.Scan0, bytes);
            src.UnlockBits(sd);
            dst.UnlockBits(dd);
            return dst;
        }
    }

    public static Bitmap Punch(string path, int threshold) {
        using (Bitmap src = To32(path)) {
            Bitmap dst = new Bitmap(src.Width, src.Height, PixelFormat.Format32bppArgb);
            Rectangle rect = new Rectangle(0, 0, src.Width, src.Height);
            BitmapData sd = src.LockBits(rect, ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb);
            BitmapData dd = dst.LockBits(rect, ImageLockMode.WriteOnly, PixelFormat.Format32bppArgb);
            int bytes = Math.Abs(sd.Stride) * src.Height;
            byte[] sp = new byte[bytes];
            byte[] dp = new byte[bytes];
            Marshal.Copy(sd.Scan0, sp, 0, bytes);
            for (int i = 0; i < bytes; i += 4) {
                int bright = (sp[i + 2] * 3 + sp[i + 1] * 6 + sp[i]) / 10;
                dp[i] = sp[i];
                dp[i + 1] = sp[i + 1];
                dp[i + 2] = sp[i + 2];
                dp[i + 3] = (byte)((bright <= threshold) ? 0 : sp[i + 3]);
            }
            Marshal.Copy(dp, 0, dd.Scan0, bytes);
            src.UnlockBits(sd);
            dst.UnlockBits(dd);
            return dst;
        }
    }
}
"@
}

function Get-GuiTextHeight([string]$Text, $Font, [int]$Width) {
    if ([string]::IsNullOrWhiteSpace($Text)) { return 0 }
    $flags = [System.Windows.Forms.TextFormatFlags]::WordBreak -bor [System.Windows.Forms.TextFormatFlags]::TextBoxControl
    $size = [System.Windows.Forms.TextRenderer]::MeasureText($Text, $Font, (New-Object System.Drawing.Size ([Math]::Max(40, $Width), 0)), $flags)
    return [Math]::Max(22, $size.Height + 6)
}

function Clear-GuiBody {
    while ($script:GuiInner.Controls.Count -gt 0) {
        $child = $script:GuiInner.Controls[0]
        $script:GuiInner.Controls.RemoveAt(0)
        $child.Dispose()
    }
    $script:GuiPathBox = $null
    $script:GuiScroll = 0
}

function Set-GuiFooter([bool]$ShowBack, [string]$NextText, [bool]$ShowNext) {
    $script:GuiBack.Visible = $ShowBack
    $script:GuiBack.Text = T "back"
    $script:GuiNext.Visible = $ShowNext
    $script:GuiNext.Text = $NextText
}

function Get-GuiContentWidth {
    $width = $script:GuiBody.ClientSize.Width
    if ($script:GuiMaxScroll -gt 0) { $width -= 16 }
    return [Math]::Max(240, $width)
}

function Set-GuiScroll([int]$Offset) {
    $max = [Math]::Max(0, $script:GuiMaxScroll)
    if ($Offset -lt 0) { $Offset = 0 }
    if ($Offset -gt $max) { $Offset = $max }
    $script:GuiScroll = $Offset
    $script:GuiInner.Top = -$Offset
    if ($script:GuiTrack) { $script:GuiTrack.Invalidate() }
}

function Update-GuiScroll {
    $view = $script:GuiBody.ClientSize.Height
    $bottom = 0
    for ($i = 0; $i -lt $script:GuiInner.Controls.Count; $i++) {
        $child = $script:GuiInner.Controls[$i]
        $edge = $child.Top + $child.Height
        if ($edge -gt $bottom) { $bottom = $edge }
    }
    $script:GuiMaxScroll = [Math]::Max(0, $bottom + 8 - $view)
    $script:GuiInner.Width = Get-GuiContentWidth
    for ($i = 0; $i -lt $script:GuiInner.Controls.Count; $i++) {
        $child = $script:GuiInner.Controls[$i]
        if ($child.Tag -is [string] -and $child.Tag -eq "stretch") {
            $child.Width = $script:GuiInner.Width
            if ($child -is [System.Windows.Forms.Label] -and -not $child.Dock) {
                $child.Height = Get-GuiTextHeight $child.Text $child.Font $child.Width
            }
        }
    }
    $bottom = 0
    for ($i = 0; $i -lt $script:GuiInner.Controls.Count; $i++) {
        $child = $script:GuiInner.Controls[$i]
        $edge = $child.Top + $child.Height
        if ($edge -gt $bottom) { $bottom = $edge }
    }
    $script:GuiMaxScroll = [Math]::Max(0, $bottom + 8 - $view)
    $script:GuiInner.Width = Get-GuiContentWidth
    $script:GuiInner.Height = [Math]::Max($view, $bottom + 8)
    $script:GuiTrack.Visible = $script:GuiMaxScroll -gt 0
    $script:GuiTrack.Height = $script:GuiBody.Height
    $script:GuiTrack.Left = $script:GuiBody.Right + 6
    $script:GuiTrack.Top = $script:GuiBody.Top
    $script:GuiTrack.BringToFront()
    Set-GuiScroll $script:GuiScroll
}

function New-GuiChoice([string]$Text, [int]$Top, [string]$Value, [bool]$Selected = $false) {
    $width = Get-GuiContentWidth
    $btn = New-Object System.Windows.Forms.Button
    $btn.Location = New-Object System.Drawing.Point 0, $Top
    $btn.Size = New-Object System.Drawing.Size $width, 46
    $btn.FlatStyle = "Flat"
    $btn.FlatAppearance.BorderSize = 1
    $btn.FlatAppearance.BorderColor = $(if ($Selected) { $script:GuiAqua } else { $script:GuiLine })
    $btn.BackColor = $script:GuiPanel
    $btn.ForeColor = $(if ($Selected) { $script:GuiAqua } else { $script:GuiWhite })
    $btn.Font = $script:GuiFontLang
    $btn.TextAlign = "MiddleLeft"
    $btn.Padding = New-Object System.Windows.Forms.Padding 16, 0, 12, 0
    $btn.Text = $Text
    $btn.Tag = "stretch"
    $btn.AccessibleName = $Value
    $btn.AccessibleDescription = $(if ($Selected) { "selected" } else { "" })
    $btn.Add_Click({
        try {
            Invoke-GuiChoice ([string]$this.AccessibleName)
        } catch {
            $script:Gui.error = $_.Exception.Message
            Go-GuiStep "error"
        }
    })
    $btn.Add_MouseEnter({
        $this.FlatAppearance.BorderColor = $script:GuiAqua
        $this.ForeColor = $script:GuiAqua
    })
    $btn.Add_MouseLeave({
        if ($this.AccessibleDescription -eq "selected") {
            $this.FlatAppearance.BorderColor = $script:GuiAqua
            $this.ForeColor = $script:GuiAqua
        } else {
            $this.FlatAppearance.BorderColor = $script:GuiLine
            $this.ForeColor = $script:GuiWhite
        }
    })
    $btn.Add_MouseWheel({
        param($sender, $e)
        Set-GuiScroll ($script:GuiScroll - [Math]::Sign($e.Delta) * 48)
    })
    $script:GuiInner.Controls.Add($btn)
}

function New-GuiLabel([string]$Text, [int]$Top, $Color, $Font) {
    $width = Get-GuiContentWidth
    $label = New-Object System.Windows.Forms.Label
    $label.Location = New-Object System.Drawing.Point 0, $Top
    $label.Size = New-Object System.Drawing.Size $width, (Get-GuiTextHeight $Text $Font $width)
    $label.ForeColor = $Color
    $label.Font = $Font
    $label.Text = $Text
    $label.Tag = "stretch"
    $label.Add_MouseWheel({
        param($sender, $e)
        Set-GuiScroll ($script:GuiScroll - [Math]::Sign($e.Delta) * 48)
    })
    $script:GuiInner.Controls.Add($label)
    return $label
}

function Invoke-GuiChoice([string]$Value) {
    switch ($script:Gui.step) {
        "lang" {
            $script:Gui.lang = $Value
            $script:UiLang = $Value
            Find-GuiVise
        }
        "folder" {
            $script:Gui.target = $Value
            Show-GuiStep
        }
        "keep" {
            if ($Value -eq "keep_yes") {
                $script:Gui.kept = $true
                $script:Gui.askSetup = $false
                Start-GuiInstall
            } else {
                $script:Gui.kept = $false
                $script:Gui.askSetup = $true
                Go-GuiStep "input"
            }
        }
        "input" {
            $script:Gui.input = $Value
            Go-GuiStep "cars"
        }
        "cars" {
            $script:Gui.cars = $Value
            Go-GuiStep "view"
        }
        "view" {
            $script:Gui.preset = $Value
            Start-GuiInstall
        }
        "share" {
            if ($Value -eq "share_yes") {
                $sent = Send-InstallAnswers @{
                    version = $script:UiVersion
                    lang = $script:Gui.lang
                    input = $(if ($script:Gui.askSetup) { $script:Gui.input } else { "" })
                    cars = $(if ($script:Gui.askSetup) { $script:Gui.cars } else { "" })
                    preset = $(if ($script:Gui.askSetup) { $script:Gui.preset } else { "" })
                    kept = [bool]$script:Gui.kept
                    answered = [bool]$script:Gui.askSetup
                }
                if ($sent) { $script:Gui.shareNote = T "share_sent" } else { $script:Gui.shareNote = T "share_fail" }
            } else {
                $script:Gui.shareNote = T "share_skip"
            }
            Go-GuiStep "finish"
        }
    }
}

function Go-GuiStep([string]$Step) {
    $script:Gui.step = $Step
    Show-GuiStep
}

function Set-GuiFolder([string]$Path) {
    $resolved = Resolve-ScriptsPath $Path
    if (-not $resolved) {
        [System.Windows.Forms.MessageBox]::Show((T "bad_folder"), "CineCam") | Out-Null
        return $false
    }
    $script:Gui.target = $resolved
    if ($script:Gui.hits -notcontains $resolved) {
        $script:Gui.hits = @($script:Gui.hits) + @($resolved)
    }
    Show-GuiStep
    return $true
}

function Find-GuiVise {
    $script:GuiTitle.Text = T "looking"
    $script:GuiLead.Text = T "looking"
    $script:GuiForm.Cursor = [System.Windows.Forms.Cursors]::WaitCursor
    $script:GuiForm.Refresh()
    [System.Windows.Forms.Application]::DoEvents()
    $hits = New-Object System.Collections.Generic.List[string]
    if (-not [string]::IsNullOrWhiteSpace($script:Gui.startTarget)) {
        $resolved = Resolve-ScriptsPath $script:Gui.startTarget
        if ($resolved) { $hits.Add($resolved) }
    }
    foreach ($hit in @(Find-ViseScripts)) {
        if (-not $hits.Contains($hit)) { $hits.Add($hit) }
    }
    $legacy = Join-Path $env:LOCALAPPDATA "VODKA\scripts"
    if ((Test-ViseScripts $legacy) -and -not $hits.Contains((Resolve-Path -LiteralPath $legacy).Path)) {
        $hits.Add((Resolve-Path -LiteralPath $legacy).Path)
    }
    $script:Gui.hits = @($hits)
    if ($hits.Count -ge 1 -and [string]::IsNullOrWhiteSpace($script:Gui.target)) {
        $script:Gui.target = $hits[0]
    } elseif ($hits.Count -eq 1) {
        $script:Gui.target = $hits[0]
    }
    $script:GuiForm.Cursor = [System.Windows.Forms.Cursors]::Default
    Go-GuiStep "folder"
}

function Start-GuiInstall {
    $script:GuiLead.Text = T "installing"
    $script:GuiForm.Refresh()
    [System.Windows.Forms.Application]::DoEvents()
    try {
        Install-CineCamFiles -Scripts $script:Gui.target -Setup @{
            lang = $script:Gui.lang
            input = $script:Gui.input
            cars = $script:Gui.cars
            preset = $script:Gui.preset
        } -AskSetup $script:Gui.askSetup -HadSettings $script:Gui.hadSettings
        $script:Gui.cancelled = $false
        Go-GuiStep "share"
    } catch {
        $script:Gui.error = $_.Exception.Message
        Go-GuiStep "error"
    }
}

function Complete-GuiVise {
    $dataDir = Join-Path $script:Gui.target ".data"
    New-Item -ItemType Directory -Force -Path $dataDir | Out-Null
    $settings = Join-Path $dataDir "cinecam.json"
    foreach ($oldName in @("vicecam.json", "coilcam.json")) {
        $oldSettings = Join-Path $dataDir $oldName
        if ((Test-Path -LiteralPath $oldSettings) -and -not (Test-Path -LiteralPath $settings)) {
            Copy-Item -LiteralPath $oldSettings -Destination $settings
            break
        }
    }
    $script:Gui.hadSettings = Test-Path -LiteralPath $settings
    if ($script:Gui.hadSettings) {
        Go-GuiStep "keep"
    } else {
        $script:Gui.askSetup = $true
        $script:Gui.kept = $false
        Go-GuiStep "input"
    }
}

function Confirm-GuiFolder {
    if ([string]::IsNullOrWhiteSpace($script:Gui.target) -or -not (Test-ViseScripts $script:Gui.target)) {
        [System.Windows.Forms.MessageBox]::Show((T "bad_folder"), "CineCam") | Out-Null
        return
    }
    $runner = Split-Path -Parent $script:Gui.target
    $viseOk = Test-Path -LiteralPath (Join-Path $runner "vise_core.dll")
    $luauOk = Test-Path -LiteralPath (Join-Path $runner "plugins\vise-luau.asi")
    if ($viseOk -and $luauOk) {
        Complete-GuiVise
    } else {
        Go-GuiStep "vise"
    }
}

function Set-GuiCopy([string]$Title, [string]$Lead) {
    $width = $script:GuiTitle.Width
    $script:GuiTitle.Text = $Title
    $script:GuiTitle.Height = Get-GuiTextHeight $Title $script:GuiFontTitle $width
    $script:GuiLead.Text = $Lead
    $script:GuiLead.Top = $script:GuiTitle.Bottom + 8
    $leadHeight = Get-GuiTextHeight $Lead $script:GuiFontUi $width
    $script:GuiLead.Height = $(if ($leadHeight -eq 0) { 0 } else { [Math]::Max(28, $leadHeight) })
    $bodyTop = $script:GuiLead.Bottom + 14
    $bodyBottom = $script:GuiBack.Top - 16
    $script:GuiBody.Top = $bodyTop
    $script:GuiBody.Height = [Math]::Max(180, $bodyBottom - $bodyTop)
    $script:GuiInner.Height = $script:GuiBody.Height
}

function Add-GuiBrowseButton([int]$Top, [string]$Caption) {
    $browse = New-Object System.Windows.Forms.Button
    $browse.Location = New-Object System.Drawing.Point 0, $Top
    $browse.Size = New-Object System.Drawing.Size 240, 42
    $browse.FlatStyle = "Flat"
    $browse.FlatAppearance.BorderSize = 1
    $browse.FlatAppearance.BorderColor = $script:GuiLine
    $browse.BackColor = $script:GuiPanel
    $browse.ForeColor = $script:GuiWhite
    $browse.Font = $script:GuiFontBtn
    $browse.Text = $Caption
    $browse.Add_Click({
        try {
            $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
            $dlg.Description = T "folder_hint"
            $dlg.ShowNewFolderButton = $false
            if (-not [string]::IsNullOrWhiteSpace($script:Gui.target)) {
                $dlg.SelectedPath = Split-Path -Parent $script:Gui.target
            }
            $answer = $dlg.ShowDialog($script:GuiForm)
            if ($answer -eq [System.Windows.Forms.DialogResult]::OK) {
                [void](Set-GuiFolder $dlg.SelectedPath)
            }
        } catch {
            [System.Windows.Forms.MessageBox]::Show($_.Exception.Message, "CineCam") | Out-Null
        }
    })
    $script:GuiInner.Controls.Add($browse)
}

function Add-GuiDropZone([int]$Top) {
    $drop = New-Object System.Windows.Forms.Panel
    $drop.Location = New-Object System.Drawing.Point 0, $Top
    $drop.Size = New-Object System.Drawing.Size (Get-GuiContentWidth), 86
    $drop.BackColor = $script:GuiPanel
    $drop.Tag = "stretch"
    $drop.AllowDrop = $true
    $drop.Add_Paint({
        $pen = New-Object System.Drawing.Pen $script:GuiAqua, 1.5
        $pen.DashStyle = [System.Drawing.Drawing2D.DashStyle]::Dash
        $rect = New-Object System.Drawing.Rectangle 1, 1, ($this.Width - 3), ($this.Height - 3)
        $_.Graphics.DrawRectangle($pen, $rect)
        $pen.Dispose()
    })
    $drop.Add_DragEnter({
        if ($_.Data.GetDataPresent([System.Windows.Forms.DataFormats]::FileDrop)) {
            $_.Effect = [System.Windows.Forms.DragDropEffects]::Copy
        }
    })
    $drop.Add_DragDrop({
        $files = $_.Data.GetData([System.Windows.Forms.DataFormats]::FileDrop)
        if ($files -and $files.Count -gt 0) { [void](Set-GuiFolder ([string]$files[0])) }
    })
    $hint = New-Object System.Windows.Forms.Label
    $hint.Dock = "Fill"
    $hint.TextAlign = "MiddleCenter"
    $hint.ForeColor = $script:GuiAqua
    $hint.Font = $script:GuiFontBtn
    $hint.Text = T "drop_zone"
    $hint.AllowDrop = $true
    $hint.Add_DragEnter({
        if ($_.Data.GetDataPresent([System.Windows.Forms.DataFormats]::FileDrop)) {
            $_.Effect = [System.Windows.Forms.DragDropEffects]::Copy
        }
    })
    $hint.Add_DragDrop({
        $files = $_.Data.GetData([System.Windows.Forms.DataFormats]::FileDrop)
        if ($files -and $files.Count -gt 0) { [void](Set-GuiFolder ([string]$files[0])) }
    })
    $drop.Controls.Add($hint)
    $script:GuiInner.Controls.Add($drop)
}

function Show-GuiFolderStep {
    Set-GuiFooter $true (T "use_folder") $true
    if ($script:Gui.hits.Count -gt 0) {
        if ($script:Gui.hits.Count -gt 1) {
            Set-GuiCopy (T "found_many") (T "folder_help")
        } else {
            Set-GuiCopy (T "found_one") (T "folder_help")
        }
        $top = 0
        foreach ($hit in $script:Gui.hits) {
            $selected = ($hit -eq $script:Gui.target)
            New-GuiChoice $hit $top $hit $selected
            $top += 52
        }
        [void](New-GuiLabel (T "folder_other") ($top + 8) $script:GuiCopy $script:GuiFontUi)
        $otherTop = $top + 16 + (Get-GuiTextHeight (T "folder_other") $script:GuiFontUi (Get-GuiContentWidth))
        Add-GuiBrowseButton $otherTop (T "browse_other")
        return
    }

    Set-GuiCopy (T "drag") (T "folder_hint")
    Add-GuiDropZone 0
    Add-GuiBrowseButton 98 (T "browse")
}

function Show-GuiStep {
    Clear-GuiBody
    $script:UiLang = $script:Gui.lang
    $script:GuiBack.Text = T "back"
    $script:GuiNext.Text = T "next"

    switch ($script:Gui.step) {
        "lang" {
            Set-GuiCopy (T "choose_lang") (T "lang_help")
            Set-GuiFooter $false "" $false
            $top = 0
            foreach ($lang in (Get-CineCamLanguages)) {
                New-GuiChoice $lang.name $top $lang.code
                $top += 52
            }
        }
        "folder" { Show-GuiFolderStep }
        "vise" {
            Set-GuiCopy (T "vise_title") (T "vise_help")
            Set-GuiFooter $true (T "yes") $true
            $runner = Split-Path -Parent $script:Gui.target
            $viseOk = Test-Path -LiteralPath (Join-Path $runner "vise_core.dll")
            $luauOk = Test-Path -LiteralPath (Join-Path $runner "plugins\vise-luau.asi")
            $lines = @()
            if ($viseOk) { $lines += (T "vise_ok") } else { $lines += (T "vise_missing") }
            if ($luauOk) { $lines += (T "luau_ok") } else { $lines += (T "luau_missing") }
            $color = if ($viseOk -and $luauOk) { $script:GuiAqua } else { $script:GuiPink }
            [void](New-GuiLabel ($lines -join "`r`n`r`n") 8 $color $script:GuiFontUi)
        }
        "keep" {
            Set-GuiCopy (T "keep_title") (T "keep_help")
            Set-GuiFooter $true "" $false
            New-GuiChoice (T "keep_yes") 0 "keep_yes"
            New-GuiChoice (T "keep_no") 52 "keep_no"
        }
        "input" {
            Set-GuiCopy (T "input_title") ((T "input_help") -f $script:UiVersion)
            Set-GuiFooter $true "" $false
            New-GuiChoice (T "input_pad") 0 "controller"
            New-GuiChoice (T "input_mkb") 52 "mkb"
        }
        "cars" {
            Set-GuiCopy (T "cars_title") (T "cars_help")
            Set-GuiFooter $true "" $false
            New-GuiChoice (T "cars_yes") 0 "auto"
            New-GuiChoice (T "cars_no") 52 "hotkey"
        }
        "view" {
            Set-GuiCopy (T "view_title") (T "view_note")
            Set-GuiFooter $true "" $false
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
            $top = 0
            foreach ($view in $views) {
                New-GuiChoice $view.name $top $view.key
                $top += 52
            }
        }
        "share" {
            Set-GuiCopy (T "done") (T "share_help")
            Set-GuiFooter $false "" $false
            [void](New-GuiLabel $script:Gui.target 0 $script:GuiGold $script:GuiFontUi)
            $askTop = 12 + (Get-GuiTextHeight $script:Gui.target $script:GuiFontUi (Get-GuiContentWidth))
            [void](New-GuiLabel (T "share_title") $askTop $script:GuiWhite $script:GuiFontBtn)
            New-GuiChoice (T "share_yes") ($askTop + 40) "share_yes"
            New-GuiChoice (T "share_no") ($askTop + 92) "share_no"
        }
        "finish" {
            Set-GuiCopy (T "done") (T "play")
            Set-GuiFooter $false (T "close") $true
            [void](New-GuiLabel ([string]$script:Gui.shareNote) 8 $script:GuiAqua $script:GuiFontUi)
        }
        "error" {
            Set-GuiCopy (T "cancelled") $script:Gui.error
            Set-GuiFooter $false (T "close") $true
        }
    }
    Update-GuiScroll
}

function Build-GuiArt {
    Add-GuiArtType
    $theme = Get-GuiTheme
    $sil = Get-GuiColor $theme.sil
    $media = Join-Path $script:GuiRoot "installer_media"
    foreach ($name in @("GuiPalm", "GuiSky", "GuiLamp", "GuiLogoBmp")) {
        $img = Get-Variable -Scope Script -Name $name -ValueOnly -ErrorAction SilentlyContinue
        if ($img) {
            $img.Dispose()
            Set-Variable -Scope Script -Name $name -Value $null
        }
    }
    $palm = Join-Path $media "palm.png"
    $sky = Join-Path $media "skyline.png"
    $lamp = Join-Path $media "lamp.png"
    if (Test-Path -LiteralPath $palm) { $script:GuiPalm = [CineCamArt]::Mask($palm, $sil) }
    if (Test-Path -LiteralPath $sky) { $script:GuiSky = [CineCamArt]::Mask($sky, $sil) }
    if (Test-Path -LiteralPath $lamp) { $script:GuiLamp = [CineCamArt]::Mask($lamp, $sil) }
    $logoPath = Join-Path $script:GuiRoot ("src\scripts\cinecam_ui\" + (Get-GuiTheme).logo)
    if (Test-Path -LiteralPath $logoPath) {
        $script:GuiLogoBmp = [CineCamArt]::Punch($logoPath, 18)
        $script:GuiLogo.Image = $script:GuiLogoBmp
    }
    if ($script:GuiScene) { $script:GuiScene.Invalidate() }
}

function Apply-GuiTheme {
    $theme = Get-GuiTheme
    $script:GuiNight = Get-GuiColor $theme.night
    $script:GuiPanel = Get-GuiColor $theme.panel
    $script:GuiPink = Get-GuiColor $theme.pink
    $script:GuiGold = Get-GuiColor $theme.gold
    $script:GuiAqua = Get-GuiColor $theme.aqua
    $script:GuiInk = Get-GuiColor $theme.ink
    $script:GuiCopy = Get-GuiColor $theme.copy
    $script:GuiWhite = [System.Drawing.Color]::White
    $script:GuiLine = [System.Drawing.Color]::FromArgb(56, $script:GuiAqua.R, $script:GuiAqua.G, $script:GuiAqua.B)
    $script:GuiForm.BackColor = $script:GuiNight
    $script:GuiBody.BackColor = $script:GuiNight
    $script:GuiInner.BackColor = $script:GuiNight
    $script:GuiTitle.ForeColor = $script:GuiWhite
    $script:GuiLead.ForeColor = $script:GuiCopy
    $script:GuiKicker.ForeColor = $script:GuiAqua
    $script:GuiSub.ForeColor = $script:GuiCopy
    $script:GuiThemeBtn.Text = $theme.name
    $script:GuiThemeBtn.BackColor = $script:GuiPanel
    $script:GuiThemeBtn.ForeColor = $script:GuiWhite
    $script:GuiThemeBtn.FlatAppearance.BorderColor = $script:GuiLine
    $script:GuiBack.BackColor = $script:GuiPanel
    $script:GuiBack.ForeColor = $script:GuiWhite
    $script:GuiBack.FlatAppearance.BorderColor = $script:GuiLine
    $script:GuiNext.BackColor = $script:GuiPink
    $script:GuiNext.ForeColor = $script:GuiInk
    $script:GuiTrack.BackColor = $script:GuiNight
    Build-GuiArt
}

function Show-CineCamInstaller {
    param(
        [string]$StartTarget = "",
        [string]$Root = ""
    )

    Add-Type -AssemblyName System.Windows.Forms
    Add-Type -AssemblyName System.Drawing
    [System.Windows.Forms.Application]::EnableVisualStyles()
    Add-GuiArtType

    $script:GuiRoot = $Root
    $script:GuiFontUi = New-Object System.Drawing.Font "Segoe UI", 11
    $script:GuiFontTitle = New-Object System.Drawing.Font "Segoe UI Semibold", 20
    $script:GuiFontSmall = New-Object System.Drawing.Font "Segoe UI", 9.5
    $script:GuiFontBtn = New-Object System.Drawing.Font "Segoe UI Semibold", 11
    $script:GuiFontLang = New-Object System.Drawing.Font "Segoe UI", 13
    $script:GuiScroll = 0
    $script:GuiMaxScroll = 0

    $script:Gui = @{
        step = "lang"
        lang = "en"
        theme = "xmas"
        startTarget = $StartTarget
        target = ""
        hits = @()
        hadSettings = $false
        askSetup = $true
        kept = $false
        input = "controller"
        cars = "auto"
        preset = "b:cinematic"
        cancelled = $true
        error = ""
        shareNote = ""
    }

    $form = New-Object System.Windows.Forms.Form
    $form.Text = "CineCam"
    $form.StartPosition = "CenterScreen"
    $form.FormBorderStyle = "FixedSingle"
    $form.MaximizeBox = $false
    $form.MinimizeBox = $true
    $form.ClientSize = New-Object System.Drawing.Size 1120, 740
    $form.Font = New-Object System.Drawing.Font "Segoe UI", 11
    $form.AllowDrop = $true
    $form.Add_HandleCreated({ Set-GuiDarkTitle $this })
    $script:GuiForm = $form

    $scene = New-Object System.Windows.Forms.Panel
    $scene.Location = New-Object System.Drawing.Point 0, 0
    $scene.Size = New-Object System.Drawing.Size 400, 740
    $scene.Add_Paint({
        $g = $_.Graphics
        $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality
        $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
        $theme = Get-GuiTheme
        $night = Get-GuiColor $theme.night
        $glowA = Get-GuiColor $theme.glowA
        $glowB = Get-GuiColor $theme.glowB
        $rect = $this.ClientRectangle
        $brush = New-Object System.Drawing.Drawing2D.LinearGradientBrush $rect, $night, $night, 90
        $blend = New-Object System.Drawing.Drawing2D.ColorBlend 5
        $blend.Positions = [single[]](0, 0.34, 0.58, 0.78, 1)
        $blend.Colors = [System.Drawing.Color[]]@(
            $night,
            [System.Drawing.Color]::FromArgb(255, [Math]::Min(255, $night.R + 18), [Math]::Min(255, $night.G + 42), [Math]::Min(255, $night.B + 28)),
            [System.Drawing.Color]::FromArgb(255, [Math]::Min(255, [int](($night.R + $glowB.R) / 2)), [Math]::Min(255, [int](($night.G + $glowB.G) / 2)), [Math]::Min(255, [int](($night.B + $glowB.B) / 2))),
            [System.Drawing.Color]::FromArgb(255, [Math]::Min(255, [int](($night.R + $glowA.R) / 2.4)), [Math]::Min(255, [int](($night.G + $glowA.G) / 2.4)), [Math]::Min(255, [int](($night.B + $glowA.B) / 2.4))),
            $night
        )
        $brush.InterpolationColors = $blend
        $g.FillRectangle($brush, $rect)
        $brush.Dispose()
        Draw-GuiGlow $g 236 486 292 168 $glowA 86
        Draw-GuiGlow $g 118 508 236 132 $glowB 74
        Draw-GuiGlow $g 198 468 148 92 $glowB 108
        if ($script:GuiSky) {
            $g.DrawImage($script:GuiSky, -36, 455, 490, 175)
        }
        if ($script:GuiPalm) {
            $cm = New-Object System.Drawing.Imaging.ColorMatrix
            $cm.Matrix33 = 0.55
            $ia = New-Object System.Drawing.Imaging.ImageAttributes
            $ia.SetColorMatrix($cm)
            $far = New-Object System.Drawing.Rectangle 175, 470, 110, 175
            $g.DrawImage($script:GuiPalm, $far, 0, 0, $script:GuiPalm.Width, $script:GuiPalm.Height, [System.Drawing.GraphicsUnit]::Pixel, $ia)
            $ia.Dispose()
            $g.DrawImage($script:GuiPalm, -28, 268, 230, 430)
            $state = $g.Save()
            $g.TranslateTransform(408, 0)
            $g.ScaleTransform(-1, 1)
            $g.DrawImage($script:GuiPalm, -18, 300, 210, 400)
            $g.Restore($state)
        }
        if ($script:GuiLamp) {
            $g.DrawImage($script:GuiLamp, 188, 500, 78, 175)
        }
        $fade = New-Object System.Drawing.Drawing2D.LinearGradientBrush (
            (New-Object System.Drawing.Rectangle 0, 640, 400, 100),
            [System.Drawing.Color]::FromArgb(0, $night),
            $night,
            90
        )
        $g.FillRectangle($fade, 0, 640, 400, 100)
        $fade.Dispose()
    })
    $form.Controls.Add($scene)
    $script:GuiScene = $scene

    $logo = New-Object System.Windows.Forms.PictureBox
    $logo.Location = New-Object System.Drawing.Point 36, 36
    $logo.Size = New-Object System.Drawing.Size 320, 92
    $logo.SizeMode = "Zoom"
    $logo.BackColor = [System.Drawing.Color]::Transparent
    $scene.Controls.Add($logo)
    $script:GuiLogo = $logo

    $kicker = New-Object System.Windows.Forms.Label
    $kicker.Location = New-Object System.Drawing.Point 40, 140
    $kicker.Size = New-Object System.Drawing.Size 320, 22
    $kicker.Font = $script:GuiFontSmall
    $kicker.BackColor = [System.Drawing.Color]::Transparent
    $kicker.Text = "CineCam " + $script:UiVersion
    $scene.Controls.Add($kicker)
    $script:GuiKicker = $kicker

    $sub = New-Object System.Windows.Forms.Label
    $sub.Location = New-Object System.Drawing.Point 40, 164
    $sub.Size = New-Object System.Drawing.Size 320, 40
    $sub.Font = $script:GuiFontSmall
    $sub.BackColor = [System.Drawing.Color]::Transparent
    $sub.Text = "Story mode driving camera"
    $scene.Controls.Add($sub)
    $script:GuiSub = $sub

    $themeBtn = New-Object System.Windows.Forms.Button
    $themeBtn.Location = New-Object System.Drawing.Point 930, 22
    $themeBtn.Size = New-Object System.Drawing.Size 160, 36
    $themeBtn.FlatStyle = "Flat"
    $themeBtn.FlatAppearance.BorderSize = 1
    $themeBtn.Font = $script:GuiFontBtn
    $themeBtn.Add_Click({
        $ids = @("xmas", "newyear", "cinecam")
        $index = [array]::IndexOf($ids, $script:Gui.theme)
        $script:Gui.theme = $ids[($index + 1) % 3]
        Apply-GuiTheme
        Show-GuiStep
    })
    $form.Controls.Add($themeBtn)
    $script:GuiThemeBtn = $themeBtn

    $title = New-Object System.Windows.Forms.Label
    $title.Location = New-Object System.Drawing.Point 428, 72
    $title.Size = New-Object System.Drawing.Size 660, 40
    $title.Font = $script:GuiFontTitle
    $form.Controls.Add($title)
    $script:GuiTitle = $title

    $lead = New-Object System.Windows.Forms.Label
    $lead.Location = New-Object System.Drawing.Point 428, 120
    $lead.Size = New-Object System.Drawing.Size 660, 52
    $lead.Font = $script:GuiFontUi
    $form.Controls.Add($lead)
    $script:GuiLead = $lead

    $body = New-Object System.Windows.Forms.Panel
    $body.Location = New-Object System.Drawing.Point 428, 184
    $body.Size = New-Object System.Drawing.Size 660, 460
    $body.AutoScroll = $false
    $form.Controls.Add($body)
    $script:GuiBody = $body

    $inner = New-Object System.Windows.Forms.Panel
    $inner.Location = New-Object System.Drawing.Point 0, 0
    $inner.Size = New-Object System.Drawing.Size 660, 460
    $body.Controls.Add($inner)
    $script:GuiInner = $inner

    $track = New-Object System.Windows.Forms.Panel
    $track.Size = New-Object System.Drawing.Size 8, 460
    $track.Visible = $false
    $track.Add_Paint({
        $g = $_.Graphics
        $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
        $rail = New-Object System.Drawing.SolidBrush $script:GuiPanel
        $g.FillRectangle($rail, 2, 0, 4, $this.Height)
        $rail.Dispose()
        if ($script:GuiMaxScroll -le 0) { return }
        $view = [Math]::Max(1, $script:GuiBody.ClientSize.Height)
        $content = $view + $script:GuiMaxScroll
        $thumbH = [Math]::Max(36, [int]($this.Height * $view / $content))
        $travel = [Math]::Max(1, $this.Height - $thumbH)
        $thumbY = [int]($travel * $script:GuiScroll / $script:GuiMaxScroll)
        $thumb = New-Object System.Drawing.SolidBrush $script:GuiAqua
        $g.FillRectangle($thumb, 1, $thumbY, 6, $thumbH)
        $thumb.Dispose()
    })
    $track.Add_MouseDown({
        $script:GuiDrag = $true
        $view = [Math]::Max(1, $script:GuiBody.ClientSize.Height)
        $content = $view + $script:GuiMaxScroll
        $thumbH = [Math]::Max(36, [int]($script:GuiTrack.Height * $view / $content))
        $travel = [Math]::Max(1, $script:GuiTrack.Height - $thumbH)
        $ratio = ($_.Y - ($thumbH / 2)) / $travel
        Set-GuiScroll ([int]($ratio * $script:GuiMaxScroll))
    })
    $track.Add_MouseMove({
        if (-not $script:GuiDrag) { return }
        $view = [Math]::Max(1, $script:GuiBody.ClientSize.Height)
        $content = $view + $script:GuiMaxScroll
        $thumbH = [Math]::Max(36, [int]($script:GuiTrack.Height * $view / $content))
        $travel = [Math]::Max(1, $script:GuiTrack.Height - $thumbH)
        $ratio = ($_.Y - ($thumbH / 2)) / $travel
        Set-GuiScroll ([int]($ratio * $script:GuiMaxScroll))
    })
    $track.Add_MouseUp({ $script:GuiDrag = $false })
    $form.Controls.Add($track)
    $script:GuiTrack = $track

    $backBtn = New-Object System.Windows.Forms.Button
    $backBtn.Location = New-Object System.Drawing.Point 428, 680
    $backBtn.Size = New-Object System.Drawing.Size 140, 42
    $backBtn.FlatStyle = "Flat"
    $backBtn.FlatAppearance.BorderSize = 1
    $backBtn.Font = $script:GuiFontBtn
    $backBtn.Add_Click({
        switch ($script:Gui.step) {
            "folder" { Go-GuiStep "lang" }
            "vise" { Go-GuiStep "folder" }
            "keep" { Go-GuiStep "folder" }
            "input" {
                if ($script:Gui.hadSettings) { Go-GuiStep "keep" } else { Go-GuiStep "folder" }
            }
            "cars" { Go-GuiStep "input" }
            "view" { Go-GuiStep "cars" }
        }
    })
    $form.Controls.Add($backBtn)
    $script:GuiBack = $backBtn

    $nextBtn = New-Object System.Windows.Forms.Button
    $nextBtn.Location = New-Object System.Drawing.Point 838, 680
    $nextBtn.Size = New-Object System.Drawing.Size 250, 42
    $nextBtn.FlatStyle = "Flat"
    $nextBtn.FlatAppearance.BorderSize = 0
    $nextBtn.Font = $script:GuiFontBtn
    $nextBtn.Add_Click({
        switch ($script:Gui.step) {
            "folder" { Confirm-GuiFolder }
            "vise" { Complete-GuiVise }
            "finish" { $script:GuiForm.Close() }
            "error" { $script:GuiForm.Close() }
        }
    })
    $form.Controls.Add($nextBtn)
    $script:GuiNext = $nextBtn

    $wheel = {
        param($sender, $e)
        Set-GuiScroll ($script:GuiScroll - [Math]::Sign($e.Delta) * 48)
    }
    $form.Add_MouseWheel($wheel)
    $body.Add_MouseWheel($wheel)
    $inner.Add_MouseWheel($wheel)

    $form.Add_DragEnter({
        if ($script:Gui.step -eq "folder" -and $_.Data.GetDataPresent([System.Windows.Forms.DataFormats]::FileDrop)) {
            $_.Effect = [System.Windows.Forms.DragDropEffects]::Copy
        }
    })
    $form.Add_DragDrop({
        if ($script:Gui.step -ne "folder") { return }
        $files = $_.Data.GetData([System.Windows.Forms.DataFormats]::FileDrop)
        if ($files -and $files.Count -gt 0) { [void](Set-GuiFolder ([string]$files[0])) }
    })

    $form.Add_FormClosed({
        foreach ($name in @("GuiPalm", "GuiSky", "GuiLamp", "GuiLogoBmp")) {
            $img = Get-Variable -Scope Script -Name $name -ValueOnly -ErrorAction SilentlyContinue
            if ($img) { $img.Dispose() }
        }
    })

    Apply-GuiTheme
    Show-GuiStep
    [void]$form.ShowDialog()
    return $script:Gui
}
