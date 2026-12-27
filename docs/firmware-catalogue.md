# Known firmware catalogue (0.7.6, extended in 0.7.7)

> **0.7.7 (13 Nov 2026): only two 16C memory layouts.** VoyagerCalc supports stock (29 slots) and extended 206 slots
> (EAEA, C9C9, ECEC) only. The intermediate extended builds B3B3, B4B4, B5B5, B7B7, E3E3, E8E8 and E9E9 are listed with
> layout `VC_MEM16_UNSUPPORTED`: keys, display and model switch work, but 16C memory files, USB 16C memory and the 16C
> inspector are refused. An unknown 16C firmware is detected as stock or 206 from its ROM; if that is not possible it is
> `VC_MEM16_UNDETERMINED` and the user chooses stock or 206 slots in Model ▸ 16C inspector layout. Nothing falls back to
> another layout. Text below that mentions 176 slots describes earlier releases.

The single authoritative data file is `core/src/firmware_catalog.def`. It is an MIT-licensed X-macro table compiled into the shared C core and consumed by Swift, so there is no second UI table or runtime-resource dependency. No firmware/ROM is included.

Each row holds the self-test CE byte (EA means ChE--EAEAh), display name, exact model/mode mask, 16C layout, explicit per-mode-memory-slot policy, service-menu number, canonical selector key for each mode, human-readable OFF / g+ENTER+ON / menu / selector sequence, notes and confirming local documentation filenames. Historical B3B3 is an unsafe aliased map, not the later linear176 map: inspection and UI host-memory loading are disabled; raw backups remain possible.

Recognition requires both the CE checksum and the exact scanned embedded mode set. The CE checksum is an additive identifier, **not** a cryptographic identity or a firmware authenticity check. Use only a trusted user-selected binary. Known entries determine the physical memory layout and mode-switch policy before heuristic detection. The inspector override never changes the firmware. Since 0.7.7 an explicit physical choice there (29 / 176 / 206 slots) is also the target when a 16C memory file is opened or read, and the source layout for a USB write; Automatic follows the firmware.

Unknown versions retain ROM-constant detection (including the 206 floor triplet) and a manual inspector-layout choice, and are labelled “Unknown firmware, layout detected as …”. Per-mode memory preservation is not promised for unknown versions. A successor with the same ROM layout is therefore usable without pretending its memory-slot policy or version is known. The current USB protocol has no version-query command, so connected-layout selection still comes from the physical calculator's self-test; an emulator profile must not be presumed to describe the USB device.

To extend: confirm the firmware version and all metadata in its documentation, add one FW row, add fixture/metadata tests, rebuild and run the complete suite. Do not guess undocumented successors or add unrelated unsupported calculators such as 10bII+. Public metadata APIs are in `voyager_core.h`; Swift value copies and identity text are in `VoyagerCalculator.swift`.

Tests cover catalogue integrity; real stock, historical 176, 3-ROM, Multi and Enhanced bins; known-profile precedence; checksum/model collisions; unknown-version 206 fallback and conservative retention; B3B3 protection; and inspector/About-facing identity. Existing Pi conversion and mode-switch retention tests remain in the full suite.

## 0.7.7 additions

- **C9C9** — HP-15C CE 3-ROM pool206 (15.0 / 15.2 / 16C), mask 14, 16C layout206, per-mode VMS1 slots, menu 4, keys B/C = 15.0, D/E = 15.2, CHS/7 = 16C (matrix 1 / 3 / 5, top-row positions 2/3, 4/5, 6/7). Boots into 15.0.
- **ECEC** — HP-12C Multi pool206 (12C / 15.2 / 16C), mask 13, 16C layout206, per-mode VMS1 slots, menu 4, keys i/PV = 12C, PMT/FV = 15.2, CHS/7 = 16C (matrix 1 / 3 / 5). Boots into 12C.
- **CCCC** — HP-15C CE triple 15.2 (15.1 / 15.2 / 15.3), mask 15.1+15.2+15.3, no 16C mode, per-image VMS1 slots, menu 4, keys e^x/10^x = 15.1, y^x/1/x = 15.2, CHS/7 = 15.3 (matrix 1 / 3 / 5). From off, 1+ON / 2+ON / 3+ON select the same images. Boots into 15.1. The flash still holds C9C9's leftover 15.0 / 15.2 / 16C ROM headers, so recognition uses the CE checksum plus that leftover ROM set; every image runs the 15.2 program, and the active image is the firmware slot at SRAM `0x20003004`.
- **CBCB** — the previous triple 15.2 build, recognised the same way. Same three images and picker keys; the 1/2/3+ON shortcuts arrived in CCCC.

Both CE codes and model sets were read from the binaries (C9C9 md5 a2e0f5d9…, ECEC md5 5571734a…) with the core's own checksum and ROM scan; mode names and keys from their guides.

ROM-constant fallback: inside the 3-ROM / Multi wrappers the 16C ROM's upper bank is stored elsewhere in flash, so the 0x1A1E / 0x1A47 floor constants cannot be read at `rb + 2*i` and pool206 builds used to fall back to 176. For a wrapper ROM (not the standalone 16C base) with the Path-C marker, the low-bank floor constant at 0x10D9 alone decides: 2F = layout206 (it is 4D on E3E3/E8E8 and E0 on stock in every wrapper checked). `core/tests/test_pool206_fw.c` checks this on real files with the catalogue match removed.

Note: a CE code is an additive checksum. A one-byte variant of E9E9 can produce EAEA's code (and C8C8 → C9C9) with the same model set; the catalogue cannot tell those apart.
