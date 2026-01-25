Option Explicit

Dim WshShell, FSO, folder, files, f
Dim scriptDir, ps1, pwsh, cmd, rc, logPath

Set WshShell = CreateObject("WScript.Shell")
Set FSO = CreateObject("Scripting.FileSystemObject")

scriptDir = FSO.GetParentFolderName(WScript.ScriptFullName)
folder = FSO.GetFolder(scriptDir)
logPath = scriptDir & "\launcher.log"

' Prefer an exact name if it exists; otherwise pick the first .ps1 found
ps1 = scriptDir & "\PowerShellProfileStudio.ps1"
If Not FSO.FileExists(ps1) Then
  ps1 = ""
  Set files = folder.Files
  For Each f In files
    If LCase(FSO.GetExtensionName(f.Name)) = "ps1" Then
      ps1 = f.Path
      Exit For
    End If
  Next
End If

If ps1 = "" Then
  Call WriteLog("ERROR: No .ps1 found in folder: " & scriptDir)
  WScript.Quit 1
End If

' Find pwsh
pwsh = ""
If FSO.FileExists("C:\Program Files\PowerShell\7\pwsh.exe") Then
  pwsh = """C:\Program Files\PowerShell\7\pwsh.exe"""
ElseIf FSO.FileExists("C:\Program Files\PowerShell\7-preview\pwsh.exe") Then
  pwsh = """C:\Program Files\PowerShell\7-preview\pwsh.exe"""
Else
  pwsh = "pwsh.exe"
End If

cmd = pwsh & " -NoProfile -ExecutionPolicy Bypass -File """ & ps1 & """"
Call WriteLog("RUN: " & cmd)

On Error Resume Next
rc = WshShell.Run(cmd, 1, True)
If Err.Number <> 0 Then
  Call WriteLog("ERROR launching: " & Err.Description)
  Err.Clear
End If
On Error GoTo 0

Sub WriteLog(msg)
  Dim ts
  Set ts = FSO.OpenTextFile(logPath, 8, True)
  ts.WriteLine Now & "  " & msg
  ts.Close
End Sub
