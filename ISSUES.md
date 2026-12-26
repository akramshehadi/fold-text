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
| 8 | 1 | live app, Wikipedia page | Web pages keep citation markers and link farms. `[1]` splits into stray `[` fragments, and the gist of the Ted Nelson article picked an "External links" entry as its second most important sentence. | Open. Strip reference superscripts and edit links, and drop the References, Notes, See also, External links and Further reading sections in the HTML reader. | |
| 9 | 1 | live app, Wikipedia page | A text longer than the largest window can never be read in full. Everything filled the 2445x1043 display and still showed `141 of 247`. The rest was unreachable. | Open. At full size the text turns pages with Space. | |
| 10 | 1 | live app | Settings typeface pop-up and steppers work, but the Settings window cannot be closed with Cmd W from the menu when a reader is behind it (to verify). | Open, verify. | |
| 11 | 1 | huge.txt, 5370 sentences | Ranking took about 29 s (embedding 27 s) with only `reading…` in the footer. | Sentences embed on up to 8 workers. Above 2000 sentences the lexical embedder ranks. The footer shows `reading 42%`. | Headless run of huge.txt finishes in 0.6 s with the ranking ready. |
| 12 | 1 | welcome essay | The ranking landed after first paint and the text swapped with no cue. | The sentence model is warmed at launch and sentences that arrive with the ranking fade in vermilion. | Unit test. Live look pending in round 2. |
| 13 | 1 | binary.txt | A binary file was reported as an unsupported "txt files" kind. | New `notText` error: "This file doesn't contain readable text." | Headless snapshot shows the failed state with the new message. |
| 14 | 1 | Info.plist | `NSAllowsArbitraryLoads` let pages load over plain http. | The key is gone. http addresses are upgraded to https and a refusal explains why. | Unit tests. Built Info.plist has no ATS key. |
