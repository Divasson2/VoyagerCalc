# Patch: VoyagerCalc 0.7.5 — model switch for HP-16C Enhanced E9E9

**Date:** 2026-11-06 (Europe/Madrid)  
**Status:** built on the Mac; not published, not pushed.

## Root cause
Model menu sent Multi key **5** for 16C. E9E9 picker `16 15.2` wants **B/C (1/2)** = 16C, **D/E (3/4)** = 15.2. Key 5 returns to `1.L 2.C 3.H`.

## Fix
`isEnhanced16C152` (images 152+160 only) → keys 1 / 3. Multi/C8C8 unchanged (1/3/5).

## Deliverables
- Version **0.7.5** (CURRENT_PROJECT_VERSION 1)
- App: `/Users/josegonzalezdivasson/Developer/VoyagerCalc-release/0.7.5/xcode/VoyagerCalc.app`
- Also: `/Users/josegonzalezdivasson/Developer/VoyagerCalc/app/build/VoyagerCalc-0.7.5.app`
- Pre-patch backups: `/Users/josegonzalezdivasson/Developer/VoyagerCalc/app/build/backup-e9e9-pre-075/`
- Tests: 176 executed, 1 skipped, 0 failures (new: testModelMenuKeys, testE9E9BothDirectionsKeepPerModeMemory)
