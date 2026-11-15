# 0.6.0: HP-15C complex numbers, matrices and the memory pool (DONE 2026-10-12 00:18 CEST)

Source: /workspace/dist/VoyagerCalc-0.6.0-src.tar.gz (md5 59f5ff14b21032aab898e9c90a526411, no fonts).
Built as BUILD-0.5.5.md (one command at a time, DEVELOPER_DIR prefix); tests with TEST_RUNNER_VC_FONT_DIR.
Spec: docs/HP15C-POOL-COMPLEX-MATRICES.md, reference decoder docs/pool15c/pool15.py.

## What's new
- Core fixes (core/src/inspect.c): dim15() ends storage at matrix A (map byte 5, 0x11D), so matrix elements
  are no longer listed as R20, R21…; flag 8 comes from dump 0xC4 bit 0 (loaded/saved files show it).
- Core API: vc_inspect_pool15() (pool map, dims, RESULT, complex, SOLVE/∫ workspace, 15.2 cold-start gap,
  storage, DIM (i), program, free, g MEM text), vc_inspect_imag() (X, Y, Z, T, LAST X imaginary parts),
  vc_inspect_matrix() (row-major elements). 15.0/15.2 from vc_model_variant.
- core/tests/test_pool15.c: all 80 dumps in docs/pool15c/dumps against pool15.py (pool15_expected.txt,
  regenerate with tests/gen_pool15_expected.py): 1385 checks, 0 failed. test_inspect still 4188/0.
- Inspector (Mac + iOS): Complex tag; X/Y/Z/T/LAST X as "a + bi" in complex mode; matrix descriptors shown as
  "matrix A (2×2)"; Memory section (pool bar in pool order, g MEM caption, legend, hover = Nut addresses);
  Matrices section (A–E, size, regs and Nut range, RESULT badge, click to expand a value grid, Copy as TSV).
  Live, from the same 10 Hz snapshot.
- PDF/text: "Memory configuration" block (DIM (i), matrices, RESULT, complex, flags, g MEM, needs-at-least,
  pool bar + legend) and a "Matrices and complex" table (DIM A..E / DIM (i), MATRIX n with meaning, RESULT,
  STO/RCL MATRIX, USER STO/RCL A, STO/RCL g, RCL DIM, f I, Re≷Im, SF/CF/F? 8, SOLVE/∫ workspace).
  Analysis fixes: DIM (i), MATRIX n, I, Re≷Im recorded; flag 8 = complex mode, flag 9 = overflow;
  RCL DIM (i) no longer counts as a use of register (i).

## Result
- build/VoyagerCalc.app 0.6.0 (app-sandbox + device.usb), build/VoyagerCalc-0.6.0-nosandbox.app 0.6.0 (device.usb);
  ad-hoc signatures verify; both touched; no .ttf in the bundles.
- Mac tests: 79 executed, 0 failures (new: Pool15Tests ×6, MemoryDocTests ×3, SnapshotTests.testRenderInspectorComplexMatrices).
  Box swift test: 72, 0 failures. iOS simulator build succeeded. No fixes were needed on the Mac.
- Snapshots: screens/mac-real/mac-15c-inspector-complex-matrices.png (dark), -light.png,
  iphone-15c-portrait-complex-matrices.png; PDF: screens/mac-real/mac-memory-config-doc.pdf (+ page1 PNG).
- Renamed: VoyagerCalc.app (0.5.7) -> VoyagerCalc-0.5.7_old.app, VoyagerCalc-0.5.7-nosandbox.app ->
  VoyagerCalc-0.5.7-nosandbox_old.app. VoyagerCalc-0.5.6-nosandbox.app is running (pid 64841): left, not killed.

## Not done / open
- The matrix grid shows at most 6 columns in the sidebar (Copy as TSV gives all); hover addresses only on Mac.
- The FinancePac sample PDF was not regenerated; any 15C export now has the memory block.
- Open points of the spec stay open (S05/S06, return stack, SOLVE nested in ∫ assumed 28, E3E3 15.2 cold gap untested).
