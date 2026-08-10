@echo off
chcp 65001 >nul
setlocal enabledelayedexpansion

rem =====================================================================
rem  Xiaomi 17T Pro (Leica) - le o filtro e o modo de cor do EXIF
rem
rem  COMO USAR
rem    a) duplo clique: escolha o idioma, arraste a foto para a janela
rem       e tecle ENTER
rem    b) ou arraste as fotos direto para cima do icone deste .bat
rem
rem  ONDE CADA COISA FICA GRAVADA
rem    Modo Leica  -> tag ExifIFD 0x889f    0 = Vibrant   1 = Authentic
rem    Filtro      -> "filterId" do JSON Xiaomi (tag IFD0 0x9999)
rem                   e "filterName" do JSON da tag ExifIFD 0x889e
rem
rem  Usamos filterId como chave porque filterName vem no idioma do
rem  celular e a camera grava "?" no lugar de qualquer caractere
rem  nao-ASCII (ex.: "S?pia" no pt-BR; em japones o nome inteiro vira
rem  "???????"). O filterId nao muda com o idioma -- foi verificado
rem  identico em pt-BR, ingles e japones.
rem
rem  IDIOMA: PT / EN / JA. Os textos e os nomes dos filtros ficam em
rem  :TEXTOS_xx e :MAPFILTRO_xx. Para mapear um filtro novo, acrescente
rem  uma linha nos tres :MAPFILTRO_xx.
rem
rem  ATENCAO ao editar: este arquivo e UTF-8 SEM BOM, e o "chcp 65001"
rem  la em cima e o que faz o japones e os acentos aparecerem certo.
rem  Um BOM aqui quebra o cmd.exe.
rem =====================================================================

rem ---------- idioma ----------
rem  Nao use a variavel LANG: o ExifTool e escrito em Perl e olha para
rem  ela. IDI e um nome seguro.
cls
echo.
echo   Idioma / Language / 言語
echo     [0] Portugues  (padrao / default / 既定)
echo     [1] English
echo     [2] 日本語
echo.
set "LG="
set /p "LG=  Escolha / Choice / 選択 (ENTER = 0): "
set "IDI=PT"
if "!LG!"=="1" set "IDI=EN"
if "!LG!"=="2" set "IDI=JA"
if /i "!LG!"=="en" set "IDI=EN"
if /i "!LG!"=="ja" set "IDI=JA"
if /i "!LG!"=="jp" set "IDI=JA"
call :TEXTOS_!IDI!

title !T_TITULO!

rem ---------- localiza o ExifTool ----------
set "EXIFTOOL="
where exiftool >nul 2>nul && set "EXIFTOOL=exiftool"
if not defined EXIFTOOL if exist "%LOCALAPPDATA%\Programs\ExifTool\ExifTool.exe" set "EXIFTOOL=%LOCALAPPDATA%\Programs\ExifTool\ExifTool.exe"
if not defined EXIFTOOL if exist "%ProgramFiles%\ExifTool\exiftool.exe" set "EXIFTOOL=%ProgramFiles%\ExifTool\exiftool.exe"
if not defined EXIFTOOL (
  echo.
  echo   !T_ERRO1!
  echo   !T_ERRO2!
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
echo.
echo   ==================================================================
echo      !T_TITULO!
echo   ==================================================================
echo.
echo   !T_INSTR1!
echo   !T_INSTR2!

set /a VAZIOS=0

:loop
echo.
set "IMG="
set /p "IMG=!T_PROMPT!"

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
if /i "!IMG!"=="quit" goto fim
if /i "!IMG!"=="q"    goto fim
if /i "!IMG!"=="終了" goto fim

call :PROCESSA "!IMG!"
goto loop


rem =====================================================================
rem  :PROCESSA  "caminho\da\foto.jpg"
rem =====================================================================
:PROCESSA
set "IMG=%~1"

if not exist "!IMG!" (
  echo.
  echo   ^>^> !T_NAOENC!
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
>>"%ARGS%" echo !T_DFMT!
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
  echo   ^>^> !T_SEMEXIF!
  goto :eof
)
if "!DT!"=="-" set "DT=!T_SEMDATA!"

call :MAPMODO
call :MAPFILTRO_!IDI!
call :MAPFALLBACK

for %%f in ("!IMG!") do set "NOME=%%~nxf"

echo.
echo   ------------------------------------------------------------------
echo    !T_ARQ! !NOME!
echo    !T_FIL! !FILTRO!
echo    !T_MOD! !MODO!
echo    !T_DAT! !DT!
echo   ------------------------------------------------------------------
goto :eof


rem =====================================================================
rem  O modo de cor nao tem string gravada no arquivo em idioma nenhum --
rem  e so o inteiro 0/1 -- entao o nome de marca da Leica serve para os
rem  tres idiomas.
:MAPMODO
set "MODO=!T_MODONI!"
if "!MD!"=="0" set "MODO=Leica Vibrant"
if "!MD!"=="1" set "MODO=Leica Authentic"
goto :eof


rem =====================================================================
rem  filterId -> nome do filtro no aplicativo da camera.
rem  Os IDs sao os mesmos nos tres idiomas; so os nomes mudam.
:MAPFILTRO_PT
set "FILTRO="
if "!FI!"=="66048"  set "FILTRO=Original - sem filtro"
if "!FI!"=="41033"  set "FILTRO=Positivo"
if "!FI!"=="41032"  set "FILTRO=Negativo"
if "!FI!"=="655411" set "FILTRO=VIV - Leica Vivid"
if "!FI!"=="655412" set "FILTRO=NAT - Leica Natural"
if "!FI!"=="655413" set "FILTRO=PB - preto e branco"
if "!FI!"=="655414" set "FILTRO=PB AC - preto e branco alto contraste"
if "!FI!"=="655415" set "FILTRO=Sépia"
if "!FI!"=="655416" set "FILTRO=Azul"
if "!FI!"=="655417" set "FILTRO=Cinematográfico"
if "!FI!"=="655436" set "FILTRO=Vibrações do ouro"
if "!FI!"=="655583" set "FILTRO=Escarlate"
if "!FI!"=="655585" set "FILTRO=Névoa azul"
if "!FI!"=="655429" set "FILTRO=Vívido"
if "!FI!"=="655447" set "FILTRO=Monções"
goto :eof

:MAPFILTRO_EN
set "FILTRO="
if "!FI!"=="66048"  set "FILTRO=Original - no filter"
if "!FI!"=="41033"  set "FILTRO=Positive"
if "!FI!"=="41032"  set "FILTRO=Negative"
if "!FI!"=="655411" set "FILTRO=VIV - Leica Vivid"
if "!FI!"=="655412" set "FILTRO=NAT - Leica Natural"
if "!FI!"=="655413" set "FILTRO=BW - black and white"
if "!FI!"=="655414" set "FILTRO=BW HC - black and white, high contrast"
if "!FI!"=="655415" set "FILTRO=Sepia"
if "!FI!"=="655416" set "FILTRO=Blue"
if "!FI!"=="655417" set "FILTRO=Cinematic"
if "!FI!"=="655436" set "FILTRO=Gold vibes"
if "!FI!"=="655583" set "FILTRO=Scarlet"
if "!FI!"=="655585" set "FILTRO=Teal mist"
if "!FI!"=="655429" set "FILTRO=Vivid"
if "!FI!"=="655447" set "FILTRO=Monsoon"
goto :eof

:MAPFILTRO_JA
set "FILTRO="
if "!FI!"=="66048"  set "FILTRO=オリジナル - フィルターなし"
if "!FI!"=="41033"  set "FILTRO=ポジティブ"
if "!FI!"=="41032"  set "FILTRO=ネガティブ"
if "!FI!"=="655411" set "FILTRO=VIV - Leica Vivid"
if "!FI!"=="655412" set "FILTRO=NAT - Leica Natural"
if "!FI!"=="655413" set "FILTRO=モノクロ"
if "!FI!"=="655414" set "FILTRO=モノクロ HC - 高コントラスト"
if "!FI!"=="655415" set "FILTRO=セピア"
if "!FI!"=="655416" set "FILTRO=青"
if "!FI!"=="655417" set "FILTRO=シネマティック"
if "!FI!"=="655436" set "FILTRO=ゴールドバイブス"
if "!FI!"=="655583" set "FILTRO=スカーレット"
if "!FI!"=="655585" set "FILTRO=ティールミスト"
if "!FI!"=="655429" set "FILTRO=ビビッド"
if "!FI!"=="655447" set "FILTRO=モンスーン"
goto :eof

rem  filterId desconhecido: cai para o filterName gravado pela camera
:MAPFALLBACK
if not defined FILTRO if defined FN if not "!FN!"=="-" set "FILTRO=!FN!  [!T_NAOMAP! !FI!]"
if not defined FILTRO set "FILTRO=!T_DESC! !FI!)"
goto :eof


rem =====================================================================
rem  Textos da interface
rem =====================================================================
:TEXTOS_PT
set "T_TITULO=Xiaomi 17T Pro  -  filtro e modo de cor Leica"
set "T_INSTR1=Arraste uma foto .jpg para esta janela e tecle ENTER."
set "T_INSTR2=Digite  sair  para fechar."
set "T_PROMPT=  Arraste a foto aqui e tecle ENTER: "
set "T_ERRO1=ERRO: ExifTool nao encontrado no PATH."
set "T_ERRO2=Instale o ExifTool ou edite a variavel EXIFTOOL neste .bat"
set "T_NAOENC=Arquivo nao encontrado:"
set "T_SEMEXIF=Nao foi possivel ler o EXIF deste arquivo."
set "T_SEMDATA=(sem data no EXIF)"
set "T_ARQ=Arquivo:"
set "T_FIL=Filtro: "
set "T_MOD=Modo:   "
set "T_DAT=Data:   "
set "T_MODONI=(nao identificado)"
set "T_NAOMAP=id nao mapeado:"
set "T_DESC=(desconhecido - filterId"
set "T_DFMT=%%d/%%m/%%Y %%H:%%M:%%S"
goto :eof

:TEXTOS_EN
set "T_TITULO=Xiaomi 17T Pro  -  Leica filter and colour mode"
set "T_INSTR1=Drag a .jpg photo into this window and press ENTER."
set "T_INSTR2=Type  quit  to close."
set "T_PROMPT=  Drag the photo here and press ENTER: "
set "T_ERRO1=ERROR: ExifTool not found on the PATH."
set "T_ERRO2=Install ExifTool or edit the EXIFTOOL variable in this .bat"
set "T_NAOENC=File not found:"
set "T_SEMEXIF=Could not read the EXIF of this file."
set "T_SEMDATA=(no date in the EXIF)"
set "T_ARQ=File:  "
set "T_FIL=Filter:"
set "T_MOD=Mode:  "
set "T_DAT=Date:  "
set "T_MODONI=(not identified)"
set "T_NAOMAP=unmapped id:"
set "T_DESC=(unknown - filterId"
set "T_DFMT=%%Y-%%m-%%d %%H:%%M:%%S"
goto :eof

:TEXTOS_JA
set "T_TITULO=Xiaomi 17T Pro  -  ライカのフィルターとカラーモード"
set "T_INSTR1=.jpg の写真をこのウィンドウにドラッグして ENTER を押してください。"
set "T_INSTR2=終了するには  終了  と入力してください。"
set "T_PROMPT=  写真をここにドラッグして ENTER: "
set "T_ERRO1=エラー: PATH に ExifTool が見つかりません。"
set "T_ERRO2=ExifTool をインストールするか、この .bat の EXIFTOOL 変数を編集してください。"
set "T_NAOENC=ファイルが見つかりません:"
set "T_SEMEXIF=このファイルの EXIF を読み取れませんでした。"
set "T_SEMDATA=(EXIF に日付がありません)"
set "T_ARQ=ファイル:  "
set "T_FIL=フィルター:"
set "T_MOD=モード:    "
set "T_DAT=日付:      "
set "T_MODONI=(判別できません)"
set "T_NAOMAP=未登録の id:"
set "T_DESC=(不明 - filterId"
set "T_DFMT=%%Y/%%m/%%d %%H:%%M:%%S"
goto :eof


rem =====================================================================
:fim
del "%FMT%"  >nul 2>nul
del "%ARGS%" >nul 2>nul
del "%OUT%"  >nul 2>nul
endlocal
exit /b 0
