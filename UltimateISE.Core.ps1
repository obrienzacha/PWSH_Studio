# ==========================================
# Ultimate ISE Core v0.1 (Stable Foundation)
# ==========================================

[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
$ErrorActionPreference = 'Stop'

# -------- CONFIG --------
$Script:AppName = "PowerShell Profile Studio — Ultimate ISE Core v0.1"
$Script:AppData = Join-Path $env:APPDATA "PWSHProfileStudio"
New-Item -ItemType Directory -Path $Script:AppData -Force | Out-Null
$Script:ProfilePath = $PROFILE
$Script:BackupDir  = Join-Path $Script:AppData "Backups"
New-Item -ItemType Directory -Path $Script:BackupDir -Force | Out-Null

# --- Resolve script folder robustly (works even when $PSScriptRoot is weird) ---
$Script:SelfPath = $PSCommandPath
if (-not $Script:SelfPath) { $Script:SelfPath = $MyInvocation.MyCommand.Path }
$Script:SelfDir = if ($Script:SelfPath) { Split-Path -Parent $Script:SelfPath } else { (Get-Location).Path }

# Auto-detect Ozzium NPad next to script
$Script:OzzNPadPath = Join-Path $Script:SelfDir "OzziumNPad_patched.exe"
if (-not (Test-Path $Script:OzzNPadPath)) {
    # Fallback: look in current working directory too
    $alt = Join-Path (Get-Location).Path "OzziumNPad_patched.exe"
    $Script:OzzNPadPath = if (Test-Path $alt) { $alt } else { $null }
}

# -------- UI HELPERS --------
function New-Button([string]$text, [System.Drawing.Color]$color) {
    $b = New-Object System.Windows.Forms.Button
    $b.Text = $text
    $b.AutoSize = $true
    $b.BackColor = $color
    $b.ForeColor = "White"
    $b.FlatStyle = "Flat"
    $b.FlatAppearance.BorderSize = 0
    $b.Margin = New-Object System.Windows.Forms.Padding(4,3,4,3)
    return $b
}

function Msg([string]$text, [string]$title="Info") {
    [System.Windows.Forms.MessageBox]::Show($text, $title) | Out-Null
}

# ---------- HELPERS ----------
function New-Button($text,$color) {
    $b = New-Object System.Windows.Forms.Button
    $b.Text = $text
    $b.AutoSize = $true
    $b.BackColor = $color
    $b.ForeColor = "White"
    $b.FlatStyle = "Flat"
    $b.FlatAppearance.BorderSize = 0
    return $b
}

function Test-IsAdmin {
    $id = [Security.Principal.WindowsIdentity]::GetCurrent()
    $p  = New-Object Security.Principal.WindowsPrincipal($id)
    return $p.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

# -------- FORM --------
$form = New-Object System.Windows.Forms.Form
$form.Text = $Script:AppName
$form.Size = New-Object System.Drawing.Size(1250, 880)
$form.StartPosition = "CenterScreen"
$form.BackColor = [System.Drawing.Color]::FromArgb(30,30,30)
$form.ForeColor = [System.Drawing.Color]::White
$form.KeyPreview = $true

# -------- TOP TOOLBAR --------
$top = New-Object System.Windows.Forms.FlowLayoutPanel
$top.Dock = "Top"
$top.Height = 44
$top.Padding = New-Object System.Windows.Forms.Padding(6,6,6,6)
$top.BackColor = [System.Drawing.Color]::FromArgb(0,122,204)
$form.Controls.Add($top)
$btnAdmin  = New-Button "Relaunch Admin" ([System.Drawing.Color]::DarkOrange)
$btnPSVer  = New-Button "PS Version" ([System.Drawing.Color]::FromArgb(60,60,60))
$btnUpdate = New-Button "Check PS Updates" ([System.Drawing.Color]::FromArgb(60,60,60))

# ToolTip (best-effort)
try {
    $Script:ToolTip = New-Object System.Windows.Forms.ToolTip
    $Script:ToolTip.SetToolTip($btnAdmin, "Relaunch this app as Administrator")
} catch { }

if (Test-IsAdmin) {
    $btnAdmin.Enabled = $false
    $btnAdmin.Text = "Admin ✔"
    $btnAdmin.BackColor = [System.Drawing.Color]::FromArgb(60,120,60)
}
$btnPSVer  = New-Button "PS Version" ([System.Drawing.Color]::FromArgb(60,60,60))
$btnUpdate = New-Button "Check PS Updates" ([System.Drawing.Color]::FromArgb(60,60,60))
$lblPol = New-Object System.Windows.Forms.Label
$lblPol.Text = "ExecutionPolicy:"
$lblPol.AutoSize = $true
$lblPol.ForeColor = "White"
$lblPol.Padding = New-Object System.Windows.Forms.Padding(10,10,0,0)
$cbPolicy = New-Object System.Windows.Forms.ComboBox
$cbPolicy.DropDownStyle = "DropDownList"
$cbPolicy.Width = 130
$cbPolicy.Items.AddRange(@("Bypass","Unrestricted","RemoteSigned","AllSigned","Restricted"))
$cbPolicy.SelectedItem = "Bypass"
$btnOpenNPad = New-Button "Open in Ozzium NPad" ([System.Drawing.Color]::FromArgb(60,60,60))
$top.Controls.AddRange(@($btnAdmin,$btnPSVer,$btnUpdate,$lblPol,$cbPolicy,$btnOpenNPad))
$Script:LaunchingNPad = $false
$Script:NPadProc = $null

# -------- MAIN SPLIT (TOP content / BOTTOM terminal) --------
$splitMain = New-Object System.Windows.Forms.SplitContainer
$splitMain.Dock = "Fill"
$splitMain.Orientation = "Horizontal"
$splitMain.SplitterDistance = 520
$form.Controls.Add($splitMain)
$form.Controls.SetChildIndex($splitMain, 0)

# -------- TOP AREA (Editor left / Cmdlets right) --------
$splitTop = New-Object System.Windows.Forms.SplitContainer
$splitTop.Dock = "Fill"
$splitTop.SplitterDistance = 860
$splitTop.BackColor = [System.Drawing.Color]::FromArgb(45,45,48)
$splitMain.Panel1.Controls.Add($splitTop)

# ===== Editor Panel =====
$tabs = New-Object System.Windows.Forms.TabControl
$tabs.Dock = "Fill"
$splitTop.Panel1.Controls.Add($tabs)
$tabEditor = New-Object System.Windows.Forms.TabPage "Profile Editor"
$tabEditor.BackColor = [System.Drawing.Color]::FromArgb(30,30,30)
$tabs.TabPages.Add($tabEditor)
$tools = New-Object System.Windows.Forms.FlowLayoutPanel
$tools.Dock = "Top"
$tools.Height = 40
$tools.Padding = New-Object System.Windows.Forms.Padding(6,6,6,0)
$tabEditor.Controls.Add($tools)
$btnLoad   = New-Button "Load Profile" ([System.Drawing.Color]::FromArgb(60,60,60))
$btnSave   = New-Button "Save Profile" ([System.Drawing.Color]::Green)
$btnBackup = New-Button "Backup" ([System.Drawing.Color]::Gray)
$btnFind   = New-Button "Find/Replace" ([System.Drawing.Color]::FromArgb(60,60,60))
$btnRunSel = New-Button "Run Selection (F8)" ([System.Drawing.Color]::FromArgb(60,60,60))
$btnRunAll = New-Button "Run File (F5)" ([System.Drawing.Color]::FromArgb(60,60,60))

$tools.Controls.AddRange(@($btnLoad,$btnSave,$btnBackup,$btnFind,$btnRunSel,$btnRunAll))
$editor = New-Object System.Windows.Forms.TextBox
$editor.Multiline = $true
$editor.Dock = "Fill"
$editor.ScrollBars = "Both"
$editor.Font = New-Object System.Drawing.Font("Consolas", 11)
$editor.BackColor = [System.Drawing.Color]::FromArgb(20,20,20)
$editor.ForeColor = "Gainsboro"
$tabEditor.Controls.Add($editor)

# ===== Cmdlets Panel =====
$cmdSplit = New-Object System.Windows.Forms.SplitContainer
$cmdSplit.Dock = "Fill"
$cmdSplit.Orientation = "Horizontal"
$cmdSplit.SplitterDistance = 330
$splitTop.Panel2.Controls.Add($cmdSplit)
$cmdHeader = New-Object System.Windows.Forms.FlowLayoutPanel
$cmdHeader.Dock = "Top"
$cmdHeader.Height = 34
$cmdHeader.Padding = New-Object System.Windows.Forms.Padding(6,6,6,0)
$cmdSplit.Panel1.Controls.Add($cmdHeader)
$txtCmdFilter = New-Object System.Windows.Forms.TextBox
$txtCmdFilter.Width = 200
$lblCmd = New-Object System.Windows.Forms.Label
$lblCmd.Text = "Filter cmdlets..."
$lblCmd.AutoSize = $true
$lblCmd.ForeColor = [System.Drawing.Color]::LightGray
$lblCmd.Padding = New-Object System.Windows.Forms.Padding(6,6,0,0)
$cmdHeader.Controls.AddRange(@($txtCmdFilter,$lblCmd))

$lstCmd = New-Object System.Windows.Forms.ListBox
$lstCmd.Dock = "Fill"
$lstCmd.BackColor = [System.Drawing.Color]::FromArgb(40,40,40)
$lstCmd.ForeColor = "LightGray"
$cmdSplit.Panel1.Controls.Add($lstCmd)
$cmdInfo = New-Object System.Windows.Forms.TextBox
$cmdInfo.Dock = "Fill"
$cmdInfo.Multiline = $true
$cmdInfo.ReadOnly = $true
$cmdInfo.ScrollBars = "Vertical"
$cmdInfo.BackColor = [System.Drawing.Color]::FromArgb(25,25,25)
$cmdInfo.ForeColor = "Khaki"
$cmdSplit.Panel2.Controls.Add($cmdInfo)

# -------- BOTTOM TERMINAL (Output + Input) --------
$termSplit = New-Object System.Windows.Forms.SplitContainer
$termSplit.Dock = "Fill"
$termSplit.Orientation = "Horizontal"
$termSplit.SplitterDistance = 240
$splitMain.Panel2.Controls.Add($termSplit)
$out = New-Object System.Windows.Forms.RichTextBox
$out.Dock = "Fill"
$out.ReadOnly = $true
$out.Font = New-Object System.Drawing.Font("Consolas", 10)
$out.BackColor = [System.Drawing.Color]::Black
$out.ForeColor = [System.Drawing.Color]::Gainsboro
$out.BorderStyle = "None"
$out.WordWrap = $false
$termSplit.Panel1.Controls.Add($out)
$in = New-Object System.Windows.Forms.TextBox
$in.Dock = "Fill"
$in.Font = New-Object System.Drawing.Font("Consolas", 10)
$in.BackColor = [System.Drawing.Color]::FromArgb(18,18,18)
$in.ForeColor = "White"
$in.BorderStyle = "FixedSingle"
$termSplit.Panel2.Controls.Add($in)

# -------- RUNSPACE (routed shell) --------
$runspace = [System.Management.Automation.Runspaces.RunspaceFactory]::CreateRunspace()
$runspace.Open()
$ps = [System.Management.Automation.PowerShell]::Create()
$ps.Runspace = $runspace
$Script:History = New-Object System.Collections.Generic.List[string]
$Script:HistIndex = 0

function Write-Out([string]$text) {
    $out.SelectionStart = $out.TextLength
    $out.AppendText($text)
    $out.SelectionStart = $out.TextLength
    $out.ScrollToCaret()
}

function Prompt-Out {
    $loc = $runspace.SessionStateProxy.Path.CurrentLocation.Path
    Write-Out("PS $loc> ")
}

function Invoke-Term([string]$cmd) {
    $cmd = ($cmd ?? "").Trim()
    if (-not $cmd) { Write-Out("`r`n"); Prompt-Out; return }

    $Script:History.Add($cmd)
    $Script:HistIndex = $Script:History.Count

    Write-Out("$cmd`r`n")

    try {
        $ps.Commands.Clear() | Out-Null
        $null = $ps.AddScript($cmd)
        $res = $ps.Invoke()

        foreach ($r in $res) { if ($null -ne $r) { Write-Out($r.ToString() + "`r`n") } }
        foreach ($e in $ps.Streams.Error) { Write-Out($e.ToString() + "`r`n") }

        $ps.Streams.Error.Clear()
    } catch {
        Write-Out($_.ToString() + "`r`n")
    }

    Write-Out("`r`n")
    Prompt-Out
}

# -------- CORE FUNCTIONS --------
function Load-Profile {
    if (Test-Path $Script:ProfilePath) {
        $editor.Text = Get-Content $Script:ProfilePath -Raw
        Msg "Loaded:`r`n$Script:ProfilePath"
    } else {
        $editor.Text = ""
        Msg "No profile found yet:`r`n$Script:ProfilePath`r`n(That's okay — save will create it.)"
    }
}

function Save-Profile {
    $dir = Split-Path $Script:ProfilePath
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    $editor.Text | Set-Content -Path $Script:ProfilePath -Encoding UTF8
    Msg "Saved:`r`n$Script:ProfilePath"
}

function Backup-Profile {
    $stamp = Get-Date -Format "yyyyMMdd_HHmmss"
    $dest = Join-Path $Script:BackupDir "profile_$stamp.ps1"
    $editor.Text | Set-Content -Path $dest -Encoding UTF8
    Msg "Backup created:`r`n$dest"
}

function Show-FindReplace {
    $dlg = New-Object System.Windows.Forms.Form
    $dlg.Text = "Find / Replace"
    $dlg.Size = New-Object System.Drawing.Size(520, 210)
    $dlg.StartPosition = "CenterParent"
    $dlg.BackColor = [System.Drawing.Color]::FromArgb(30,30,30)
    $dlg.ForeColor = "White"
    $lblF = New-Object System.Windows.Forms.Label
    $lblF.Text = "Find:"
    $lblF.Location = New-Object System.Drawing.Point(10,15)
    $lblF.AutoSize = $true
    $txtF = New-Object System.Windows.Forms.TextBox
    $txtF.Location = New-Object System.Drawing.Point(80,12)
    $txtF.Width = 400
    $lblR = New-Object System.Windows.Forms.Label
    $lblR.Text = "Replace:"
    $lblR.Location = New-Object System.Drawing.Point(10,50)
    $lblR.AutoSize = $true
    $txtR = New-Object System.Windows.Forms.TextBox
    $txtR.Location = New-Object System.Drawing.Point(80,47)
    $txtR.Width = 400
    $btnFindNext = New-Button "Find Next" ([System.Drawing.Color]::FromArgb(60,60,60))
    $btnFindNext.Location = New-Object System.Drawing.Point(80,85)
    $btnReplace = New-Button "Replace" ([System.Drawing.Color]::FromArgb(60,60,60))
    $btnReplace.Location = New-Object System.Drawing.Point(180,85)
    $btnReplaceAll = New-Button "Replace All" ([System.Drawing.Color]::DarkOrange)
    $btnReplaceAll.Location = New-Object System.Drawing.Point(280,85)
    $state = [PSCustomObject]@{ LastIndex = 0 }

    $btnFindNext.Add_Click({
        $find = $txtF.Text
        if (-not $find) { return }
        $start = [Math]::Max($editor.SelectionStart + $editor.SelectionLength, $state.LastIndex)
        $idx = $editor.Text.IndexOf($find, $start, [System.StringComparison]::OrdinalIgnoreCase)
        if ($idx -lt 0) { $idx = $editor.Text.IndexOf($find, 0, [System.StringComparison]::OrdinalIgnoreCase) }
        if ($idx -ge 0) {
            $editor.Focus()
            $editor.SelectionStart = $idx
            $editor.SelectionLength = $find.Length
            $editor.ScrollToCaret()
            $state.LastIndex = $idx + $find.Length
        } else {
            [System.Media.SystemSounds]::Beep.Play()
        }
    })

    $btnReplace.Add_Click({
        if ($editor.SelectionLength -gt 0 -and $txtF.Text -and ($editor.SelectedText -ieq $txtF.Text)) {
            $editor.SelectedText = $txtR.Text
        }
        $btnFindNext.PerformClick()
    })

    $btnReplaceAll.Add_Click({
        $find = $txtF.Text
        if (-not $find) { return }
        $editor.Text = [Regex]::Replace($editor.Text, [Regex]::Escape($find), [System.Text.RegularExpressions.MatchEvaluator]{ param($m) $txtR.Text }, "IgnoreCase")
    })

    $dlg.Controls.AddRange(@($lblF,$txtF,$lblR,$txtR,$btnFindNext,$btnReplace,$btnReplaceAll))
    $dlg.ShowDialog($form) | Out-Null
}

function Refresh-Cmdlets {
    $Script:AllCmdlets = Get-Command -CommandType Cmdlet,Function,Alias | Sort-Object Name -Unique | Select-Object -ExpandProperty Name
    $lstCmd.Items.Clear()
    $lstCmd.Items.AddRange($Script:AllCmdlets)
}

# -------- EVENTS --------
$btnLoad.Add_Click({ Load-Profile })
$btnSave.Add_Click({ Save-Profile })
$btnBackup.Add_Click({ Backup-Profile })
$btnFind.Add_Click({ Show-FindReplace })

$btnRunAll.Add_Click({
    Write-Out("`r`n# --- Run File (Editor) ---`r`n")
    Invoke-Term $editor.Text
})
$btnRunSel.Add_Click({
    if (-not $editor.SelectedText) { [System.Media.SystemSounds]::Beep.Play(); return }
    Write-Out("`r`n# --- Run Selection (Editor) ---`r`n")
    Invoke-Term $editor.SelectedText
})

$form.Add_KeyDown({
    param($sender,$e)
    if ($e.KeyCode -eq 'F5') { $e.SuppressKeyPress = $true; $btnRunAll.PerformClick(); return }
    if ($e.KeyCode -eq 'F8') { $e.SuppressKeyPress = $true; $btnRunSel.PerformClick(); return }
})

$in.Add_KeyDown({
    param($sender,$e)

    if ($e.KeyCode -eq 'Enter') {
        $e.SuppressKeyPress = $true
        $cmd = $in.Text
        $in.Clear()
        Invoke-Term $cmd
        return
    }

    if ($e.KeyCode -eq 'Up') {
        if ($Script:History.Count -gt 0) {
            $e.SuppressKeyPress = $true
            $Script:HistIndex = [Math]::Max(0, $Script:HistIndex - 1)
            $in.Text = $Script:History[$Script:HistIndex]
            $in.SelectionStart = $in.TextLength
        }
        return
    }

    if ($e.KeyCode -eq 'Down') {
        if ($Script:History.Count -gt 0) {
            $e.SuppressKeyPress = $true
            $Script:HistIndex = [Math]::Min($Script:History.Count, $Script:HistIndex + 1)
            if ($Script:HistIndex -ge $Script:History.Count) { $in.Clear() }
            else { $in.Text = $Script:History[$Script:HistIndex] }
            $in.SelectionStart = $in.TextLength
        }
        return
    }
})

$txtCmdFilter.Add_TextChanged({
    $f = $txtCmdFilter.Text.Trim()
    $filtered = if ($f) { $Script:AllCmdlets | Where-Object { $_ -like "*$f*" } } else { $Script:AllCmdlets }
    $lstCmd.Items.Clear()
    $lstCmd.Items.AddRange($filtered)
})

$lstCmd.Add_SelectedIndexChanged({
    if (-not $lstCmd.SelectedItem) { return }
    $name = [string]$lstCmd.SelectedItem
    try {
        $h = Get-Help $name -ErrorAction SilentlyContinue
        $syn = $h.Synopsis
        if (-not $syn) { $syn = "(No synopsis available.)" }
        $cmdInfo.Text = "$name`r`n`r`n$syn"
    } catch {
        $cmdInfo.Text = "$name`r`n`r`n(Help not available.)"
    }
})

$lstCmd.Add_DoubleClick({
    if ($lstCmd.SelectedItem) {
        $in.Focus()
        $in.SelectedText = "$($lstCmd.SelectedItem) "
        $in.SelectionStart = $in.TextLength
    }
})

$btnAdmin.Add_Click({
    # Resolve pwsh path
    $pwsh = "$env:ProgramFiles\PowerShell\7\pwsh.exe"
    if (-not (Test-Path $pwsh)) { $pwsh = "pwsh.exe" }

    # Resolve script path (this only works when launched from file)
    $self = $PSCommandPath
    if (-not $self) { $self = $MyInvocation.MyCommand.Path }

    if (-not $self -or -not (Test-Path $self)) {
        [System.Windows.Forms.MessageBox]::Show(
            "Relaunch as Admin requires launching from a saved .ps1 file (not pasted).",
            "Cannot Relaunch"
        ) | Out-Null
        return
    }

    # Start elevated without an interactive console popping up
    Start-Process -FilePath $pwsh -Verb RunAs -WindowStyle Hidden -ArgumentList @(
        "-NoProfile",
        "-ExecutionPolicy", "Bypass",
        "-STA",
        "-File", "`"$self`""
    ) | Out-Null

    # Close current instance
    $form.Close()
})

$btnPSVer.Add_Click({
    $v = $PSVersionTable | Out-String
    Msg $v "PSVersionTable"
})

$btnUpdate.Add_Click({
    Start-Process "https://github.com/PowerShell/PowerShell/releases"
})

$cbPolicy.Add_SelectedIndexChanged({
    try {
        Set-ExecutionPolicy -Scope Process -ExecutionPolicy $cbPolicy.SelectedItem -Force
        Write-Out("`r`n# ExecutionPolicy (Process) set to $($cbPolicy.SelectedItem)`r`n")
        Prompt-Out
    } catch {
        Msg "Failed to set ExecutionPolicy:`r`n$_" "Error"
    }
})

$btnOpenNPad.Add_Click({
    if ($Script:LaunchingNPad) { return }
    $Script:LaunchingNPad = $true

    try {
        if (-not $Script:OzzNPadPath -or -not (Test-Path $Script:OzzNPadPath)) {
            Msg "Ozzium NPad not found. Place OzziumNPad_patched.exe next to this script." "Missing Ozzium NPad"
            return
        }

        # Create empty profile on disk if missing (NO save-from-editor)
        $dir = Split-Path $Script:ProfilePath
        if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
        if (-not (Test-Path $Script:ProfilePath)) { "" | Set-Content -Path $Script:ProfilePath -Encoding UTF8 }

        # If already running, bring it forward instead of spawning duplicates
        if ($Script:NPadProc -and -not $Script:NPadProc.HasExited) {
            try {
                # best effort focus
                $Script:NPadProc.Refresh()
            } catch {}
            return
        }

        $Script:NPadProc = Start-Process -FilePath $Script:OzzNPadPath -ArgumentList "`"$Script:ProfilePath`"" -PassThru
    }
    finally {
        # small delay prevents double-click spam triggering multiple launches
        Start-Sleep -Milliseconds 250
        $Script:LaunchingNPad = $false
    }
})


# -------- STARTUP --------
Write-Out("Ultimate ISE Core v0.1 ready.`r`n")
Write-Out("F5 = Run File, F8 = Run Selection. Enter runs command in the input box.`r`n`r`n")
Prompt-Out
Refresh-Cmdlets
Load-Profile
$in.Focus()

[System.Windows.Forms.Application]::EnableVisualStyles()
[System.Windows.Forms.Application]::Run($form)
