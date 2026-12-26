# DECISIONS

Decisions made without the owner present, newest last.

1. **"Subsession for each phase" = forked subagents.** The brief asks for a subsession per phase and also forbids ending the turn. Separate app sessions only report back after the turn ends, so each phase's bulk work runs in forked or fresh subagents that return within this run. The main thread keeps the idea, the judgment calls and the verification.
2. **Build tooling.** XcodeGen generates the Xcode project from `project.yml` so the project file is reproducible from a clean checkout. The generated `.xcodeproj` is committed too.

## Apple Intelligence is unavailable here, so the core is extractive
FoundationModels reports `appleIntelligenceNotEnabled` on this Mac. The core ranking uses NLEmbedding sentence vectors, which ship with macOS and need no key. This also keeps a promise the product makes: nothing on screen is invented, every word is the author's.

## Four shortlisted ideas dropped after search
SF Symbols by sketch (Apple Visual Search does it), You are the optimizer (Human Descent, ValleyViz), Mac's diary (familiar with a twist), On this day in your files (small twist, needs personal folders). Evidence in UNIQUENESS.md.

## The app is Fold
Chosen over Window synth after running both prototypes. Reasons in UNIQUENESS.md. One sentence: a reader where the window size is the level of detail, so a small window shows the sentences that matter most and a large one shows everything.

## Long documents
A text too long for the largest window shows as much as fits, and the footer says how much is folded away. Text size (Cmd +/-) is the second lever. No scrolling anywhere, because scrolling would break the one rule that the window is the throttle.

## Visual direction is Galley (2026-12-25)
Three directions were rendered from the real sample text: Galley (paper and serif), Instrument (dark, mono, spine map) and Broadsheet (masthead, justified columns). Galley won because a proof sheet says what the app promises, that the text is the original with marks on it. It takes the document map from Instrument as a footer gauge and the display scaling from Broadsheet. Details are in DESIGN.md.

## Fold is silent (2026-12-25)
No sound design. A reading app that makes noise gets muted. Touch feedback on the trackpad replaces it and can be switched off.

## Input paths (2026-12-25)
Paste, file open, drag and drop, the Services menu and a dropped web link. Fetching a link is the only feature that needs the network. Everything else is local.

## Phase 4, round 1: long texts turn pages

The earlier rule said a text too long for the largest window shows as much as fits. Live testing on a 247 sentence Wikipedia article showed the cost. Everything filled a 2445x1043 display and still hid 106 sentences, with no way to reach them. A reader that cannot show the whole text is a toy.

New rule. Everything always shows everything. If the whole text does not fit the largest window the screen allows, the text turns pages with Space, the arrow keys or a two-finger swipe. The footer reads `page 2 of 3 · everything`. Dragging the window smaller folds the text again, so the window stays the throttle. Scrolling is still absent, because a page is a fixed thing and a scroll position is not.

Rejected. Scrolling at full detail (breaks the one rule). Shrinking the type until it fits (unreadable on long texts). Leaving it as is and calling it a triage tool (dishonest menu item).

## Phase 4, round 1: web pages are cleaned harder, and prose outranks lists

The gist of a Wikipedia article led with an "External links" entry. The HTML reader now drops citation superscripts and the apparatus sections (References, Notes, See also, External links, Further reading). The ranker gets a prose prior so a line with no verb or a bibliography entry sinks.

## Phase 4, round 1: very long texts use the lexical ranker

Above 2000 sentences the sentence model costs about a millisecond per sentence even on eight cores. Those texts are ranked with the lexical embedder and finish in well under a second. The ranking is coarser. A 5000 sentence text at 23 sentences is a coarse view anyway.

## The gist never exceeds twelve sentences

The Gist was 12% of the text. On a 5370 sentence file that is 644 sentences, which is not a gist. It is now 12% with a floor of 3 and a ceiling of 12, so Cmd 2 always lands on a window you can take in at a glance. Unfold a Step still grows from there.

## Full screen reads as a book spread

In full screen Fold sets at most three columns, centred, at body size. A window on the same 3440 point display can use seven. Seven columns across a whole display is a newspaper wall, and nobody reads that way with nothing else on screen. Three columns is a spread you can hold in view.

## Quitting in full screen comes back as a window

Fold remembers the frame the window had before it went full screen and reopens there. It does not reopen in full screen. A reader whose size means something should not come back at a size you did not choose.

## Is it remarkable? (end of Phase 4)

The honest answer after five rounds. The core idea holds up. Resizing a window and watching an article shrink to its one essential sentence, with the last line always on the bottom margin, is a thing you show somebody. It needs no account, no key and no network, and it has no settings you must touch. That clears the bar set in Phase 1, so there is no return to Phase 1.

What stays ordinary. The ranking is extractive, so the gist is made of the author's sentences and reads a little abrupt when a kept sentence leans on a dropped one. The anaphora rule and the fold marks soften that and do not remove it. A generative model would read smoother and would cost the property that every visible word is the author's. That trade was made on purpose and is recorded here so the next person does not undo it by accident.

Known cosmetic limits left in. A heading directly above a sub-heading shows both. A heading can sit at a column foot with a single line of its text under it.

## Hand-test fixes (2026-12-25)

- Selection lives on the laid-out page, not on the document. A resize or a page turn drops it, because the characters under it change. Offsets come from the same composed string CoreText drew, so a hit test and a highlight cannot disagree.
- In the folded view a scroll does not unfold anything. The window size stays the only control for detail, and the footer says so. Scrolling to unfold was considered and left out because a stray scroll would change the text under the reader.
- Vertical scrolling turns pages as well as sideways swipes. A reader who meets a long text scrolls down first.
- Reduce Motion stays quiet. It removes the spring, the fade and the crossfade and adds nothing in their place.

