# VoyagerCalc 0.6.4 — user feedback: analysis and plan

Written 2026-10-15 (Europe/Madrid). Read-only analysis: **no shipped code was changed.**
Feedback from the maintainer of `rejig` (Manz-format converter). Everything below was checked
against the source in `/workspace/MacVoyagerApp`, the box core (`core/build/vcore`) and the
public Manz / rejig sources. Where something is a hypothesis and not tested, it says so.

Scratch files only in `/tmp` (`/tmp/corex` = a patched copy of the core for one experiment,
`/tmp/fwt`, `/tmp/fwt2` = synthetic firmware variants, `/tmp/manz` = the public Manz simulator
download used as a format reference). **The HP firmware Jose supplied
(`/workspace/Firmware/hp12c-user/HP12C_SAM4_01-30-2015.bin`) was used locally only and has
not been copied into any repo, tarball or published folder.** Nothing in this document contains
its bytes (only addresses, sizes and checksums).

---------------------------------------------------------------------------------------------

## 0. Summary (read this first)

| # | Item | Verdict | Size | Release |
|---|------|---------|------|---------|
| 1 | Firmware D1D1 not recognised | **Root cause found and reproduced.** D1D1 is HP's stock 2015-01-30 HP-12C firmware. It passes our size and vector checks and is rejected only at the last step: the display-routine fingerprint (16 bytes, SHA-256) misses by two instructions. The error text is also unhelpful. A full-flash BOSSA dump (with bootloader) is rejected with a cryptic message. | Clear errors + full-dump handling: **S**. Actually *running* stock 12C firmware: **M–L, uncertain** | errors/dumps **0.6.5**; stock-12C run **later / optional** |
| 2 | `.15c` clash with Manz text | Real clash. Manz `.15c` = program text; ours = 2 KB binary. The Manz format is now fully known (from its own source, see §2). Export and import are both feasible. | **M** (export) + **M** (import) + **S** (rename, three apps) | **0.7** |
| 3a | Emblem shows all three models | Same three-panel logo is pasted on all three photo faces by `make_faces.py`. Art-only fix. | S | 0.6.5 |
| 3b | Registers & Program should grow the window | SwiftUI `.inspector` takes its width out of the calculator. Needs an AppKit window-resize hook. | S | 0.6.5 |
| 3c | Light-mode flyout contrast | Measured: the f/g legend colours are **2.2:1 / 2.5:1** on white, far under WCAG. A *darker grey background makes it worse* (1.5:1 / 1.8:1 at #D8D8D8). Fix is darker legend colours, not a darker panel. | S | 0.6.5 |
| 3d | Export name not prefilled | Name is rebuilt each time from the title or memory-file name; nothing remembers the last export. | XS | 0.6.5 |
| 3e | LCD comma shape | Our tail is a wedge that is *wider at the bottom*, touches the dot and is twice too long. Measured from Jose's photo, redraw spec in §3e. | XS | 0.6.5 |
| 3f | Preferences dialog | No `Settings` scene exists. PDF paper/fonts and Face move there. | S–M | 0.6.5 (or 0.7) |
| 3g | 15C green cast, 16C more, jump between them | Measured. **Not caused by our processing** (outside the LCD and badge, our faces are byte-identical to the rectified source photos). The casts are in the three source photos. Fix: per-photo neutralisation + common levels in `make_faces.py`. | S | 0.6.5 |

Recommended order: **0.6.5** = clear firmware errors + full-dump support + 3a, 3b, 3c, 3d, 3e, 3g,
(3f if time allows). **0.7** = file formats (item 2) incl. the rename. **Later** = running stock
HP firmware.

Three questions for Jose are at the end (§5).

---------------------------------------------------------------------------------------------

## 1. Firmware "not recognised"

### 1.1 How the app loads and validates firmware today

`core/src/machine.c`, `vc_load_firmware` (called from `CalculatorMachine.loadFirmware`; the app
side, `AppModel.firmwarePicked`, probes with a scratch calculator, shows the error text and only
then remembers the file via `FirmwareStore`; the app does no checking of its own):

1. **Size**: `0x1C000 ≤ len ≤ 0x3C000`. Anything else: *"file size is not that of an HP-15C CE /
   HP-16C CE firmware (about 112 KB)"*. (`FLASH_BASE` = 0x4000, `FLASH_SIZE` = 0x40000.)
2. **Vector table at file offset 0**: initial SP inside SRAM (0x20000000 + 64 KB) and reset
   vector inside `[0x4000, 0x4000+len)`. Otherwise *"the file does not start with an ARM vector
   table for address 0x4000"*. So the loader assumes the file **is the application image that
   goes to flash address 0x4000** (no bootloader).
3. **Fingerprints** (the only "model detection"):
   * `FP16`: three 16-byte SHA-256 windows at fixed addresses 0x8894 / 0x893A / 0x9BB8 → `runner_ok`.
   * `FP_PAINT`: 16-byte SHA-256 of the *first 16 bytes of the LCD paint routine*, searched over
     the whole image in 2-byte steps; it must hit **exactly once** → `paint` address.
   * Family: `runner_ok && paint == 0xBDA2` → 16C; `paint == 0x18D92` → our 12C multi build;
     `paint && !runner_ok && paint > 0x14000` → 15C (paint at 0x1CDBA in the C8C8 / 0A0A family).
     Otherwise *"firmware not recognised as an HP-12C, HP-15C or HP-16C CE firmware this core
     knows"*.
4. **Model inside the image** is read at run time from the Nut ROM word 5 (0x14F = 12C, 0x10F =
   15C, 0x0FF = 16C) of the ROM whose address the firmware keeps at SRAM `0x20000010`.
5. **Not checked at all**: the CE checksum (the byte at file offset 0x1BFEF; displayed by the
   calculator as `XYXY`), the file name, the extension, any header or signature. There is no
   bootloader awareness.

How the CE checksum works (VoyagerFlash `ce_checksum`, verified here): byte at 0x1BFEF =
(sum of all 114688 bytes − that byte) mod 256. `D1D1` therefore only says "the byte is 0xD1";
it does **not** identify a model: our own `Voyager16-fmem-ok.bin` is also D1D1 and loads as 16C.

### 1.2 What happens to the file Jose supplied (tested headless)

`HP12C_SAM4_01-30-2015.bin`: 114688 bytes (0x1C000), md5 `4ba46292cbdce022bd3fa8ecf121ba7b`.

| Check | Result |
|---|---|
| CE checksum | byte @0x1BFEF = 0xD1 and (sum − byte) mod 256 = 0xD1 → **it is D1D1**, i.e. the stock firmware dumped by the maintainer is the same content as this file |
| Size | exactly the image size → passes |
| Vector table | SP 0x200013C0, reset 0x000110EF, 42 of 47 vectors point into 0x4000–0x1FFFF → valid app image for 0x4000 → passes |
| Strings in the image | HP copyright/date strings (`…2009-06-01…`, `C 2008 hp`) |
| Nut ROM | exactly one ROM; word 5 = **0x14F → the HP-12C ROM**. No 12C+15C+16C selector at `0x20000010` (the core reads 0 there) |
| FP16 fingerprints | miss (so `runner_ok` = 0, as for all non-16C) |
| **FP_PAINT** | **0 hits → `paint` = 0 → family NONE → "firmware not recognised…"** |

The decisive finding: the stock 12C image **does contain the same paint routine as the 15C CE
family**, at **0xE1CA** (stock 15C CE 0A0A: 0x1CDBA). The first 16 bytes differ in exactly two
halfwords:

```
0A0A  38b5 0446 0025 615d 2846 fff7 c2fd 6d1c ...   (ldrb r1,[r4,r5])  ldr r0,[pc,#..] = 0x488d
12C   38b5 0446 0025 295d 2846 fff7 c2fd 6d1c ...   (ldrb r1,[r5,r4])  ldr r0,[pc,#..] = 0x4875
```

i.e. a register-allocation swap and a different PC-relative literal offset. The rest of the
routine matches (the longest common runs are > 30 bytes). So the failure is **brittle exact
fingerprinting**, not a wrong size, offset or file damage. Our own scratch test (below) confirms
the routine is the right hook.

### 1.3 Other inputs tried (synthetic, built from the stock file and from C8C8)

| Input | Size | Result today |
|---|---|---|
| exact image | 114688 | stock 12C: *not recognised* (above). Our own C8C8/0A0A etc.: accepted |
| image − 1 byte | 114687 | "file size is not that of …" |
| image + 0x4000 of 0xFF at the end | 131072 | size passes; stock 12C: *not recognised*; our own builds: accepted |
| **BOSSA full flash from 0x0: 16 KB bootloader (0xFF) + image** | 131072 | **"the file does not start with an ARM vector table for address 0x4000"** |
| same with a zero-filled bootloader | 131072 | same message |
| full dump + 0x20000 more padding (256 KB flash chip) | 262144 | "file size is not that of …" |

### 1.4 BOSSA behaviour (research)

* `bossac -r` with no size reads the **whole flash from offset 0** (SAM4L: 128 KB = 0x20000 bytes
  for the C2C part; BOSSA reports the chip's own flash size, so 256 KB parts give 0x40000).
* On the SAM4L the SAM-BA bootloader is **flash-resident in 0x0–0x3FFF**, so a default dump
  **includes the bootloader**; the app image starts at file offset 0x4000. Only
  `--offset=0x4000` plus a size of 0x1C000 produces the bare 114688-byte image.
* Our own tool (VoyagerFlash) refuses to touch below 0x4000 and demands exactly 114688 bytes.
* **Padding differs**: erased flash reads 0xFF, but some tools/boards give 0x00 for the unused
  part; our test used both.

### 1.5 Ranked causes (with evidence)

1. **Exact-fingerprint detection rejects any CE build whose paint routine differs by even one
   instruction — and the stock HP-12C 2015 firmware is exactly such a build.** *Proven*: Jose's
   file reproduces it, the 16-byte window differs by two halfwords (§1.2). **This is the cause
   for "D1D1 not recognised" if the dump was a bare 0x4000 image.** Same weakness proven earlier on
   another valid CE build (`B5B5`, `a6fd8511…`) which also has zero paint hits.
2. **The forum 12C file (EFEF, 2025-03-20) probably fails for the same reason** — *hypothesis,
   not tested: the file is not on the box.* The forum says it runs "the original HP12c firmware on
   the emulation layer already used on the HP15c CE": that is the stock-12C code lineage above,
   and it predates our `0x18D92` multi build, so its paint routine is not the one we fingerprint.
3. **A default BOSSA dump (0x20000 bytes from 0x0)** fails earlier with the vector-table message,
   which says nothing about the bootloader or the 0x4000 offset. Not the cause if he used
   `--offset=0x4000`, but a very likely trap for anyone using plain `bossac -r`.
4. Other causes ruled out: size (all our files and Jose's are 114688), checksum or file name
   (never checked), model/extension (never checked).

*One question settles which of 1 or 3 hit him: which of the three messages did he see?*
(size / "ARM vector table" / "not recognised as an HP-12C…").

### 1.6 Does our ATSAM4L core handle the stock 12C image? (experiment)

In a **scratch copy** (`/tmp/corex`) I forced the paint address to 0xE1CA and the family to
"15C". Result: the image **loads and boots**, `display: 0.00` appears (the 12C default) — so
the SAM4L core, the Nut engine and the paint hook run it. Key presses then had **no effect** in
my quick test; also the model is not detected (no `0x20000010` selector, the core falls back to
the forced family) and the 12C key mapping/ON-key handling is unverified for this image. So:
**loosening detection is easy; actually using stock 12C firmware needs more work** (ROM
selection without the 0x20000010 pointer, 12C key matrix, ON key, then testing). Also the stock
firmware has no VoyagerSave, so the 2 KB memory-file features would not apply to it.

### 1.7 Proposed fix

**A. Structure first (0.6.5, S):**
* Accept a file of **0x20000 bytes (or any size ≥ 0x20000 up to 0x40000)** whose bytes at 0x4000
  form a valid vector table: strip the first 0x4000 bytes, say so ("This is a full flash dump
  including the bootloader; using the application part 0x4000–0x1FFFF").
* Accept trailing 0xFF/0x00 padding after a valid 0x1C000 image (already works for size).
* Compute and show the CE checksum (`D1D1`) in every message.

**B. Recognise by structure, not by one hash (0.6.5, S–M):**
* Find the paint routine by **content-tolerant matching**: anchor on the opcode skeleton and mask
  register fields, BL targets and PC-relative literal offsets (the two differing halfwords in
  §1.2 would then match), *or* by cross-reference: the routine that loads the LCDCA base
  `0x400B0000` from a literal (stock 12C literal at 0xD7C8, stock 15C at 0x1C3D8).
* Detect the model by the Nut ROM scan (`variant_at`: words 0x04E 0x270 0x238 0x2EE, word 5),
  not only by the paint address. That also gives "this image contains: 12C ROM".
* Keep the exact fingerprints as the *known-good* list (they say "tested"); treat the tolerant
  match as "recognised, untested" with a one-line warning.

**C. Messages (0.6.5, XS)** — say what was found and what is expected, e.g.:
* wrong size: "This file is 98,304 bytes. VoyagerCalc needs the HP firmware image for flash address
  0x4000: 114,688 bytes (112 KB). A full flash dump is 131,072 bytes and is also accepted."
* full dump not valid: "This looks like a full flash dump (131,072 bytes) but the data at 0x4000
  is not a firmware image. Expected a vector table there."
* stock HP firmware (checksum/ROM known): "This is HP's original HP-12C firmware (checksum D1D1,
  12C ROM). VoyagerCalc runs Voyager firmware; see <link>." (until stock 12C is supported, §1.6).
* unknown but structurally valid: "A valid CE firmware (checksum XXXX, contains: 12C ROM) but its
  display routine was not found, so it cannot be run here."

**D. Run stock 12C (later, M–L, optional):** needs the work listed in §1.6. Lower priority than the
rest; ask Jose (Q1) whether it is wanted. HP firmware must never be bundled — it stays
user-supplied, as for every firmware today.

**E. Tests (with A–C):** add the synthetic cases of §1.3 as unit tests (full dump 0xFF/0x00,
256 KB, short, padded); a skeleton-match test using two real paint windows (0A0A vs the stock 12C
window, kept as 16 hex bytes in the test, not the file).

**Needed from Jose/the maintainer for full verification:** the real 2025-03-20 EFEF 12C build and
the exact file/command used for the D1D1 backup.

---------------------------------------------------------------------------------------------

## 2. File format: `.15c` binary vs Manz text

### 2.1 Manz HP-15C Simulator `.15c` (read from its own source, v5.1.00, `HP-15C.tcl`)

I downloaded the public Source and Programs packages (100 sample programs) and read the
writer (`prgm_write_std`) and reader (`prgm_load`, `prgm_read`). This is the real grammar:

```
# ------------------------------------------------------------------------------   ← separator ("# " + 78 dashes)
# HEWLETT·PACKARD 15C Simulator program        ← header comments (any "#" line is ignored,
# Created with version 5.1.00                     except the documentation tags below)
# ------------------------------------------------------------------------------
#T:Delta Days                                  ← title
#D:Calculates the days between two given dates. ← description, one "#D:" line per line, HTML allowed;
#D:                                               "\n" inside a line is an escape for a newline
#L-1:Delta Days                                 ← label notes: #L<label>: text   (#L-1 = the program itself)
#L0:Julian Day Number for a given date
#R14:Date 2                                     ← storage-register notes: #R<n>:  (R.0–R.9 are numbered 10–19)
#F0:Input format: 0 = MM.DDYYYY, 1 = DD.MMYYYY ← flag notes: #F<n>:
# ------------------------------------------------------------------------------
                                               ← blank line
   000 {             }                         ← step 000 is always empty
   001 {    42 21 11 } f LBL A                 ← NNN { key codes } mnemonic
   002 {       44 ,4 } STO ,4                  ← "." key written as "," or "." (setting); older files "48"
   003 {       43 33 } g R⬆
   ...
# ------------------------------------------------------------------------------   ← trailer
```

* Step line = `%03d {%12s } %s`: key codes (HP-15C keyboard codes, row·10+column, 0 for column 10)
  right-aligned in width 3 each, then the mnemonic.
* **Reader rules** (`prgm_load`): trim; empty lines skipped; lines starting `#` are comments, except
  `#D:` and `#T/#F/#L/#R…:` which are the documentation; every other line must contain `{…}`; in
  the braces `,N`/`.N` is turned into `48 N`; the key sequence must be a valid sequence (checked
  against its key table); **the mnemonic after `}` is ignored**; step number is ignored (order
  counts); step 000 is inserted if missing. Limits: ≤ 1000 steps and ≤ the free program bytes of
  the configured memory (`(totregs − 5·flag8 − dataregs + 1)·7`). Anything else → "invalid command
  at line N".
* **Encoding**: written as **UTF-16 LE with BOM by default** (preference "Encode programs in
  UTF-16 (LE)" can be switched off → UTF-8). Reader accepts a UTF-16 LE BOM, a UTF-8 BOM, or no
  BOM (system default, UTF-8 on macOS/Linux).
* Non-ASCII in mnemonics: `⬆ ⬇ ↔ ×` and **Greek capital chi `Χ` in `LSTΧ`**; only matters for
  display since the mnemonic is ignored.
* **The `.15c` file holds the program and its documentation only.** Register contents, flags, stack,
  modes and matrices are not in it (the simulator keeps them in its own `HP-15C.mme` memory file).
  The simulator can also exchange *VoyagerSave memory dumps* with a 15C CE (Devices menu); the
  file name/extension it uses for those is **not verified** (see Q2).
* Other tools: **rejig** writes the same grammar with its own header (`# HP-15C program generated
  by rejig --to hp15c (vX)`, `# Character encoding: UTF-8`, `# Byte count: N`), reads Manz files
  as-is, and treats a *non-indented* `#` line as header (ignored) but an **indented** `#` line inside
  the program as a `REM` step. JRPN writes/reads the same format (UTF-8). RLM-15CX also uses
  `.15c` but as JSON.

### 2.2 What we do today

* "Save Memory File…" writes the **2048-byte VoyagerSave image** (`MemoryFile`) with the model's
  extension (`.12c/.15c/.16c`, `VoyagerCalculator.fileExtension`); UTTypes
  `com.josegonzalezdivasson.voyagercalc.memory12c/15c/16c` are **declared in both Info.plists
  for those extensions**, so on a Mac with both apps Finder will offer ours for Manz files.
  Open requires exactly 2048 bytes: a Manz text file gives "not a calculator memory file (it
  must be exactly 2048 bytes)".
* Backups: `~/Documents/VoyagerCalc Backups/HP-<model> calculator <date>.<ext>` (same extensions,
  `.bin` if the variant is unknown).
* "Export Listing as Text…" (`ProgramDocModel.exportText` → `ProgramDocument.plainText()`) writes a
  **report**, not Manz: title, model, firmware, steps, date, LABELS / REGISTERS AND FLAGS /
  MEMORY CONFIGURATION / MATRICES AND COMPLEX tables, then a `LISTING` table
  (Step | Display | Keys | Comment). Not importable by any other tool.
* Notes sidecar `<file>.voyagerdoc` (JSON: title, author, description, labels, registers, flags,
  step comments).
* **Other apps**: VoyagerInterface-Linux (`voyagerinterface.py`): extension map
  `{.12c,.15c,.16c}`, dialogs filter `*.bin *.12c *.15c *.16c`, and **`flag8_for_write` /
  `guess_model_from_name` / `warnings_for` use the extension** (so a rename must be mirrored there).
  The Mac VoyagerInterface (`voyager-src/VoyagerInterface/ContentView.swift`) proposes
  `memory.15c` as the default name for every model and opens `.data` (anything).

### 2.3 The gap

| Wanted | Today | Gap |
|---|---|---|
| binary with its own extension | `.12c/.15c/.16c` | rename + keep reading the old names |
| "Export File as Text…" = Manz format, `.15c`, our extras as comments | report text, `.txt` | new exporter |
| import the Manz text | none (Open requires 2048 bytes) | new importer |
| old binaries still open | n/a | sniff by content |

### 2.4 Design

**Extension.** Proposal: **`.12cmem`, `.15cmem`, `.16cmem`** (model stays in the name — the Linux
tool and our "saved from a 15C, now running 16C" note depend on that; Jose suggested `.15cmem`).
Same names in VoyagerCalc (UTTypes + both Info.plists), Mac VoyagerInterface (default name by
model, not always `.15c`) and VoyagerInterface-Linux (map + dialog filters + `flag8_for_write` +
`guess_model_from_name`, with new tests). Backups use the new names too.

**Reading (all three apps), by content — never by extension alone:**
1. size == 2048 and no text signature → binary memory image (any of the old or new names, `.bin`).
2. BOM `FF FE` / `FE FF` / `EF BB BF`, or ≥ 99 % printable text containing `{…}` step lines →
   Manz text → importer.
3. anything else → a specific message ("2,048 bytes expected for a calculator memory image; this
   file is N bytes and looks like text/binary").
Edge: a 2048-byte UTF-16 text file is impossible to confuse (BOM test comes first).

**Export "Export File as Text…" → Manz `.15c`** (HP-15C only; for 12C/16C keep the report text,
renamed "Export Listing as Text…", because no equivalent Manz format is verified for them —
rejig has 16C/11C readers and a 16C simulator format; ask later if wanted):
* Header and separator exactly like Manz (`# HEWLETT·PACKARD 15C Simulator program` /
  `# Created with …`; ours: `# Exported by VoyagerCalc 0.7.0`).
* `#T:` title, `#D:` description, `#L…:`, `#R…:`, `#F…:` from our `ProgramDocument`
  (titles, description, label/register/flag notes map 1:1; author goes into `#D:` or the extras).
* Step lines `%03d {%12s } mnemonic`, key codes from our program tables (already in the same
  key-code convention: `42,21,11` = f LBL A), the "." key as `48` (accepted by every Manz version
  and rejig; 4.6+ writes `,N`).
* **Extras as specially formatted comments** — safe because Manz ignores every `#` line that does
  not start with `#T:/#D:/#F…/#L…/#R…`. Use a **space after `#`** so none of those tags can match,
  and a keyed prefix, e.g.
  `# voyagercalc: format=1 model=15C variant=15.2 flags=0x.. mode=…` ,
  `# voyagercalc.reg R3=… ` (register values), `# voyagercalc.flag …`, `# voyagercalc.matrix A=…`,
  `# voyagercalc.step 012: comment text` (step comments).
  **Never indent these** (rejig turns indented `#` lines into REM program steps) and never put a
  `}` in a step line comment (Manz parses `{(.*)}` greedily).
* Encoding: UTF-8 (rejig, JRPN) with a Preferences switch for UTF-16 LE+BOM like the Manz default.
  Reading accepts all three. *Not verified:* whether the Manz simulator on macOS loads our UTF-8
  without BOM — the reader code says it falls back to the system encoding (UTF-8 on macOS), so it
  should; test with the real app (Q2).

**Import (Manz text → calculator):** two ways, recommend the first:
* **Key injection (recommended):** put the machine in PRGM mode, `f CLEAR PRGM`, press the key
  codes of each step. Robust across firmwares and memory configs, gives real "Error 4/10"
  behaviour, needs no memory-layout code. Needs a key-code → key-index map (we have the key tables)
  and a headless test in `vcore`. Pre-check against Manz limits and the machine's free bytes.
* Direct byte assembly: needs a complete key-sequence → program-byte assembler. Check done here:
  of **7,378 steps in the 100 Manz sample programs, 6,703 (91 %)** already match our one-byte op
  table exactly after normalising `,N`/`.N`; the rest are two-byte instructions (`OP15X`) and
  USER-mode forms (`… u`). Doable but more work and more risk.
* Import also: `#T/#D/#L/#R/#F` → `ProgramDocument` (sidecar), `# voyagercalc…` → registers/flags
  (offered, not forced). Default is to load the program into the running 15C and ask before
  replacing existing program memory.
* Accept 15C only (others: clear message).

**Work and effort:**
1. Extension rename + sniffing in Mac app, VoyagerInterface Mac, VoyagerInterface-Linux, plists,
   UTTypes, docs, tests — **S–M** (the Linux flag-8 logic must be re-tested; it was the 0.6.4 bug area).
2. Manz exporter (+ unit test that every sample line round-trips) — **M**.
3. Manz importer by key injection (+ vcore test, + test against all 100 sample programs) — **M**.
4. Preferences switch for encoding — XS (with 3f).
5. Remove the Finder association clash: our `.15c` UTType declaration must go in 0.7 (otherwise a
   renamed app still claims `.15c`); keep reading old files via the sniffing, not via the UTType.

---------------------------------------------------------------------------------------------

## 3. Further notes

### 3a. Emblem shows all three models (Photo mode) — S
`art/tools/make_faces.py: replace_badge` covers the original HP badge (`badges.json`) with
`art/icon/AppIcon-square-1024.png`, the **three-panel 12C/15C/16C logo**, on every face
(`face_<m>.png`, bundled as `face_<m>_nolcd.png`). There is one face image per model and the
multi-firmware build switches face with the model, so the fix is art-only:
* **Option 1 (recommended):** a single-panel badge per face, in that model's colours (12C gold,
  15C/16C silver). `art/icon/make_icon_square.py` already has `badge1(t, g)` for exactly this.
* **Option 2:** keep the three panels and light only the active one (others dimmed): shows
  "which of three" but looks less like the real calculators.
Effort: parametrise `LOGO` per model, regenerate the three faces (venv in `/workspace/.venv-faces`),
check crops, re-bundle. No Swift change.

### 3b. Registers & Program should enlarge the window — S
`calculator.inspector(isPresented:)` with `.inspectorColumnWidth(min 260, ideal 320, max 520)`
(`VoyagerCalcApp.swift`, `CalculatorWithInspector`) lays the flyout inside the existing window, so
the calculator shrinks; `.windowResizability(.contentMinSize)` does not grow the frame.
Fix (macOS only): a small `NSViewRepresentable` that finds the `NSWindow`; when `showInspector`
turns on, grow the frame by the inspector's width (ideal 320, clamped to `visibleFrame`, keep the
top-left corner, shift left if it would leave the screen, never resize a full-screen/zoomed
window) and remember the added width; when it turns off, shrink by the same amount if the user
did not resize meanwhile. Not on iOS/iPad. Manual test matrix: normal, zoomed, full screen, near the
right screen edge, two displays.

### 3c. Light-mode flyout contrast — S
Measured WCAG contrast (relative luminance, sRGB):

| foreground | on white | #ECECEC | #D8D8D8 | pointer band #D3F1D3 |
|---|---|---|---|---|
| f gold `#E3A33B` (current) | **2.19** | 1.86 | 1.54 | 1.81 |
| g blue `#5AA9E6` (current) | **2.54** | 2.15 | 1.79 | 2.10 |
| f dark `#9A620A` (current "on band") | 5.09 | 4.31 | 3.57 | 4.19 |
| g dark `#1C639E` (current "on band") | 6.31 | 5.34 | 4.43 | 5.20 |
| proposed f `#7F4F00` | 6.95 | 5.88 | 4.88 | 5.72 |
| proposed g `#0A4F8C` | 8.37 | 7.08 | 5.87 | 6.89 |

The current legend colours (used outside the pointer band, `InspectorColors.f/g`) are **below the
3:1 minimum** and far from 4.5:1 on any light panel; **making the panel darker grey lowers the
contrast further** (mid-luminance gold/blue meet mid-grey). So the literal request ("darker grey")
needs one of:
* **A (recommended):** keep a light panel (#ECECEC–#F6F6F6, slightly greyer than now so it
  separates from the white window) and use the **dark legend set** (`#7F4F00`, `#0A4F8C`) in light
  mode everywhere (≥ 4.5:1 on all of them); dark mode keeps the bright set (`#E3A33B` 6.4:1 on
  #2C2C2E). Body text #1D1D1F is 11.8–16.8:1.
* **B:** a genuinely dark panel in light mode (#3A3A3C): the bright legends then give 5.2:1 / 4.5:1
  but all other text must be switched to light and it looks heavy next to a light window.
Add a small test that computes these ratios from the colour constants and fails below 4.5:1.

### 3d. Repeating "Export File as Text…" prefill — XS
`exportText` sets the name to `title + " listing"` each time; `exportFinished`/`exporterClosed`
reset `exportNameOverride`; `baseName` falls back to the memory file name, which is only set when
a file was opened (not after "Save Memory File…"), so the name is often the generic "Untitled
program listing". Fix: remember the last chosen file name per kind (memory, text, PDF, notes) in
`AppModel` after a successful export (from the returned URL), reuse it as the default next time,
and set `memoryFileName` after a successful Save Memory. Keep the extension logic (Manz `.15c`
from 0.7).

### 3e. LCD comma glyph — XS (spec from Jose's photo)
Photo: `docs/lcd-comma-reference.jpg` ("36,10"). Correction received: the round blob is just the
**decimal point**; the comma is that same dot plus a slanted tail. **Keep the dot as is; redraw
only the tail.** Measured on the photo (dot box = 32 × 31 px = 1.00 unit D):

* gap between dot and tail: about 0.08–0.10 D (a thin light line separates them); ours touches.
* tail top at y = 1.06 D (below the dot's top edge), **top width ≈ 0.75 D** (x from −0.10 to 0.66 D),
  i.e. slightly offset to the left of the dot's centre.
* the tail **narrows towards the bottom** and **slants down-left**: width 0.78 D at the top →
  0.50 D at y = 1.66 D → 0.19 D at the tip (y = 1.86 D); the left edge moves from −0.09 to −0.34 D,
  the right edge from 0.66 to 0.06 D (right edge slanted about twice as much).
* total tail length ≈ 0.80 D (ends 0.86 D below the dot's bottom); ours is 1.6 D long.
* Ours today (`LCDView.swift` lines 55–60) is a quadrilateral from the dot's bottom-right
  `(maxX, maxY)` to `(maxX−0.2D, +1.6D)`, `(minX−0.5D, +1.6D)`, `(minX, maxY)`: **wider at the
  bottom (1.3 D) than at the top (1.0 D)**, touching the dot, twice too long — the opposite of the
  real glyph, as Jose said.

New tail path (`D = dotSize`, origin = dot's top-left, y down; `dot` is the existing rect):
```
P0 (-0.10, 1.06)   P1 (0.66, 1.06)   P2 (0.12, 1.68)
P3 (-0.08, 1.86)   P4 (-0.30, 1.84)  P5 (-0.34, 1.66)   close
```
(`move(P0) line(P1) line(P2) line(P3) line(P4) line(P5) closeSubpath`, each point =
`dot.minX + x·D`, `dot.minY + y·D`.) A mock-up built from these numbers next to the photo crop
is in `docs/lcd-comma-tail-proposal.png` (left photo, right proposal; the tip can be rounded by
a hair after a look at 1×/2× in the app). Optional separate tweak: in the photo the dot is
about 0.19 of the digit height (ours ≈ 0.14, `dotSize = cellW·0.13`); not part of the ask. Add a
snapshot test of one comma cell.

### 3f. PDF settings → Preferences — S–M
There is no `Settings` scene today. File menu holds: *PDF Paper Size* (picker), *PDF Fonts*
(HP 15C fonts: use/forget), and *Calculator ▸ Face* (Photo/Drawn) and *Keyboard* (skin) in the
Calculator menu. Plan: a `Settings { PreferencesView() }` scene (⌘, comes free) with tabs
**General** (Face, Keyboard skin, Turbo default), **Documents** (PDF paper, PDF fonts, text-export
encoding UTF-8/UTF-16 from 0.7), and remove those items from the File menu (keep a "Preferences…"
entry). `AppModel` already stores `paper`, `faceStyle`, `skin` — move the views, not the model. iOS
has no Settings scene: reuse the view in a sheet from the corner menu. Effort S for the Mac,
+S for iOS.

### 3g. Colour: 15C green cast, 16C more, 15C↔16C jump — S
**Finding: our pipeline does not colour-correct anything.** `make_faces.py` only rectifies,
measures, patches the badge and cleans the LCD. I compared `faces/face_<m>_nolcd.png` with
`work/rect_<m>.png` outside the LCD and badge: **identical (max difference 0)**. So the cast is in
the three source photographs (three different cameras / white balances), and the "jump" is
photo-to-photo. (Swift applies no tint either; only `brightness(−0.12)` on pressed keys.)

Statistics with the LCD (±6 px) and the badge (±10 px) masked, all remaining opaque pixels:

| face | mean RGB (all) | bright neutral (plate) RGB | dark (L<60: body/keys) RGB | luma p1 / p50 / p99 |
|---|---|---|---|---|
| 12C | 90.1 / 87.8 / 82.4 | 232.6 / 230.0 / 222.2 | 30.8 / 31.7 / 31.4 | 7.9 / 58.5 / 244.9 |
| **15C** | 88.1 / **93.4** / 89.5 | 231.1 / **236.5** / 234.6 | 29.2 / **33.4** / 32.0 | 12.4 / 44.7 / 252.8 |
| **16C** | 81.7 / 84.7 / **90.6** | 182.4 / 187.1 / **196.9** | 36.4 / 39.5 / **44.4** | 0.1 / 57.0 / 203.9 |

Plate, left and right of the LCD: 15C (231, 237, 237) → G−R = **+5.9**; 16C (184, 189, 201) → G−R
+4.6 and **B−R +17** (cool); 12C is warm (R−B +11–38, partly the real gold plate). Reading:
* 15C: **green over red by ≈ 5–6 levels on plate and body** (a green/cyan cast); 16C: the same
  green lift **plus a strong blue cast** (blues ≈ +14 over red, black level lifted to 36–44).
* **White point**: 15C plate ≈ 235–253, 16C plate ≈ 190–204 (**≈ 20 % darker**); **black point** 15C p1 ≈ 12
  vs 16C ≈ 0 with a lifted, blue "black" body. That is the visible jump when switching.

Proposed correction (in `make_faces.py`, after `rectify`, **before** the LCD cleaning and badge,
applied to the whole photo, alpha untouched, LCD re-flattened and badge repainted afterwards so
they are not affected — that is the masking concern):
1. **Neutralise** per photo: per-channel gains so the bright-neutral set (L > 150, chroma < 25) has
   equal R=G=B: 15C ≈ (1.013, 0.990, 0.998); 16C ≈ (1.035, 1.009, 0.959); leave 12C (it has a
   genuine warm plate) or give it a mild, separately approved gain.
2. **Same black point, white point and gamma**: map each face's masked p1 → 8 and p99 → 250,
   then a gamma so the median luma equals the common target (take the 15C's 44.7 as reference, or the
   mean of the three). Because the real 16C CE plate is somewhat darker than the 15C's, offer the
   levels as a **partial** match (e.g. 16C plate to ≈ 225 instead of 250) if a full match looks
   unnaturally white — Jose's call from a before/after strip.
3. Keep the f (gold) and g (blue) keys: check them after the gains (shifts of ≤ 4 % — fine).
4. Output: before/after crops, a side-by-side strip 12C/15C/16C, a printed table of the same
   statistics after correction (G−R and B−R within ±1.5, p1/p99 equal within ±3) — add the
   statistic as a unit test so a new photo cannot reintroduce a cast.
Effort S (script + QA); regenerate three faces and re-bundle.

---------------------------------------------------------------------------------------------

## 4. Recommended order, versions

**0.6.5 — quick fixes (target: a few days of work in total)**
1. Firmware loader: full-dump support, specific messages, checksum shown, stock-HP detection
   message (§1.7 A, C, E) — fixes the most severe complaint with the least risk.
2. Tolerant paint/ROM detection (§1.7 B) — together with 1 if tests are green; otherwise 0.6.6.
3. 3e comma tail (XS), 3d prefilled export name (XS), 3c legend colours + test (S).
4. 3b window growth (S), 3a emblem (S, art), 3g colour correction (S, art).
5. 3f Preferences (S–M): include if time allows, else first item of 0.7 (the encoding switch
   needs it anyway).

**0.7 — file formats**
1. Binary rename `.12cmem/.15cmem/.16cmem` + content sniffing in all three apps; remove our
   `.15c` UTType (§2.4).
2. Manz export; 3. Manz import by key injection; 4. Preferences encoding switch.
Ship the rename and the exporter together (a renamed binary without the text export would
leave nothing writing `.15c`).

**Later / optional:** run stock HP-12C firmware (§1.6, §1.7 D).

---------------------------------------------------------------------------------------------

## 5. Questions for Jose (max 3)

1. **Firmware:** can the maintainer send (a) the 2025-03-20 EFEF 12C build from the forum and (b) the
   exact `bossac` command he used for the D1D1 backup — and which of the three messages did the app
   show? And do you want stock HP-12C firmware actually *running* in the app (M–L, uncertain), or
   only a clear "this is HP's original firmware, not supported" message in 0.6.5?
2. **Format names:** are `.12cmem / .15cmem / .16cmem` (model kept in the name) OK, and may I ship
   the rename together with the Manz export in 0.7? Can you test one exported UTF-8 file in the
   real Manz simulator (and tell me which extension its VoyagerSave dumps use), so I know whether
   UTF-16 must be the default?
3. **Light-mode flyout:** OK to keep a light grey panel and make the f/g legends darker
   (`#7F4F00` / `#0A4F8C`, ≥ 4.5:1), instead of a darker panel (which lowers contrast)? And for the
   16C photo: full white-point match to the 15C, or partial (real 16C plate is darker)?
