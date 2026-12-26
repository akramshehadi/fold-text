# Uniqueness evidence

This file records the prior-art search for the six shortlisted ideas in [IDEAS.md](IDEAS.md). Searching was done on 2026-12-25 with web search. Each idea got its own researcher with the instruction to try to prove the idea already exists.

**Honest limits.** "No equivalent found" means only that these searches did not surface one. It is not proof. The search tool could not reach reddit.com directly. `site:` filters were not reliably honoured. The Mac App Store, Setapp and Product Hunt were covered through the web index, not through their own in-store search.

## Summary

| Idea | Verdict | Outcome |
|---|---|---|
| Fold (window size = level of detail) | No equivalent found | **Survivor, prototyped** |
| Window synth | No equivalent found on the Mac. A Windows precedent exists. | **Survivor, prototyped** |
| SF Symbols by sketch | Equivalent found (Apple ships it) | Dropped |
| You are the optimizer | Equivalent found (Human Descent) | Dropped |
| Mac's diary | Familiar idea with a twist | Dropped |
| On this day in your files | Familiar idea with a small twist | Dropped |

## 1. Fold: the window size is the level of detail

**Verdict: no equivalent found** for window size driving the level of detail of a text. Adjustable summary length by a dragged control does exist, including natively on the Mac. Only the "the window is the slider" mechanic appears to be new.

Closest products, and how Fold differs:

1. **macOS Summarize service** (https://appleinsider.com/articles/18/05/07/how-to-shorten-long-text-documents-in-macos-with-the-summarize-service). Native, extractive, with a 1 to 100% slider. This is the most dangerous precedent. It works on selected text in a small popup with a slider. It has no tie to window size, does not fit text to the space available, does not animate, and is a hidden Services menu item.
2. **Margins** (https://github.com/vivekhaldar/margins). Native Mac AI editor with a "Size" slider. Generative, stepped (100/75/50/25/10%), read-only below 100%. No window or pinch link.
3. **Skim Reader** (https://apps.apple.com/us/app/skim-reader/id6758281041). On-device RSS reader for iPhone and iPad with five stepped lengths. Not on the Mac, RSS only.
4. **PG Strata** (https://www.pgstrata.com/). Pinch changes essay density in four steps. Web only, a fixed set of Paul Graham essays, summaries reportedly pre-generated.
5. **StretchText Swift package** (https://github.com/joaaosc/StretchText). On-device, extractive library. Tap a paragraph to expand it. No window or pinch control, not an app.
6. **Frankie Roberto's "responsive text"** (https://www.smashingmagazine.com/2012/02/ever-justification-for-responsive-text/). The closest precedent for the window idea: smaller screens show less content. Web, hand-written versions at CSS breakpoints, not arbitrary text.
7. **Arc Search pinch to summarize** (https://techcrunch.com/2024/02/23/arc-browsers-new-ai-powered-pinch-to-summarize-feature-is-clever-but-often-miss-the-mark/). iPhone, one-shot summary, not continuous.
8. Research paper on device-sized summaries (https://www.sciencedirect.com/science/article/abs/pii/S0020019017301850).

Queries run (23):

1. resize window to summarize text mac app
2. semantic zoom text reader app LLM pinch to summarize
3. text that rewrites itself to fit the window, responsive summarization window size
4. site:news.ycombinator.com semantic zoom text LLM summary levels
5. "responsive text" shrink browser window article gets shorter summary demo
6. stretchtext OR telescopic text AI summarization app macOS
7. site:github.com semantic zoom summarization reader slider pinch macOS SwiftUI
8. site:producthunt.com adjustable summary length slider reader zoom article
9. Mac App Store reading app drag slider to shorten article summary length on-device Apple Intelligence
10. reddit macapps pinch to zoom summary reading app article condense
11. Amelia Wattenberger zoom text levels of abstraction LLM prototype
12. "fit to window" summary app "no scrolling" resize window more detail less detail article AI mac
13. Show HN resize the window and the text summarizes itself LLM article shrinks
14. macOS app pinch trackpad to summarize text semantic zoom reader PDF on-device Show HN 2026
15. Setapp reading app summary depth slider condense documents Mac AI reader "summary length"
16. "zoomable summaries" OR "fisheye" text reader LLM continuous detail slider prototype "semantic zoom" document reading
17. Arc Search "pinch to summarize" gesture; also Mac browser pinch summarize article
18. Mac App Store "pinch to summarize" OR "semantic zoom" reader app for Mac articles PDF Apple on-device model 2026
19. content-aware text resizing: window size determines summary length, research prototype "resizable" text summarization interface
20. site:reddit.com mac app summary that gets shorter when you make window smaller reader
21. "elastic text" OR "squishable text" OR "accordion" reader AI: squeeze the window and the article gets shorter demo
22. github LLM "resize the window" summary "more detail" text adapts to window size app
23. "telescopic text" OR "stretchtext" resize window app reading "window size" level of detail Ted Nelson modern implementation Mac

## 2. Window synth

**Verdict: no equivalent found** for a native macOS instrument where each window is a typed synth module and window geometry is the patch. The looser premise, "drag real windows to make sound", is already taken on Windows and the web.

Closest products, and how the idea differs:

1. **HWND-Marimba** (https://github.com/feedseawave/hwnd-marimba). Desktop windows as resonators. Width sets pitch, edge-dragging bends it, nearby windows trigger chords. Windows 11 only. A marimba, with no module roles or signal patching. The biggest threat.
2. **Entangled remix** (https://github.com/ore-codes/entangled). Each browser window hums a note. Web drone, no modules.
3. **Reactable Live** (https://reactable.com/live/). Modules patch by type and proximity. Same patching grammar, so spatial patching itself is not new. Objects on one canvas, not OS windows.
4. **Setta** (https://setta.dev/). Canvas of sections with an audio demo. Cable-based, layout does not change the program.
5. **bgstaal multipleWindow3dScene** (https://github.com/bgstaal/multipleWindow3dScene). The window-position sync trick. Visual only.
6. **Tapkit** (https://tapkit.martinrue.com/). Floating Mac desktop instruments. Position has no documented musical role.

Queries run (22, plus one that failed because reddit.com is unreachable):

1. synthesizer where each window is a module, drag windows to patch, macOS app
2. multi window music instrument where window position on screen changes sound
3. drag browser windows to make music experiment web audio window.screenX distance modulates sound
4. site:news.ycombinator.com Show HN windows as instruments synth move windows around desktop
5. site:github.com multi-window synth window position audio oscillator entangled windows
6. reddit I made a synthesizer out of macOS windows overlap to connect
7. "window synth" each window is an oscillator, drag windows to play, spatial patching toy
8. Bjorn Staal entangled windows music sound remix multiple windows synth
9. Mac App Store music toy arrange windows on your desktop to make sounds instrument
10. Product Hunt instrument made of desktop windows move windows to compose music
11. proximity-based modular synth modules connect by distance no cables Reactable-like desktop app mac
12. Setapp music app windows as modules generative sound toy mac floating panels sequencer
13. "popup windows" music experiment browser tabs orchestra each window plays instrument bouncing windows sound
14. twitter demo "each window is" synth module macOS overlap windows patch 2024 2025 audio
15. github "multiple windows" music sequencer three.js window position generative audio experiment inspired by bgstaal multipleWindow3dScene
16. macOS app windows are instruments arrange windows to make music SwiftUI each window a voice hackathon
17. Hacker News Show HN music made by moving browser windows around, windows talk to each other sound
18. "window" based synthesizer art project drag windows closer louder overlap filter "desktop" sound art OR net art
19. desktop windows as musical instrument app window size sets pitch collision chords github macOS Swift
20. reddit r/synthesizers OR r/macapps app where you move windows to make music each window is a sound
21. bouncing ball between desktop windows makes notes music toy Mac windows as walls resonators app
22. modular synth where every module is its own floating window (limited to apps.apple.com, producthunt.com, setapp.com, news.ycombinator.com)

## 3. SF Symbols by sketch. Dropped.

**Verdict: equivalent found.** Apple's own SF Symbols app has Visual Search, where you sketch and get similar symbols (https://9to5mac.com/2026/12/15/you-can-now-doodle-your-way-through-apples-sf-symbols-library/, https://www.macrumors.com/2026/12/07/sf-symbols-can-find-icons-from-sketches/). Third parties ship it too: SF Search (https://apps.apple.com/us/app/sf-search/id6738096244, discussed at https://news.ycombinator.com/item?id=42260673) and SF Symbols Finder (https://apps.apple.com/app/sf-symbols-finder/id6479301549). Semantic search exists as well: Apple "Enhanced Search" (https://developer.apple.com/sf-symbols/), FindSFSymbols (https://github.com/tornikegomareli/FindSFSymbols), Semantic SF (https://apps.apple.com/us/app/semantic-sf/id6738750845), and the sketch-svg-match library (https://x.com/antfu7/status/2130833660001788167).

The only possible gap, live re-ranking while drawing, is unconfirmed and too thin to be a new core idea.

Queries run (13):

1. draw to search SF Symbols app Mac
2. sketch SF Symbol finder draw a shape find matching symbol
3. site:github.com SF Symbols sketch recognition CoreML draw classifier
4. SF Symbols semantic search AI app macOS natural language
5. site:news.ycombinator.com draw to search icons SF Symbols
6. site:producthunt.com SF Symbols search draw
7. reddit macapps SwiftUI "I made an app" draw SF Symbol to find it
8. Mac App Store find icon by drawing SF Symbols doodle search
9. shapecatcher for icons: handwriting recognition search Apple symbols, draw to find glyph mac
10. r/SwiftUI OR r/iOSProgramming sketch to find SF Symbol on-device app I built
11. Setapp icon browser SF Symbols search app draw
12. "sf-symbols" draw search macOS app github trackpad sketch symbol matcher Vision feature print
13. SF Symbols 8 "Visual Search" sketch results update as you draw

## 4. You are the optimizer. Dropped.

**Verdict: equivalent found.** Human Descent (https://humandescent.net/, source https://github.com/misko/human_descent) already lets a human optimise a real MNIST network by hand on live 3D loss surfaces. ValleyViz (https://github.com/IlianK/ValleyViz) already has the race against optimisers. Also close: Gradient Golf (https://www.kudosai.com/Play-and-Learn/Gradient-Golf), The Descent (https://vibeengines.com/lab/gradient-descent), Good AI Guide (https://goodaiguide.com/gradient-descent/), gradient-descent-visualizer (https://github.com/ajithpinninti/gradient-descent-visualizer). A native Mac marble version would be the same fantasy with a different renderer.

Queries run (17):

1. gradient descent game where you play as the optimizer
2. loss landscape marble game race against SGD Adam human player
3. site:itch.io gradient descent game loss landscape ball
4. site:news.ycombinator.com Show HN gradient descent game beat the optimizer
5. site:github.com gradient descent game 3D loss surface human vs optimizer
6. Mac App Store loss landscape visualizer app gradient descent 3D Metal
7. reddit MachineLearning I made a game where you are gradient descent
8. Product Hunt neural network training game explore loss landscape interactive 3D
9. interactive optimizer visualization race "can you beat Adam" find the minimum in the fog
10. losslandscape.com explorer interactive real neural network loss surface browser play
11. iOS app gradient descent game roll ball downhill learn machine learning
12. "human descent" OR "be the optimizer" game train MNIST by hand controller loss landscape
13. game "you are the optimizer" loss surface roll the ball race Adam momentum 3D browser Show HN 2025 2026
14. apps.apple.com gradient descent game Mac iPad "loss surface" marble optimizer
15. Gradient Isles OR "gradient descent" 3D marble game tilt landscape escape local minima Steam
16. game race gradient descent by hand in the dark you only see local slope beat SGD momentum Adam playable
17. "Human Descent" "you are the optimizer" MNIST 3D loss landscape challenge (limited to humandescent.net, github.com)

## 5. Mac's diary. Dropped.

**Verdict: no exact equivalent found, but it is a familiar idea with a twist.** AI-written journals of computer activity are a crowded category: Dayflow (https://github.com/JerryZLiu/Dayflow), Lens (https://tractorandsilo.com/lens), ChatGPT Computer History (https://www.kaspersky.co.uk/blog/chatgpt-computer-history-macos-risks-benefits/30880/), daymate (https://github.com/mzymazy/daymate). The power log as a data source is used by Timespent (https://github.com/Nabwinsaud/timespent) and lidlog (https://github.com/runtuck/lidlog). Only the first-person voice of the Mac is new, and the brief says a twist is not enough. Two further problems: the power log may hold only about a week, and the on-device language model is not enabled on this machine, so the diary could not be tested here.

Queries run (18):

1. mac app writes a diary from your computer's perspective, first person, AI
2. automatic journal from Mac activity on-device AI daily summary app
3. pmset log visualizer mac app sleep wake history timeline
4. site:github.com "my computer writes a diary" LLM daily activity first person
5. Show HN my Mac keeps a diary about me LLM
6. site:producthunt.com AI auto journal from your computer activity Mac
7. reddit macapps app that writes daily journal of what you did on your Mac automatically local LLM
8. "diary" written by your laptop, laptop's point of view app lid opened woke me up AI
9. Mac App Store screen time diary narrative AI story of your day
10. Setapp automatic time tracking AI daily recap Mac app timeline memory
11. github pmset -g log parser timeline lid open close swift app
12. app where your Mac tells you about its day in first person "from your Mac" journal personality
13. "Apple Foundation Models" mac app daily journal from system activity written on-device 2026 Show HN
14. site:reddit.com macapps "diary" my Mac wrote about me sleep wake lid AI app I made
15. github AI laptop diary "from the perspective of" MacBook knowledgeC screen time journal local model
16. Mac App Store app shows when your Mac was on, asleep, woke history timeline daily activity graph
17. "computer's diary" OR "my Mac's diary" app AI writes entries as your computer
18. Hacker News LLM reads system logs writes diary as the computer "diary" server narrates its own day first person

## 6. On this day in your files. Dropped.

**Verdict: no equivalent found, but the twist is small.** It is Timehop or Photos Memories pointed at a different data source. Closest: Photo Flashbacks (https://apps.apple.com/us/app/photo-flashbacks/id6761300927), git-rewind (https://github.com/506058115-cmd/git-rewind), Obsidian Daily Echoes (https://github.com/wojciechpolak/obsidian-daily-echoes), githop (https://github.com/neonichu/githop), OneDrive "On this day" (https://learn.microsoft.com/en-us/answers/questions/5156541/on-this-day-feature-of-onedrive-photos-three-issue), Trailback (https://trailback.app/mac). It would also need to read the user's personal folders, which conflicts with working only inside the project folder during an unattended run.

Queries run (23):

1. "on this day" files mac app see what you created years ago
2. Timehop for your files and documents app
3. site:github.com "on this day" files modified previous years macOS Spotlight mdfind
4. site:news.ycombinator.com Show HN "on this day" files on your computer memories
5. site:producthunt.com daily memories from your Mac files documents "on this day"
6. what was I working on this day last year mac app file history timeline
7. reddit macapps app that shows old files created on this date nostalgia
8. mac app browse files by date timeline view memories Mac App Store
9. macOS app "this day in history" for your own files documents code screenshots not just photos
10. github "on this day" your old files and projects daily resurfacing script notes code Obsidian "years ago today" files
11. "years ago today" you created these files Mac menu bar app resurface forgotten files daily
12. Setapp app rediscover old files from your past timeline by creation date Mac
13. reddit datahoarder "on this day" script for files across drives random old file rediscover
14. Alfred workflow OR Raycast extension "on this day" files created previous years
15. Show HN timehop for my code and documents "a year ago you were working on"
16. OneDrive OR Dropbox OR "Google Drive" "on this day" documents files memories feature not photos
17. "file memories" app Mac daily flashback to old projects designs screenshots 2026
18. Windows tool "on this day" for all files on your PC documents created on this date in previous years
19. github git "on this day" commits from previous years local repositories CLI "what you committed a year ago"
20. "on this day" screenshots Mac app resurface old screenshots anniversary
21. DEVONthink OR HoudahSpot OR EagleFiler smart folder "on this day" previous years documents anniversary search
22. indie Mac app launch "throwback" your files "from this day" years ago Downloads Desktop Documents folder
23. github macOS app "on this day" files SwiftUI NSMetadataQuery creation date memories


## Prototype comparison and the decision

Both survivors were built as runnable prototypes in `scratch/` and launched as real apps on 2026-12-25.

**Fold** (`scratch/proto-fold`). Riskiest part: can an on-device extractive ranker produce a nested ordering that reads well at every size. Result: on a 52-sentence essay the 1, 3, 6 and 12 sentence cuts are coherent after two ranker fixes (anaphora dependency, lead bonus). Core interaction: seen running at 340x210 (one sentence), 720x560 (12 sentences), 1400x820 (everything, three columns) and during a continuous animated resize, where new sentences arrive tinted and the text always ends at the bottom edge. Binary search over CoreText layout keeps up with a 60 Hz resize.

**Window synth** (`scratch/proto-synth`). Riskiest part: a pure geometry to patch mapping that is audibly meaningful. Result: headless renders show pitch following x position (130.8 Hz to 659.3 Hz), the filter cutoff following distance (507 Hz to 4263 Hz) and silence when the clock is unpatched. The four windows launch and show live readouts.

**Why Fold won.**
- Legible in ten seconds without sound. A person resizes a window and understands it. The synth needs explanation of which window does what.
- Worth opening next week. Fold does a job people have every day (deciding how much of a long text to read). The synth is a toy that is fun once.
- AI makes something new possible. The ranking is what turns window size into a level of detail. The synth uses no intelligence at all.
- Testable without a human. Every part of Fold can be judged from screenshots. The synth's real quality is how it sounds, which nobody can hear during this run.
- Prior art risk. HWND-Marimba shows the windows-as-instrument idea exists on Windows. Nothing found does window size as level of detail.

No equivalent found for Fold in the searches listed above. That is not proof that none exists.
