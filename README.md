# Xiaomi 17T Pro — reading the Leica colour mode and filter from EXIF

The Xiaomi 17T Pro (Leica co-engineered camera) records **which Leica colour
mode and which Leica filter were active** when a photo was taken. Neither is
exposed by ordinary EXIF viewers: one lives in an undocumented integer tag, the
other inside a JSON blob in a vendor tag that ExifTool only shows with `-u -U`.

This repo documents where that data lives and ships two Windows tools:

| Tool | What it does |
|---|---|
| `leica-info.bat` | Drag a photo onto a console window, get mode + filter + date |
| `leica-tag-folder.bat` + `.ps1` | Batch-copy a folder's photos into a subfolder, tagged and renamed with mode + filter |

> **Status / scope.** Findings come from one device (Xiaomi 17T Pro, build
> device `warhol`, MediaTek, UI language pt-BR) and one firmware, verified
> against a 30-shot controlled test. Tool UI strings and filter names are
> currently Portuguese; an English pass is pending a test with the phone set
> to English, because the camera writes **localised** filter names.

---

## Findings

### 1. The Authentic / Vibrant toggle → `ExifIFD 0x889f`

The master Leica look toggle is stored in an undocumented ExifIFD tag as a
plain integer:

| `0x889f` | Leica colour mode |
|---|---|
| `0` | **Leica Vibrant** |
| `1` | **Leica Authentic** |

This is *not* in the JSON blob, and it is *not* in any string. It took a
controlled test to find (see [Methodology](#methodology)).

### 2. The filter → `filterId`, in a JSON blob

Two vendor tags carry a JSON object.

**`IFD0 0x9999`** — ExifTool surfaces its fields under a `[JSON]` group:

```json
{"mirror":false,"sensorType":"rear","Hdr":"auto","OpMode":36866,
 "smallPicture":false,"AIScene":0,"filterId":655411,"zoomMultiple":5}
```

**`ExifIFD 0x889e`** — needs `-u -U` (ExifTool treats it as unknown) and
`-api limitlongvalues=0` (otherwise the value is truncated):

```json
{"buildDevice":"warhol","customize":"","cvLensName":"","filterName":"VIV",
 "livephotoInfo":"","version":3,"waterLogo":"XIAOMI","waterName":"17T Pro"}
```

**Use `filterId`, not `filterName`.** `filterName` has two defects:

1. It is written in the **phone's UI language**.
2. The camera firmware **mangles accented characters into a literal `?`**
   (byte `0x3F`). The file genuinely contains `"S?pia"`, `"Mon??es"`,
   `"Vibra??es do ouro"`. This is not a decoding artefact on the reading
   side — it is in the stored bytes.

`filterId` is numeric and language-independent.

### 3. Filter ID table

Leica filters occupy the `0x0A00xx` range; the low byte is the filter index.
`Positivo` / `Negativo` sit in a separate `0x00A04x` range and write **no**
`filterName` at all.

| `filterId` | hex | Filter (pt-BR UI) | `filterName` as stored |
|---|---|---|---|
| 66048 | `0x010200` | Original | `Original` |
| 41033 | `0x00A049` | Positivo | *(empty)* |
| 41032 | `0x00A048` | Negativo | *(empty)* |
| 655411 | `0x0A0033` | VIV | `VIV` |
| 655412 | `0x0A0034` | NAT | `NAT` |
| 655413 | `0x0A0035` | PB | `PB` |
| 655414 | `0x0A0036` | PB AC | `PB AC` |
| 655415 | `0x0A0037` | Sépia | `S?pia` |
| 655416 | `0x0A0038` | Azul | `Azul` |
| 655417 | `0x0A0039` | Cinematográfico | `Cinematogr?fico` |
| 655436 | `0x0A004C` | Vibrações do ouro | `Vibra??es do ouro` |
| 655583 | `0x0A00DF` | Escarlate | `Escarlate` |
| 655585 | `0x0A00E1` | Névoa azul | `N?voa azul` |
| 655429 | `0x0A0045` | Vívido | `V?vido` |
| 655447 | `0x0A0057` | Monções | `Mon??es` |

Note the IDs are **not contiguous** and not in UI order — `Vibrações do ouro`
(`0x4C`) sits between `Cinematográfico` (`0x39`) and `Escarlate` (`0xDF`) in
the carousel, and `Vívido` (`0x45`) / `Monções` (`0x57`) come last.

### 4. Filter **strength** is not recorded

The camera lets you dial a filter's intensity (a 0–100 slider). **That value is
not stored anywhere in the file.** Three shots of the same filter
(`Vibrações do ouro`, Leica Authentic, `filterId` 655436) at strengths 100, 65
and 27 were compared exhaustively:

| Checked | Result |
|---|---|
| All 195 parsed EXIF tags | only timestamps, ISO/brightness and thumbnail pixels differ |
| `0x889e` and `0x9999` JSON | identical |
| `APP4 XIAOMI_CUSTOMIZE` | byte-for-byte identical |
| Byte diff of the whole 52,633-byte EXIF block | only timestamps, exposure, thumbnail |
| `APP3 ALGO_COMMON` / `XMDBG_HAL` | 0.1–0.2 % of bytes match across the three → encrypted/compressed |
| Bytes after EOI | none |

The APP3 scan specifically looked for any offset holding `100`/`65`/`27` in any
of the 6 permutations — zero hits across ~7,000 offsets. The strength is baked
into the pixels and thrown away.

*Also spotted:* `ExifIFD 0x8889` holds the string `"HDR"` when HDR fired. It is
an HDR indicator, unrelated to filter strength.

### 5. Where the mode is *not*

For completeness, these were checked and ruled out:

- `customize` in `0x889e` — always `""`
- `IFD0 0x88a3` — always `{}`
- MakerNote (`0x0001`–`0x0010`) — constant across all 37 test shots
- `APP4 XIAOMI_CUSTOMIZE` — a plain mirror of the EXIF tags, nothing new
- `APP3 ALGO_COMMON` and `APP3 XMDBG_HAL…` — opaque binary/encrypted blobs
- A raw byte scan of all files found **no** occurrence of the strings
  `leica`, `authentic`, `vibrant`, `natural`, or `classic` anywhere

---

## Methodology

`filterName` alone is ambiguous: `NAT` and `VIV` look like they could *be* the
Authentic/Vibrant toggle, but they also appear in the same field as `Original`,
which suggests they are entries in the filter carousel instead. Metadata
inspection cannot settle that.

The resolution was a controlled shoot: **all 15 filters in order, in Leica
Vibrant, then all 15 again in Leica Authentic** — 30 photos.

- `0x889f` split exactly **15 / 15** at the timestamp gap where the mode was
  switched (00:34:13 → 00:34:20).
- Every `filterId` appears exactly twice: once with `0x889f = 0`, once with `1`.
- `NAT` and `VIV` appear in *both* halves, which rules them out as the toggle.

A separate earlier set of 7 photos, shot while flipping the toggle between
shots of the same filter, is consistent with the same mapping.

**Caveats.** `Positivo` (41033) and `Negativo` (41032) are the only entries
whose names rest on the reported shooting order rather than on the camera's own
string — those two write no `filterName`. Everything else is self-labelled by
the camera.

---

## Requirements

- **[ExifTool](https://exiftool.org/)** on `PATH` (or at
  `%LOCALAPPDATA%\Programs\ExifTool\ExifTool.exe`). Developed against 13.59.
- Windows. `leica-tag-folder` uses PowerShell (5.1 or 7+, auto-detected).

---

## `leica-info.bat` — inspect one photo

Double-click, drag a `.jpg` into the window, press Enter. It loops until you
type `sair`. You can also drop photos straight onto the `.bat` icon.

```
   Arquivo: IMG_20260810_003404.jpg
   Filtro:  Sepia
   Modo:    Leica Vibrant
   Data:    10/08/2026 00:34:04
```

Filter names in this script are unaccented (`Sepia`, `Moncoes`) because
`cmd.exe` handles accented literals in `.bat` files poorly. The mapping table
is isolated at the bottom of the file under `:MAPFILTRO`.

## `leica-tag-folder.bat` — batch-tag a folder

Put `leica-tag-folder.bat` and `leica-tag-folder.ps1` in a photo folder and
double-click, or drag a folder onto the `.bat`.

It scans **that folder only** (no subfolders), picks out the 17T Pro photos,
creates a `leica-tagged` subfolder (`leica-tagged-2`, `3`, … if it exists) and
writes tagged copies there:

```
IMG_20260810_003409 - Leica Vibrant - Escarlate.jpg
IMG_20260810_003425 - Leica Authentic - NAT.jpg
```

The same label goes into the metadata, so it shows up in IrfanView, Explorer
and most viewers without relying on the filename:

| Tag | Why |
|---|---|
| `EXIF:ImageDescription` | generic viewers |
| `EXIF:UserComment` | generic viewers |
| `XPTitle`, `XPComment` | Explorer's *Title* / *Comments* columns |
| `IPTC:Caption-Abstract` | IrfanView caption |
| `XMP-dc:Title`, `XMP-dc:Description` | Adobe-family tools |

**Originals are never modified** — the script copies first, then writes tags to
the copy. The copy is lossless: verified that the compressed pixel data
(`ImageDataHash`) and the trailing HDR gain map are byte-identical to the
source.

Options:

```powershell
.\leica-tag-folder.ps1 -Folder "D:\photos" -ModelPattern "17T Pro" -OutPrefix "leica-tagged"
```

Unmapped `filterId`s don't fail — they fall back to the camera's raw
`filterName` plus the numeric ID, and are listed at the end of the run so you
can add them to `$FilterMap`.

---

## Windows gotchas worth knowing

These cost real debugging time and are commented inline in the scripts.

**ExifTool + non-ASCII paths.** ExifTool reads `argv` as bytes in the ANSI code
page, so a path with Japanese characters (or accents) fails with the misleading
`Wildcards don't work in the directory specification`. The fix used
everywhere here: write the arguments to an **argfile encoded as UTF-8 without
BOM**, put `-charset filename=utf8` *inside* that argfile, and invoke
`exiftool -@ argfile`. In `.bat`, `chcp 65001` makes `echo` emit UTF-8, so the
path can be written to the argfile correctly.

**`cmd.exe` quirks hit while writing `leica-info.bat`:**

- `for /f "usebackq" ... in (`"%EXE%" args`)` captures **nothing** when the
  executable is quoted. Redirect to a temp file and read that instead.
- The child `cmd` spawned by `for /f`, and ExifTool itself, will **consume the
  parent's stdin**, killing the drag-and-drop loop. Hence `<nul` on the
  ExifTool call and the temp-file approach.
- `for /f` silently **drops empty lines**, so the ExifTool print format prefixes
  every line (`D#`, `M#`, `I#`, `N#`) — `filterName` is legitimately empty for
  Positivo/Negativo.
- `set /p` reads only the **first line** from a *pipe*, which makes the
  interactive loop untestable via piped stdin. That is a cmd limitation, not a
  script bug.

**ExifTool `-common_args`.** Putting `-charset`/`-overwrite_original` after
`-common_args` applies them **too late** when using `-execute` blocks: IPTC got
written as latin-1 and `.jpg_original` backups were left behind. Repeat the
options inside each block instead.

---

## Contributing

Most useful additions:

- **Other filter IDs** — shoot the filter, run `leica-info.bat`, note the
  `filterId` it reports as unmapped, add it to the table and to `$FilterMap` /
  `:MAPFILTRO`.
- **Other Xiaomi Leica models** — does `0x889f` mean the same thing on a 14/15
  Ultra? Are the `0x0A00xx` filter IDs shared?
- **Other UI languages** — confirm whether `filterId` values are stable across
  languages (expected) and how badly `filterName` mangles non-ASCII.

---

## License

MIT.
