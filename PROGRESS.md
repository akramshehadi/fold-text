# PROGRESS

Read this first after any restart. Continue from "Next", do not start over.

## Preflight (2026-12-25) — done

| Check | Result | Workaround |
|---|---|---|
| Xcode | 26.2 (17C52), Swift 6.2.3, macOS 26.7.2, Apple M2 Max, 32 GB | `xcrun` prints harmless "couldn't create cache file" warnings inside the command sandbox. Always pass `-derivedDataPath build/DerivedData`. |
| Tools | git, xcodegen, ffmpeg, sips, iconutil present. No swiftlint. | Not needed. |
| Web search | Works (WebSearch tool). | — |
| Disk | 603 GB free | — |
| Launch an app | `open` and direct binary launch are crippled inside the Bash sandbox (no WindowServer/XPC). | Launch with computer-use `open_application` by bundle id. First grant: start the binary once from Bash so it is "running", call `request_access` with its name, kill it, then `open_application`. |
| Screenshot | `screencapture` fails in sandbox ("could not create image from display"). | computer-use `app_screenshot` works per window. Also build an in-app debug snapshot/frame dumper for animation sequences. |
| UI control | computer-use `app_click` / `app_key` verified on a test app (click registered, counter went 0 -> 1). The classifier requires a fresh `app_screenshot` in an earlier response before clicks. | — |
| Process control | Sandbox hides processes from earlier commands; `pkill`/`kill` of apps I launched needs the unsandboxed retry. | Only ever kill apps this run launched. |

## Status
- [x] Preflight
- [ ] Phase 1: invent + uniqueness
- [ ] Phase 2: design
- [ ] Phase 3: build
- [ ] Phase 4: test/polish (5+ rounds)
- [ ] Deliver

## Next
Phase 1: write 30+ raw ideas in IDEAS.md, shortlist 6, search for prior art.

## Known issues
None yet.


## Phase 1: done (2026-12-25)
- IDEAS.md (40 ideas, shortlist of 6), UNIQUENESS.md (search evidence, prototype comparison).
- Prototypes in scratch/proto-fold and scratch/proto-synth, both launched and judged.
- Chosen idea: **Fold**. Window size is the level of detail of a text.
- Workarounds learned: swiftc needs `-module-cache-path build/mc`; NLEmbedding only loads outside the sandbox; launch apps by starting the binary unsandboxed in the background, then drive with computer-use app_* tools.

## Next
Phase 2: DESIGN.md brief, three rendered visual directions, pick one, icon.

## Phase 2: done (2026-12-25)
- Three directions rendered in design/mockups (A, B, C). Galley chosen and refined in light and dark (A2 files).
- DESIGN.md written. Icon drawn by design/icon/icon.swift into design/icon/out.

## Phase 3: in progress
- Done: FoldCore (split, rank, fold, import), 58 tests passing on my own run, project.yml and Fold.xcodeproj, icon in the asset catalog. Commit 8c78656.
- Running: a subagent is building the interface in Sources/Fold plus FoldLayout and its tests. It adds launch arguments --snapshot and --frames for headless checks.
- Next: review its diff, run the tests, launch the real app through computer-use, then Phase 4 rounds. Test documents are in testdata/.
- Build: CLANG_MODULE_CACHE_PATH=$PWD/build/mc xcodebuild -project Fold.xcodeproj -scheme Fold -derivedDataPath build/DerivedData build (unsandboxed).
- Interface landed in a798f90. Live walkthrough under way through computer-use app_* tools. Issues 3 to 7 fixed and retested live. 73 tests pass.
- Still to verify live: corner drag (needs the window on the current Space, so use --frames instead), copy and export, Open, Open Location, Open Recent, New Window, empty and error states, light mode, full screen, Settings, text size, drag and drop, restore on relaunch, idle CPU and memory.
- Known issues to fix: huge.txt ranking takes over 90 s, binary.txt error text is misleading, NSAllowsArbitraryLoads is broad, missing tests for WindowPlanner and friends.

## Update, Phase 4 round 1 (2026-12-25 evening)

Done and committed (`f3dcf55`): parallel embedding and lexical ranking above 2000 sentences, footer progress, fresh fade when the ranking lands, truthful binary file error, ATS removed with https upgrade, FoldTests bundle. 136 tests pass.

Verified live in round 1: Settings (switch, text size stepper, typeface pop-up), About, Open Location with a real Wikipedia page, Everything, The Gist, Bigger Text, Actual Size, Unfold a Step, fold mark click, Undo with frame, New Window, Welcome to Fold reusing an empty window.

In progress (implementer subagent, batch 2): issue 8 web page cleanup, prose prior in the ranker, `--dump k`, issue 9 page turning for texts longer than the screen with `--page n`.

Next: review and verify batch 2, retest live, commit. Then rounds 2 to 5: light mode, tiny and huge windows, `--frames` sequences, export, copy, paste, drag and drop, full screen, relaunch restore, idle CPU and memory, the designer review and the first-time-user review. Then DELIVER.

Known limits for NEEDS_HUMAN.md: Edit > Copy cannot be driven by the test tools, corner drag by hand, haptic feel, VoiceOver, Services, sleep and wake.

## Update, Phase 4 round 2 (2026-12-25 night)

Done: batch 2 committed as `f59ff8e` (paging, web cleanup). Batch 3 fixes issues 15 to 21 (display-scale margins, word truncation, welcome routing and cascade, Edit menu, welcome text, gist cap, symbol fallback). 210 tests pass. All retested headless or live, see ISSUES.md.

Verified live in round 2: paging keys and menu on a 5370 sentence text, bad host error state, Edit menu contents, Help not duplicating the welcome, cascade, The Gist cap.

Next: round 3 (light mode live, `--frames` sequences, shrink out of paged mode, relaunch restore, idle CPU and memory, rapid input), then the designer and first-time-user reviews, rounds 4 and 5, then DELIVER (README, screenshots/, clean checkout build).

## Update, Phase 4 round 3

Done: resize frame sequences (k monotonic 1 to 38, layout under 8 ms on the welcome text, 40 ms worst case on a 99 sentence article), idle CPU 0.0% and 139 MB with a 5370 sentence text, every edge-case file, light and dark live, fold mark click, undo and redo, quit and relaunch restore (same document and frame). Issues 22 to 25 found and fixed. 213 tests pass.

Next: round 4 (designer's ten weakest details, first-time user pass), round 5 (full regression), then DELIVER.

## Update, Phase 4 rounds 4 and 5

Round 4 done (`eeeafd3`, `0ac5f12`): headings stay with their text, lead-ins and list tails stay out of the gist, a full stop inside brackets no longer splits a sentence, error hints are balanced, quitting in full screen restores the windowed frame. Issues 26 to 31. Live: rapid commands, full screen on the ultrawide display, paged reading, Open Recent, Open Location bad input, Close All, idle 0.0% CPU, 148 to 164 MB after a burst of commands.

Round 5 done: 18 states rendered and viewed in light and dark. One cosmetic flaw, issue 32, fixed. No functional bug. 218 tests pass.

Next: DELIVER. Clean checkout build, final live pass on that build, screenshots/, README.

## Update, DELIVER

Done: Release build from a clean clone with no compiler warnings, final live pass on that build, `screenshots/` (12 renders, one live window capture, the icon), `dist/Fold.app` (not in git), README.md. All phases complete.

## Update, hand-test fixes (2026-12-25)

A person tried the NEEDS_HUMAN.md checks and reported four defects. All four are fixed as issues 33 to 36.

Done: scrolling and swiping turn pages and explain themselves when there are none, text selection with copy and Services support, a single Reduce Motion switch with a `--reduce-motion` launch option, the Services entry registered and switched on by default. 234 tests pass. `dist/Fold.app` rebuilt from the Release configuration.

Seen live: selection highlight, both no-pages hints, page turns by scrolling, the Reduce Motion difference, the service opening a window when called from another process.

Known gaps: no real trackpad was used, ⌘C on a selection was not pressed live, and the Services entry was not seen inside another app's menu.

Next: nothing planned.

## Update, window drag regression (2026-12-25)

Done: issue 37. A press off the text moves the window again. 235 tests pass. `dist/Fold.app` rebuilt.

Known gap: the window move was not seen live.

Next: nothing planned.

