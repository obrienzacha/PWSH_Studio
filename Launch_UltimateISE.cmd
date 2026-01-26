@echo off
setlocal
cd /d "%~dp0"
"%ProgramFiles%\PowerShell\7\pwsh.exe" -NoProfile -ExecutionPolicy Bypass -File "%~dp0UltimateISE.Core.ps1"
