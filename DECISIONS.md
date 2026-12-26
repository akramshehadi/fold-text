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
