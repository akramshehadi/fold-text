# Issues

Every issue found while testing Fold, with its fix and the retest result.

| # | Round | Found | Issue | Fix | Retest |
|---|---|---|---|---|---|
| 1 | design | mockup render | Display text drew mirrored in the small mockup windows because the CoreText text matrix was not reset. | Set the text matrix to identity before each frame draw. | Mockups re-rendered and read correctly. |
| 2 | core | unit test | Hard-wrapped plain text joined only the first two lines of a paragraph. | Compare against the previous physical line, not the merged paragraph. | `testHardWrappedLinesAreRejoined` passes. |
| 3 | build | live app | View and Edit commands were disabled whenever Fold had no key window, so nothing could be driven from the menu bar in the background. | AppDelegate forwards reader commands and their validation to the frontmost reader. | One Sentence, The Gist, Unfold a Step pressed from the menu with Fold in the background. |
| 4 | build | live app | One Sentence showed three sentences because it used a fixed 380x230 size. | `WindowPlanner.oneSentence()` picks the largest card size whose body fit is exactly one sentence. | Live window shows `1 of 52` in display type. |
| 5 | build | live app | Keyboard steps stopped about 12 pt short of the target. The spring was cancelled by its own move and resize notifications and read the pixel-rounded window frame each tick. | The spring keeps its own position and is cancelled only by `windowWillStartLiveResize` and `windowWillMove`. | One Sentence lands on 360x180 and shows one sentence. |
| 6 | build | live app | Everything grew the window into a 820x1240 tower with two narrow columns. | The planner tries wider column counts and prefers a shape no taller than 0.9 of its width. | Everything gives a 1212x851 three-column page. |
| 7 | build | live app | Undo of an unfold removed the sentences but left the window at its grown size, so other sentences flowed in and the undo looked wrong. | The undo record carries the window frame from before the change and springs back to it. | Unfold then Undo returns to the same 520x330 window and the same 5 sentences. |
