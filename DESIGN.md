# Fold: design brief

## The idea in one sentence
The window is the throttle. Make it small and the text keeps only the sentences that matter most. Make it large and every word comes back.

## Feeling
A galley proof on a quiet desk. Unhurried, literate, exact. The app should feel like paper that happens to be intelligent, and never like a tool with a document inside it.

## Signature moment
You drag the corner of the window outward. Sentences return to the places the author put them, each arriving in vermilion ink that dries to black. The last line always lands on the bottom margin. You drag inward and the text drains back to its bones. There is no scroll bar because there is nothing below.

## Main interaction
- Resize the window. That is the whole interface.
- A small vermilion dot marks every place where sentences are folded away. Click one and that passage unfolds and stays unfolded.
- Keyboard: `⌘]` unfolds one step, `⌘[` folds one step, `⌘1` one sentence, `⌘2` the gist, `⌘3` everything. The window itself moves, on a spring.
- `⌘C` copies exactly what is showing, so any size is a summary you can paste.

## Type
- Body: New York (the system serif), 17 pt, 4 pt extra leading, ragged right. It is the Mac's own book face and it carries long reading.
- Display: when three sentences or fewer are showing, the same face in medium weight grows to fill the window, up to 64 pt. One sentence in a postcard window reads like a pull quote.
- Chrome: SF Mono 10 pt, tracked, lower case, at 42 percent ink. There are only two pieces of chrome, the count and the gauge.
- Hierarchy comes from size and ink alone. No bold labels, no boxes.

## Color
| Role | Light | Dark |
|---|---|---|
| Paper | `#F3EDE0` | `#1A1714` |
| Ink | `#1E1A15` | `#EDE6D6` |
| Quiet ink (chrome) | ink at 42% | ink at 42% |
| Vermilion (new text, fold marks) | `#D4432A` | `#F0603F` |

Vermilion is the proof reader's ink. It appears only where the text has just changed or where something is folded away. Nothing else in the app is colored. Body text contrast is 14.6:1 in light and 13.9:1 in dark.

## Layout
- Margins 36 pt. Top margin 40 pt so the text clears the traffic lights. Footer band 34 pt.
- Columns form on their own when the window is wide. Target measure 360 pt, 30 pt gutter. A single column never exceeds 560 pt and is centred.
- Footer left: `12 of 52 · 23%`. Footer right: the gauge, one tick per sentence, tall for shown, short for folded, vermilion for just arrived. The gauge is the whole document seen from far away.
- The title bar is transparent and empty. The paper runs to the edge of the window.

## Pages
Everything always shows everything. When the whole text does not fit the largest window the screen allows, the text turns pages. Space, the right arrow or a two-finger swipe goes forward. Shift Space or the left arrow goes back. A page starts at a sentence and ends at a sentence. The footer reads `page 2 of 3 · everything` and the gauge lights the span on the page. The turn is a short cross fade, about 0.18 s, with no slide, because paper does not slide. Dragging the window smaller leaves the pages and folds the text again. There is still no scroll bar. A page is a fixed thing and a scroll position is not.

## Motion
- Sentences never slide. They appear in place in vermilion and fade to ink over 0.7 s with an ease out. Text that was already there reflows instantly, as text does in any window.
- Keyboard steps move the window frame on a critically damped spring (response 0.32 s). A new key press retargets the spring mid flight. Dragging the window always wins.
- Reduce Motion: no fade and no spring. New sentences are simply there, and the gauge shows what changed.

## Sound and touch
Fold is silent. Reading apps that make noise get muted. On a Force Touch trackpad each arriving or departing sentence gives one light alignment tick, so the corner of the window feels like it has detents. It can be turned off in Settings.

## States
- First launch: the window opens at index card size on an essay about stretchtext written for this app. It is its own tutorial. The reader resizes it because the text tells them to.
- Empty: paper, and one line of display type: "Drop a text here." Under it in chrome type: "or paste, or press ⌘O". A drag over the window turns the line vermilion.
- Loading: the text appears at once using a lead based order, and the footer reads `reading…` with the gauge filling. When the real ranking lands the sentences that change arrive in vermilion like any others.
- Error: the same single line treatment in plain words ("That file has no text in it.") with what to do next. No alerts for recoverable problems.

## Why this look belongs to this idea
Folding only keeps the author's own sentences, and the promise is that nothing was invented. A proof sheet says the same thing: this is the original, with marks on it. The vermilion dot is an editor's mark for "something was here". The paper has no cards, no panels and no glow because the content is one object that changes size, and any container drawn around it would say otherwise.

## Directions explored
Rendered with `design/mockups/mock.swift` from the real sample text.

| Direction | File | Verdict |
|---|---|---|
| A Galley | `design/mockups/A-galley.png` | Warm, literate, honest about omissions through its fold marks. Chosen. |
| B Instrument | `design/mockups/B-instrument.png` | The spine map is a real idea, but the dark technical look belongs to a developer tool and makes reading feel like monitoring. |
| C Broadsheet | `design/mockups/C-broadsheet.png` | Strong masthead and a striking one sentence state. Justified columns open rivers, the red label shouts, and the masthead spends height that the text needs. |

Taken further as `A2-galley-light.png` and `A2-galley-dark.png`: Galley keeps its paper and marks, takes the document map from B as a quiet footer gauge, and takes the display scaling from C in its own serif.

## Icon
A sheet of galley paper in the macOS rounded square. Lines of text shorten toward the bottom, one vermilion fold mark sits between them, and the lower right corner carries the three diagonal strokes of the 1984 grow box. The grow box is the control the app is about.
