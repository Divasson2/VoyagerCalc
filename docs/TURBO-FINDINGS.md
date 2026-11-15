# Turbo and the 4 / 12 / 48 MHz clock (2026-10-19, measured on the box)

## What the code does
* Normal (Qt EngineWorker::tick, Mac CalculatorEngine): 10 ms of calculator time per 10 ms of wall time (QElapsedTimer /
  DispatchTime, catch-up capped). Platform-neutral code; measured 1.00x on Linux (tst_speed) and under wine (Windows build).
* Turbo: runs 10 ms slices back to back for 15 ms (Qt) / 20 ms (Mac), then checks keys and the display: calculator time runs
  as fast as the host can, busy or idle.
* The clock is the firmware's own setting (hidden menu g+ENTER+ON, key 5: 4 -> 12 -> 48 MHz; default 4). The core reads the
  firmware's CPU-clock variable (0x2000085C CE, 0x20000008 stock) every 10 ms tick and sets the slice length:
  ARM instructions per 10 ms = MHz x 7,500 (4 MHz 30,000; 12 MHz 90,000; 48 MHz 360,000). It is not a label: it changes how
  much the CPU does per unit of calculator time, exactly like the real calculator. Timers (10 ms tick, auto-off, stopwatch,
  blink) count calculator time and are not affected by the clock.

## Measured (15C CE C5C5, 300/3000-pass count-down loop, Xeon box one core)
| clock | normal (real time) | Turbo | Turbo gain |
|---|---|---|---|
| 4 MHz (default) | 40.5 s / 3000 passes (4.2 s / 300) | 1.4 s (0.15 s) | about 29x |
| 12 MHz | 12.7 s | 1.25 s | about 10x |
| 48 MHz | 2.3 s | 0.9 s | about 2.6x |
Turbo is host-bound (~90 M ARM instructions/s here), so with Turbo the clock setting hardly matters; without Turbo the
clock setting gives the real CE speed-up (17x from 4 to 48 MHz).

## Why users see "no effect", and a side effect
* Keystrokes finish in a few ms either way; Turbo only shows with running programs (and at 48 MHz the gain is small).
* Idle Turbo runs ~1,200x real time, so all calculator-time timers race: the auto power-off fires ~0.3 s (wall) after the
  last activity (measured: 270 ms = 4.8 min calculator time), the stopwatch firmware runs ~1,000x fast, a 150 ms click is
  minutes of calculator time.

## Recommendation
Keep it only as "fast programs": run fast only while the firmware is busy (slice did not end in WFI sleep, i.e. a program
is running) and in real time when it sleeps. That keeps auto-off, stopwatch and blinking correct and keeps the 10-30x gain
for programs at 4/12 MHz. Tooltip: "Runs programs as fast as this computer can. Typing is unchanged. The calculator's
own speed setting (4/12/48 MHz) still applies when Turbo is off." Otherwise remove it and point users to the 48 MHz menu.

## 0.7.1: Turbo removed; the "normal speed is ~30 % fast" finding (2026-10-20, not fixed)
Turbo is gone from the Qt apps (menu, badge, EngineWorker): the emulator always runs in calculator real time.

Jose's observation: at 4 MHz VoyagerCalc runs programs about 30 % faster than a real 15C CE. Cause, as far as the box can tell:
* The core sets the slice to `tick_insn = MHz/100 x 0.75` ARM instructions per 10 ms tick (4 MHz: 30,000). The 0.75
  instructions-per-clock figure is marked "(estimate)" in the Python reference (wholecalc.py) and was copied from it. It was
  never measured against hardware.
* Ruled out: the tick ISR (~567 instructions/tick, about 2 %). Flash wait states: FLASHCALW FWS reads 0 because the
  firmware's clock-switch routine is hooked and skipped. Real hardware at 4 MHz has 0 wait states anyway, but the hook
  means any wait-state cost is not modelled.
* Fitting the 4 MHz and 48 MHz timings gives about 9.4k instructions of fixed overhead per tick. A real-speed match at 4 MHz
  would need about 0.58 IPC, not 0.75. That is plausible for a Cortex-M4 running from flash with branches and loads.
* Not changed because changing the constant breaks instruction-for-instruction timing parity with the Python reference
  comparisons (tests/run_all.sh), and the real 12 / 48 MHz speeds are unmeasured, so one factor might not fit all clocks.
* Proposed calibration: time the same counted loop (e.g. 3000-pass DSE loop) with a stopwatch on a real 15C CE at 4, 12 and
  48 MHz. Then set a per-clock IPC (vc option, default the measured value) and update the Python reference to match.

## test10: real-speed calibration (2026-10-21)
The host pacing was already tied to wall-clock time: EngineWorker runs 10 ms of calculator time per 10 ms of wall time,
measured with QElapsedTimer and with no catch-up after a stall. So the firmware tick, auto-off, stopwatch and blinking
already followed the real clock (tst_speed: idle and busy both 1.00x). What ran fast was the work done in each tick,
the instruction budget. No pacing layer can fix that, because it is how fast the emulated CPU is.
* Fix, contained to the budget: new core call vc_set_clock_ipc() (VC_API_VERSION 6). The default stays VC_IPC_REFERENCE 0.75,
  so vcore and the Python comparisons are bit-for-bit unchanged. The apps (Emulator constructor) set VC_IPC_REAL = 0.577
  (0.75 / 1.3, from Jose's ~30 % observation at 4 MHz). The CPU core and instruction semantics are untouched.
* Measured: the 300-pass loop at 4 MHz takes 5.56 s (test9: 4.2 s), about 1.32x slower, and stays 1.00x real time.
* Open: the same factor is applied at 12 and 48 MHz (flash wait states at 48 MHz may make the real CE slower still). A
  stopwatch run on a real CE at 12 and 48 MHz would confirm it or give per-clock values.
