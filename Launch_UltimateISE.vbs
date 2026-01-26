Set objShell = CreateObject("Wscript.Shell")
scriptDir = CreateObject("Scripting.FileSystemObject").GetParentFolderName(WScript.ScriptFullName)
ps1 = Chr(34) & scriptDir & "\UltimateISE.Core.ps1" & Chr(34)
pwsh = Chr(34) & "C:\Program Files\PowerShell\7\pwsh.exe" & Chr(34)

cmd = pwsh & " -NoProfile -ExecutionPolicy Bypass -File " & ps1
objShell.Run cmd, 0, False