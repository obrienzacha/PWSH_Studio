$LogPath = Join-Path $PSScriptRoot "run.log"
"START $(Get-Date -Format o) :: $PSCommandPath" | Add-Content $LogPath -Encoding UTF8

$ErrorActionPreference = 'Stop'
trap {
  "CRASH $(Get-Date -Format o) :: $($_ | Out-String)" | Add-Content $LogPath -Encoding UTF8
  Add-Type -AssemblyName System.Windows.Forms
  [System.Windows.Forms.MessageBox]::Show("Crashed. See:`r`n$LogPath","Crash") | Out-Null
  exit 1
}

<#
.SYNOPSIS
  PowerShell Profile Studio - Unobtainium (ISE-ish, Original Tabs)
.DESCRIPTION
  Restores original tabs (Profile Editor / ASCII Studio / Modules / GitHub Sync)
  Fixes:
   - Terminal: in-app interactive runspace terminal (input works)
   - Cmdlet filter + info + double-click inserts into terminal input
   - Avoids WinForms properties that crash on some hosts
#>

[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

# ---------- CONFIG ----------
$Script:CurrentProfilePath = $PROFILE
$Script:AppData = Join-Path $env:APPDATA "PWSHProfileStudio"
if (-not (Test-Path $Script:AppData)) { New-Item -ItemType Directory -Path $Script:AppData | Out-Null }
$Script:CredFile = Join-Path $Script:AppData "creds.xml"

$Script:AllCmdlets = @()

# ---------- UI ----------
$form = New-Object System.Windows.Forms.Form
$form.Text = "PowerShell Profile Studio (Unobtainium)"
$form.Size = New-Object System.Drawing.Size(1200, 850)
$form.StartPosition = "CenterScreen"
$form.BackColor = [System.Drawing.Color]::FromArgb(30, 30, 30)
$form.ForeColor = [System.Drawing.Color]::White
$form.KeyPreview = $true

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

# TAB 4: GITHUB SYNC
$tabGit = New-Object System.Windows.Forms.TabPage "GitHub Sync"
$tabGit.BackColor = [System.Drawing.Color]::FromArgb(30, 30, 30)
$tabControl.TabPages.Add($tabGit)

$grpAuth = New-Object System.Windows.Forms.GroupBox
$grpAuth.Text="1. Login & Save Credentials"
$grpAuth.ForeColor="White"
$grpAuth.Location=New-Object System.Drawing.Point(10,10)
$grpAuth.Size=New-Object System.Drawing.Size(800,140)
$tabGit.Controls.Add($grpAuth)

$lblUser = New-Object System.Windows.Forms.Label
$lblUser.Text="Username:"; $lblUser.Location=New-Object System.Drawing.Point(10,25)
$lblUser.AutoSize=$true
$grpAuth.Controls.Add($lblUser)

$txtUser = New-Object System.Windows.Forms.TextBox
$txtUser.Location=New-Object System.Drawing.Point(100,22)
$txtUser.Width=150
$grpAuth.Controls.Add($txtUser)

$lblToken = New-Object System.Windows.Forms.Label
$lblToken.Text="Access Token:"; $lblToken.Location=New-Object System.Drawing.Point(10,55)
$lblToken.AutoSize=$true
$grpAuth.Controls.Add($lblToken)

$txtToken = New-Object System.Windows.Forms.TextBox
$txtToken.Location=New-Object System.Drawing.Point(100,52)
$txtToken.Width=300
$txtToken.PasswordChar='*'
$grpAuth.Controls.Add($txtToken)

$btnGetToken = New-StyledButton "?" ([System.Drawing.Color]::Gray)
$btnGetToken.Location=New-Object System.Drawing.Point(410,50)
$btnGetToken.Width=30
$grpAuth.Controls.Add($btnGetToken)

$chkSave = New-Object System.Windows.Forms.CheckBox
$chkSave.Text="Save Credentials"
$chkSave.Location=New-Object System.Drawing.Point(100,80)
$chkSave.AutoSize=$true
$grpAuth.Controls.Add($chkSave)

$btnAuth = New-StyledButton "Login & Fetch Repos" ([System.Drawing.Color]::Green)
$btnAuth.Location=New-Object System.Drawing.Point(230,78)
$grpAuth.Controls.Add($btnAuth)

$grpRepo = New-Object System.Windows.Forms.GroupBox
$grpRepo.Text="2. Select Repository"
$grpRepo.ForeColor="White"
$grpRepo.Location=New-Object System.Drawing.Point(10,160)
$grpRepo.Size=New-Object System.Drawing.Size(800,80)
$tabGit.Controls.Add($grpRepo)

$cbRepos = New-Object System.Windows.Forms.ComboBox
$cbRepos.Location=New-Object System.Drawing.Point(10,30)
$cbRepos.Width=400
$cbRepos.DropDownStyle="DropDownList"
$grpRepo.Controls.Add($cbRepos)

$btnConnect = New-StyledButton "Connect to Selected" ([System.Drawing.Color]::DarkOrange)
$btnConnect.Location=New-Object System.Drawing.Point(420,28)
$grpRepo.Controls.Add($btnConnect)

$grpAct = New-Object System.Windows.Forms.GroupBox
$grpAct.Text="3. Actions"
$grpAct.ForeColor="White"
$grpAct.Location=New-Object System.Drawing.Point(10,250)
$grpAct.Size=New-Object System.Drawing.Size(800,80)
$tabGit.Controls.Add($grpAct)

$btnPull = New-StyledButton "Pull" ([System.Drawing.Color]::Gray)
$btnPull.Location=New-Object System.Drawing.Point(10,30)
$grpAct.Controls.Add($btnPull)

$btnPush = New-StyledButton "Commit & Push" ([System.Drawing.Color]::Gray)
$btnPush.Location=New-Object System.Drawing.Point(100,30)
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

# ---------- BOTTOM: TERMINAL ----------
$pnlTerm = New-Object System.Windows.Forms.Panel
$pnlTerm.Dock="Fill"
$pnlTerm.BackColor="Black"
$splitVert.Panel2.Controls.Add($pnlTerm)

$rtbOut = New-Object System.Windows.Forms.RichTextBox
$rtbOut.Dock="Fill"
$rtbOut.ReadOnly=$true
$rtbOut.Font = New-Object System.Drawing.Font("Consolas", 10)
$rtbOut.BackColor="Black"
$rtbOut.ForeColor="Gainsboro"
$rtbOut.BorderStyle="None"
$rtbOut.WordWrap=$false
$pnlTerm.Controls.Add($rtbOut)

$txtIn = New-Object System.Windows.Forms.TextBox
$txtIn.Dock="Bottom"
$txtIn.Font = New-Object System.Drawing.Font("Consolas", 10)
$txtIn.BackColor=[System.Drawing.Color]::FromArgb(18,18,18)
$txtIn.ForeColor="White"
$txtIn.BorderStyle="FixedSingle"
$pnlTerm.Controls.Add($txtIn)

function Term-Write([string]$t) {
    $rtbOut.SelectionStart = $rtbOut.TextLength
    $rtbOut.SelectionLength = 0
    $rtbOut.AppendText($t)
    $rtbOut.ScrollToCaret()
}

# --- Runspace-backed terminal ---
$Script:Runspace = $null
$Script:PS = $null
$Script:History = New-Object System.Collections.Generic.List[string]
$Script:HistIndex = -1

function Term-Prompt {
    $loc = $Script:Runspace.SessionStateProxy.Path.CurrentLocation.Path
    Term-Write("PS $loc> ")
}

function Term-Init {
    $iss = [System.Management.Automation.Runspaces.InitialSessionState]::CreateDefault()
    $Script:Runspace = [System.Management.Automation.Runspaces.RunspaceFactory]::CreateRunspace($iss)
    $Script:Runspace.Open()
    $Script:PS = [System.Management.Automation.PowerShell]::Create()
    $Script:PS.Runspace = $Script:Runspace

    Term-Write("Unobtainium Terminal (In-App) - Engine $($PSVersionTable.PSVersion)`r`n`r`n")
    Term-Prompt
}

function Term-Invoke([string]$cmd) {
    if (-not $Script:PS) { Term-Init }
    if ([string]::IsNullOrWhiteSpace($cmd)) { Term-Write("`r`n"); Term-Prompt; return }

    $Script:History.Add($cmd); $Script:HistIndex = $Script:History.Count

    Term-Write("$cmd`r`n")
    try {
        $Script:PS.Commands.Clear() | Out-Null
        $null = $Script:PS.AddScript($cmd)
        $res = $Script:PS.Invoke()

        foreach ($e in $Script:PS.Streams.Error)   { Term-Write($e.ToString() + "`r`n") }
        foreach ($w in $Script:PS.Streams.Warning) { Term-Write($w.ToString() + "`r`n") }
        foreach ($r in $res) { if ($null -ne $r) { Term-Write($r.ToString() + "`r`n") } }

        $Script:PS.Streams.Error.Clear()
        $Script:PS.Streams.Warning.Clear()

    } catch {
        Term-Write($_.ToString() + "`r`n")
    }

    Term-Write("`r`n")
    Term-Prompt
}

# Make terminal input actually run on Enter + history on up/down
$txtIn.Add_KeyDown({
    if ($_.KeyCode -eq 'Enter') {
        $_.SuppressKeyPress = $true
        $cmd = $txtIn.Text
        $txtIn.Clear()
        Term-Write("`r`n")
        Term-Invoke $cmd
    }
    elseif ($_.KeyCode -eq 'Up') {
        if ($Script:History.Count -gt 0) {
            $_.SuppressKeyPress = $true
            $Script:HistIndex = [Math]::Max(0, $Script:HistIndex - 1)
            $txtIn.Text = $Script:History[$Script:HistIndex]
            $txtIn.SelectionStart = $txtIn.TextLength
        }
    }
    elseif ($_.KeyCode -eq 'Down') {
        if ($Script:History.Count -gt 0) {
            $_.SuppressKeyPress = $true
            $Script:HistIndex = [Math]::Min($Script:History.Count, $Script:HistIndex + 1)
            if ($Script:HistIndex -ge $Script:History.Count) { $txtIn.Clear() }
            else { $txtIn.Text = $Script:History[$Script:HistIndex] }
            $txtIn.SelectionStart = $txtIn.TextLength
        }
    }
})

# Clicking terminal focuses input
$pnlTerm.Add_Click({ $txtIn.Focus() })
$rtbOut.Add_Click({ $txtIn.Focus() })

# ---------- CMDLETS: filter + info + dblclick insert ----------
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

$lstCmd.Add_DoubleClick({
    if ($lstCmd.SelectedItem) {
        $txtIn.Focus()
        $txtIn.SelectedText = "$($lstCmd.SelectedItem) "
        $txtIn.SelectionStart = $txtIn.TextLength
    }
})

# ---------- YOUR ORIGINAL EVENTS ----------
# Credentials load
if (Test-Path $Script:CredFile) {
    try {
        $creds = Import-Clixml $Script:CredFile
        if ($creds.User -and $creds.Token) {
            $txtUser.Text = $creds.User
            $txtToken.Text = $creds.Token
            $chkSave.Checked = $true
        }
    } catch {}
}

# GitHub auth
$btnAuth.Add_Click({
    $u = $txtUser.Text; $t = $txtToken.Text
    if (!$u -or !$t) { [System.Windows.Forms.MessageBox]::Show("Enter User and Token"); return }
    $form.Cursor = [System.Windows.Forms.Cursors]::WaitCursor
    try {
        $pair = [Convert]::ToBase64String([Text.Encoding]::ASCII.GetBytes("$($u):$($t)"))
        $repos = Invoke-RestMethod -Uri "https://api.github.com/user/repos?per_page=100" -Headers @{Authorization="Basic $pair"; "User-Agent"="PWSHProfileStudio"}
        $cbRepos.Items.Clear()
        foreach ($r in $repos) { $cbRepos.Items.Add($r.clone_url) }

        if ($chkSave.Checked) {
            [PSCustomObject]@{ User=$u; Token=$t } | Export-Clixml $Script:CredFile
        } elseif (Test-Path $Script:CredFile) {
            Remove-Item $Script:CredFile -Force
        }

        $Script:GitUser = $u; $Script:GitToken = $t
        [System.Windows.Forms.MessageBox]::Show("Login Success!")
    } catch {
        [System.Windows.Forms.MessageBox]::Show("Auth Failed: $_")
    }
    $form.Cursor = [System.Windows.Forms.Cursors]::Default
})

$btnConnect.Add_Click({
    $url = $cbRepos.SelectedItem
    if (!$url) { [System.Windows.Forms.MessageBox]::Show("Select a Repo."); return }

    Set-Location (Split-Path $Script:CurrentProfilePath)

    if (!(Test-Path .git)) { git init | Out-Null }

    # Make sure GCM is enabled (Windows)
    git config --global credential.helper manager-core | Out-Null

    # Set origin WITHOUT embedding token
    git remote remove origin 2>$null
    git remote add origin $url

    [System.Windows.Forms.MessageBox]::Show("Connected. Git will prompt via Git Credential Manager on first push/pull.")
})


$btnPush.Add_Click({
    Set-Location (Split-Path $Script:CurrentProfilePath)
    git add .
    git commit -m "Update" 2>$null
    git branch -M main
    git push -u origin main
})

$btnPull.Add_Click({
    Set-Location (Split-Path $Script:CurrentProfilePath)
    git pull origin main
})
# Save/Backup profile
$btnSave.Add_Click({
    $dir = Split-Path $Script:CurrentProfilePath
    if(!(Test-Path $dir)){ New-Item -ItemType Directory -Path $dir | Out-Null }
    $txtEditor.Text | Set-Content $Script:CurrentProfilePath -Encoding UTF8
    [System.Windows.Forms.MessageBox]::Show("Saved.")
})

$btnBackup.Add_Click({
    $stamp = Get-Date -Format "yyyyMMdd_HHmmss"
    $dest = Join-Path $Script:AppData "profile_backup_$stamp.ps1"
    $txtEditor.Text | Set-Content $dest -Encoding UTF8
    [System.Windows.Forms.MessageBox]::Show("Backup created:`r`n$dest")
})

# ASCII buttons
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

# Modules search/install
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
        [System.Windows.Forms.MessageBox]::Show("Search Error: $_")
    }
    $form.Cursor = [System.Windows.Forms.Cursors]::Default
})

$btnModInst.Add_Click({
    if ($lstMod.SelectedItems.Count -gt 0) {
        $n = $lstMod.SelectedItems[0].Text
        if ([System.Windows.Forms.MessageBox]::Show("Install $n?","Confirm","YesNo") -eq 'Yes') {
            Install-Module -Name $n -Scope CurrentUser -Force
            [System.Windows.Forms.MessageBox]::Show("Installed.")
        }
    }
})
$ErrorActionPreference = 'Stop'

$Script:AppData = Join-Path $env:APPDATA "PWSHProfileStudio"
if (-not (Test-Path $Script:AppData)) { New-Item -ItemType Directory -Path $Script:AppData | Out-Null }
$Script:CrashLog = Join-Path $Script:AppData "crash.log"

trap {
    $msg = @"
==== CRASH $(Get-Date -Format o) ====
$($_ | Out-String)

SCRIPT: $PSCommandPath
PS: $($PSVersionTable.PSVersion)
"@
    $msg | Add-Content -Path $Script:CrashLog -Encoding UTF8
    # show a visible message too (even when launched hidden)
    Add-Type -AssemblyName System.Windows.Forms
    [System.Windows.Forms.MessageBox]::Show("Profile Studio crashed. See:`r`n$Script:CrashLog","Crash",0,16) | Out-Null
    exit 1
}

# Toolbar misc
$btnUpdate.Add_Click({ Start-Process "https://github.com/PowerShell/PowerShell/releases" })
$btnGetToken.Add_Click({ Start-Process "https://github.com/settings/tokens" })
$btnOMP.Add_Click({ Start-Process "pwsh.exe" -ArgumentList "-NoExit -Command `"winget install JanDeDobbeleer.OhMyPosh -s winget`"" })
$btnNPP.Add_Click({ $p="C:\Program Files\Notepad++\notepad++.exe"; if (Test-Path $p) { Start-Process $p $Script:CurrentProfilePath } })
$btnAdmin.Add_Click({
    Start-Process "pwsh.exe" -ArgumentList "-NoProfile","-NoExit","-ExecutionPolicy","Bypass","-File","`"$PSCommandPath`"" -Verb RunAs
    $form.Close()
})

# Startup
$form.Add_Shown({
    # Load profile into editor
    if (Test-Path $Script:CurrentProfilePath) { $txtEditor.Text = Get-Content $Script:CurrentProfilePath -Raw }

    # Terminal init + focus
    Term-Init
    $txtIn.Focus()

    # Cmdlets
    Load-Cmdlets
})

$form.Add_FormClosing({
    try {
        if ($Script:PS) { $Script:PS.Dispose() }
        if ($Script:Runspace) { $Script:Runspace.Close(); $Script:Runspace.Dispose() }
    } catch {}
})

[System.Windows.Forms.Application]::EnableVisualStyles()
[System.Windows.Forms.Application]::Run($form)