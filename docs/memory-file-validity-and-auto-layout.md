# Raw VoyagerSave memory validity and automatic layout (0.7.6)

## Findings, not a claimed checksum tag

A raw `.16c` / raw `.15c` CM file is 2,048 bytes copied from SRAM `0x20000018..0x20000817`; it is not a firmware file. There is **no global content/layout checksum stored in this export**. Do not confuse three different mechanisms:

1. The wrapper's CM initialization routine compares a **constant 64-bit magic**, not a computed sum: file +7F0..+7F7 = `AF 54 39 FE D9 67 BC 12` (LE words FE3954AF / 12BC67D9). It covers **no data bytes**. The identical routine at ARM 8894..88FA is present in stock 0E0E, B7B7, E9E9 and EAEA. It loads the CPU pointer from global +14, compares two words at CPU+7E8 and returns on a match; otherwise (or on forced reset) it clears 7F8 bytes and writes those constants. Live CPU is normally SRAM20000020, so CPU+7E8 = SRAM20000808 = **file+7F0**, not file+7E8. Earlier September dump-map notes were off by eight and must not be followed here. A scratch diagnostic executes the actual comparator in all four bins: 68 checks, arbitrary full-pool mutations accepted, every individual magic-byte mutation rejected. Separate whole-calculator tests show storage-byte AND program-opcode mutations survive power-off/load/ON without updating any checksum.
2. E9E9/EAEA **internal per-mode slots** really do have a checksum and generation, but their 16-byte headers are **not exported**. Slot0 header SRAM3010..301F, data3020..381F; slot1 header3820..382F, data3830..402F. Header: `VMS1` (31534D56), generation/mode/length word, checksum, complement. Seed `s=6E16C152 XOR headerWord`; for every LE32 word w with r bytes remaining before that word, `s=((ROL32(s,1)+w) mod 2^32) XOR r`, r=800,7FC,...,4. All 800 data bytes are covered. Generation1 in E9E9, generation2 only for EAEA's 16C, generation1 for 15.2. This does disambiguate internal slots, **but none of it is in the 2 KB raw file**. See firmware `SPEC-PER-MODE-MEMORY-SLOTS.md` and the MIT builders.
3. The CE self-test XXXXh checksum identifies **flash firmware**, not RAM. It is the additive sum of the 1C000 firmware bytes excluding byte1BFEF, modulo256, displayed twice. It is not a field of a `.16c`/`.15c` memory file. ROM floor constants are likewise not serialized layout tags.

Some historical hardware `.15c` captures have `...BC 00` rather than `...BC 12` in the last magic byte; that is not treated as a layout or firmware identifier. Those files remain subject to the existing model-specific scratch-load checks. Non-2048 Manz `.15c` XML/text programs are not raw memory and must not be interpreted as CM.

## Verified map

| File offsets | Meaning |
|---|---|
| +000..007 | Common eight-byte prefix: LE word800 then word0 in the captured raw files; length-like/header words, NOT a checksum, firmware version or Nut PC |
| +008..06F | Nut CPU state: A/B/C/M/N, G/key pointer, return stack, control/status, TEF masks (old CPU-only offset tables require +8) |
| +04E bit7 | Extended RAM selected; converter refuses an active capture |
| +168..6E7 | Linear176 pool (floor4D, remap minus2D); E3E3 is +8 bytes later |
| +168..7D7 | 206 pool (floor2F, remap minus0F) |
| +6F0..7D7 | Stock29-slot / 203 usable-byte pool (floorE0) |
| +7D8..7DF | FD / I low56 |
| +7E0..7E7 | FE: program boundary low12 bits; I high bits must not be mistaken for a pointer |
| +7E8..7EF | FF: current program pointer low12 bits |
| +7F0..7F7 | Fixed magic |
| +7F8..7FF | Keyboard/debounce/tail |

FE/FF are logical addresses and are unchanged by the MIT176↔206 conversion. For p!=0, a=p&FF, pos=p>>8 (after masking to 12 bits); require floor<=a<=FC and 1<=pos<=7. Lines=(FC-a)*7+pos, max999 and max slots*7; FF must not exceed FE. FE=0 is the empty convention. The first program cell is at6E0 (176),6E8 (earlyE3E3),7D0 (stock/206).

## Automatic policy and its honest limits

- `vc_memory_analyze16` enumerates stock/176/E3E3/206 hypotheses using magic, pointer ranges and capacity, 56-bit cell padding, and zero reserved regions outside each pool. This is structural validity, **not proof of provenance**.
- Nonzero bytes in the first allocated program cell provide the strongest practical program-placement evidence. The app calls this **inferred from program placement**, never a firmware checksum. In particular, opcode00 is legal LBL0: an all-LBL0 program is possible, so this preference is not an infallible mathematical layout tag. Likewise, historical B3B3 aliasing cannot be reconstructed or certified from raw pool placement; the known B3B3 target remains blocked for inspection/interactive import.
- If competing source interpretations convert to **exactly identical bytes**, that common conversion is safe and used automatically. This handles a sparse stock/206 program when importing into176 without pretending to know which one saved it.
- If interpretations remain unresolved, select the current physical firmware layout and keep the bytes unchanged, with a small non-modal status note. Empty images and legal zero-opcode collision fixtures test this path. Sparse stock and206 can be byte-for-byte identical, so no algorithm can always identify their origin from this file alone. No dialog or fake checksum claim can change that fact.
- A safe generalized converter moves low data and whole program cells for stock/176/E3E3/206. It preserves CPU/header, FD/FE/FF/I, magic and keyboard bytes, refuses active/malformed captures or data/program that would be lost, and never rewrites the source file. Every executed corpus conversion is reverse-converted and checked byte-for-byte.
- The initial memory-map modal is removed. The ordinary destructive replacement confirmation with Save Backup First remains. Each confirmed import retains the prior emulator CM and notes for **Undo Load**, offered in the non-modal status line. USB device layout is never inferred from the emulator; unknown connected layout still blocks a write. No USB write was performed for this work.

The scratch model-load validator remains necessary: the Nut ROM can reject incompatible model state or clear it. Merely starting successfully is not proof of layout compatibility.
