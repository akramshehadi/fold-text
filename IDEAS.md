# Raw ideas

Written before any searching. The first ten are the ones anybody would produce. They are listed so they can be thrown away on purpose.

## 1–10: the obvious ones (discarded up front)

1. Menu bar gauge of local LLM tokens per second. *A system stat monitor.*
2. Spotlight-style window that asks an on-device model about your files. *A launcher plus a chat box.*
3. Typing sounds, mechanical keyboard edition. *Klack and a dozen others.*
4. Trackpad as a kitchen scale using Force Touch. *TrackWeight went viral in 2025.*
5. Lid angle sensor as a theremin or creaking door. *LidAngleSensor, 2025.*
6. Screen-recording memory you can search. *Rewind and its clones.*
7. Disk usage treemap, but prettier. *DaisyDisk, GrandPerspective.*
8. Apps that live in the notch. *NotchNook and friends.*
9. Haptic tick when the cursor crosses a button. *Tactile, Textur, FeelMyMac, all 2026.*
10. Token counter treemap for a repo ("du for tokens"). *repomix, gitingest, code2prompt.*

## 11–40: pushing past

Starting point: **a hidden thing the Mac knows**

11. **Mac's diary.** `pmset -g log` holds weeks of sleep, wake, lid, charger and display events. The Mac writes a first-person diary entry about each day with an on-device model.
12. **Provenance map.** Every download carries a "where from" extended attribute. Show your Downloads folder as a map of where things came from.
13. **On this day in your files.** File timestamps as a memory: what you were making on this date one, five, ten years ago.
14. **Icon quiz.** A daily guessing game made from the blurred icons of the apps on your own Mac.
15. **Spotlight census.** Use counts, authors, page counts, GPS: a yearbook of what your Mac knows about your stuff.
16. **Pasteboard X-ray.** Drag anything onto a window and see every representation it carries.

Starting point: **a sense the computer ignores**

17. **Pressure reading.** Force Touch pressure as a third axis while reading: press harder on a word to go deeper into it.
18. **Haptic safe.** A daily lock to crack by feel. Rotate with two fingers, feel for the detent in the trackpad.
19. **Trackpad abacus.** A soroban you flick with real multi-touch and haptic clicks.
20. **HDR ink.** Use the XDR display's brighter-than-white range as a highlighter for reading.
21. **Thermal weather.** The Mac's thermal state rendered as weather. *Wallpaper territory, dropped.*

Starting point: **the window itself**

22. **Fold: the window size is the level of detail.** Drop in any article, PDF or text. Shrink the window and the text condenses itself to fit, with no scrolling. Postcard size is one sentence. Full screen is everything. Stretchtext (Ted Nelson, 1967) done with the one gesture every Mac user already knows.
23. **Window synth.** Every window is a sound module. Distance, overlap and alignment between windows on the desktop are the patch cables.
24. **Lens world.** A hidden garden is anchored to your display. The window is the only viewport onto it. Move the window to explore.
25. **Slosh.** Windows with physics. Shake a window and its contents slosh and settle.
26. **Stretch time.** Window width is a time span. Widen the window to see more of a timeline.

Starting point: **a physical object**

27. **Slide rule.** A real, draggable slide rule with haptic detents.
28. **Light table.** Stack images and slide transparency with pressure. *Exists in photo tools.*
29. **Paper shredder.** Drag files in to destroy them. *Deletes user files, dropped.*
30. **Rolodex of people from your mail.** *Needs contacts permission, dropped.*

Starting point: **a feeling**

31. **Lost in SF Symbols.** Every Mac developer knows the shape they want and not its name. Draw the icon roughly with the trackpad and get the matching SF Symbols, ranked live as you draw.
32. **Dream.** While the Mac sleeps it "dreams" about the files touched that day and shows the dream on wake.
33. **Déjà vu.** "Last time you plugged into this display you were working on…"

Starting point: **AI culture**

34. **You are the optimizer.** Roll a marble down a real neural-net loss landscape rendered in Metal. Race SGD and Adam to the minimum.
35. **Multiverse text.** A loom: see the branching tree of next-token probabilities and steer through it with the trackpad.
36. **Touchable neural net.** A tiny network training live. Grab a weight and pull it, hear and see the result.
37. **Embedding compass.** Fly between two concepts through your own files.
38. **Voice choir.** Every installed system voice is a choir member. Type chords.

Starting point: **a strange use of a sensor or signal**

39. **Bonjour sonar.** A radar sweep of your local network with sonar pings. *Local network permission prompt, risky unattended.*
40. **Typing seismograph.** Your typing rhythm as a daily drawing.

## Shortlist of six

Chosen for: one-sentence idea, Mac-only, worth reopening, and fully testable with nobody at the keyboard.

| # | Idea | Why it made the cut |
|---|---|---|
| 22 | **Fold** (window size = level of detail) | The gesture is universal, the result is immediately legible, and it is useful every day. |
| 31 | **SF Symbols by sketch** | A real, weekly pain for the exact audience. |
| 23 | **Window synth** | Could only exist on a windowed desktop. |
| 11 | **Mac's diary** | Uses knowledge the Mac already has and nobody reads. |
| 13 | **On this day in your files** | Strong feeling, daily reason to return. |
| 34 | **You are the optimizer** | Direct line to AI culture. |

Left off the shortlist although liked: **Haptic safe (18)** and **Trackpad abacus (19)**. Their core is the feel of the trackpad, which cannot be verified without a human hand. The brief prefers ideas whose core can be tested unattended.
