# Fold

**Fold is a reader where the size of the window is the level of detail.** Drag the window small and an article folds down to the one sentence it could least afford to lose. Drag it large and the text unfolds, sentence by sentence, until every word is back. Nothing scrolls. The last line always sits on the bottom margin.

Ted Nelson described this in 1967 and called it stretchtext. Fold builds it with the models that ship in macOS. Everything runs on the Mac. There is no account, no key and no network use unless you ask Fold to open a web address.

![Fold at postcard size](screenshots/03-one-sentence.png)
![The same article in a medium window](screenshots/05-medium.png)

More screenshots of the running app are in [screenshots/](screenshots/). The icon is [screenshots/icon.png](screenshots/icon.png).

## How to use it

1. Open `dist/Fold.app`. The first window holds a short text about Fold itself. Pull its corner.
2. Give it something to read. Drop a file or a link on the window, paste with ⌘V, press ⌘O for a file or ⌘L for a web address. Fold reads plain text, Markdown, RTF, HTML, Word and PDF.
3. Resize. Sentences in vermilion are the ones that just arrived. A vermilion dot marks a place where text is folded away. Click a dot to unfold only that spot.

| Keys | What they do |
| --- | --- |
| ⌘] and ⌘[ | Unfold a step, fold a step |
| ⌘1, ⌘2, ⌘3 | One sentence, the gist, everything |
| Space, arrows, swipe or scroll | Turn pages when a text is too long for the screen at full detail |
| ⌥⌘[ | Fold every unfolded spot back |
| ⌘Z | Undo an unfold |
| Drag, double-click, ⌘A | Select text. Escape clears the selection |
| ⌘C, ⇧⌘C | Copy the selection or, with none, what is visible. Copy everything |
| ⇧⌘E | Export the visible text |
| ⌘+, ⌘−, ⌘0 | Text size |
| ⌃⌘F | Full screen |

## How to build it

You need Xcode 26 on macOS 26.

```bash
xcodebuild -project Fold.xcodeproj -scheme Fold -configuration Release -derivedDataPath build/DerivedData build
```

The app lands in `build/DerivedData/Build/Products/Release/Fold.app`. The project file is generated from `project.yml` by XcodeGen and is checked in, so XcodeGen is optional.

```bash
xcodebuild -project Fold.xcodeproj -scheme Fold -derivedDataPath build/DerivedData test
```

A clean clone builds with no compiler warnings. Xcode prints one notice from its own `appintentsmetadataprocessor` tool, which says the app has no App Intents. That is true and harmless.

## How it works

`Sources/FoldCore` has no interface code. It splits a text into sentences, ranks them into one nested order, and lays out the top *k* in columns with CoreText. The ranking blends sentence embeddings, TextRank, position, a penalty for sentences that lean on a missing neighbour, and a diversity pass. Because the order is nested, a bigger window only ever adds sentences. `Sources/Fold` is the AppKit app. On every resize it searches for the largest *k* that fits and draws it.

## Honest strengths

- The idea is clear in ten seconds and needs no instructions.
- Every visible word is the author's. Fold selects and never rewrites.
- It is fast. Layout takes 4 to 20 ms on a 98 sentence article, measured by the app's own snapshot output. Idle CPU measured 0.0%.
- No account, no key, no telemetry. Files are only read, never changed.
- 218 automated tests, and five rounds of testing against the running app. Every issue found is in [ISSUES.md](ISSUES.md).

## Honest weaknesses

- The gist is extractive. Kept sentences can read abruptly side by side, and a text whose point is spread thinly across many sentences folds badly.
- Ranking quality depends on Apple's English sentence model. Other languages fall back to a simpler lexical ranking. Fold displays them correctly and ranks them less well.
- Texts above 2000 sentences use the lexical ranking to stay fast.
- Web pages are cleaned by rules. Some sites will leave navigation text in, and pages behind a login or built by script will not load.
- A heading directly above a sub-heading shows both. A heading can sit at the foot of a column with one line under it.
- The app is ad hoc signed. It is not notarized, so another Mac will ask for confirmation before the first launch.
- It was built and tested with nobody at the keyboard. The list below was not checked by hand.

## Not yet checked by a human

These are from [NEEDS_HUMAN.md](NEEDS_HUMAN.md), which says how to check each one in under a minute.

- Dragging the window corner by hand. Resizing was tested through commands, launch options and rendered frame sequences.
- Trackpad ticks on resize.
- Two-finger swipe on a real trackpad. Synthetic scroll events turn pages in tests and in the live app.
- Paste and Copy, to avoid overwriting the clipboard. This includes copying a selection.
- Drag and drop of files and links.
- Saving an export to a file.
- VoiceOver and the Reduce Motion system setting. The `--reduce-motion` launch option was seen live.
- The Services > Fold Selection entry inside another app's menu. The service is registered and works when called from another process.
- Sleep and wake.
- Moving a window between two displays by hand.
- Leaving full screen.

## Other documents

- [DESIGN.md](DESIGN.md) is the design brief.
- [UNIQUENESS.md](UNIQUENESS.md) is the search for prior work.
- [DECISIONS.md](DECISIONS.md) records every choice made without asking.
- [ISSUES.md](ISSUES.md) lists every bug found and how its fix was checked.
- [IDEAS.md](IDEAS.md) holds the ideas that lost.
- [PROGRESS.md](PROGRESS.md) is the running log.
