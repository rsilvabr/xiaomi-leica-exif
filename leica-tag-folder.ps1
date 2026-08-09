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
#>

[CmdletBinding()]
param(
    # Pasta a varrer. Padrao: a pasta onde este script esta.
    [string] $Folder,

    # So processa fotos cujo modelo casa com este padrao.
    [string] $ModelPattern = '17T Pro',

    # Prefixo da subpasta de saida.
    [string] $OutPrefix = 'leica-tagged'
)

$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

# --------------------------------------------------------------------
# filterId -> nome do filtro no aplicativo da camera (pt-BR)
#
# Usamos filterId (numerico, estavel) em vez de filterName porque o
# filterName vem no idioma do aparelho E a camera grava "?" literal no
# lugar das letras acentuadas -- o arquivo contem mesmo "S?pia".
# Para outro idioma, basta trocar os nomes aqui.
# --------------------------------------------------------------------
$FilterMap = @{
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

$ModeMap = @{ '0' = 'Leica Vibrant'; '1' = 'Leica Authentic' }

# --------------------------------------------------------------------
# Localiza o ExifTool
# --------------------------------------------------------------------
function Find-ExifTool {
    $cmd = Get-Command exiftool -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    foreach ($p in @(
        "$env:LOCALAPPDATA\Programs\ExifTool\ExifTool.exe",
        "$env:ProgramFiles\ExifTool\exiftool.exe"
    )) { if (Test-Path -LiteralPath $p) { return $p } }
    throw "ExifTool nao encontrado. Instale-o ou deixe exiftool.exe no PATH."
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
if (-not $Folder -or $Folder.Trim() -eq '') {
    $Folder = if ($PSScriptRoot) { $PSScriptRoot } else { (Get-Location).Path }
}
$Folder = (Resolve-Path -LiteralPath $Folder).Path

$exiftool = Find-ExifTool
$tmp = [System.IO.Path]::GetTempPath()

Write-Host ''
Write-Host '  ==================================================================' -ForegroundColor Cyan
Write-Host '     Xiaomi 17T Pro  -  etiquetar fotos com o modo/filtro Leica'      -ForegroundColor Cyan
Write-Host '  ==================================================================' -ForegroundColor Cyan
Write-Host ''
Write-Host "  Pasta:    $Folder"
Write-Host "  ExifTool: $exiftool"
Write-Host ''

# ---- 1. lista os JPEG da pasta (sem subpastas) ----------------------
$photos = @(Get-ChildItem -LiteralPath $Folder -File |
            Where-Object { $_.Extension -match '^\.(jpg|jpeg)$' } |
            Sort-Object Name)

if ($photos.Count -eq 0) {
    Write-Host '  Nenhum .jpg encontrado nesta pasta.' -ForegroundColor Yellow
    return
}
Write-Host "  $($photos.Count) arquivo(s) .jpg encontrado(s). Lendo o EXIF..."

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
    '-d','%Y-%m-%d %H:%M:%S',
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
        $skipped += [pscustomobject]@{ Arquivo = $name; Motivo = "modelo '$model'" }
        continue
    }

    $modeName = if ($ModeMap.ContainsKey($mode)) { $ModeMap[$mode] } else { 'Leica (modo desconhecido)' }

    if ($FilterMap.ContainsKey($fid)) {
        $filterLabel = $FilterMap[$fid]
    } elseif ($fname -and $fname -ne '-' -and $fname.Trim() -ne '') {
        # filterId novo: usa o nome cru da camera e avisa
        $filterLabel = "$fname (id $fid)"
    } else {
        $filterLabel = "filtro desconhecido (id $fid)"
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
    Write-Host "  Nenhuma foto casou com o modelo '$ModelPattern'." -ForegroundColor Yellow
    if ($skipped.Count -gt 0) { $skipped | Format-Table -AutoSize | Out-String | Write-Host }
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

Write-Host "  Saida:    $outDir"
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

Write-Host '  Escrevendo as etiquetas...'
& $exiftool -@ $writeArgFile 2>$null | Out-Null

# ---- 7. resumo -------------------------------------------------------
Write-Host ''
$jobs |
    Select-Object @{n='Arquivo';e={$_.Arquivo}},
                  @{n='Data';e={$_.Data}},
                  @{n='Modo';e={$_.Modo}},
                  @{n='Filtro';e={$_.Filtro}} |
    Format-Table -AutoSize | Out-String -Width 200 | Write-Host

Write-Host "  $($jobs.Count) foto(s) exportada(s) para:" -ForegroundColor Green
Write-Host "  $outDir" -ForegroundColor Green

if ($skipped.Count -gt 0) {
    Write-Host ''
    Write-Host "  $($skipped.Count) arquivo(s) ignorado(s) (nao sao do $ModelPattern):" -ForegroundColor Yellow
    $skipped | Format-Table -AutoSize | Out-String | Write-Host
}

$unknown = @($jobs | Where-Object { $_.Filtro -match 'id \d+' })
if ($unknown.Count -gt 0) {
    Write-Host ''
    Write-Host '  Atencao: filterId novo, ainda nao mapeado. Acrescente em $FilterMap:' -ForegroundColor Yellow
    $unknown | Select-Object Arquivo, Filtro | Format-Table -AutoSize | Out-String | Write-Host
}

foreach ($f in @($fmtFile, $readArgFile, $writeArgFile)) {
    Remove-Item -LiteralPath $f -ErrorAction SilentlyContinue
}
