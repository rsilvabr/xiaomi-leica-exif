<#
    leica-tag-folder.ps1
    ----------------
    Varre UMA pasta (sem subpastas) atras de fotos do Xiaomi 17T Pro,
    descobre o modo de cor Leica (Authentic/Vibrant) e o filtro usado,
    e re-exporta copias etiquetadas numa subpasta nova.

    Os arquivos ORIGINAIS nunca sao tocados: o script copia e so depois
    escreve as tags na copia.

    Etiqueta (ex.: "Leica Vibrant - Escarlate") vai para:
      - o nome do arquivo
      - EXIF ImageDescription / UserComment
      - XP Title / XP Comment  (colunas Titulo e Comentarios do Explorer)
      - IPTC Caption-Abstract  (o que o IrfanView mostra como legenda)
      - XMP dc:title / dc:description

    Onde a informacao mora no arquivo original:
      Modo Leica -> tag ExifIFD 0x889f   0 = Vibrant   1 = Authentic
      Filtro     -> "filterId" do JSON Xiaomi na tag IFD0 0x9999

    IDIOMA / LANGUAGE / 言語
      Ao abrir, o script pergunta em que idioma mostrar os textos e os
      nomes dos filtros: 0 = portugues (padrao), 1 = ingles, 2 = japones.
      Tambem da para passar -Lang pt|en|ja direto na linha de comando.

    ATENCAO ao editar: este arquivo TEM de ficar em UTF-8 COM BOM.
    O Windows PowerShell 5.1 le .ps1 sem BOM como ANSI, e ai os acentos
    e o japones viram lixo.
#>

[CmdletBinding()]
param(
    # Pasta a varrer. Padrao: a pasta onde este script esta.
    [string] $Folder,

    # So processa fotos cujo modelo casa com este padrao.
    [string] $ModelPattern = '17T Pro',

    # Prefixo da subpasta de saida.
    [string] $OutPrefix = 'leica-tagged',

    # pt | en | ja  (ou 0 | 1 | 2). Vazio = pergunta ao abrir.
    [string] $Lang
)

$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

# --------------------------------------------------------------------
# filterId -> nome do filtro no aplicativo da camera, por idioma de UI.
#
# Usamos filterId (numerico, estavel) em vez de filterName porque o
# filterName vem no idioma do aparelho E a camera grava "?" literal no
# lugar de qualquer caractere nao-ASCII -- o arquivo contem mesmo
# "S?pia" no pt-BR, e em japones o nome inteiro vira "???????".
#
# Os IDs foram verificados iguais nos tres idiomas de UI (30 fotos em
# pt-BR + 15 em ingles + 15 em japones), entao a mesma tabela serve
# para todos; so os nomes mudam.
# --------------------------------------------------------------------
$FilterMaps = @{
    pt = @{
        '66048'  = 'Original'
        '41033'  = 'Positivo'
        '41032'  = 'Negativo'
        '655411' = 'VIV'
        '655412' = 'NAT'
        '655413' = 'PB'
        '655414' = 'PB AC'
        '655415' = 'Sépia'
        '655416' = 'Azul'
        '655417' = 'Cinematográfico'
        '655436' = 'Vibrações do ouro'
        '655583' = 'Escarlate'
        '655585' = 'Névoa azul'
        '655429' = 'Vívido'
        '655447' = 'Monções'
    }
    en = @{
        '66048'  = 'Original'
        '41033'  = 'Positive'
        '41032'  = 'Negative'
        '655411' = 'VIV'
        '655412' = 'NAT'
        '655413' = 'BW'
        '655414' = 'BW HC'
        '655415' = 'Sepia'
        '655416' = 'Blue'
        '655417' = 'Cinematic'
        '655436' = 'Gold vibes'
        '655583' = 'Scarlet'
        '655585' = 'Teal mist'
        '655429' = 'Vivid'
        '655447' = 'Monsoon'
    }
    ja = @{
        '66048'  = 'オリジナル'
        '41033'  = 'ポジティブ'
        '41032'  = 'ネガティブ'
        '655411' = 'VIV'
        '655412' = 'NAT'
        '655413' = 'モノクロ'
        '655414' = 'モノクロ HC'
        '655415' = 'セピア'
        '655416' = '青'
        '655417' = 'シネマティック'
        '655436' = 'ゴールドバイブス'
        '655583' = 'スカーレット'
        '655585' = 'ティールミスト'
        '655429' = 'ビビッド'
        '655447' = 'モンスーン'
    }
}

# O modo de cor nao tem string nenhuma gravada no arquivo, em idioma
# nenhum -- e so o inteiro 0/1. Mantemos o nome de marca da Leica nos
# tres idiomas para que o nome do arquivo fique igual em qualquer um.
$ModeMap = @{ '0' = 'Leica Vibrant'; '1' = 'Leica Authentic' }

# --------------------------------------------------------------------
# Textos da interface, por idioma
# --------------------------------------------------------------------
$Texts = @{
    pt = @{
        Title      = 'Xiaomi 17T Pro  -  etiquetar fotos com o modo/filtro Leica'
        LblFolder  = '  Pasta:    '
        LblTool    = '  ExifTool: '
        LblOut     = '  Saida:    '
        NoExifTool = 'ExifTool nao encontrado. Instale-o ou deixe exiftool.exe no PATH.'
        NoJpg      = '  Nenhum .jpg encontrado nesta pasta.'
        Found      = '  {0} arquivo(s) .jpg encontrado(s). Lendo o EXIF...'
        NoMatch    = "  Nenhuma foto casou com o modelo '{0}'."
        Writing    = '  Escrevendo as etiquetas...'
        Done       = '  {0} foto(s) exportada(s) para:'
        SkipHdr    = '  {0} arquivo(s) ignorado(s) (nao sao do {1}):'
        ReasonMdl  = "modelo '{0}'"
        UnkMode    = 'Leica (modo desconhecido)'
        UnkFilter  = 'filtro desconhecido (id {0})'
        NewIdWarn  = '  Atencao: filterId novo, ainda nao mapeado. Acrescente em $FilterMaps:'
        ColFile    = 'Arquivo'
        ColDate    = 'Data'
        ColMode    = 'Modo'
        ColFilter  = 'Filtro'
        ColReason  = 'Motivo'
        DateFmt    = '%d/%m/%Y %H:%M:%S'
    }
    en = @{
        Title      = 'Xiaomi 17T Pro  -  tag photos with the Leica mode/filter'
        LblFolder  = '  Folder:   '
        LblTool    = '  ExifTool: '
        LblOut     = '  Output:   '
        NoExifTool = 'ExifTool not found. Install it or put exiftool.exe on your PATH.'
        NoJpg      = '  No .jpg found in this folder.'
        Found      = '  {0} .jpg file(s) found. Reading the EXIF...'
        NoMatch    = "  No photo matched the model '{0}'."
        Writing    = '  Writing the labels...'
        Done       = '  {0} photo(s) exported to:'
        SkipHdr    = '  {0} file(s) skipped (not a {1}):'
        ReasonMdl  = "model '{0}'"
        UnkMode    = 'Leica (unknown mode)'
        UnkFilter  = 'unknown filter (id {0})'
        NewIdWarn  = '  Heads-up: new filterId, not mapped yet. Add it to $FilterMaps:'
        ColFile    = 'File'
        ColDate    = 'Date'
        ColMode    = 'Mode'
        ColFilter  = 'Filter'
        ColReason  = 'Reason'
        DateFmt    = '%Y-%m-%d %H:%M:%S'
    }
    ja = @{
        Title      = 'Xiaomi 17T Pro  -  ライカのモード/フィルターで写真にタグを付ける'
        LblFolder  = '  フォルダー: '
        LblTool    = '  ExifTool:   '
        LblOut     = '   出力先:    '
        NoExifTool = 'ExifTool が見つかりません。インストールするか exiftool.exe を PATH に置いてください。'
        NoJpg      = '  このフォルダーに .jpg が見つかりません。'
        Found      = '  .jpg が {0} 件見つかりました。EXIF を読み込んでいます...'
        NoMatch    = "  モデル '{0}' に一致する写真がありません。"
        Writing    = '  ラベルを書き込んでいます...'
        Done       = '  {0} 枚の写真を次の場所に書き出しました:'
        SkipHdr    = '  {0} 件のファイルをスキップしました ({1} ではありません):'
        ReasonMdl  = "モデル '{0}'"
        UnkMode    = 'Leica (不明なモード)'
        UnkFilter  = '不明なフィルター (id {0})'
        NewIdWarn  = '  注意: 未登録の filterId です。$FilterMaps に追加してください:'
        ColFile    = 'ファイル'
        ColDate    = '日付'
        ColMode    = 'モード'
        ColFilter  = 'フィルター'
        ColReason  = '理由'
        DateFmt    = '%Y/%m/%d %H:%M:%S'
    }
}

# --------------------------------------------------------------------
# Escolha do idioma
# --------------------------------------------------------------------
function Resolve-Lang {
    param([string] $Value)
    $alias = @{
        '0'='pt'; 'pt'='pt'; 'pt-br'='pt'; 'ptbr'='pt'; 'portugues'='pt'; 'português'='pt'
        '1'='en'; 'en'='en'; 'en-us'='en'; 'english'='en'; 'ingles'='en'; 'inglês'='en'
        '2'='ja'; 'ja'='ja'; 'jp'='ja'; 'japanese'='ja'; 'japones'='ja'; 'japonês'='ja'; '日本語'='ja'
    }
    if ($null -eq $Value) { return $null }
    $k = $Value.Trim().ToLowerInvariant()
    if ($k -eq '') { return $null }
    if ($alias.ContainsKey($k)) { return $alias[$k] }
    return 'invalid'
}

function Select-Language {
    param([string] $Preset)

    if ($Preset -and $Preset.Trim() -ne '') {
        $r = Resolve-Lang $Preset
        if ($r -and $r -ne 'invalid') { return $r }
        Write-Host "  Idioma '$Preset' desconhecido -- usando portugues." -ForegroundColor Yellow
        return 'pt'
    }

    Write-Host ''
    Write-Host '  Idioma / Language / 言語' -ForegroundColor Cyan
    Write-Host '    [0] Portugues  (padrao / default / 既定)'
    Write-Host '    [1] English'
    Write-Host '    [2] 日本語'
    Write-Host ''

    # Read-Host lanca excecao em host nao-interativo; ai cai no padrao.
    try { $answer = Read-Host '  Escolha / Choice / 選択 (ENTER = 0)' }
    catch { return 'pt' }

    $r = Resolve-Lang $answer
    if ($null -eq $r) { return 'pt' }
    if ($r -eq 'invalid') {
        Write-Host '  Opcao invalida -- usando portugues.' -ForegroundColor Yellow
        return 'pt'
    }
    return $r
}

# --------------------------------------------------------------------
# Localiza o ExifTool
# --------------------------------------------------------------------
function Find-ExifTool {
    param([string] $NotFoundMessage)
    $cmd = Get-Command exiftool -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    foreach ($p in @(
        "$env:LOCALAPPDATA\Programs\ExifTool\ExifTool.exe",
        "$env:ProgramFiles\ExifTool\exiftool.exe"
    )) { if (Test-Path -LiteralPath $p) { return $p } }
    throw $NotFoundMessage
}

# Grava um argfile em UTF-8 sem BOM.
# E assim que caminhos com japones/acentos passam pelo ExifTool no
# Windows -- junto com -charset filename=utf8 dentro do proprio argfile.
function Write-ArgFile {
    param([string] $Path, [string[]] $Lines)
    [System.IO.File]::WriteAllLines($Path, $Lines, (New-Object System.Text.UTF8Encoding($false)))
}

# Troca por "_" os caracteres que o Windows nao aceita em nome de arquivo.
function Get-SafeName {
    param([string] $Text)
    $bad = [System.IO.Path]::GetInvalidFileNameChars()
    $sb = New-Object System.Text.StringBuilder
    foreach ($ch in $Text.ToCharArray()) {
        if ($bad -contains $ch) { [void]$sb.Append('_') } else { [void]$sb.Append($ch) }
    }
    ($sb.ToString() -replace '\s+', ' ').Trim()
}

# --------------------------------------------------------------------
# Inicio
# --------------------------------------------------------------------
$lang      = Select-Language $Lang
$T         = $Texts[$lang]
$FilterMap = $FilterMaps[$lang]

if (-not $Folder -or $Folder.Trim() -eq '') {
    $Folder = if ($PSScriptRoot) { $PSScriptRoot } else { (Get-Location).Path }
}
$Folder = (Resolve-Path -LiteralPath $Folder).Path

$exiftool = Find-ExifTool $T.NoExifTool
$tmp = [System.IO.Path]::GetTempPath()

Write-Host ''
Write-Host '  ==================================================================' -ForegroundColor Cyan
Write-Host "     $($T.Title)"                                                     -ForegroundColor Cyan
Write-Host '  ==================================================================' -ForegroundColor Cyan
Write-Host ''
Write-Host "$($T.LblFolder)$Folder"
Write-Host "$($T.LblTool)$exiftool"
Write-Host ''

# ---- 1. lista os JPEG da pasta (sem subpastas) ----------------------
$photos = @(Get-ChildItem -LiteralPath $Folder -File |
            Where-Object { $_.Extension -match '^\.(jpg|jpeg)$' } |
            Sort-Object Name)

if ($photos.Count -eq 0) {
    Write-Host $T.NoJpg -ForegroundColor Yellow
    return
}
Write-Host ($T.Found -f $photos.Count)

# ---- 2. le tudo numa unica chamada do ExifTool ----------------------
$SEP = '|#|'
$fmtFile = Join-Path $tmp 'addleica_fmt.txt'
Write-ArgFile $fmtFile @(
    ('$FileName' + $SEP + '$Model' + $SEP + '$DateTimeOriginal' + $SEP +
     '$Exif_0x889f' + $SEP + '$FilterId' + $SEP +
     '${Exif_0x889e;s/.*"filterName":"//;s/".*//}')
)

$readArgs = @(
    '-charset','filename=utf8',
    '-api','limitlongvalues=0',
    '-u','-U','-m','-f','-q','-q',
    '-d',$T.DateFmt,
    '-p',$fmtFile
) + $photos.FullName

$readArgFile = Join-Path $tmp 'addleica_read.txt'
Write-ArgFile $readArgFile $readArgs

$raw = & $exiftool -@ $readArgFile 2>$null

# ---- 3. monta a lista de trabalho -----------------------------------
$jobs    = @()
$skipped = @()

foreach ($line in $raw) {
    if (-not $line -or $line.Trim() -eq '') { continue }
    $f = $line -split [regex]::Escape($SEP)
    if ($f.Count -lt 6) { continue }

    $name = $f[0]; $model = $f[1]; $date = $f[2]
    $mode = $f[3]; $fid = $f[4];   $fname = $f[5]

    if ($model -notmatch [regex]::Escape($ModelPattern)) {
        $skipped += [pscustomobject]@{
            Arquivo = $name
            Motivo  = ($T.ReasonMdl -f $model)
        }
        continue
    }

    $modeName = if ($ModeMap.ContainsKey($mode)) { $ModeMap[$mode] } else { $T.UnkMode }

    if ($FilterMap.ContainsKey($fid)) {
        $filterLabel = $FilterMap[$fid]
    } elseif ($fname -and $fname -ne '-' -and $fname.Trim() -ne '') {
        # filterId novo: usa o nome cru da camera e avisa
        $filterLabel = "$fname (id $fid)"
    } else {
        $filterLabel = ($T.UnkFilter -f $fid)
    }

    $jobs += [pscustomobject]@{
        Arquivo  = $name
        Origem   = Join-Path $Folder $name
        Data     = $date
        Modo     = $modeName
        Filtro   = $filterLabel
        Etiqueta = "$modeName - $filterLabel"
    }
}

if ($jobs.Count -eq 0) {
    Write-Host ''
    Write-Host ($T.NoMatch -f $ModelPattern) -ForegroundColor Yellow
    if ($skipped.Count -gt 0) {
        $skipped |
            Select-Object @{n=$T.ColFile;e={$_.Arquivo}}, @{n=$T.ColReason;e={$_.Motivo}} |
            Format-Table -AutoSize | Out-String | Write-Host
    }
    return
}

# ---- 4. cria a subpasta de saida ------------------------------------
$outDir = Join-Path $Folder $OutPrefix
$n = 1
while (Test-Path -LiteralPath $outDir) {
    $n++
    $outDir = Join-Path $Folder ("$OutPrefix-$n")
}
New-Item -ItemType Directory -Path $outDir | Out-Null

Write-Host "$($T.LblOut)$outDir"
Write-Host ''

# ---- 5. copia com o novo nome ---------------------------------------
$writeArgs = @()
foreach ($j in $jobs) {
    $base = [System.IO.Path]::GetFileNameWithoutExtension($j.Arquivo)
    $ext  = [System.IO.Path]::GetExtension($j.Arquivo)
    $newName = (Get-SafeName "$base - $($j.Etiqueta)") + $ext

    $dest = Join-Path $outDir $newName
    $k = 1
    while (Test-Path -LiteralPath $dest) {
        $k++
        $dest = Join-Path $outDir ((Get-SafeName "$base - $($j.Etiqueta)") + " ($k)" + $ext)
    }

    Copy-Item -LiteralPath $j.Origem -Destination $dest
    $j | Add-Member -NotePropertyName Destino -NotePropertyValue $dest

    # Um bloco por arquivo, tudo numa unica chamada do ExifTool.
    # As opcoes vao repetidas em cada bloco de proposito: via
    # -common_args elas chegam tarde demais e o ExifTool acaba
    # gravando o IPTC em latin1 e deixando backups .jpg_original.
    $writeArgs += @(
        '-charset','filename=utf8',
        '-charset','exif=utf8',
        '-charset','iptc=utf8',
        '-codedcharacterset=utf8',
        '-overwrite_original',
        '-m','-q','-q',
        "-ImageDescription=$($j.Etiqueta)",
        "-UserComment=$($j.Etiqueta)",
        "-XPTitle=$($j.Etiqueta)",
        "-XPComment=$($j.Etiqueta)",
        "-IPTC:Caption-Abstract=$($j.Etiqueta)",
        "-XMP-dc:Title=$($j.Etiqueta)",
        "-XMP-dc:Description=$($j.Etiqueta)",
        $dest,
        '-execute'
    )
}

# ---- 6. escreve as tags (uma unica chamada do ExifTool) -------------
$writeArgFile = Join-Path $tmp 'addleica_write.txt'
Write-ArgFile $writeArgFile $writeArgs

Write-Host $T.Writing
& $exiftool -@ $writeArgFile 2>$null | Out-Null

# ---- 7. resumo -------------------------------------------------------
Write-Host ''
$jobs |
    Select-Object @{n=$T.ColFile;e={$_.Arquivo}},
                  @{n=$T.ColDate;e={$_.Data}},
                  @{n=$T.ColMode;e={$_.Modo}},
                  @{n=$T.ColFilter;e={$_.Filtro}} |
    Format-Table -AutoSize | Out-String -Width 200 | Write-Host

Write-Host ($T.Done -f $jobs.Count) -ForegroundColor Green
Write-Host "  $outDir" -ForegroundColor Green

if ($skipped.Count -gt 0) {
    Write-Host ''
    Write-Host ($T.SkipHdr -f $skipped.Count, $ModelPattern) -ForegroundColor Yellow
    $skipped |
        Select-Object @{n=$T.ColFile;e={$_.Arquivo}}, @{n=$T.ColReason;e={$_.Motivo}} |
        Format-Table -AutoSize | Out-String | Write-Host
}

$unknown = @($jobs | Where-Object { $_.Filtro -match 'id \d+' })
if ($unknown.Count -gt 0) {
    Write-Host ''
    Write-Host $T.NewIdWarn -ForegroundColor Yellow
    $unknown |
        Select-Object @{n=$T.ColFile;e={$_.Arquivo}}, @{n=$T.ColFilter;e={$_.Filtro}} |
        Format-Table -AutoSize | Out-String | Write-Host
}

foreach ($f in @($fmtFile, $readArgFile, $writeArgFile)) {
    Remove-Item -LiteralPath $f -ErrorAction SilentlyContinue
}
