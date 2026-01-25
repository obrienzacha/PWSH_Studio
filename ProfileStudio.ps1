<#
.SYNOPSIS
    PowerShell Profile Studio - Unobtainium Edition
.DESCRIPTION
    Fixes: Credential Persistence (Git), Terminal Loading, and Cmdlet UI.
#>

# --- 1. SETUP ---
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

# --- 2. WIN32 API (For Terminal Embedding) ---
if (-not ([System.Management.Automation.PSTypeName]'Win32Utils').Type) {
    Add-Type -MemberDefinition @"
        [DllImport("user32.dll")]
        public static extern IntPtr SetParent(IntPtr hWndChild, IntPtr hWndNewParent);
        [DllImport("user32.dll")]
        public static extern int SetWindowLong(IntPtr hWnd, int nIndex, int dwNewLong);
        [DllImport("user32.dll")]
        public static extern bool MoveWindow(IntPtr hWnd, int X, int Y, int nWidth, int nHeight, bool bRepaint);
        [DllImport("user32.dll")]
        public static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);
"@ -Name "Win32Utils" -Namespace Win32
}

# --- 3. CONFIG & STORAGE ---
$Script:CurrentProfilePath = $PROFILE
$Script:AppData = Join-Path $env:APPDATA "PWSHProfileStudio"
if (-not (Test-Path $Script:AppData)) { New-Item -ItemType Directory -Path $Script:AppData | Out-Null }
$Script:CredFile = Join-Path $Script:AppData "creds.xml"
$Script:EmbeddedProcess = $null

# --- 4. MAIN FORM ---
$form = New-Object System.Windows.Forms.Form
$form.Text = "PowerShell Profile Studio (Unobtainium)"
$form.Size = New-Object System.Drawing.Size(1200, 850)
$form.StartPosition = "CenterScreen"
$form.BackColor = [System.Drawing.Color]::FromArgb(30, 30, 30)
$form.ForeColor = [System.Drawing.Color]::White

# --- TOP TOOLBAR ---
$topPanel = New-Object System.Windows.Forms.FlowLayoutPanel
$topPanel.Dock = "Top"; $topPanel.Height = 40
$topPanel.BackColor = [System.Drawing.Color]::FromArgb(0, 122, 204)
$topPanel.Padding = New-Object System.Windows.Forms.Padding(5)
$form.Controls.Add($topPanel)

function New-StyledButton ($text, $color) {
    $btn = New-Object System.Windows.Forms.Button
    $btn.Text = $text; $btn.AutoSize = $true; $btn.BackColor = $color; $btn.ForeColor = "White"
    $btn.FlatStyle = "Flat"; $btn.FlatAppearance.BorderSize = 0; $btn.Margin = New-Object System.Windows.Forms.Padding(3,2,3,2)
    return $btn
}

$btnAdmin = New-StyledButton "Relaunch Admin" ([System.Drawing.Color]::DarkOrange)
$btnUpdate = New-StyledButton "Update PS (GitHub)" ([System.Drawing.Color]::FromArgb(60,60,60))
$btnNPP = New-StyledButton "Notepad++" ([System.Drawing.Color]::FromArgb(60,60,60))
$btnOMP = New-StyledButton "Install Oh-My-Posh" ([System.Drawing.Color]::FromArgb(60,60,60))
$topPanel.Controls.AddRange(@($btnAdmin, $btnUpdate, $btnNPP, $btnOMP))

# --- BOTTOM TERMINAL ---
$splitVert = New-Object System.Windows.Forms.SplitContainer
$splitVert.Dock = "Fill"; $splitVert.Orientation = "Horizontal"
$splitVert.SplitterDistance = 550 # Give top section more room
$splitVert.BackColor = [System.Drawing.Color]::FromArgb(45, 45, 48)
$form.Controls.Add($splitVert); $form.Controls.SetChildIndex($splitVert, 0)

$pnlTerm = New-Object System.Windows.Forms.Panel; $pnlTerm.Dock="Fill"; $pnlTerm.BackColor="Black"
$splitVert.Panel2.Controls.Add($pnlTerm)
$lblTermLoad = New-Object System.Windows.Forms.Label; $lblTermLoad.Text="Initializing Terminal..."; $lblTermLoad.ForeColor="Cyan"; $lblTermLoad.Location=New-Object System.Drawing.Point(10,10); $lblTermLoad.AutoSize=$true
$pnlTerm.Controls.Add($lblTermLoad)
$btnRetryTerm = New-StyledButton "Force Retry Terminal" ([System.Drawing.Color]::Red); $btnRetryTerm.Location=New-Object System.Drawing.Point(10, 40); $btnRetryTerm.Visible=$false
$pnlTerm.Controls.Add($btnRetryTerm)

# --- MIDDLE SPLIT (Left: Tabs, Right: Cmdlets) ---
$splitHorz = New-Object System.Windows.Forms.SplitContainer
$splitHorz.Dock = "Fill"; $splitHorz.SplitterDistance = 850; $splitHorz.BackColor = [System.Drawing.Color]::FromArgb(45, 45, 48)
$splitVert.Panel1.Controls.Add($splitHorz)

# === LEFT TABS ===
$tabControl = New-Object System.Windows.Forms.TabControl; $tabControl.Dock = "Fill"
$splitHorz.Panel1.Controls.Add($tabControl)

# TAB 1: EDITOR
$tabEditor = New-Object System.Windows.Forms.TabPage "Profile Editor"
$tabEditor.BackColor = [System.Drawing.Color]::FromArgb(30, 30, 30)
$tabControl.TabPages.Add($tabEditor)
$pnlEdTools = New-Object System.Windows.Forms.FlowLayoutPanel; $pnlEdTools.Dock = "Top"; $pnlEdTools.Height = 35
$btnSave = New-StyledButton "Save Profile" ([System.Drawing.Color]::Green)
$btnBackup = New-StyledButton "Backup" ([System.Drawing.Color]::Gray)
$pnlEdTools.Controls.AddRange(@($btnSave, $btnBackup))
$tabEditor.Controls.Add($pnlEdTools)
$txtEditor = New-Object System.Windows.Forms.TextBox; $txtEditor.Multiline=$true; $txtEditor.Dock="Fill"; $txtEditor.ScrollBars="Both"; $txtEditor.Font = New-Object System.Drawing.Font("Consolas", 11); $txtEditor.BackColor = [System.Drawing.Color]::FromArgb(30, 30, 30); $txtEditor.ForeColor="Gainsboro"
$tabEditor.Controls.Add($txtEditor)

# TAB 2: ASCII STUDIO
$tabAscii = New-Object System.Windows.Forms.TabPage "ASCII Studio"
$tabAscii.BackColor = [System.Drawing.Color]::FromArgb(30, 30, 30)
$tabControl.TabPages.Add($tabAscii)
$grpGen = New-Object System.Windows.Forms.GroupBox; $grpGen.Text="Generator"; $grpGen.ForeColor="White"; $grpGen.Location=New-Object System.Drawing.Point(10,10); $grpGen.Size=New-Object System.Drawing.Size(350,120); $tabAscii.Controls.Add($grpGen)
$txtBanInput = New-Object System.Windows.Forms.TextBox; $txtBanInput.Location=New-Object System.Drawing.Point(10,20); $txtBanInput.Width=200; $grpGen.Controls.Add($txtBanInput)
$cbStyle = New-Object System.Windows.Forms.ComboBox; $cbStyle.Location=New-Object System.Drawing.Point(220,20); $cbStyle.Width=100; $cbStyle.DropDownStyle="DropDownList"; $cbStyle.Items.AddRange(@("Big", "Block", "Cyber", "Wide")); $cbStyle.SelectedIndex=0; $grpGen.Controls.Add($cbStyle)
$btnBanGen = New-StyledButton "Generate Text" ([System.Drawing.Color]::Gray); $btnBanGen.Location=New-Object System.Drawing.Point(10,50); $grpGen.Controls.Add($btnBanGen)
$grpLib = New-Object System.Windows.Forms.GroupBox; $grpLib.Text="Library"; $grpLib.ForeColor="White"; $grpLib.Location=New-Object System.Drawing.Point(370,10); $grpLib.Size=New-Object System.Drawing.Size(300,120); $tabAscii.Controls.Add($grpLib)
$cbLib = New-Object System.Windows.Forms.ComboBox; $cbLib.Location=New-Object System.Drawing.Point(10,20); $cbLib.Width=200; $cbLib.DropDownStyle="DropDownList"; $cbLib.Items.AddRange(@("Warning Box", "Ghost", "Computer", "Coffee", "Owl")); $cbLib.SelectedIndex=0; $grpLib.Controls.Add($cbLib)
$btnLibLoad = New-StyledButton "Load Art" ([System.Drawing.Color]::Gray); $btnLibLoad.Location=New-Object System.Drawing.Point(10,50); $grpLib.Controls.Add($btnLibLoad)
$btnBanIns = New-StyledButton "Insert to Editor" ([System.Drawing.Color]::DarkOrange); $btnBanIns.Location=New-Object System.Drawing.Point(10,140); $tabAscii.Controls.Add($btnBanIns)
$txtBanPrev = New-Object System.Windows.Forms.TextBox; $txtBanPrev.Multiline=$true; $txtBanPrev.ScrollBars="Both"; $txtBanPrev.Location=New-Object System.Drawing.Point(10,180); $txtBanPrev.Size=New-Object System.Drawing.Size(800,300); $txtBanPrev.Font=New-Object System.Drawing.Font("Consolas",10); $txtBanPrev.BackColor="Black"; $txtBanPrev.ForeColor="Lime"; $tabAscii.Controls.Add($txtBanPrev)

# TAB 3: MODULES
$tabMod = New-Object System.Windows.Forms.TabPage "Modules"
$tabMod.BackColor = [System.Drawing.Color]::FromArgb(30, 30, 30)
$tabControl.TabPages.Add($tabMod)
$txtModSearch = New-Object System.Windows.Forms.TextBox; $txtModSearch.Location=New-Object System.Drawing.Point(10,10); $txtModSearch.Width=300; $tabMod.Controls.Add($txtModSearch)
$btnModSearch = New-StyledButton "Search PSGallery" ([System.Drawing.Color]::Gray); $btnModSearch.Location=New-Object System.Drawing.Point(320,8); $tabMod.Controls.Add($btnModSearch)
$lstMod = New-Object System.Windows.Forms.ListView; $lstMod.View="Details"; $lstMod.FullRowSelect=$true; $lstMod.Location=New-Object System.Drawing.Point(10,45); $lstMod.Size=New-Object System.Drawing.Size(800,350); $lstMod.BackColor=[System.Drawing.Color]::FromArgb(40,40,40); $lstMod.ForeColor="White"
$lstMod.Columns.Add("Name",200)|Out-Null; $lstMod.Columns.Add("Ver",80)|Out-Null; $lstMod.Columns.Add("Description",400)|Out-Null; $tabMod.Controls.Add($lstMod)
$btnModInst = New-StyledButton "Install Selected" ([System.Drawing.Color]::DarkOrange); $btnModInst.Location=New-Object System.Drawing.Point(10,410); $tabMod.Controls.Add($btnModInst)

# TAB 4: GITHUB SYNC (Credential Persistence)
$tabGit = New-Object System.Windows.Forms.TabPage "GitHub Sync"
$tabGit.BackColor = [System.Drawing.Color]::FromArgb(30, 30, 30)
$tabControl.TabPages.Add($tabGit)
$grpAuth = New-Object System.Windows.Forms.GroupBox; $grpAuth.Text="1. Login & Save Credentials"; $grpAuth.ForeColor="White"; $grpAuth.Location=New-Object System.Drawing.Point(10,10); $grpAuth.Size=New-Object System.Drawing.Size(800,140); $tabGit.Controls.Add($grpAuth)
$lblUser = New-Object System.Windows.Forms.Label; $lblUser.Text="Username:"; $lblUser.Location=New-Object System.Drawing.Point(10,25); $lblUser.AutoSize=$true; $grpAuth.Controls.Add($lblUser)
$txtUser = New-Object System.Windows.Forms.TextBox; $txtUser.Location=New-Object System.Drawing.Point(100,22); $txtUser.Width=150; $grpAuth.Controls.Add($txtUser)
$lblToken = New-Object System.Windows.Forms.Label; $lblToken.Text="Access Token:"; $lblToken.Location=New-Object System.Drawing.Point(10,55); $lblToken.AutoSize=$true; $grpAuth.Controls.Add($lblToken)
$txtToken = New-Object System.Windows.Forms.TextBox; $txtToken.Location=New-Object System.Drawing.Point(100,52); $txtToken.Width=300; $txtToken.PasswordChar='*'; $grpAuth.Controls.Add($txtToken)
$btnGetToken = New-StyledButton "?" ([System.Drawing.Color]::Gray); $btnGetToken.Location=New-Object System.Drawing.Point(410,50); $btnGetToken.Width=30; $grpAuth.Controls.Add($btnGetToken)
$chkSave = New-Object System.Windows.Forms.CheckBox; $chkSave.Text="Save Credentials"; $chkSave.Location=New-Object System.Drawing.Point(100,80); $chkSave.AutoSize=$true; $grpAuth.Controls.Add($chkSave)
$btnAuth = New-StyledButton "Login & Fetch Repos" ([System.Drawing.Color]::Green); $btnAuth.Location=New-Object System.Drawing.Point(230,78); $grpAuth.Controls.Add($btnAuth)

$grpRepo = New-Object System.Windows.Forms.GroupBox; $grpRepo.Text="2. Select Repository"; $grpRepo.ForeColor="White"; $grpRepo.Location=New-Object System.Drawing.Point(10,160); $grpRepo.Size=New-Object System.Drawing.Size(800,80); $tabGit.Controls.Add($grpRepo)
$cbRepos = New-Object System.Windows.Forms.ComboBox; $cbRepos.Location=New-Object System.Drawing.Point(10,30); $cbRepos.Width=400; $cbRepos.DropDownStyle="DropDownList"; $grpRepo.Controls.Add($cbRepos)
$btnConnect = New-StyledButton "Connect to Selected" ([System.Drawing.Color]::DarkOrange); $btnConnect.Location=New-Object System.Drawing.Point(420,28); $grpRepo.Controls.Add($btnConnect)

$grpAct = New-Object System.Windows.Forms.GroupBox; $grpAct.Text="3. Actions"; $grpAct.ForeColor="White"; $grpAct.Location=New-Object System.Drawing.Point(10,250); $grpAct.Size=New-Object System.Drawing.Size(800,80); $tabGit.Controls.Add($grpAct)
$btnPull = New-StyledButton "Pull" ([System.Drawing.Color]::Gray); $btnPull.Location=New-Object System.Drawing.Point(10,30); $grpAct.Controls.Add($btnPull)
$btnPush = New-StyledButton "Commit & Push" ([System.Drawing.Color]::Gray); $btnPush.Location=New-Object System.Drawing.Point(100,30); $grpAct.Controls.Add($btnPush)

# === RIGHT SIDE (CMDLETS WITH INFO BOX) ===
$splitCmd = New-Object System.Windows.Forms.SplitContainer; $splitCmd.Dock="Fill"; $splitCmd.Orientation="Horizontal"; $splitCmd.SplitterDistance=400
$splitHorz.Panel2.Controls.Add($splitCmd)

# Top: List
$pnlCmdHead = New-Object System.Windows.Forms.FlowLayoutPanel; $pnlCmdHead.Dock="Top"; $pnlCmdHead.Height=30
$txtCmdFilter = New-Object System.Windows.Forms.TextBox; $txtCmdFilter.Width=200; $txtCmdFilter.Text="Filter..."; $pnlCmdHead.Controls.Add($txtCmdFilter)
$splitCmd.Panel1.Controls.Add($pnlCmdHead)
$lstCmd = New-Object System.Windows.Forms.ListBox; $lstCmd.Dock="Fill"; $lstCmd.BackColor=[System.Drawing.Color]::FromArgb(40,40,40); $lstCmd.ForeColor="LightGray"
$splitCmd.Panel1.Controls.Add($lstCmd)

# Bottom: Description Box (Replaces Tooltip)
$grpInfo = New-Object System.Windows.Forms.GroupBox; $grpInfo.Text="Cmdlet Info"; $grpInfo.Dock="Fill"; $grpInfo.ForeColor="White"
$splitCmd.Panel2.Controls.Add($grpInfo)
$txtCmdInfo = New-Object System.Windows.Forms.TextBox; $txtCmdInfo.Dock="Fill"; $txtCmdInfo.Multiline=$true; $txtCmdInfo.ReadOnly=$true; $txtCmdInfo.BackColor=[System.Drawing.Color]::FromArgb(30,30,30); $txtCmdInfo.ForeColor="Yellow"; $txtCmdInfo.ScrollBars="Vertical"
$grpInfo.Controls.Add($txtCmdInfo)

# ================= EVENTS =================

# 1. CREDENTIAL LOADING
if (Test-Path $Script:CredFile) {
    try {
        $creds = Import-Clixml $Script:CredFile
        if ($creds.User -and $creds.Token) {
            $txtUser.Text = $creds.User
            $txtToken.Text = $creds.Token
            $chkSave.Checked = $true
        }
    } catch { Write-Host "Could not load saved credentials." }
}

# 2. TERMINAL EMBEDDING (Aggressive Mode)
$form.Add_Shown({
    $shell = if ($PSVersionTable.PSVersion.Major -ge 6) { "pwsh.exe" } else { "powershell.exe" }
    $psi = New-Object System.Diagnostics.ProcessStartInfo; $psi.FileName=$shell; $psi.Arguments="-NoLogo -NoExit -Command `"Write-Host 'Unobtainium Terminal ($shell)' -ForegroundColor Cyan`""
    $psi.UseShellExecute=$false; $psi.WindowStyle='Normal'
    
    $embedLogic = {
        try {
            $Script:EmbeddedProcess = [System.Diagnostics.Process]::Start($psi)
            $attempts = 0
            # Wait longer (up to 5 seconds)
            while ($Script:EmbeddedProcess.MainWindowHandle -eq 0 -and $attempts -lt 50) { Start-Sleep -Milliseconds 100; $attempts++; $Script:EmbeddedProcess.Refresh() }
            
            if ($Script:EmbeddedProcess.MainWindowHandle -ne 0) {
                $hWnd = $Script:EmbeddedProcess.MainWindowHandle
                $style = [Win32.Win32Utils]::GetWindowLong($hWnd, -16); $style = $style -band -not 0x00C00000 -band -not 0x00040000 
                $null = [Win32.Win32Utils]::SetWindowLong($hWnd, -16, $style); $null = [Win32.Win32Utils]::SetParent($hWnd, $pnlTerm.Handle)
                [Win32.Win32Utils]::MoveWindow($hWnd, 0, 0, $pnlTerm.Width, $pnlTerm.Height, $true)
                $pnlTerm.Add_Resize({ [Win32.Win32Utils]::MoveWindow($hWnd, 0, 0, $pnlTerm.Width, $pnlTerm.Height, $true) })
                $lblTermLoad.Visible = $false; $btnRetryTerm.Visible=$false
            } else { $lblTermLoad.Text="Timeout waiting for Terminal."; $btnRetryTerm.Visible=$true }
        } catch { $lblTermLoad.Text="Embed Error: $_"; $btnRetryTerm.Visible=$true }
    }
    
    & $embedLogic
    $btnRetryTerm.Add_Click($embedLogic)
})
$form.Add_FormClosing({ if ($Script:EmbeddedProcess -and -not $Script:EmbeddedProcess.HasExited) { $Script:EmbeddedProcess.Kill() } })

# 3. CMDLET INFO BOX (Replaces Tooltips)
$lstCmd.Add_SelectedIndexChanged({
    if ($lstCmd.SelectedItem) {
        $cmdName = $lstCmd.SelectedItem
        $def = (Get-Command $cmdName -ErrorAction SilentlyContinue).Definition
        $txtCmdInfo.Text = "$cmdName`r`n`r`nSYNTAX:`r`n$def"
    }
})
$lstCmd.Add_DoubleClick({ if ($lstCmd.SelectedItem -and $Script:EmbeddedProcess) { [System.Windows.Forms.SendKeys]::SendWait("$($lstCmd.SelectedItem) ") } })

# 4. GITHUB AUTH & SAVE
$btnAuth.Add_Click({
    $u = $txtUser.Text; $t = $txtToken.Text
    if (!$u -or !$t) { [System.Windows.Forms.MessageBox]::Show("Enter User and Token"); return }
    $form.Cursor = [System.Windows.Forms.Cursors]::WaitCursor
    try {
        $pair = [Convert]::ToBase64String([Text.Encoding]::ASCII.GetBytes("$($u):$($t)"))
        $repos = Invoke-RestMethod -Uri "https://api.github.com/user/repos?per_page=100" -Headers @{Authorization="Basic $pair"}
        $cbRepos.Items.Clear(); foreach ($r in $repos) { $cbRepos.Items.Add($r.clone_url) }
        
        # SAVE CREDENTIALS if Checked
        if ($chkSave.Checked) {
            $obj = [PSCustomObject]@{ User=$u; Token=$t }
            $obj | Export-Clixml $Script:CredFile
        } elseif (Test-Path $Script:CredFile) { Remove-Item $Script:CredFile }
        
        $Script:GitUser = $u; $Script:GitToken = $t
        [System.Windows.Forms.MessageBox]::Show("Login Success!")
    } catch { [System.Windows.Forms.MessageBox]::Show("Auth Failed: $_") }
    $form.Cursor = [System.Windows.Forms.Cursors]::Default
})

# Other Events (Standard)
$btnConnect.Add_Click({
    $url = $cbRepos.SelectedItem
    if (!$url) { [System.Windows.Forms.MessageBox]::Show("Select a Repo."); return }
    $authUrl = $url.Replace("https://", "https://$($Script:GitUser):$($Script:GitToken)@")
    Set-Location (Split-Path $Script:CurrentProfilePath); if (!(Test-Path .git)) { git init }
    git config --local credential.helper ""; git remote remove origin 2>$null; git remote add origin $authUrl; [System.Windows.Forms.MessageBox]::Show("Connected.")
})
$btnPush.Add_Click({ Set-Location (Split-Path $Script:CurrentProfilePath); git add .; git commit -m "Update"; git push -u origin master })
$btnPull.Add_Click({ Set-Location (Split-Path $Script:CurrentProfilePath); git pull origin master })
$btnAdmin.Add_Click({ $shell="powershell.exe"; if ($PSVersionTable.PSVersion.Major -ge 6) { $shell="pwsh.exe" }; Start-Process $shell -ArgumentList "-NoProfile", "-NoExit", "-ExecutionPolicy", "Bypass", "-File", "`"$PSCommandPath`"" -Verb RunAs; $form.Close() })
$btnBanGen.Add_Click({
    $text = $txtBanInput.Text.ToUpper(); $style = $cbStyle.SelectedItem; $lines = @("","","","","")
    if ($style -eq "Big") { $text.ToCharArray() | % { $c=[string]$_; if($c -eq " "){0..4|%{$lines[$_]+="   "}}else{$lines[0]+=" $c$c$c ";$lines[1]+="$c   $c";$lines[2]+="$c $c $c";$lines[3]+="$c   $c";$lines[4]+="$c   $c "} } }
    elseif ($style -eq "Block") { $text.ToCharArray() | % { $c=[string]$_; if($c -eq " "){0..4|%{$lines[$_]+=" "}}else{$lines[0]+="███ ";$lines[1]+="█$c█ ";$lines[2]+="███ ";$lines[3]+="   ";$lines[4]+="   "} } }
    elseif ($style -eq "Cyber") { $text.ToCharArray() | % { $c=[string]$_; if($c -eq " "){0..4|%{$lines[$_]+=" "}}else{$lines[0]+="[-]";$lines[1]+="|$c|";$lines[2]+="[_]";$lines[3]+="   ";$lines[4]+="   "} } }
    elseif ($style -eq "Wide") { $lines[0] = $text -replace "(.)",'$1 ' }
    $txtBanPrev.Text = ($lines -join "`r`n")
})
$btnLibLoad.Add_Click({
    $sel = $cbLib.SelectedItem
    $art = switch ($sel) { "Warning" { "################`r`n#   WARNING    #`r`n################" } "Ghost" { " .-.\r\n(o o) boo!\r\n| O \\ \r\n \\   \\ \r\n  `~~~'" } "Computer" { " .----.\r\n| >_   |\r\n|______|\r\n |    |\r\n |____|" } "Coffee" { "  ( ( \r\n   ) ) \r\n........\r\n|      |]\r\n\\      /\r\n `----'" } "Owl" { " {o,o}\r\n /)  )\r\n  \" \" " } }
    $txtBanPrev.Text = $art
})
$btnBanIns.Add_Click({ $txtEditor.AppendText("`r`n" + $txtBanPrev.Text + "`r`n") })
$btnModSearch.Add_Click({ $term = $txtModSearch.Text; if (!$term) { return }; $form.Cursor = [System.Windows.Forms.Cursors]::WaitCursor; $lstMod.Items.Clear(); try { $res = Find-Module -Name "*$term*" -Repository PSGallery -ErrorAction Stop | Select Name, Version, Description; foreach ($m in $res) { $i = New-Object System.Windows.Forms.ListViewItem($m.Name); $i.SubItems.Add($m.Version.ToString())|Out-Null; $i.SubItems.Add($m.Description)|Out-Null; $lstMod.Items.Add($i) } } catch { [System.Windows.Forms.MessageBox]::Show("Search Error: $_") }; $form.Cursor = [System.Windows.Forms.Cursors]::Default })
$btnModInst.Add_Click({ if ($lstMod.SelectedItems.Count -gt 0) { $n = $lstMod.SelectedItems[0].Text; if ([System.Windows.Forms.MessageBox]::Show("Install $n?","Confirm","YesNo") -eq 'Yes') { Install-Module -Name $n -Scope CurrentUser -Force; [System.Windows.Forms.MessageBox]::Show("Installed.") } } })
$timer = New-Object System.Windows.Forms.Timer; $timer.Interval=100; $timer.Add_Tick({ $timer.Stop(); $cmds = Get-Command | Select-Object -ExpandProperty Name -First 2000; $lstCmd.Items.AddRange($cmds) }); $timer.Start()
if (Test-Path $Script:CurrentProfilePath) { $txtEditor.Text = Get-Content $Script:CurrentProfilePath -Raw }
$btnSave.Add_Click({ $dir=Split-Path $Script:CurrentProfilePath; if(!(Test-Path $dir)){New-Item -ItemType Directory -Path $dir|Out-Null}; $txtEditor.Text|Set-Content $Script:CurrentProfilePath; [System.Windows.Forms.MessageBox]::Show("Saved.") })
$btnUpdate.Add_Click({ Start-Process "https://github.com/PowerShell/PowerShell/releases" })
$btnGetToken.Add_Click({ Start-Process "https://github.com/settings/tokens" })
$btnOMP.Add_Click({ $shell="powershell.exe"; if ($PSVersionTable.PSVersion.Major -ge 6) { $shell="pwsh.exe" }; Start-Process $shell -ArgumentList "-NoExit -Command `"winget install JanDeDobbeleer.OhMyPosh -s winget`"" })
$btnNPP.Add_Click({ $p="C:\Program Files\Notepad++\notepad++.exe"; if (Test-Path $p) { Start-Process $p $Script:CurrentProfilePath } })

# --- RUN ---
$form.ShowDialog() | Out-Null