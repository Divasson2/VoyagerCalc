# Why HP's original 12C firmware shows 0.00 but ignores the keys

Date: 2026-10-15 (Madrid). Read-only investigation. **No shipped source was changed.**
All experiments were done in scratch copies under `/tmp/stock` and `/tmp/stock-fix` on the build box.
This document contains addresses, register names and analysis only. **It contains no HP firmware bytes**, and the
file `HP12C_SAM4_01-30-2015.bin` was read in place and never copied into the repo, a test, a tarball or a published folder.

Firmware analysed: `/workspace/Firmware/hp12c-user/HP12C_SAM4_01-30-2015.bin`, 114688 bytes, image at flash 0x4000
(our loader: family 98, "STOCK", checksum D1D1, contains the 12C ROM).

> **Status (2026-10-15): implemented in 0.6.6**, see docs/BUILD-0.6.6.md. The text below is the analysis as written before the change.

## 1. Summary (plain language)

The stock 12C runs fine in our emulator up to the idle loop: it boots, initialises the LCD and shows 0.00, and it scans
the keyboard correctly on every 10 ms tick. A key press is even put into its key queue. The problem is one step later.

After a key arrives, the firmware's main loop starts a battery-voltage measurement with the ADC (analog-to-digital converter)
and then **busy-waits until the ADC "end of conversion" interrupt handler clears a flag byte in RAM**. Our emulator
never delivers that interrupt for this firmware, so the main loop spins forever at one address (0xB5EE) and never
processes the key. The display keeps whatever it last drew (0.00).

Why the emulator does not deliver it: the emulator's ADC interrupt rule is not based on the hardware state. It is
based on a **hard-coded RAM address that only exists in the CE multi-firmware layout** (`0x20000855`, "an ADC
reading is pending"). The stock firmware keeps the same variable at `0x20000001`, so the emulator never sees the
condition and never fires the interrupt.

The fix is small. Deliver the ADC interrupt by the hardware rule: a conversion was started, the ADC interrupt is
enabled in the ADC's own interrupt-enable register, and IRQ 69 is enabled in the NVIC. In a scratch copy this makes the
stock 12C behave like a real HP-12C: `1 ENTER 2 +` shows `3.00`.

## 2. Method

* Scratch copy of `core/src` with a bus-log hook (every peripheral read/write with address, value and PC) and a
  per-instruction trace hook; STOCK refusal removed in the copy only.
* Headless run from reset (no GUI), 300 ms to several virtual minutes, with scripted key presses.
* Disassembly with capstone (Thumb, M-class) via small scripts (`/tmp/stock/armdis.py`, `xref.py`, `lits.py`).
* Tools `/tmp/stock/tools/st1.c … st13.c`: access summary, key/state timelines, PC traces, memory-write watches,
  hang-state dump, old-vs-hardware ADC rule comparison, full demo, SRAM layout, annunciators, key torture test.

## 3. What the firmware touches (boot to idle)

Summary of the peripheral access log (reads and writes by block; counts are for the first 300 ms):

| Block | What the firmware does | Does the emulator satisfy it? |
|---|---|---|
| Flash controller (HFLASHC 0x400A0000) | wait-state setup, FSR polled (6 reads) | yes (special case in the bus model) |
| PM (0x400E0000) | clock select, divider, unlock writes (0x400E0058 17x), status polls (0x400E0028) | yes, via the generic "ready after N reads" behaviour |
| SCIF (0x400E0800) | oscillator / PLL setup, ready bit polled (0x400E0848, 4 reads) | yes, same |
| BSCIF (0x400F0400) | 32 kHz RC osc setup; status 0x400F0414 polled 2520 times (about 40 reads per sleep) | yes, same |
| BPM (0x400F0000) | unlock + PMCON rewrite before every sleep (63 times in 300 ms) | accepted; value not interpreted |
| AST (0x400F0800) | periodic interrupt every 10 ms (PIR 0x0A, wake enable, IER 0x100); BUSY polled | yes: tick injected after every 10 ms slice |
| EIC (0x400F1000) | one external-interrupt line configured (the NMI / ON-key line), enabled | never raised (not needed, see 5) |
| GPIO (0x400E1000) | the 4 x 10 keyboard matrix: column drives and row reads (PVR 0x400E1060 / 0x1260 / 0x1460) | yes: PVR is modelled as the key matrix |
| LCDCA (0x40080000) | LCD controller enable, contrast, segment data writes; busy polled | yes |
| ADCIFE (0x40038000) | enable, config, one conversion per key event; interrupt enable (IER 0x30 = 1) | **no: the SEOC interrupt is never delivered** |
| WDT (0x400F0C00) | clear / config | accepted |
| NVIC | ISER1 bit 7 = IRQ 39 (AST), ISER2 bit 5 = IRQ 69 (ADCIFE), ICER1 bit 7 | tracked, but only partly used |
| SCB | VTOR = 0x4000; SCR = 0x04 (SLEEPDEEP) before each WFI | accepted |
| SysTick | never touched | n/a |
| USB | USBC IRQ 18 vector exists, but the IRQ is never enabled in this run | n/a |

The firmware enables exactly two interrupts: **IRQ 39 (AST periodic)** and **IRQ 69 (ADCIFE, end of conversion)**.
The first is delivered by our emulator, the second is not (for this image).

## 4. Execution flow and the exact stall

1. Reset, clocks, GPIO, LCD, AST (10 ms) and ADC initialised; display shows 0.00.
2. Main loop sleeps in WFI (wrapper at 0xC310: BPM unlock, PMCON rewrite, SCR = SLEEPDEEP, WFI, poll BSCIF status).
3. Every 10 ms the AST interrupt fires. Its handler scans the matrix, debounces, and pushes key codes into a key FIFO
   and a 64-bit pressed-key mask at 0x20000D58. This part works in the emulator. The log shows the matrix reads and
   the FIFO filling.
4. When the main loop wakes and sees a key, it sets the "ADC pending" byte `[0x20000001] = 1`, triggers an ADC
   conversion (CR.STRIG, CR bit 3) and then loops at 0xB5EE until `[0x20000001]` becomes 0.
5. On real hardware the conversion ends, SEOC fires IRQ 69, and the ADC handler (vector word 16+69, which branches
   to the handler) reads the last converted value (LCV, 0x2C), computes the battery reading, stores it at
   `[0x20000004]`, clears the SEOC flag (SCR 0x0C) and **clears `[0x20000001]`**.
6. In our emulator step 5 never happens, so step 4 spins forever. Everything else in the system is alive: the AST
   ticks keep coming (60 in 600 ms), the keys keep being scanned and queued; the CPU just never leaves the loop.

State dump at the stall: PC cycling in 0xB5EE..0xB5F2, `[0x20000000+1] = 1`, ADC enabled, conversion started, IER = 1,
NVIC ISER2 bit 5 set.

## 5. Why the emulator misses it, and how the CE firmware differs

The emulator is a simplified SoC with no real NVIC/exception model. It runs in 10 ms slices and, after each slice,
calls interrupt service routines directly:

* AST tick: if `ast_en` (set by the NVIC ISER1 bit 7 write).
* ADC: `if (rd8(c, 0x20000855) == 1 && c->adc_en)` in `vc_run_ms` (about line 656 of `core/src/machine.c`).

That second condition is the problem. It was written against the CE multi firmware, where the same "power and battery"
variable block is based at `0x20000854` and the "ADC pending" byte is `+1`, i.e. `0x20000855`.
I confirmed this by disassembling the CE (E3E3) ADC handler: it loads the block pointer `0x20000854` and runs
`ldr [LCV]; … str [r4+4]; movs r1,#0; strb r1,[r4,#1]`, which is the same code shape as the stock handler, whose block
pointer is `0x20000000`. So the two builds share the same source structure and the same peripheral usage; only the
RAM base of that block moved (the CE has about 2 KB more static data before it). Only about 15 % of 24-byte code windows
of the stock image appear unchanged in the CE image, so the two are separate builds and not a binary patch.

Same offsets, different base (struct "power block"):

| field | offset | CE multi | stock 12C | emulator use |
|---|---|---|---|---|
| ADC pending flag | +1 | 0x20000855 | 0x20000001 | gate for ADC interrupt (the bug) |
| battery reading | +4 | 0x20000858 | 0x20000004 | not used |
| CPU clock in Hz | +8 | 0x2000085C | 0x20000008 | tick length (4/12/48 MHz) |

Other CE-only addresses read by the shipped core (`0x20000010` active-model byte in `update_active_model`,
`0x20000014` Nut state pointer in `nut_ram`, `0x20000018` Continuous Memory image) have a different meaning in the
stock image, so the inspector and memory import/export cannot work for it without more analysis.

Key injection: the CE and the stock use the same method. Our core does not write key codes into firmware RAM. It drives
the GPIO input register (PVR) for the 4 x 10 matrix, and the firmware's own AST handler scans and queues the keys. So
**the keyboard path is already correct for stock**; confirmed because the key mask and FIFO fill in the stock log.
The boot-time peripheral register set of the CE and stock images is identical (127 distinct register entries each).

## 6. Sleep, WFI and wake sources

* The stock firmware does sleep: the main loop executes WFI in the wrapper at 0xC310..0xC33A with SLEEPDEEP set
  and a BPM PMCON rewrite before every sleep (63 sleeps in 300 ms).
* It relies on a wake interrupt, and the only one it needs is the **AST periodic interrupt (IRQ 39)**, which our emulator
  already delivers once per 10 ms slice. The ADC interrupt wakes it too, and that is the one missing.
* The EIC line 0 (NMI, the ON key wake from deep power-off) is configured but not needed here. In the emulator, "off"
  is just a continued sleep with ticks, and ON is detected by the normal key scan. Confirmed in the demo (ON/OFF cycle
  keeps memory; 5-minute auto-off and ON wake work).
* SysTick, RTC/other timers and wait-state interrupts are not used.
* One simplification to know: real "backup" power-off resets the CPU on wake; the emulator never resets. Fine for this
  firmware because the memory is kept in RAM.

## 7. Scratch fix and demonstration

Change in the scratch copy (`/tmp/stock-fix/src/machine.c`, diff is 21 lines against shipped, 2 hunks):

1. `vc_start`: drop the STOCK refusal (for the experiment only).
2. In `vc_run_ms`, replace the gate by the hardware rule:

```c
uint32_t adc_ier = 0, nvic2 = 0;
amap_get(&c->mm, ADC_BASE + 0x30, &adc_ier);   // ADCIFE IER
amap_get(&c->mm, 0xE000E108u, &nvic2);          // NVIC ISER2
if (c->adc_en && c->adc_conv && (adc_ier & 1) && (nvic2 & 0x20)) {   // enabled + started + SEOC irq + IRQ69
    /* deliver ADC ISR exactly as before */
}
```

Results with the fix (display read from the emulator LCD):

| keys | display |
|---|---|
| 1 ENTER 2 + | **3.00** |
| 6 ENTER 7 x | 42.00 |
| a TVM entry (n, i, PMT, FV) then PV; then `f 4` | PV = -613.91; after `f 4`: -613.9133 |
| ON/OFF then ON | display blank, then comes back with the value and memory kept |
| idle 5 minutes | auto-off (blank), ON wakes it |

Key torture test (`st13`): 3 passes over all 39 non-ON keys, 117 taps with hold times 200, 40 and 20 ms: with the
fix, after every tap the CPU is back in the WFI idle loop (117 of 117, no stuck, no faults); without the fix, 0 of 117.

Regression on the other firmware: shipped core vs the scratch core on 82 CE / other firmware files, running the same
key scripts: **82 identical, 0 different**. Besides that, the old rule and the new hardware rule fire the ADC interrupt
on exactly the same ticks on CE firmware (tick-for-tick comparison, `st9`).

## 8. What the real change would be

Core (C), about 10 to 15 lines in total:

1. `vc_run_ms`: the hardware ADC rule above (about 5 lines; works for stock and CE, so the 0x20000855 hack can go).
2. `vc_start`: allow `VC_FAMILY_STOCK`; set the model from the ROM it contains (stock 12C ROM -> model 12C;
   `c->model = family == STOCK ? 12C : ...`). The loader already recognises the ROM (info text "contains the 12C ROM").
3. Optional accuracy: read the CPU clock for the tick length from the per-family address (stock `0x20000008`,
   CE `0x2000085C`). Without it the stock runs at the default 30000 instructions per 10 ms. That is a slower virtual
   clock than the real 48 MHz during long computations, but all the key tests still work.
4. Loader error text: **the 0.6.5 message "the firmware never reports which calculator it is running" is wrong.**
   The true reason was the undelivered ADC interrupt; reword it, or remove the message once the stock runs.

App (Swift): handle `.stock` as a runnable 12C (display, keyboard and the Platinum-style layout are the same 12C
model); about a screenful of changes. Features that depend on CE-only RAM (inspector with registers and program
memory, Continuous Memory import/export, the model auto-detect byte) must be disabled or reworked for stock,
because the Nut state lives elsewhere in this image. That would be a separate analysis (locate the Nut CPU struct
via the key handler, around the ROM header at 0x480C).

## 9. What it implies for other HP-original firmware

* The 12C stock image fails for a general reason: **the emulator's interrupt delivery is keyed on addresses taken
  from the CE firmware instead of on peripheral state**. Any other original (10C, 11C, 15C, 16C, 12C Platinum
  stock images, if they use the same Cortex-M4 platform and HAL, which is likely since the 12C and the CE are the same
  generation of code) will have the same structure (ADC battery read after a key event) but different RAM bases,
  so each would stall in the same way. The hardware rule fixes all of them in one go.
* Same for the clock address and any other `0x2000....` read in `vc_run_ms`: treat each as "per-build", or better,
  derive them from peripheral writes (for example the PM/SCIF clock configuration) rather than from RAM.
* Each original still needs its own check for: the ROM id, which model it contains, and the LCD segment mapping
  (the 12C one works; the others may differ in annunciators).
* The firmware itself: it is a Nut-instruction interpreter (HP's calculator core) in an ARM wrapper with a key FIFO
  plus pressed-key mask, 5-minute auto-off, a BPM sleep wrapper and an ADC battery monitor. The CE multi firmware is
  built from the same source with the hardware abstraction unchanged, which is why a correct hardware-level model
  works for both and an address-level model works for only one.
* About the emulator: its simplified SoC (direct ISR calls after each slice, "ready after N reads" polling trick,
  no NVIC) is good enough for this firmware family when the rules follow the hardware. The remaining non-modelled
  things (EIC/NMI wake, real backup reset, USB, SysTick) are not needed by the stock 12C.

## 10. Artifacts (scratch only, not shipped, no HP bytes in them except as read from the original path at run time)

`/tmp/stock/src` (instrumented core copy), `/tmp/stock/tools/st1..st13.c`, `/tmp/stock/armdis.py`, `xref.py`, `lits.py`,
`/tmp/stock-fix` (core copy with the fix, 21-line diff), `/tmp/regress.sh` and `/tmp/regress.out`.
