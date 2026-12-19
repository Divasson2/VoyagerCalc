# Can the HP-15C CE / HP-16C CE be a keypad for the computer? (read-only analysis)

Date: 2026-10-10 (Europe/Madrid). Written by Cody for Jose.
Nothing was changed, built, flashed or sent, and the Mac was not touched. The `.p12` files
were not opened. Sources: firmware images `Voyager16-ext-stopwatch-8989.bin`,
`Voyager16-ext-path-c-trim4-show-B7B7.bin`, `hp15c-…-trim4-show-C8C8.bin`
(disassembled with Capstone), our notes, and `VoyagerInterface/HIDManager.swift`. I also ran
two short **simulator** runs (whole-calculator model, on the box) to check the HID mode
behaviour. **No hardware tests were done.**

Addresses are flash addresses. HP-16C 8989 and B7B7 have **the same addresses** for all USB
code. The HP-15C C8C8 equivalents are given in brackets.

---

## Short answer

* **Not with today's firmware.** In f-ENTER-ON mode the calculator **never sends anything on
  its own**. It only answers the host's `0xFE` (memory) and `'Q'` (display) commands, and
  **no command returns the last key**.
* In that mode the calculator **keeps working as a calculator**. The keyboard scan, key
  queue and Nut ROM all run, and USB is serviced in between. So a "keypad" needs **a small
  firmware addition**.
* **Easiest:** Option 1. Add one new HID command (or a key report) to the firmware, about
  100–200 bytes of code, plus a small Mac helper app that turns calculator keys into Mac
  keystrokes.
* **Nicest for the user but much more work and risk:** Option 2. The firmware becomes a
  standard USB keyboard. The USB stack is **Atmel ASF `udi_hid_generic` only**; there is
  **no keyboard class in the binary**.
* One thing works **today with no firmware change**: a helper that reads the **display**
  (`'Q'`) and types the shown number into the Mac. That is a "send result to computer"
  feature, not a keypad.

---

## 1. What the calculator does in f-ENTER-ON (USB/HID) mode

### It stays the normal calculator main loop, not a separate USB loop

The main loop is `0x917C` [15C `0x1A194`]. In order:

1. `0x91BA` `bl 0x9374` checks whether the key queue is empty. If not, it peeks the key
   (`0x9390`), handles the contrast keys `0x28`/`0x29`, and otherwise dispatches the key to
   the Nut ROM: `0x91B4 bl 0x8A72` → clock up → `bl 0x72E4` (Nut run) → clock down.
2. When the queue is empty and the Nut is idle, it goes to `0x92C4`. **If the USB flag
   `[0x20000854]` is set**, it reloads the auto-off timer (`0x92C8 str r5,[r6]`, with
   `r6 = 0x20000828`, `r5 = 0x493E0` = 300,000 ms) and drains the USB receive queue byte by
   byte into the command handler: `0x92EA bl 0x893A` [15C `0x1A302 bl 0x16934`].
3. If the USB flag is clear, it waits and sleeps (`0x92F6 bl 0x8AF8`, WFI).
4. If the Nut has switched itself off (`0x8A96` reads Nut state byte `+0x42`), it goes to
   `0x920C`. That turns **USB off** (`bl 0x8CBC` with r0=0 → `0x9DB6` → `0xCAA2` USBC
   detach), sleeps (`0x8F24`), and on wake checks the ON chords. Chord matrix
   `0x00000000_C2000000` (f + ENTER + ON) → `0x924A bl 0x8CBC(1)` turns USB on. Matrix
   `0x1_42000000` → `0xBED0` (g + ENTER + ON, service menu).

The **keyboard scan runs as normal**: the 10 ms timer interrupt `0xA3BE` → scan `0xA4FC` →
enqueue `0x93CA` (from `KEYBOARD-DEBOUNCE.md`), and nothing in the USB path turns it off.

**Simulator check** (HP-16C 8989, whole-calculator model):
* After f + ENTER + ON, `[0x20000854]` = 1 (USB on).
* Pressing 1 2 3 on the simulated keyboard changed the display (`Pr Error` → `      23 h`),
  and the USB flag stayed 1.
* For 3 simulated minutes the USB flag stayed set and the CPU did **not sleep** (30 WFI
  sleeps per minute, against about 6,000 per minute in normal mode).

### The calculator only answers. It never sends on its own

* The only routine that sends IN reports is `0x985C` → `0xC226`
  (ASF `udi_hid_generic_send_report_in`): `udd_ep_run(0x81, …, 64 bytes)`.
* Its only caller is `0x88FC` (sends a buffer in `[len ≤ 63][data]` chunks, busy-waiting
  while the endpoint is busy).
* `0x88FC` is called from **only two places**:
  * `0x899E`, the `'Q'`/`'q'` display reply (35 bytes: `[cmd, 0x20, 0x00, LCDCA DRL3/DRH3 …
    DRL0/DRH0]`);
  * `0x89B4`, the `0xFE` memory dump (2,048 bytes from `0x20000018`).
* So a pressed key produces **no USB traffic**.

### The host cannot poll for keys

The command handler `0x893A` [15C `0x16934`]:

| Byte from host | Action |
|---|---|
| `0x00`–`0x27` | inject a key (`bl 0x93CA` enqueue, then `bl 0x72E4` run Nut) |
| `0x51` / `0x71` (`Q`/`q`) | reply with the 32 raw LCD segment bytes |
| `0xFE` | reply with the 2,048-byte memory |
| `0x43` (`C`) | write one 32-byte memory block |
| `0xFF` | 16C: nothing. 15C: 1-byte reply `0x0F`/`0x10` (model ID) |
| anything else | ignored |

* **None of these returns the key state or the last key.**
* The key state lives at `0x20000D78`: the 64-bit matrix, the queue at `+0x0B`, and the last
  key at `+0x1C` = `0x20000D94`. That is **outside** the 2 KB window `0x20000018–0x20000817`,
  so even the `0xFE` dump does not expose it.
* The host could poll `'Q'` and watch the **display** change, but that tells you what the
  calculator shows, not which key was pressed.

### Two more things found

* **Feature report (4 bytes, SET_REPORT):** handler `0xC28C` → `0x9840`. If the bytes are
  `AA 55 AA 55`, it calls `0x9DB6` (USB detach), so the host can disconnect the calculator.
  The USB flag is not cleared there.
* **GET_REPORT for Input is not handled:** ASF `setup_report` at `0xC200` accepts only
  feature reports with `wValue = 0x0300` and `wLength = 4`, so it would stall.
  * Answers to `0xFE`/`'Q'` really arrive on the **interrupt IN endpoint 0x81**.
  * VoyagerInterface reads with `IOHIDDeviceGetReport(kIOHIDReportTypeInput)` in a polling
    loop. If that works on Jose's Mac, macOS must be handing back the interrupt data, but I
    could not prove that from the code.
  * For any new app the safe way is `IOHIDDeviceRegisterInputReportCallback` (event-driven
    interrupt IN), keeping the device open.

## 2. USB descriptors (identical in 8989, B7B7 and C8C8)

The descriptors live in the compressed `.data` blob (they look scrambled in the `.bin` because
of the compression, for example `fd 00 1b` = three zero bytes). I read them **from RAM after
the simulated start-up**:

* device descriptor at `0x20000B58`
* configuration descriptor at `0x20000B6C`
* report descriptor at `0x20000B20`
* strings at `0x20000A78`
* class callbacks `udi_api` = {`0xC1B5`, `0xC1E9`, `0xC1ED`, `0xC1FD`}
  (15C: {`0x1D24D`, `0x1D281`, `0x1D285`, `0x1D295`})

**Device descriptor** `12 01 00 02 00 00 00 08 f0 03 41 13 00 01 01 02 03 01`

| Field | Value |
|---|---|
| bcdUSB | 2.00 (runs at full speed) |
| Class / subclass / protocol | 0 / 0 / 0 (class defined per interface) |
| bMaxPacketSize0 | 8 |
| idVendor | `0x03F0` (HP) |
| idProduct | `0x1341` |
| bcdDevice | 1.00 |
| iManufacturer / iProduct / iSerial | 1 / 2 / 3 |
| Configurations | 1 |

**Configuration** `09 02 29 00 01 01 00 e0 32`: total 41 bytes, 1 interface,
bmAttributes `0xE0` (self-powered + remote wake-up), bMaxPower `0x32` = **100 mA**.

**Interface** `09 04 00 00 02 03 00 00 00`: interface 0, 2 endpoints, **class 3 (HID),
subclass 0 (no boot), protocol 0 (none)**.

**HID descriptor** `09 21 11 01 00 01 22 35 00`: HID 1.11, country 0, one report descriptor
of **53 bytes**.

**Endpoints**
* `07 05 81 03 40 00 14`: **EP1 IN, interrupt, 64 bytes, bInterval 20 ms**
* `07 05 02 03 40 00 14`: **EP2 OUT, interrupt, 64 bytes, 20 ms**

**Report descriptor (53 bytes)**
```
06 FF FF   Usage Page (Vendor-defined 0xFFFF)
09 01      Usage (1)
A1 01      Collection (Application)
09 02 09 03 15 00 26 FF 00 75 08 95 40 81 02   Input : 64 bytes (usages 2,3)
09 04 09 05 15 00 26 FF 00 75 08 95 40 91 02   Output: 64 bytes (usages 4,5)
09 06 09 07 15 00 26 FF 00 75 08 95 04 B1 02   Feature: 4 bytes (usages 6,7)
C0         End Collection
```
This is **fully vendor-defined** (no report IDs), not a keyboard. macOS will not treat it as
a keyboard.

**Strings**
* Language `0x0409`
* Manufacturer **"HP"**
* Product **"Voyager"** (stored as ASCII; ASF converts it to UTF-16 when the host asks)
* Serial is string 3, built at run time; I did not decode its contents.

**About "HP10bII+":** that text is **not in any of the three firmware images** (ASCII or
UTF-16). The calculator tells the computer it is "HP" / "Voyager". The "HP10bII+" name seen
in Windows Device Manager probably comes from Windows remembering this VID/PID
(`03F0:1341`) from the HP 10bII+, which used the same USB platform. This could be checked
on Windows, but it doesn't matter for macOS.

**USB stack:** this is **Atmel ASF** (UDC/UDD for the SAM4L USBC at `0x400A5000`) with
**`udi_hid_generic`**. The evidence:
* the `udi_api` layout (enable/disable/setup/getsetting);
* enable `0xC1B4` calls `udd_ep_run(2, …, 64)` and `UDI_HID_GENERIC_ENABLE_EXT` (`0x983A`);
* `udi_hid_setup` is at `0xD758`;
* `setup_report` (`0xC200`) and the feature callback match the ASF source;
* OUT-received `0xC29C` passes 64-byte reports to the parser `0x8CEE`.

**There is no keyboard class**: no `05 01 09 06` (Generic Desktop / Keyboard) descriptor,
no `05 07` key usage page, no boot interface, no ASF `udi_hid_kbd` code shape, and no
readable USB strings apart from "HP" / "Voyager".

## 3. Option 1: Mac helper app (calculator stays a vendor HID device)

### Today, no firmware change: "send the display to the Mac"

* **How:** the helper keeps the device open and sends `'Q'` (one OUT report whose first byte
  is `0x51`) every 50–100 ms. It decodes the 32 LCD bytes into text and, when you press a Mac
  hotkey (or when the calculator shows a new stable value), **types that number** into the
  front app.
* **What's needed:** a map from LCD segments to characters. Our `SEGMAP` is for the Nut
  display registers, so the LCDCA bit map still has to be worked out, which we can do in the
  simulator.
* **Latency:** one OUT plus one IN at 20 ms intervals, so about 20–45 ms per poll.
* **Limits:** it is not a keypad. You can't send +, ENTER and so on to the Mac. Also, while
  the calculator runs a long program, USB isn't serviced (the main loop only reaches
  `0x92C4` when the Nut is idle), so polls just wait.

### Real keypad: smallest firmware change

Add a small "host key" FIFO of about 16 bytes of RAM, filled when the USB flag
`[0x20000854]` is set. Two ways:

**(a) Polled.** Simplest and safest.
1. Hook the key enqueue `0x93CA` [15C `0x1A402`]. Today the stopwatch patch already
   branches there to `0x1E694`. When the USB flag is set, it also pushes the key code into
   the host FIFO.
2. Add a command byte in the unused range, for example `'K'` = `0x4B`, to `0x893A`. It
   replies through `0x88FC` with `[0x4B, n, k1 … kn]` and empties the FIFO.
3. **The host polls `'K'` every 20–30 ms**, giving a latency of about 20–50 ms plus the key
   debounce.

**(b) Pushed.** Lowest latency.
* In the main loop's USB branch (`0x92C4`), if the FIFO isn't empty, send one report
  `[len, 'K', codes…]` with `0x985C`. That routine returns "busy" instead of blocking, so it
  never stalls the loop.
* No host polling is needed: the key shows up at the host's next 20 ms poll of EP 0x81.
* **Never send from the timer interrupt.**

**Optional "keypad only" flag:** set by another command byte. Keys go **only** to the host
and are not executed by the Nut (you skip the `0x8A72` dispatch). Without it, each key also
works on the calculator, which can be nice because the display echoes what you type.

**Size:** about 100–200 bytes of Thumb code and about 20 bytes of RAM.
* **16C:** there are large zero areas in flash (for example 8989 `0x1163C`, the B7B7
  equivalent being partly used, and `0x1F0C8`, 2,872 bytes).
* **15C C8C8:** about 2.8 KB at `0x1F502`.
* These must be checked as genuinely unused before use (not reserved by the Nut ROM table or
  a flash data page).
* RAM is not a problem (stack top `0x200013E0`).

**Host side:**
* IOKit `IOHIDManager` matched on VID `0x03F0`, PID `0x1341`, **usage page 0xFFFF / usage 1**.
* Open once and use `IOHIDDeviceRegisterInputReportCallback` (not GetReport polling, and
  not closing and reopening per transfer as `HIDManager.swift` does).
* Map the key codes (10 × row + column, with f/g handled in the helper) to Mac keys and post
  them with `CGEventPost`.

## 4. Option 2: the calculator as a standard USB keyboard

What would have to change:

1. **Descriptors.** Either:
   * **Composite**: keep interface 0 (vendor, so VoyagerSave keeps working) and add
     interface 1. That means class 3, **subclass 1 (boot), protocol 1 (keyboard)**, a
     keyboard HID descriptor, and a new **EP3 IN interrupt, 8 bytes, 5–10 ms**. The config
     total goes from 41 to 66 bytes and `bNumInterfaces` from 1 to 2.
   * Or a **separate "keyboard mode"** (a different ON chord) that swaps in a keyboard-only
     descriptor set, maybe with its own PID.
   * The descriptors sit in the compressed `.data` blob, so we'd either re-encode the blob
     or put new descriptors in free flash and repoint the pointer table (`0x20000B94…`).
2. **Report descriptor.** The standard 63-byte boot keyboard: modifiers, a reserved byte,
   6 key slots, and 5 LED output bits.
3. **Class code.** About 0.5–1 KB: an ASF `udi_hid_kbd`-style `udi_api` (enable/disable,
   setup with GET_REPORT / SET_REPORT LEDs / SET_IDLE / GET and SET_PROTOCOL), an 8-byte
   send, and **a press report followed by a release report** for each key.
4. **Endpoint table.** The ASF build sizes its USBC endpoint table for 2 endpoints at
   compile time. Adding EP3 means patching every place that bound appears. This is the
   **riskiest part**. Keyboard-only mode avoids it by reusing EP1/EP2, but then the fixed
   64-byte sizes (`0xC260 movs r3,#0x40`, wMaxPacketSize) must become 8 in that mode only.
5. **Key map.** Use **keypad usages** so the keyboard layout (QWERTY/AZERTY/Spanish) doesn't
   matter:

| Calculator key | HID usage |
|---|---|
| 0–9 | KP0 `0x62`, KP1–KP9 `0x59`–`0x61` |
| `.` | KP. `0x63` |
| `+` | KP+ `0x57` |
| `−` | KP− `0x56` |
| `×` | KP* `0x55` |
| `÷` | KP/ `0x54` |
| ENTER | KP Enter `0x58` |
| ← (16C BSP / 15C g←) | Backspace `0x2A` |
| CHS | `-` (as minus) |
| others | Esc `0x29`, Tab `0x2B`, arrows `0x4F`–`0x52` (SST/BST) |

   * 16C hex A–F would be letters `0x04`–`0x09`, and those **do** depend on the layout
     (AZERTY turns "a" into "q").
   * f/g shifted keys can be used for extras (=, %, Esc, Tab, arrows).

6. **Room:** flash is fine on the 16C and tight but probably fine on the 15C (about 2.8 KB
   free). RAM is fine.
7. **Testing:** our simulator does **not** model the USBC peripheral, so every enumeration
   test would be on real hardware. A mistake can break enumeration, and with it VoyagerSave
   backups, until the firmware is reflashed through the bootloader. The bootloader itself is
   not affected.

**Effort:** 1–3 weeks plus hardware testing on all three images. Risk: medium to high.

## 5. Practical points

* **Power:**
  * In USB mode the CPU runs at **48 MHz** (`hp-ce-hid-f-enter-on-fix.md`) and the main loop
    **never sleeps** (simulator: 30 sleeps/min against about 6,000/min normally; the WFI
    `0x8AF8` is only on the non-USB branch).
  * My estimate: roughly **8–15 mA** continuous (SAM4L at 48 MHz plus the USB transceiver),
    against microamps in normal idle.
  * On two CR2032 cells that is on the order of a day of USB mode, not months. This is an
    estimate and needs measuring.
* **Auto-off:** normally 5 minutes (`0x20000828`, reload `0x493E0`). In USB mode the main
  loop **reloads it on every pass** (`0x92C8`), so **USB mode never times out**. It ends
  when you press ON (the Nut switches off → `0x920C` → USB off) or when the host sends the
  feature report `AA 55 AA 55` (detach). It does not survive power-off; f + ENTER + ON is
  needed again each time.
* **Bus power or battery:**
  * The descriptor says *self-powered*, with 100 mA maximum.
  * Whether the calculator can run from USB power without batteries depends on the circuit
    board, not the firmware. Our blog drafts say "use … USB power", but that is not proven
    here.
  * **Hardware test:** take the batteries out, plug in USB, f + ENTER + ON.
* **macOS permissions:**
  * Option 1 helper: reading a **vendor-defined** HID device needs **no Input Monitoring**
    permission (that is only for keyboard/mouse usages).
  * **Typing into other apps** with `CGEventPost` needs **Accessibility** permission. Users
    must allow it in System Settings → Privacy & Security → Accessibility.
  * That is fine for a notarised direct download. A sandboxed Mac App Store app cannot get
    this, so the helper would be direct download only.
* **Driver and entitlements:** no driver or kext is needed (macOS's built-in HID driver).
  * A notarised, hardened-runtime, **non-sandboxed** app needs **no entitlement** for
    IOHIDManager.
  * A sandboxed app needs `com.apple.security.device.usb`.
  * `disable-library-validation` and the DriverKit entitlement in the VoyagerInterface
    project are not needed.
* **Option 2 on macOS:** works with no app and no permissions. On first plug-in macOS may
  show the **Keyboard Setup Assistant** (asking to press the key next to left Shift). The
  user can just close it, or we can test whether a keypad-only keyboard skips it. The
  keyboard would also work on Windows, Linux and iPad.

## 6. Recommendation

| | Option 1 (helper + small firmware command) | Option 2 (USB keyboard) |
|---|---|---|
| User gets | Calculator keys type into the Mac; display echo; a Mac app needed; Accessibility permission | A plug-in keypad on any computer, no app |
| Firmware work | about 100–200 bytes, one new command or key report; low risk; most of it testable in our simulator (hook + FIFO) | New USB interface, descriptors and endpoint changes; untestable in our simulator; medium to high risk |
| Effort | Firmware 1–2 days; helper 3–5 days | 1–3 weeks plus repeated hardware tests |
| Keeps VoyagerSave | Yes, unchanged | Yes only if done as composite or a separate mode |

**Recommendation:**
1. Do **Option 1(a)**, the polled `'K'` command, on the HP-16C first, then the 15C.
2. Build it into the planned Mac Voyager app as a "Use calculator as keypad" switch.
3. The zero-firmware "send display value to Mac" feature can be built first as a quick demo.
4. Consider Option 2 later only if customers want a no-app keypad.

**Needs a hardware test (in order):**
1. Do `0xFE`/`'Q'` replies arrive reliably on macOS through an input-report callback, and
   what is the real round-trip time?
2. Does the real keyboard feel normal in USB mode (the simulator says it works)?
3. Current draw in USB mode on battery.
4. Whether the calculator runs from USB power alone.
5. For Option 1: key latency and missed or double keys at normal typing speed.
6. For Option 2: enumeration on macOS/Windows and the Keyboard Setup Assistant.

**Questions for Jose:**
* Should keys also act on the calculator (echo), or go only to the Mac?
* Hex keys on the 16C: keypad style or letters?
* Is direct download acceptable for the helper (it needs Accessibility, so no App Store)?
