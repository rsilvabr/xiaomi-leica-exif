@echo off
rem =====================================================================
rem  Lancador do leica-tag-folder.ps1
rem
rem  Deixe este .bat na mesma pasta do .ps1 e:
rem    - duplo clique  -> processa a pasta onde os dois estao
rem    - ou arraste uma pasta para cima do icone deste .bat
rem =====================================================================
chcp 65001 >nul

set "PS=powershell"
where pwsh >nul 2>nul && set "PS=pwsh"

if not exist "%~dp0leica-tag-folder.ps1" (
  echo.
  echo   ERRO: leica-tag-folder.ps1 nao esta na mesma pasta deste .bat.
  echo.
  pause
  exit /b 1
)

if "%~1"=="" (
  "%PS%" -NoProfile -ExecutionPolicy Bypass -File "%~dp0leica-tag-folder.ps1"
) else (
  "%PS%" -NoProfile -ExecutionPolicy Bypass -File "%~dp0leica-tag-folder.ps1" -Folder "%~1"
)

echo.
pause
