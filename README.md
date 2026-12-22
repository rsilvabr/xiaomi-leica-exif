# Xiaomi 17T Pro — read the Leica colour mode and filter from EXIF

Xiaomi's Leica camera records **which colour mode** (Authentic or Vibrant) and
**which Leica filter** were active when you took a photo. No ordinary EXIF
viewer shows either one: the mode sits in an undocumented numeric tag, and the
filter is buried in a JSON blob that ExifTool only reveals with special flags.

These two Windows tools read it back for you.

| Tool | What it does |
|---|---|
| `leica-info.bat` | Drag one photo onto a window → mode, filter and date |
| `leica-tag-folder.bat` | Tag a whole folder at once, so the mode shows up in IrfanView and Explorer |

Both ask for a language when they open — **Portuguese** (the default),
**English** or **Japanese** — and name the filters the way that phone's camera
app does.

> Just want to know what a photo was shot with? **[Quick start](#quick-start)**
> is all you need. The [Reference](#reference--what-the-camera-stores) section
> further down is for people who want the raw tag numbers.

---

## Quick start

### 1. Install ExifTool

Both tools are thin wrappers around [ExifTool](https://exiftool.org/) — you
need it installed first.

1. Download the **Windows Executable** from [exiftool.org](https://exiftool.org/).
2. Unzip it.
3. Rename `exiftool(-k).exe` to **`exiftool.exe`** — this step is easy to miss,
   and nothing works without it. Keep the `exiftool_files` folder next to it.
4. Put both somewhere on your `PATH`.

If you'd rather not touch `PATH`, drop them in
`%LOCALAPPDATA%\Programs\ExifTool\` instead — the scripts look there too.

### 2. Pick a language

Both tools ask as soon as they open:

```
  Idioma / Language / 言語
    [0] Portugues  (padrao / default / 既定)
    [1] English
    [2] 日本語

  Escolha / Choice / 選択 (ENTER = 0):
```

Just press Enter for Portuguese. The choice drives both the interface text and
the filter names — `Sépia`, `Sepia` and `セピア` are the same filter carrying
the same `filterId`, so the language is purely a display setting.

`leica-tag-folder.ps1` also accepts `-Lang pt|en|ja` on the command line, which
skips the question.

### 3. Check a single photo

Double-click **`leica-info.bat`**, drag a `.jpg` into the window, press Enter:

```
   Arquivo: IMG_20260810_003404.jpg
   Filtro:  Sépia
   Modo:    Leica Vibrant
   Data:    10/08/2026 00:34:04
```

The same photo with `[2]` selected:

```
   ファイル:   IMG_20260810_003404.jpg
   フィルター: セピア
   モード:     Leica Vibrant
   日付:       2026/08/10 00:34:04
```

It keeps asking for the next photo until you type `sair` / `quit` / `終了`. You
can also drop photos straight onto the `.bat` icon in Explorer.

### 4. Tag a whole folder

Put **`leica-tag-folder.bat`** and **`leica-tag-folder.ps1`** together in a
folder of photos and double-click the `.bat`. (Or drag any folder onto it.)

It reads every photo in that folder — **subfolders are left alone** — and
writes labelled copies into a new `leica-tagged` subfolder:

```
IMG_20260810_003409 - Leica Vibrant - Escarlate.jpg
IMG_20260810_003425 - Leica Authentic - NAT.jpg
```

**Your originals are never touched.** The script copies each photo first, then
writes tags to the copy. Run it again and you get `leica-tagged-2`, `-3`, and
so on, so nothing is ever overwritten.

Photos marked read-only are copied but get no label, and in Windows PowerShell
5.1 neither do the ones after them. Clear the mark first.

The label also goes into the file's metadata, so it shows up even if you rename
the file later:

| Tag | Where you'll see it |
|---|---|
| `EXIF:ImageDescription`, `EXIF:UserComment` | most photo viewers |
| `XPTitle`, `XPComment` | Explorer's *Title* / *Comments* columns |
| `IPTC:Caption-Abstract` | IrfanView's caption |
| `XMP-dc:Title`, `XMP-dc:Description` | Photoshop, Lightroom, Bridge |

The copies are lossless — the compressed pixel data and the HDR gain map come
out byte-identical to the originals. Nothing is re-encoded.

The label is written in the language you picked, and so is the new file name.
The **mode** stays `Leica Vibrant` / `Leica Authentic` in all three — the camera
stores no text for it in any language (it is a bare `0`/`1`), and keeping the
Leica brand terms means the file names line up whichever language you use.

### Advanced options

```powershell
.\leica-tag-folder.ps1 -Folder "D:\photos" -Lang en -ModelPattern "17T Pro" -OutPrefix "leica-tagged"
```

A filter this project hasn't catalogued yet won't cause a failure — the tools
fall back to the raw name the camera wrote plus its numeric ID, and list it at
the end of the run so you can add it to the table.

---

## Reference — what the camera stores

> **Scope.** Everything below comes from one device (Xiaomi 17T Pro, build
> device `warhol`, MediaTek) on one firmware, verified against 60 controlled
> shots: 30 with a Portuguese UI (all 15 filters × both colour modes), then all
> 15 filters again with the UI switched to English and once more in Japanese.
> Other models and firmwares are unconfirmed.

### The colour mode → `ExifIFD 0x889f`

The Authentic / Vibrant toggle is stored in an undocumented ExifIFD tag as a
plain integer:

| `0x889f` | Leica colour mode |
|---|---|
| `0` | **Leica Vibrant** |
| `1` | **Leica Authentic** |

It is not in the JSON blob, and it is not written as text anywhere. Finding it
took a controlled test — see [How this was worked
out](#how-this-was-worked-out).

### The filter → `filterId`, inside a JSON blob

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
2. The camera firmware **replaces every non-ASCII character with a literal `?`**
   (byte `0x3F`), one `?` per character. The file genuinely contains `"S?pia"`,
   `"Mon??es"`, `"Vibra??es do ouro"`. This is not a decoding artefact on the
   reading side — it is in the stored bytes.

Defect 2 is survivable in Portuguese and invisible in English, but in Japanese
it destroys the value completely: `Cinematic` is stored as `"???????"` and
`Blue` as `"?"`. A byte scan of a Japanese-UI file finds **no** run of
Japanese text in any encoding anywhere in the file — not in UTF-8, not in
UTF-16, not in the APP3/APP4 blobs. The name is simply gone.

`filterId`, by contrast, was **byte-identical across all three UI languages**
for all 15 filters. It is the only stable key.

### Filter ID table

Leica filters occupy the `0x0A00xx` range; the low byte is the filter index.
`Positivo` / `Negativo` sit in a separate `0x00A04x` range and write **no**
`filterName` at all.

| `filterId` | hex | pt-BR | English | 日本語 |
|---|---|---|---|---|
| 66048 | `0x010200` | Original | Original | オリジナル |
| 41033 | `0x00A049` | Positivo | Positive † | ポジティブ |
| 41032 | `0x00A048` | Negativo | Negative † | ネガティブ |
| 655411 | `0x0A0033` | VIV | VIV | VIV |
| 655412 | `0x0A0034` | NAT | NAT | NAT |
| 655413 | `0x0A0035` | PB | BW | モノクロ |
| 655414 | `0x0A0036` | PB AC | BW HC | モノクロ HC |
| 655415 | `0x0A0037` | Sépia | Sepia | セピア |
| 655416 | `0x0A0038` | Azul | Blue | 青 |
| 655417 | `0x0A0039` | Cinematográfico | Cinematic | シネマティック |
| 655436 | `0x0A004C` | Vibrações do ouro | Gold vibes | ゴールドバイブス |
| 655583 | `0x0A00DF` | Escarlate | Scarlet | スカーレット |
| 655585 | `0x0A00E1` | Névoa azul | Teal mist | ティールミスト |
| 655429 | `0x0A0045` | Vívido | Vivid | ビビッド |
| 655447 | `0x0A0057` | Monções | Monsoon | モンスーン |

† `Positivo` / `Negativo` write no `filterName` in **any** language, so the
camera never labels them. The Japanese names were read off the camera UI
directly; the English pair still rests on the shooting order, though
`ポジティブ` / `ネガティブ` being straight transliterations of *positive* /
*negative* supports it.

The English column is what the camera itself wrote — English is pure ASCII, so
it survives the `?` mangling intact. The Japanese column could not be read back
the same way (see above); it was filled in from the camera UI and then checked
against the one thing the file does preserve, the **character count** of the
mangled string. All eleven checkable names match exactly:

| `filterId` | stored | chars | Japanese name |
|---|---|---|---|
| 66048 | `?????` | 5 | オリジナル (5) |
| 655413 | `????` | 4 | モノクロ (4) |
| 655414 | `???? HC` | 4 + ` HC` | モノクロ HC |
| 655415 | `???` | 3 | セピア (3) |
| 655416 | `?` | 1 | 青 (1) |
| 655417 | `???????` | 7 | シネマティック (7) |
| 655436 | `????????` | 8 | ゴールドバイブス (8) |
| 655583 | `??????` | 6 | スカーレット (6) |
| 655585 | `???????` | 7 | ティールミスト (7) |
| 655429 | `????` | 4 | ビビッド (4) |
| 655447 | `?????` | 5 | モンスーン (5) |

The IDs are **not contiguous** and not in UI order — `Vibrações do ouro`
(`0x4C`) sits between `Cinematográfico` (`0x39`) and `Escarlate` (`0xDF`) in
the carousel, and `Vívido` (`0x45`) / `Monções` (`0x57`) come last. The
carousel order is the same in all three languages.

### Filter **strength** is not recorded

The camera lets you dial a filter's intensity on a 0–100 slider. **That value
is not stored anywhere in the file.** Three shots of the same filter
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

### Ruled out

For completeness, these were checked and contain nothing useful:

- `customize` in `0x889e` — always `""`
- `IFD0 0x88a3` — always `{}`
- MakerNote (`0x0001`–`0x0010`) — constant across all 37 test shots
- `APP4 XIAOMI_CUSTOMIZE` — a plain mirror of the EXIF tags, nothing new
- `APP3 ALGO_COMMON` and `APP3 XMDBG_HAL…` — opaque binary/encrypted blobs
- A raw byte scan of all files found **no** occurrence of the strings
  `leica`, `authentic`, `vibrant`, `natural`, or `classic` anywhere

---

## How this was worked out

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

**Caveat.** `Positivo` (41033) and `Negativo` (41032) are the only entries
whose names rest on the reported shooting order rather than on the camera's own
string — those two write no `filterName`. Everything else is self-labelled by
the camera.

### The language test

The multi-language table came from a second controlled shoot: the phone's UI
was switched to English, all 15 filters were shot in carousel order, then the
UI was switched to Japanese and the 15 were shot again.

- Every `filterId` came back **identical** to the Portuguese run, in the same
  carousel order. The IDs are genuinely language-independent, as assumed.
- The English `filterName` values are clean ASCII and self-labelling, so the
  English column is read straight off the camera. `Névoa azul` turning out to
  be **`Teal mist`**, not "blue mist", is the kind of thing only the camera's
  own string will tell you.
- The Japanese `filterName` values arrive as pure `?` runs. A scan of a
  Japanese-UI file for any run of ≥3 consecutive Japanese characters — UTF-8
  and UTF-16LE, across the whole file, not just the EXIF — returned **nothing**.
  Only the character count survives, which is what the second table above
  checks the names against.
- `0x889f` stayed `0` throughout both runs (Leica Vibrant), confirming the mode
  is orthogonal to the UI language.

---

## Notes for developers

These cost real debugging time and are commented inline in the scripts.

**ExifTool + non-ASCII paths.** ExifTool reads `argv` as bytes in the ANSI code
page, so a path with Japanese characters (or accents) fails with the misleading
`Wildcards don't work in the directory specification`. The fix used
everywhere here: write the arguments to an **argfile encoded as UTF-8 without
BOM**, put `-charset filename=utf8` *inside* that argfile, and invoke
`exiftool -@ argfile`. In `.bat`, `chcp 65001` makes `echo` emit UTF-8, so the
path can be written to the argfile correctly.

**`cmd.exe` quirks hit while writing `leica-info.bat`:**

- ``for /f "usebackq" ... in (`"%EXE%" args`)`` captures **nothing** when the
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

**Non-ASCII text *inside* the scripts.** Adding Japanese to the tools means the
source files themselves now carry non-ASCII, and the two file types want
opposite things:

- **`.bat` must be UTF-8 *without* BOM.** A BOM lands in front of `@echo off`
  and breaks cmd. With `chcp 65001` at the top, cmd reads UTF-8 literals in the
  body correctly — `set "FILTRO=セピア"` and `set "FILTRO=Sépia"` both print
  right. (An earlier version of this project avoided accents in the `.bat` out
  of caution; that turned out to be unnecessary.)
- **`.ps1` must be UTF-8 *with* BOM.** Windows PowerShell 5.1 reads a BOM-less
  `.ps1` as ANSI, which turns `セピア` into mojibake. PowerShell 7 assumes UTF-8
  either way, but `leica-tag-folder.bat` falls back to `powershell` when `pwsh`
  is absent, so the BOM is not optional.

**Don't call a cmd variable `LANG`.** ExifTool is a Perl program and reads
`LANG` from the environment. `leica-info.bat` uses `IDI` for the chosen
language instead.

**ExifTool `-common_args`.** ExifTool **ignores** it inside an argfile (`-@`), so
a `-charset`/`-overwrite_original` after it does not reach the other `-execute`
blocks: IPTC got written as latin-1 and `.jpg_original` backups were left
behind. Repeat the options inside each block instead.

---

## Contributing

Most useful additions:

- **Other filter IDs** — shoot the filter, run `leica-info.bat`, note the
  `filterId` it reports as unmapped, then add it to the table and to all three
  language maps: `$FilterMaps` in the `.ps1`, `:MAPFILTRO_PT` / `_EN` / `_JA`
  in the `.bat`.
- **More UI languages** — a fourth language is now a matter of adding one entry
  to `$FilterMaps` / `$Texts` and one `:MAPFILTRO_xx` / `:TEXTOS_xx` block. The
  `filterId` values are already confirmed stable across pt-BR, English and
  Japanese, so no new EXIF work is needed — only the names off the phone.
- **The two unlabelled filters** — `Positivo` (41033) and `Negativo` (41032)
  write no `filterName` in any language. The Japanese names came from the
  camera UI; the English pair is still the weakest row in the table, and a
  screenshot of the carousel in English would settle it.
- **Other Xiaomi Leica models** — does `0x889f` mean the same thing on a 14/15
  Ultra? Are the `0x0A00xx` filter IDs shared?

---

## License

MIT — see [LICENSE](LICENSE).
