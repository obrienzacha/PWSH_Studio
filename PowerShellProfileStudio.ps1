# ============================
# PowerShell Profile Studio (Unobtainium)
# ISE-style terminal + Workspace Git + GCM auth
# ============================

# --- lightweight run log beside the script (helps when launched hidden) ---
$LogPath = Join-Path $PSScriptRoot "run.log"
"START $(Get-Date -Format o) :: $PSCommandPath" | Add-Content $LogPath -Encoding UTF8

$ErrorActionPreference = 'Stop'
trap {
    "CRASH $(Get-Date -Format o) :: $($_ | Out-String)" | Add-Content $LogPath -Encoding UTF8
    Add-Type -AssemblyName System.Windows.Forms
    [System.Windows.Forms.MessageBox]::Show("Crashed. See:`r`n$LogPath","Crash") | Out-Null
    exit 1
}

# --- SETUP ---
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

# ---------- CONFIG ----------
$Script:CurrentProfilePath = $PROFILE
$Script:AppData = Join-Path $env:APPDATA "PWSHProfileStudio"
if (-not (Test-Path $Script:AppData)) { New-Item -ItemType Directory -Path $Script:AppData | Out-Null }
$Script:CredFile = Join-Path $Script:AppData "creds.xml"

# Workspace mode (Option A)
# For testing (now):
$Script:WorkspaceRoot = Join-Path $Script:AppData "RepoWorkspace"
# Later switch to:
# $Script:WorkspaceRoot = Join-Path $HOME "Documents\GitHub\PowershellProfile"
New-Item -ItemType Directory -Path $Script:WorkspaceRoot -Force | Out-Null

$Script:RepoPath = $null
$Script:RepoUrl  = $null

# Cmdlets cache
$Script:AllCmdlets = @()

# ---------- HELPERS ----------
function New-StyledButton ($text, $color) {
    $btn = New-Object System.Windows.Forms.Button
    $btn.Text = $text
    $btn.AutoSize = $true
    $btn.BackColor = $color
    $btn.ForeColor = "White"
    $btn.FlatStyle = "Flat"
    $btn.FlatAppearance.BorderSize = 0
    $btn.Margin = New-Object System.Windows.Forms.Padding(3,2,3,2)
    return $btn
}

function Sanitize-RepoUrl([string]$url) {
    if (-not $url) { return $null }
    return ($url -replace '^https:\/\/[^@]+@', 'https://')
}

function Ensure-GCM {
    # Use modern helper name
    try { git config --global credential.helper manager | Out-Null } catch {}

    $ver = & git credential-manager --version 2>$null
    if (-not $ver) {
        [System.Windows.Forms.MessageBox]::Show(
            "Git Credential Manager not found. Reinstall Git for Windows with GCM.",
            "GCM Missing"
        ) | Out-Null
        return $false
    }
    return $true
}

function Require-RepoConnected {
    if (-not $Script:RepoPath -or -not (Test-Path (Join-Path $Script:RepoPath ".git"))) {
        [System.Windows.Forms.MessageBox]::Show("Connect to a repo first (Clone / Connect).") | Out-Null
        return $false
    }
    return $true
}

# ---------- UI ----------
$form = New-Object System.Windows.Forms.Form
$form.Text = "PowerShell Profile Studio (Unobtainium)"
$form.Size = New-Object System.Drawing.Size(1200, 850)
$form.StartPosition = "CenterScreen"
$form.BackColor = [System.Drawing.Color]::FromArgb(30, 30, 30)
$form.ForeColor = [System.Drawing.Color]::White
$form.KeyPreview = $true

# --- TOP TOOLBAR ---
$topPanel = New-Object System.Windows.Forms.FlowLayoutPanel
$topPanel.Dock = "Top"; $topPanel.Height = 40
$topPanel.BackColor = [System.Drawing.Color]::FromArgb(0, 122, 204)
$topPanel.Padding = New-Object System.Windows.Forms.Padding(5)
$form.Controls.Add($topPanel)

$btnAdmin  = New-StyledButton "Relaunch Admin" ([System.Drawing.Color]::DarkOrange)
$btnUpdate = New-StyledButton "Update PS (GitHub)" ([System.Drawing.Color]::FromArgb(60,60,60))
$btnNPP    = New-StyledButton "Notepad++" ([System.Drawing.Color]::FromArgb(60,60,60))
$btnOMP    = New-StyledButton "Install Oh-My-Posh" ([System.Drawing.Color]::FromArgb(60,60,60))
$topPanel.Controls.AddRange(@($btnAdmin,$btnUpdate,$btnNPP,$btnOMP))

# --- MAIN SPLIT (Top content + Bottom terminal) ---
$splitVert = New-Object System.Windows.Forms.SplitContainer
$splitVert.Dock = "Fill"
$splitVert.Orientation = "Horizontal"
$splitVert.SplitterDistance = 550
$splitVert.BackColor = [System.Drawing.Color]::FromArgb(45, 45, 48)
$form.Controls.Add($splitVert)
$form.Controls.SetChildIndex($splitVert, 0)

# --- TOP AREA split: left tabs / right cmdlets ---
$splitHorz = New-Object System.Windows.Forms.SplitContainer
$splitHorz.Dock = "Fill"
$splitHorz.SplitterDistance = 850
$splitHorz.BackColor = [System.Drawing.Color]::FromArgb(45, 45, 48)
$splitVert.Panel1.Controls.Add($splitHorz)

# ---------- LEFT: TABS ----------
$tabControl = New-Object System.Windows.Forms.TabControl
$tabControl.Dock = "Fill"
$splitHorz.Panel1.Controls.Add($tabControl)

# TAB 1: PROFILE EDITOR
$tabEditor = New-Object System.Windows.Forms.TabPage "Profile Editor"
$tabEditor.BackColor = [System.Drawing.Color]::FromArgb(30, 30, 30)
$tabControl.TabPages.Add($tabEditor)

$pnlEdTools = New-Object System.Windows.Forms.FlowLayoutPanel
$pnlEdTools.Dock = "Top"; $pnlEdTools.Height = 35
$btnSave = New-StyledButton "Save Profile" ([System.Drawing.Color]::Green)
$btnBackup = New-StyledButton "Backup" ([System.Drawing.Color]::Gray)
$pnlEdTools.Controls.AddRange(@($btnSave,$btnBackup))
$tabEditor.Controls.Add($pnlEdTools)

$txtEditor = New-Object System.Windows.Forms.TextBox
$txtEditor.Multiline = $true
$txtEditor.Dock = "Fill"
$txtEditor.ScrollBars = "Both"
$txtEditor.Font = New-Object System.Drawing.Font("Consolas", 11)
$txtEditor.BackColor = [System.Drawing.Color]::FromArgb(30, 30, 30)
$txtEditor.ForeColor = "Gainsboro"
$tabEditor.Controls.Add($txtEditor)

# TAB 2: ASCII STUDIO
$tabAscii = New-Object System.Windows.Forms.TabPage "ASCII Studio"
$tabAscii.BackColor = [System.Drawing.Color]::FromArgb(30, 30, 30)
$tabControl.TabPages.Add($tabAscii)

$grpGen = New-Object System.Windows.Forms.GroupBox
$grpGen.Text="Generator"; $grpGen.ForeColor="White"
$grpGen.Location=New-Object System.Drawing.Point(10,10)
$grpGen.Size=New-Object System.Drawing.Size(350,120)
$tabAscii.Controls.Add($grpGen)

$txtBanInput = New-Object System.Windows.Forms.TextBox
$txtBanInput.Location=New-Object System.Drawing.Point(10,20)
$txtBanInput.Width=200
$grpGen.Controls.Add($txtBanInput)

$cbStyle = New-Object System.Windows.Forms.ComboBox
$cbStyle.Location=New-Object System.Drawing.Point(220,20)
$cbStyle.Width=100
$cbStyle.DropDownStyle="DropDownList"
$cbStyle.Items.AddRange(@("Big","Block","Cyber","Wide"))
$cbStyle.SelectedIndex=0
$grpGen.Controls.Add($cbStyle)

$btnBanGen = New-StyledButton "Generate Text" ([System.Drawing.Color]::Gray)
$btnBanGen.Location=New-Object System.Drawing.Point(10,50)
$grpGen.Controls.Add($btnBanGen)

$grpLib = New-Object System.Windows.Forms.GroupBox
$grpLib.Text="Library"; $grpLib.ForeColor="White"
$grpLib.Location=New-Object System.Drawing.Point(370,10)
$grpLib.Size=New-Object System.Drawing.Size(300,120)
$tabAscii.Controls.Add($grpLib)

$cbLib = New-Object System.Windows.Forms.ComboBox
$cbLib.Location=New-Object System.Drawing.Point(10,20)
$cbLib.Width=200
$cbLib.DropDownStyle="DropDownList"
$cbLib.Items.AddRange(@("Warning Box","Ghost","Computer","Coffee","Owl"))
$cbLib.SelectedIndex=0
$grpLib.Controls.Add($cbLib)

$btnLibLoad = New-StyledButton "Load Art" ([System.Drawing.Color]::Gray)
$btnLibLoad.Location=New-Object System.Drawing.Point(10,50)
$grpLib.Controls.Add($btnLibLoad)

$btnBanIns = New-StyledButton "Insert to Editor" ([System.Drawing.Color]::DarkOrange)
$btnBanIns.Location=New-Object System.Drawing.Point(10,140)
$tabAscii.Controls.Add($btnBanIns)

$txtBanPrev = New-Object System.Windows.Forms.TextBox
$txtBanPrev.Multiline=$true
$txtBanPrev.ScrollBars="Both"
$txtBanPrev.Location=New-Object System.Drawing.Point(10,180)
$txtBanPrev.Size=New-Object System.Drawing.Size(800,300)
$txtBanPrev.Font=New-Object System.Drawing.Font("Consolas",10)
$txtBanPrev.BackColor="Black"
$txtBanPrev.ForeColor="Lime"
$tabAscii.Controls.Add($txtBanPrev)

# TAB 3: MODULES
$tabMod = New-Object System.Windows.Forms.TabPage "Modules"
$tabMod.BackColor = [System.Drawing.Color]::FromArgb(30, 30, 30)
$tabControl.TabPages.Add($tabMod)

$txtModSearch = New-Object System.Windows.Forms.TextBox
$txtModSearch.Location=New-Object System.Drawing.Point(10,10)
$txtModSearch.Width=300
$tabMod.Controls.Add($txtModSearch)

$btnModSearch = New-StyledButton "Search PSGallery" ([System.Drawing.Color]::Gray)
$btnModSearch.Location=New-Object System.Drawing.Point(320,8)
$tabMod.Controls.Add($btnModSearch)

$lstMod = New-Object System.Windows.Forms.ListView
$lstMod.View="Details"
$lstMod.FullRowSelect=$true
$lstMod.Location=New-Object System.Drawing.Point(10,45)
$lstMod.Size=New-Object System.Drawing.Size(800,350)
$lstMod.BackColor=[System.Drawing.Color]::FromArgb(40,40,40)
$lstMod.ForeColor="White"
$lstMod.Columns.Add("Name",200)|Out-Null
$lstMod.Columns.Add("Ver",80)|Out-Null
$lstMod.Columns.Add("Description",400)|Out-Null
$tabMod.Controls.Add($lstMod)

$btnModInst = New-StyledButton "Install Selected" ([System.Drawing.Color]::DarkOrange)
$btnModInst.Location=New-Object System.Drawing.Point(10,410)
$tabMod.Controls.Add($btnModInst)

# TAB 4: GITHUB SYNC (A + C)
$tabGit = New-Object System.Windows.Forms.TabPage "GitHub Sync"
$tabGit.BackColor = [System.Drawing.Color]::FromArgb(30, 30, 30)
$tabControl.TabPages.Add($tabGit)

$grpAuth = New-Object System.Windows.Forms.GroupBox
$grpAuth.Text="1. Repo List (Optional Token) + Git Sign-In (GCM)"
$grpAuth.ForeColor="White"
$grpAuth.Location=New-Object System.Drawing.Point(10,10)
$grpAuth.Size=New-Object System.Drawing.Size(800,160)
$tabGit.Controls.Add($grpAuth)

$lblUser = New-Object System.Windows.Forms.Label
$lblUser.Text="Username:"
$lblUser.Location=New-Object System.Drawing.Point(10,25)
$lblUser.AutoSize=$true
$grpAuth.Controls.Add($lblUser)

$txtUser = New-Object System.Windows.Forms.TextBox
$txtUser.Location=New-Object System.Drawing.Point(100,22)
$txtUser.Width=150
$grpAuth.Controls.Add($txtUser)

$lblToken = New-Object System.Windows.Forms.Label
$lblToken.Text="Access Token (optional):"
$lblToken.Location=New-Object System.Drawing.Point(10,55)
$lblToken.AutoSize=$true
$grpAuth.Controls.Add($lblToken)

$txtToken = New-Object System.Windows.Forms.TextBox
$txtToken.Location=New-Object System.Drawing.Point(170,52)
$txtToken.Width=300
$txtToken.PasswordChar='*'
$grpAuth.Controls.Add($txtToken)

$btnGetToken = New-StyledButton "?" ([System.Drawing.Color]::Gray)
$btnGetToken.Location=New-Object System.Drawing.Point(480,50)
$btnGetToken.Width=30
$grpAuth.Controls.Add($btnGetToken)

$chkSave = New-Object System.Windows.Forms.CheckBox
$chkSave.Text="Save Token (not recommended long-term)"
$chkSave.Location=New-Object System.Drawing.Point(170,80)
$chkSave.AutoSize=$true
$grpAuth.Controls.Add($chkSave)

$btnAuth = New-StyledButton "Fetch Repos (API)" ([System.Drawing.Color]::Green)
$btnAuth.Location=New-Object System.Drawing.Point(330,76)
$grpAuth.Controls.Add($btnAuth)

$btnGcmLogin = New-StyledButton "Sign in to GitHub (GCM)" ([System.Drawing.Color]::FromArgb(60,60,60))
$btnGcmLogin.Location=New-Object System.Drawing.Point(10,110)
$btnGcmLogin.Width = 200
$grpAuth.Controls.Add($btnGcmLogin)

$lblWorkspace = New-Object System.Windows.Forms.Label
$lblWorkspace.Text="Workspace: (not connected)"
$lblWorkspace.Location=New-Object System.Drawing.Point(220,115)
$lblWorkspace.AutoSize=$true
$lblWorkspace.ForeColor=[System.Drawing.Color]::Gainsboro
$grpAuth.Controls.Add($lblWorkspace)

$grpRepo = New-Object System.Windows.Forms.GroupBox
$grpRepo.Text="2. Select Repository (Cloned into Workspace)"
$grpRepo.ForeColor="White"
$grpRepo.Location=New-Object System.Drawing.Point(10,180)
$grpRepo.Size=New-Object System.Drawing.Size(800,80)
$tabGit.Controls.Add($grpRepo)

$cbRepos = New-Object System.Windows.Forms.ComboBox
$cbRepos.Location=New-Object System.Drawing.Point(10,30)
$cbRepos.Width=520
$cbRepos.DropDownStyle="DropDownList"
$grpRepo.Controls.Add($cbRepos)

$btnConnect = New-StyledButton "Clone / Connect" ([System.Drawing.Color]::DarkOrange)
$btnConnect.Location=New-Object System.Drawing.Point(540,28)
$grpRepo.Controls.Add($btnConnect)

$grpAct = New-Object System.Windows.Forms.GroupBox
$grpAct.Text="3. Actions (GCM Auth)"
$grpAct.ForeColor="White"
$grpAct.Location=New-Object System.Drawing.Point(10,270)
$grpAct.Size=New-Object System.Drawing.Size(800,80)
$tabGit.Controls.Add($grpAct)

$btnPull = New-StyledButton "Pull (main)" ([System.Drawing.Color]::Gray)
$btnPull.Location=New-Object System.Drawing.Point(10,30)
$grpAct.Controls.Add($btnPull)

$btnPush = New-StyledButton "Commit & Push (main)" ([System.Drawing.Color]::Gray)
$btnPush.Location=New-Object System.Drawing.Point(120,30)
$grpAct.Controls.Add($btnPush)

# ---------- RIGHT: CMDLETS ----------
$splitCmd = New-Object System.Windows.Forms.SplitContainer
$splitCmd.Dock="Fill"
$splitCmd.Orientation="Horizontal"
$splitCmd.SplitterDistance=400
$splitHorz.Panel2.Controls.Add($splitCmd)

$pnlCmdHead = New-Object System.Windows.Forms.FlowLayoutPanel
$pnlCmdHead.Dock="Top"
$pnlCmdHead.Height=30
$splitCmd.Panel1.Controls.Add($pnlCmdHead)

$txtCmdFilter = New-Object System.Windows.Forms.TextBox
$txtCmdFilter.Width=200
$txtCmdFilter.Text=""
$pnlCmdHead.Controls.Add($txtCmdFilter)

$lblFilterHint = New-Object System.Windows.Forms.Label
$lblFilterHint.Text="Filter..."
$lblFilterHint.AutoSize=$true
$lblFilterHint.ForeColor=[System.Drawing.Color]::LightGray
$lblFilterHint.Padding=New-Object System.Windows.Forms.Padding(6,6,0,0)
$pnlCmdHead.Controls.Add($lblFilterHint)

$lstCmd = New-Object System.Windows.Forms.ListBox
$lstCmd.Dock="Fill"
$lstCmd.BackColor=[System.Drawing.Color]::FromArgb(40,40,40)
$lstCmd.ForeColor="LightGray"
$splitCmd.Panel1.Controls.Add($lstCmd)

$grpInfo = New-Object System.Windows.Forms.GroupBox
$grpInfo.Text="Cmdlet Info"
$grpInfo.Dock="Fill"
$grpInfo.ForeColor="White"
$splitCmd.Panel2.Controls.Add($grpInfo)

$txtCmdInfo = New-Object System.Windows.Forms.TextBox
$txtCmdInfo.Dock="Fill"
$txtCmdInfo.Multiline=$true
$txtCmdInfo.ReadOnly=$true
$txtCmdInfo.BackColor=[System.Drawing.Color]::FromArgb(30,30,30)
$txtCmdInfo.ForeColor="Yellow"
$txtCmdInfo.ScrollBars="Vertical"
$grpInfo.Controls.Add($txtCmdInfo)

# ---------- BOTTOM: ONE SHARED ISE-STYLE TERMINAL ----------
$pnlTerm = New-Object System.Windows.Forms.Panel
$pnlTerm.Dock="Fill"
$pnlTerm.BackColor="Black"
$splitVert.Panel2.Controls.Add($pnlTerm)

$term = New-Object System.Windows.Forms.RichTextBox
$term.Dock="Fill"
$term.Font = New-Object System.Drawing.Font("Consolas", 10)
$term.BackColor = [System.Drawing.Color]::Black
$term.ForeColor = [System.Drawing.Color]::Gainsboro
$term.BorderStyle="None"
$term.WordWrap=$false
$pnlTerm.Controls.Add($term)

# --- Runspace backend for terminal ---
$Script:Runspace = [System.Management.Automation.Runspaces.RunspaceFactory]::CreateRunspace()
$Script:Runspace.Open()
$Script:PS = [System.Management.Automation.PowerShell]::Create()
$Script:PS.Runspace = $Script:Runspace

$Script:InputStart = 0
$Script:History = New-Object System.Collections.Generic.List[string]
$Script:HistIndex = 0

function TermAppend([string]$text) {
    $term.AppendText($text)
    $term.SelectionStart = $term.TextLength
    $term.ScrollToCaret()
}

function TermPrompt {
    $loc = $Script:Runspace.SessionStateProxy.Path.CurrentLocation.Path
    TermAppend("PS $loc> ")
    $Script:InputStart = $term.TextLength
}

function TermRun([string]$cmd) {
    $cmd = ($cmd ?? "").TrimEnd()
    if ([string]::IsNullOrWhiteSpace($cmd)) {
        TermAppend("`r`n")
        TermPrompt
        return
    }

    $Script:History.Add($cmd)
    $Script:HistIndex = $Script:History.Count

    TermAppend("`r`n")
    try {
        $Script:PS.Commands.Clear() | Out-Null
        $null = $Script:PS.AddScript($cmd)
        $res = $Script:PS.Invoke()

        foreach ($e in $Script:PS.Streams.Error) { TermAppend($e.ToString() + "`r`n") }
        foreach ($w in $Script:PS.Streams.Warning) { TermAppend($w.ToString() + "`r`n") }
        foreach ($r in $res) { if ($null -ne $r) { TermAppend($r.ToString() + "`r`n") } }

        $Script:PS.Streams.Error.Clear()
        $Script:PS.Streams.Warning.Clear()
    } catch {
        TermAppend($_.ToString() + "`r`n")
    }

    TermAppend("`r`n")
    TermPrompt
}

# init terminal
TermAppend("Unobtainium Terminal (ISE-style) — type right here.  Enter=Run, Up/Down=History`r`n`r`n")
TermPrompt

# lock output & handle input
$term.Add_KeyDown({
    # keep caret after prompt
    if ($term.SelectionStart -lt $Script:InputStart) {
        $term.SelectionStart = $term.TextLength
        $term.SelectionLength = 0
    }

    # prevent edits into protected region
    if ($_.KeyCode -eq 'Back' -and $term.SelectionStart -le $Script:InputStart) { $_.SuppressKeyPress = $true; return }
    if ($_.KeyCode -eq 'Left' -and $term.SelectionStart -le $Script:InputStart) { $_.SuppressKeyPress = $true; return }
    if ($_.KeyCode -eq 'Home') { $_.SuppressKeyPress = $true; $term.SelectionStart = $Script:InputStart; return }

    # history up/down
    if ($_.KeyCode -eq 'Up') {
        $_.SuppressKeyPress = $true
        if ($Script:History.Count -gt 0) {
            $Script:HistIndex = [Math]::Max(0, $Script:HistIndex - 1)
            $term.Select($Script:InputStart, $term.TextLength - $Script:InputStart)
            $term.SelectedText = $Script:History[$Script:HistIndex]
            $term.SelectionStart = $term.TextLength
        }
        return
    }
    if ($_.KeyCode -eq 'Down') {
        $_.SuppressKeyPress = $true
        if ($Script:History.Count -gt 0) {
            $Script:HistIndex = [Math]::Min($Script:History.Count, $Script:HistIndex + 1)
            $term.Select($Script:InputStart, $term.TextLength - $Script:InputStart)
            $term.SelectedText = ($(if ($Script:HistIndex -ge $Script:History.Count) { "" } else { $Script:History[$Script:HistIndex] }))
            $term.SelectionStart = $term.TextLength
        }
        return
    }

    # enter runs
    if ($_.KeyCode -eq 'Enter') {
        $_.SuppressKeyPress = $true
        $cmd = $term.Text.Substring($Script:InputStart)
        TermRun $cmd
        return
    }
})

$term.Add_MouseDown({
    if ($term.SelectionStart -lt $Script:InputStart) {
        $term.SelectionStart = $term.TextLength
        $term.SelectionLength = 0
    }
})

# ---------- CMDLETS ----------
function Load-Cmdlets {
    $Script:AllCmdlets = Get-Command -CommandType Cmdlet,Function,Alias |
        Sort-Object Name -Unique |
        Select-Object -ExpandProperty Name
    $lstCmd.Items.Clear()
    $lstCmd.Items.AddRange($Script:AllCmdlets)
}

$txtCmdFilter.Add_TextChanged({
    $f = $txtCmdFilter.Text.Trim()
    $filtered = if ($f) { $Script:AllCmdlets | Where-Object { $_ -like "*$f*" } } else { $Script:AllCmdlets }
    $lstCmd.Items.Clear()
    $lstCmd.Items.AddRange($filtered)
})

$lstCmd.Add_SelectedIndexChanged({
    if (-not $lstCmd.SelectedItem) { return }
    $cmdName = [string]$lstCmd.SelectedItem
    try {
        $help = Get-Help $cmdName -ErrorAction SilentlyContinue
        $syn = $help.Synopsis
        $syntax = ($help.syntax | Out-String).Trim()
        if (-not $syn) { $syn = "(No synopsis available.)" }
        if (-not $syntax) { $syntax = "(No syntax available.)" }
        $txtCmdInfo.Text = "$cmdName`r`n`r`nSYNOPSIS:`r`n$syn`r`n`r`nSYNTAX:`r`n$syntax"
    } catch {
        $txtCmdInfo.Text = "$cmdName`r`n`r`n(Help not available.)"
    }
})

# Cmdlet double-click inserts into the ONE terminal pane
$lstCmd.Add_DoubleClick({
    if ($lstCmd.SelectedItem) {
        $insert = "$($lstCmd.SelectedItem) "
        $term.SelectionStart = $term.TextLength
        if ($term.TextLength -lt $Script:InputStart) { $Script:InputStart = $term.TextLength }
        $term.AppendText($insert)
        $term.SelectionStart = $term.TextLength
        $term.Focus()
    }
})

# ---------- CREDENTIAL LOAD ----------
if (Test-Path $Script:CredFile) {
    try {
        $creds = Import-Clixml $Script:CredFile
        if ($creds.User)  { $txtUser.Text = $creds.User }
        if ($creds.Token) { $txtToken.Text = $creds.Token; $chkSave.Checked = $true }
    } catch {}
}

# ---------- GITHUB TAB EVENTS ----------
# Repo list via GitHub API (optional token)
$btnAuth.Add_Click({
    $u = $txtUser.Text.Trim()
    $t = $txtToken.Text.Trim()
    if (!$u -or !$t) { [System.Windows.Forms.MessageBox]::Show("Enter Username and Token (API)."); return }

    $form.Cursor = [System.Windows.Forms.Cursors]::WaitCursor
    try {
        $pair = [Convert]::ToBase64String([Text.Encoding]::ASCII.GetBytes("$u`:$t"))
        $repos = Invoke-RestMethod -Uri "https://api.github.com/user/repos?per_page=100" -Headers @{
            Authorization = "Basic $pair"
            "User-Agent"  = "PWSHProfileStudio"
        }

        $cbRepos.Items.Clear()
        foreach ($r in $repos) { $cbRepos.Items.Add($r.clone_url) }

        if ($chkSave.Checked) {
            [PSCustomObject]@{ User=$u; Token=$t } | Export-Clixml $Script:CredFile
        } elseif (Test-Path $Script:CredFile) {
            Remove-Item $Script:CredFile -Force
        }

        [System.Windows.Forms.MessageBox]::Show("Repo list loaded.")
    } catch {
        [System.Windows.Forms.MessageBox]::Show("Repo list failed:`r`n$_") | Out-Null
    } finally {
        $form.Cursor = [System.Windows.Forms.Cursors]::Default
    }
})

# Sign-in via GCM (smooth Google login)
$btnGcmLogin.Add_Click({
    if (-not (Ensure-GCM)) { return }

    # If no repo chosen yet, we can still trigger auth via a GitHub URL
    $url = $Script:RepoUrl
    if (-not $url) { $url = "https://github.com" }

    $form.Cursor = [System.Windows.Forms.Cursors]::WaitCursor
    try {
        git ls-remote $url | Out-Null
        [System.Windows.Forms.MessageBox]::Show("GitHub sign-in completed (GCM).") | Out-Null
    } catch {
        [System.Windows.Forms.MessageBox]::Show("Sign-in check failed:`r`n$_") | Out-Null
    } finally {
        $form.Cursor = [System.Windows.Forms.Cursors]::Default
    }
})

# Clone/Connect into Workspace
$btnConnect.Add_Click({
    if (-not (Ensure-GCM)) { return }

    $url = Sanitize-RepoUrl ([string]$cbRepos.SelectedItem)
    if (-not $url) { [System.Windows.Forms.MessageBox]::Show("Select a repo first."); return }

    $Script:RepoUrl = $url
    $repoName  = ($url.Split('/')[-1]).Replace(".git","")
    $localPath = Join-Path $Script:WorkspaceRoot $repoName

    $form.Cursor = [System.Windows.Forms.Cursors]::WaitCursor
    try {
        if (-not (Test-Path (Join-Path $localPath ".git"))) {
            if (Test-Path $localPath) { Remove-Item $localPath -Recurse -Force }
            Set-Location $Script:WorkspaceRoot
            git clone $url $localPath | Out-Null
        }

        $Script:RepoPath = $localPath
        Set-Location $Script:RepoPath

        $lblWorkspace.Text = "Workspace: " + $Script:RepoPath
        TermAppend("`r`n# Connected repo workspace:`r`n# $Script:RepoPath`r`n")
        TermRun("Set-Location '$Script:RepoPath'")
    } catch {
        [System.Windows.Forms.MessageBox]::Show("Connect failed:`r`n$_") | Out-Null
    } finally {
        $form.Cursor = [System.Windows.Forms.Cursors]::Default
    }
})

$btnPull.Add_Click({
    if (-not (Require-RepoConnected)) { return }
    if (-not (Ensure-GCM)) { return }

    $form.Cursor = [System.Windows.Forms.Cursors]::WaitCursor
    try {
        Set-Location $Script:RepoPath
        git pull origin main
        TermAppend("`r`n# Pulled origin/main`r`n")
        TermPrompt
    } catch {
        [System.Windows.Forms.MessageBox]::Show("Pull failed:`r`n$_") | Out-Null
    } finally {
        $form.Cursor = [System.Windows.Forms.Cursors]::Default
    }
})

$btnPush.Add_Click({
    if (-not (Require-RepoConnected)) { return }
    if (-not (Ensure-GCM)) { return }

    $form.Cursor = [System.Windows.Forms.Cursors]::WaitCursor
    try {
        Set-Location $Script:RepoPath
        git add .
        git commit -m "Update" 2>$null
        git branch -M main
        git push -u origin main
        TermAppend("`r`n# Pushed to origin/main`r`n")
        TermPrompt
    } catch {
        [System.Windows.Forms.MessageBox]::Show("Push failed:`r`n$_") | Out-Null
    } finally {
        $form.Cursor = [System.Windows.Forms.Cursors]::Default
    }
})

# ---------- PROFILE SAVE/BACKUP ----------
$btnSave.Add_Click({
    $dir = Split-Path $Script:CurrentProfilePath
    if(!(Test-Path $dir)){ New-Item -ItemType Directory -Path $dir | Out-Null }
    $txtEditor.Text | Set-Content $Script:CurrentProfilePath -Encoding UTF8
    [System.Windows.Forms.MessageBox]::Show("Saved.") | Out-Null
})

$btnBackup.Add_Click({
    $stamp = Get-Date -Format "yyyyMMdd_HHmmss"
    $dest = Join-Path $Script:AppData "profile_backup_$stamp.ps1"
    $txtEditor.Text | Set-Content $dest -Encoding UTF8
    [System.Windows.Forms.MessageBox]::Show("Backup created:`r`n$dest") | Out-Null
})

# ---------- ASCII ----------
$btnBanGen.Add_Click({
    $text = $txtBanInput.Text.ToUpper()
    $style = $cbStyle.SelectedItem
    $lines = @("","","","","")

    if ($style -eq "Big") {
        $text.ToCharArray() | ForEach-Object {
            $c=[string]$_
            if($c -eq " "){0..4|ForEach-Object{$lines[$_]+="   "}}
            else{
                $lines[0]+=" $c$c$c "
                $lines[1]+="$c   $c"
                $lines[2]+="$c $c $c"
                $lines[3]+="$c   $c"
                $lines[4]+="$c   $c "
            }
        }
    } elseif ($style -eq "Block") {
        $text.ToCharArray() | ForEach-Object {
            $c=[string]$_
            if($c -eq " "){0..4|ForEach-Object{$lines[$_]+=" "}}
            else{
                $lines[0]+="███ "
                $lines[1]+="█$c█ "
                $lines[2]+="███ "
                $lines[3]+="    "
                $lines[4]+="    "
            }
        }
    } elseif ($style -eq "Cyber") {
        $text.ToCharArray() | ForEach-Object {
            $c=[string]$_
            if($c -eq " "){0..4|ForEach-Object{$lines[$_]+=" "}}
            else{
                $lines[0]+="[-] "
                $lines[1]+="|$c| "
                $lines[2]+="[_] "
                $lines[3]+="    "
                $lines[4]+="    "
            }
        }
    } elseif ($style -eq "Wide") {
        $lines = @($text -replace "(.)",'$1 ')
    }

    $txtBanPrev.Text = ($lines -join "`r`n")
})

$btnLibLoad.Add_Click({
    $sel = $cbLib.SelectedItem
    $art = switch ($sel) {
        "Warning Box" { "################`r`n#   WARNING    #`r`n################" }
        "Ghost" { " .-.`r`n(o o) boo!`r`n| O \`r`n \   \`r`n  `~~~'" }
        "Computer" { " .----.`r`n| >_   |`r`n|______|`r`n |    |`r`n |____|" }
        "Coffee" { "  ( (`r`n   ) )`r`n........`r`n|      |]`r`n\      /`r`n `----'" }
        "Owl" { " {o,o}`r`n /)  )`r`n  "" "" " }
        default { "" }
    }
    $txtBanPrev.Text = $art
})

$btnBanIns.Add_Click({ $txtEditor.AppendText("`r`n" + $txtBanPrev.Text + "`r`n") })

# ---------- MODULES ----------
$btnModSearch.Add_Click({
    $term = $txtModSearch.Text
    if (!$term) { return }
    $form.Cursor = [System.Windows.Forms.Cursors]::WaitCursor
    $lstMod.Items.Clear()
    try {
        $res = Find-Module -Name "*$term*" -Repository PSGallery -ErrorAction Stop | Select Name, Version, Description
        foreach ($m in $res) {
            $i = New-Object System.Windows.Forms.ListViewItem($m.Name)
            $i.SubItems.Add($m.Version.ToString()) | Out-Null
            $i.SubItems.Add($m.Description) | Out-Null
            $lstMod.Items.Add($i) | Out-Null
        }
    } catch {
        [System.Windows.Forms.MessageBox]::Show("Search Error: $_") | Out-Null
    }
    $form.Cursor = [System.Windows.Forms.Cursors]::Default
})

$btnModInst.Add_Click({
    if ($lstMod.SelectedItems.Count -gt 0) {
        $n = $lstMod.SelectedItems[0].Text
        if ([System.Windows.Forms.MessageBox]::Show("Install $n?","Confirm","YesNo") -eq 'Yes') {
            try {
                Install-Module -Name $n -Scope CurrentUser -Force -ErrorAction Stop
                [System.Windows.Forms.MessageBox]::Show("Installed.") | Out-Null
            } catch {
                [System.Windows.Forms.MessageBox]::Show("Install failed: $_") | Out-Null
            }
        }
    }
})

# ---------- TERMINAL (ISE-STYLE SINGLE PANE; SHARED ACROSS TABS) ----------
# One RichTextBox for output + prompt + typing, like ISE.

$pnlTerm.Controls.Clear()

$Script:InputStart = 0
$Script:History    = New-Object System.Collections.Generic.List[string]
$Script:HistIndex  = 0

$term = New-Object System.Windows.Forms.RichTextBox
$term.Dock="Fill"
$term.Font = New-Object System.Drawing.Font("Consolas", 10)
$term.BackColor = [System.Drawing.Color]::Black
$term.ForeColor = [System.Drawing.Color]::Gainsboro
$term.BorderStyle="None"
$term.WordWrap=$false
$pnlTerm.Controls.Add($term)

$Script:Runspace = [System.Management.Automation.Runspaces.RunspaceFactory]::CreateRunspace()
$Script:Runspace.Open()
$Script:PS = [System.Management.Automation.PowerShell]::Create()
$Script:PS.Runspace = $Script:Runspace

function TermAppend([string]$text) {
    $term.AppendText($text)
    $term.SelectionStart = $term.TextLength
    $term.ScrollToCaret()
}

function TermPrompt {
    $loc = $Script:Runspace.SessionStateProxy.Path.CurrentLocation.Path
    TermAppend("PS $loc> ")
    $Script:InputStart = $term.TextLength
}

function TermRun([string]$cmd) {
    $cmd = ($cmd ?? "").TrimEnd()

    if ([string]::IsNullOrWhiteSpace($cmd)) {
        TermAppend("`r`n")
        TermPrompt
        return
    }

    $Script:History.Add($cmd)
    $Script:HistIndex = $Script:History.Count

    TermAppend("`r`n")

    try {
        $Script:PS.Commands.Clear() | Out-Null
        $null = $Script:PS.AddScript($cmd)
        $res = $Script:PS.Invoke()

        foreach ($e in $Script:PS.Streams.Error)   { TermAppend($e.ToString() + "`r`n") }
        foreach ($w in $Script:PS.Streams.Warning) { TermAppend($w.ToString() + "`r`n") }
        foreach ($r in $res) { if ($null -ne $r) { TermAppend($r.ToString() + "`r`n") } }

        $Script:PS.Streams.Error.Clear()
        $Script:PS.Streams.Warning.Clear()
    } catch {
        TermAppend($_.ToString() + "`r`n")
    }

    TermAppend("`r`n")
    TermPrompt
}

function TermInsert([string]$text) {
    if (-not $text) { return }
    # force caret to end / input region
    if ($term.SelectionStart -lt $Script:InputStart) {
        $term.SelectionStart = $term.TextLength
        $term.SelectionLength = 0
    }
    $term.SelectionStart = $term.TextLength
    $term.AppendText($text)
    $term.SelectionStart = $term.TextLength
    $term.Focus()
}

TermAppend("Unobtainium Terminal (ISE-style) — type right here.  Enter=Run, Up/Down=History`r`n`r`n")
TermPrompt

$term.Add_KeyDown({
    # keep caret after prompt
    if ($term.SelectionStart -lt $Script:InputStart) {
        $term.SelectionStart = $term.TextLength
        $term.SelectionLength = 0
    }

    # protect prompt/output
    if ($_.KeyCode -eq 'Back' -and $term.SelectionStart -le $Script:InputStart) { $_.SuppressKeyPress = $true; return }
    if ($_.KeyCode -eq 'Left' -and $term.SelectionStart -le $Script:InputStart) { $_.SuppressKeyPress = $true; return }
    if ($_.KeyCode -eq 'Home') { $_.SuppressKeyPress = $true; $term.SelectionStart = $Script:InputStart; return }

    # history
    if ($_.KeyCode -eq 'Up') {
        $_.SuppressKeyPress = $true
        if ($Script:History.Count -gt 0) {
            $Script:HistIndex = [Math]::Max(0, $Script:HistIndex - 1)
            $term.Select($Script:InputStart, $term.TextLength - $Script:InputStart)
            $term.SelectedText = $Script:History[$Script:HistIndex]
            $term.SelectionStart = $term.TextLength
        }
        return
    }
    if ($_.KeyCode -eq 'Down') {
        $_.SuppressKeyPress = $true
        if ($Script:History.Count -gt 0) {
            $Script:HistIndex = [Math]::Min($Script:History.Count, $Script:HistIndex + 1)
            $term.Select($Script:InputStart, $term.TextLength - $Script:InputStart)
            $term.SelectedText = ($(if ($Script:HistIndex -ge $Script:History.Count) { "" } else { $Script:History[$Script:HistIndex] }))
            $term.SelectionStart = $term.TextLength
        }
        return
    }

    # Enter runs
    if ($_.KeyCode -eq 'Enter') {
        $_.SuppressKeyPress = $true
        $cmd = $term.Text.Substring($Script:InputStart)
        TermRun $cmd
        return
    }
})

$term.Add_MouseDown({
    if ($term.SelectionStart -lt $Script:InputStart) {
        $term.SelectionStart = $term.TextLength
        $term.SelectionLength = 0
    }
})

# ---------- CMDLETS: insert into terminal ----------
$lstCmd.Add_DoubleClick({
    if ($lstCmd.SelectedItem) {
        TermInsert("$($lstCmd.SelectedItem) ")
    }
})

# ---------- GITHUB WORKSPACE MODE (OPTION A + GCM) ----------
$Script:WorkspaceRoot = Join-Path $Script:AppData "RepoWorkspace"
New-Item -ItemType Directory -Path $Script:WorkspaceRoot -Force | Out-Null
$Script:RepoPath = $null
$Script:RepoUrl  = $null

function Ensure-GCM {
    try { git config --global credential.helper manager | Out-Null } catch {}
    $ver = & git credential-manager --version 2>$null
    if (-not $ver) {
        [System.Windows.Forms.MessageBox]::Show(
            "Git Credential Manager not found. Reinstall Git for Windows with GCM.",
            "GCM Missing"
        ) | Out-Null
        return $false
    }
    return $true
}

function Sanitize-RepoUrl([string]$url) {
    if (-not $url) { return $null }
    return ($url -replace '^https:\/\/[^@]+@', 'https://')
}

function Require-RepoConnected {
    if (-not $Script:RepoPath -or -not (Test-Path (Join-Path $Script:RepoPath ".git"))) {
        [System.Windows.Forms.MessageBox]::Show("Connect to a repo first (Clone / Connect).") | Out-Null
        return $false
    }
    return $true
}

function Set-GitHandlersOnce {
    # Repo list via API token (optional)
    $btnAuth.Add_Click({
        $u = $txtUser.Text.Trim()
        $t = $txtToken.Text.Trim()
        if (!$u -or !$t) { [System.Windows.Forms.MessageBox]::Show("Enter Username and Token (API).") | Out-Null; return }

        $form.Cursor = [System.Windows.Forms.Cursors]::WaitCursor
        try {
            $pair = [Convert]::ToBase64String([Text.Encoding]::ASCII.GetBytes("$u`:$t"))
            $repos = Invoke-RestMethod -Uri "https://api.github.com/user/repos?per_page=100" -Headers @{
                Authorization = "Basic $pair"
                "User-Agent"  = "PWSHProfileStudio"
            }

            $cbRepos.Items.Clear()
            foreach ($r in $repos) { $cbRepos.Items.Add($r.clone_url) }

            if ($chkSave.Checked) {
                [PSCustomObject]@{ User=$u; Token=$t } | Export-Clixml $Script:CredFile
            } elseif (Test-Path $Script:CredFile) {
                Remove-Item $Script:CredFile -Force
            }

            [System.Windows.Forms.MessageBox]::Show("Repo list loaded.") | Out-Null
        } catch {
            [System.Windows.Forms.MessageBox]::Show("Repo list failed:`r`n$_") | Out-Null
        } finally {
            $form.Cursor = [System.Windows.Forms.Cursors]::Default
        }
    })

    # GCM sign-in
    $btnGcmLogin.Add_Click({
        if (-not (Ensure-GCM)) { return }

        if (-not $Script:RepoUrl) {
            [System.Windows.Forms.MessageBox]::Show("Pick a repo and Clone / Connect first.") | Out-Null
            return
        }

        $form.Cursor = [System.Windows.Forms.Cursors]::WaitCursor
        try {
            git ls-remote $Script:RepoUrl | Out-Null
            [System.Windows.Forms.MessageBox]::Show("GitHub sign-in completed (GCM).") | Out-Null
        } catch {
            [System.Windows.Forms.MessageBox]::Show("Sign-in check failed:`r`n$_") | Out-Null
        } finally {
            $form.Cursor = [System.Windows.Forms.Cursors]::Default
        }
    })

    # Clone/Connect into workspace
    $btnConnect.Add_Click({
        if (-not (Ensure-GCM)) { return }

        $url = Sanitize-RepoUrl ([string]$cbRepos.SelectedItem)
        if (-not $url) { [System.Windows.Forms.MessageBox]::Show("Select a repo first.") | Out-Null; return }

        $Script:RepoUrl = $url

        $repoName  = ($url.Split('/')[-1]).Replace(".git","")
        $localPath = Join-Path $Script:WorkspaceRoot $repoName

        $form.Cursor = [System.Windows.Forms.Cursors]::WaitCursor
        try {
            if (-not (Test-Path (Join-Path $localPath ".git"))) {
                if (Test-Path $localPath) { Remove-Item $localPath -Recurse -Force }
                Set-Location $Script:WorkspaceRoot
                git clone $url $localPath | Out-Null
            }

            $Script:RepoPath = $localPath
            Set-Location $Script:RepoPath

            $lblWorkspace.Text = "Workspace: " + $Script:RepoPath

            TermAppend("`r`n# Connected repo workspace:`r`n# $Script:RepoPath`r`n`r`n")
            TermPrompt

            [System.Windows.Forms.MessageBox]::Show("Connected:`r`n$Script:RepoPath") | Out-Null
        } catch {
            [System.Windows.Forms.MessageBox]::Show("Connect failed:`r`n$_") | Out-Null
        } finally {
            $form.Cursor = [System.Windows.Forms.Cursors]::Default
        }
    })

    # Pull
    $btnPull.Add_Click({
        if (-not (Require-RepoConnected)) { return }
        if (-not (Ensure-GCM)) { return }

        $form.Cursor = [System.Windows.Forms.Cursors]::WaitCursor
        try {
            Set-Location $Script:RepoPath
            TermAppend("`r`n# git pull origin main`r`n")
            TermRun("git pull origin main")
        } catch {
            [System.Windows.Forms.MessageBox]::Show("Pull failed:`r`n$_") | Out-Null
        } finally {
            $form.Cursor = [System.Windows.Forms.Cursors]::Default
        }
    })

    # Push
    $btnPush.Add_Click({
        if (-not (Require-RepoConnected)) { return }
        if (-not (Ensure-GCM)) { return }

        $form.Cursor = [System.Windows.Forms.Cursors]::WaitCursor
        try {
            Set-Location $Script:RepoPath
            TermAppend("`r`n# git add/commit/push`r`n")
            TermRun("git add .; git commit -m 'Update' 2>`$null; git branch -M main; git push -u origin main")
        } catch {
            [System.Windows.Forms.MessageBox]::Show("Push failed:`r`n$_") | Out-Null
        } finally {
            $form.Cursor = [System.Windows.Forms.Cursors]::Default
        }
    })
}

# Ensure we wire handlers only once per run
Set-GitHandlersOnce

# ---------- TOOLBAR MISC ----------
$btnUpdate.Add_Click({ Start-Process "https://github.com/PowerShell/PowerShell/releases" })
$btnGetToken.Add_Click({ Start-Process "https://github.com/settings/tokens" })
$btnOMP.Add_Click({ Start-Process "pwsh.exe" -ArgumentList "-NoExit -Command `"winget install JanDeDobbeleer.OhMyPosh -s winget`"" })
$btnNPP.Add_Click({ $p="C:\Program Files\Notepad++\notepad++.exe"; if (Test-Path $p) { Start-Process $p $Script:CurrentProfilePath } })
$btnAdmin.Add_Click({
    Start-Process "pwsh.exe" -ArgumentList "-NoProfile","-NoExit","-ExecutionPolicy","Bypass","-File","`"$PSCommandPath`"" -Verb RunAs
    $form.Close()
})

# ---------- STARTUP ----------
$form.Add_Shown({
    if (Test-Path $Script:CurrentProfilePath) {
        $txtEditor.Text = Get-Content $Script:CurrentProfilePath -Raw
    }

    Load-Cmdlets
    $term.Focus()
})

# ---------- CLEANUP ----------
$form.Add_FormClosing({
    try {
        if ($Script:PS) { $Script:PS.Dispose() }
        if ($Script:Runspace) { $Script:Runspace.Close(); $Script:Runspace.Dispose() }
    } catch {}
})

[System.Windows.Forms.Application]::EnableVisualStyles()
[System.Windows.Forms.Application]::Run($form)
