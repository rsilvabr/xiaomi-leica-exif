@echo off
chcp 65001 >nul
setlocal enabledelayedexpansion
title Xiaomi 17T Pro - Filtro / Modo Leica

rem =====================================================================
rem  Xiaomi 17T Pro (Leica) - le o filtro e o modo de cor do EXIF
rem
rem  COMO USAR
rem    a) duplo clique: arraste a foto para dentro da janela e ENTER
rem    b) ou arraste as fotos direto para cima do icone deste .bat
rem
rem  ONDE CADA COISA FICA GRAVADA
rem    Modo Leica  -> tag ExifIFD 0x889f    0 = Vibrant   1 = Authentic
rem    Filtro      -> "filterId" do JSON Xiaomi (tag IFD0 0x9999)
rem                   e "filterName" do JSON da tag ExifIFD 0x889e
rem
rem  Usamos filterId como chave porque filterName vem no idioma do
rem  celular e a camera grava "?" no lugar das letras acentuadas
rem  (ex.: "S?pia", "Mon??es"). O filterId nao muda com o idioma.
rem
rem  Para mapear um filtro novo, acrescente uma linha em :MAPFILTRO.
rem =====================================================================

rem ---------- localiza o ExifTool ----------
set "EXIFTOOL="
where exiftool >nul 2>nul && set "EXIFTOOL=exiftool"
if not defined EXIFTOOL if exist "%LOCALAPPDATA%\Programs\ExifTool\ExifTool.exe" set "EXIFTOOL=%LOCALAPPDATA%\Programs\ExifTool\ExifTool.exe"
if not defined EXIFTOOL if exist "%ProgramFiles%\ExifTool\exiftool.exe" set "EXIFTOOL=%ProgramFiles%\ExifTool\exiftool.exe"
if not defined EXIFTOOL (
  echo.
  echo   ERRO: ExifTool nao encontrado no PATH.
  echo   Instale o ExifTool ou edite a variavel EXIFTOOL neste .bat
  echo.
  pause
  exit /b 1
)

set "FMT=%TEMP%\leicainfo_fmt.txt"
set "ARGS=%TEMP%\leicainfo_args.txt"
set "OUT=%TEMP%\leicainfo_out.txt"

rem ---------- arquivo de formato do ExifTool ----------
rem  Cada linha leva um prefixo (D# M# I# N#) porque o "for /f" do cmd
rem  descarta linhas vazias, e o filterName pode vir vazio.
>"%FMT%"  echo D#$DateTimeOriginal
>>"%FMT%" echo M#$Exif_0x889f
>>"%FMT%" echo I#$FilterId
>>"%FMT%" echo N#${Exif_0x889e;s/.*"filterName":"//;s/".*//}

rem ---------- modo "arrastou para o icone" ----------
if not "%~1"=="" (
  echo.
  for %%A in (%*) do call :PROCESSA "%%~A"
  echo.
  pause
  goto fim
)

rem ---------- modo interativo ----------
cls
echo.
echo   ==================================================================
echo      Xiaomi 17T Pro  -  filtro e modo de cor Leica
echo   ==================================================================
echo.
echo   Arraste uma foto .jpg para esta janela e tecle ENTER.
echo   Digite  sair  para fechar.

set /a VAZIOS=0

:loop
echo.
set "IMG="
set /p "IMG=  Arraste a foto aqui e tecle ENTER: "

if not defined IMG (
  rem protecao contra loop infinito caso a entrada padrao acabe
  set /a VAZIOS+=1
  if !VAZIOS! geq 10 goto fim
  goto loop
)
set /a VAZIOS=0

rem remove as aspas que o arrastar-e-soltar adiciona quando ha espacos
set IMG=!IMG:"=!

rem remove espacos sobrando no inicio e no fim
for /f "tokens=* delims= " %%x in ("!IMG!") do set "IMG=%%x"
if not defined IMG goto loop

if /i "!IMG!"=="sair" goto fim
if /i "!IMG!"=="exit" goto fim
if /i "!IMG!"=="q"    goto fim

call :PROCESSA "!IMG!"
goto loop


rem =====================================================================
rem  :PROCESSA  "caminho\da\foto.jpg"
rem =====================================================================
:PROCESSA
set "IMG=%~1"

if not exist "!IMG!" (
  echo.
  echo   ^>^> Arquivo nao encontrado:
  echo      !IMG!
  goto :eof
)

rem ---------- monta o argfile em UTF-8 ----------
rem  O "chcp 65001" la em cima faz o echo gravar o caminho em UTF-8, e
rem  "-charset filename=utf8" faz o ExifTool le-lo de volta corretamente.
rem  E assim que caminhos com japones/acentos funcionam no Windows.
>"%ARGS%"  echo -charset
>>"%ARGS%" echo filename=utf8
>>"%ARGS%" echo -api
>>"%ARGS%" echo limitlongvalues=0
>>"%ARGS%" echo -u
>>"%ARGS%" echo -U
>>"%ARGS%" echo -m
>>"%ARGS%" echo -f
>>"%ARGS%" echo -q
>>"%ARGS%" echo -q
>>"%ARGS%" echo -d
>>"%ARGS%" echo %%d/%%m/%%Y %%H:%%M:%%S
>>"%ARGS%" echo -p
>>"%ARGS%" echo %FMT%
>>"%ARGS%" echo !IMG!

set "DT="
set "MD="
set "FI="
set "FN="

rem  Gravamos a saida num arquivo em vez de usar  for /f in (`comando`)
rem  porque com o exe entre aspas o for /f nao captura nada, e o cmd
rem  filho do for /f consome a entrada padrao do loop.
rem  O  <nul  impede que o ExifTool consuma essa entrada.
"%EXIFTOOL%" -@ "%ARGS%" > "%OUT%" 2>nul <nul

for /f "usebackq tokens=1* delims=#" %%a in ("%OUT%") do (
  if "%%a"=="D" set "DT=%%b"
  if "%%a"=="M" set "MD=%%b"
  if "%%a"=="I" set "FI=%%b"
  if "%%a"=="N" set "FN=%%b"
)

if not defined DT (
  echo.
  echo   ^>^> Nao foi possivel ler o EXIF deste arquivo.
  goto :eof
)
if "!DT!"=="-" set "DT=(sem data no EXIF)"

call :MAPMODO
call :MAPFILTRO

for %%f in ("!IMG!") do set "NOME=%%~nxf"

echo.
echo   ------------------------------------------------------------------
echo    Arquivo: !NOME!
echo    Filtro:  !FILTRO!
echo    Modo:    !MODO!
echo    Data:    !DT!
echo   ------------------------------------------------------------------
goto :eof


rem =====================================================================
:MAPMODO
set "MODO=(nao identificado)"
if "!MD!"=="0" set "MODO=Leica Vibrant"
if "!MD!"=="1" set "MODO=Leica Authentic"
goto :eof


rem =====================================================================
rem  filterId -> nome do filtro no aplicativo da camera.
rem  Nomes sem acento de proposito: o cmd.exe nao lida bem com
rem  acentuacao dentro de .bat. Troque a vontade se preferir.
:MAPFILTRO
set "FILTRO="
if "!FI!"=="66048"  set "FILTRO=Original - sem filtro"
if "!FI!"=="41033"  set "FILTRO=Positivo"
if "!FI!"=="41032"  set "FILTRO=Negativo"
if "!FI!"=="655411" set "FILTRO=VIV - Leica Vivid"
if "!FI!"=="655412" set "FILTRO=NAT - Leica Natural"
if "!FI!"=="655413" set "FILTRO=PB - preto e branco"
if "!FI!"=="655414" set "FILTRO=PB AC - preto e branco alto contraste"
if "!FI!"=="655415" set "FILTRO=Sepia"
if "!FI!"=="655416" set "FILTRO=Azul"
if "!FI!"=="655417" set "FILTRO=Cinematografico"
if "!FI!"=="655436" set "FILTRO=Vibracoes do ouro"
if "!FI!"=="655583" set "FILTRO=Escarlate"
if "!FI!"=="655585" set "FILTRO=Nevoa azul"
if "!FI!"=="655429" set "FILTRO=Vivido"
if "!FI!"=="655447" set "FILTRO=Moncoes"

rem  filterId desconhecido: cai para o filterName gravado pela camera
if not defined FILTRO if defined FN if not "!FN!"=="-" set "FILTRO=!FN!  [id !FI! nao mapeado]"
if not defined FILTRO set "FILTRO=(desconhecido - filterId=!FI!)"
goto :eof


rem =====================================================================
:fim
del "%FMT%"  >nul 2>nul
del "%ARGS%" >nul 2>nul
del "%OUT%"  >nul 2>nul
endlocal
exit /b 0
