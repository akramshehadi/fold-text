# Needs a human

Fold was built and tested with nobody at the keyboard. The checks below could not be done by the test tools, or would have touched things outside the project folder. Each one takes under a minute.

| What | Why it was not tested | How to check |
| --- | --- | --- |
| Dragging the window corner by hand | The test tools cannot drag a window edge. Resizing was tested through the menu commands, the launch options and rendered frame sequences. | Drag the corner in and out. Text should fold and unfold with the last line on the bottom margin, and nothing should flicker. |
| Trackpad ticks | A haptic cannot be observed from software. | Resize on a Force Touch trackpad. Each arriving or departing sentence should give one light tick. Turn it off in Settings and it should stop. |
| Two-finger swipe to turn pages | The test tools cannot send trackpad gestures. The keys and menu items for page turns were tested. | Open a long text, press ⌘3, swipe left and right with two fingers. |
| Paste and Copy | The tests would have had to overwrite your clipboard. The code paths are covered by unit tests. | Copy any article text, press ⌘V in Fold. Press ⌘C and paste into another app. |
| Drag and drop | The test tools cannot drag files between apps. The same loading path is used by Open and by the launch options, which were tested. | Drop a text file, a PDF or a link on a Fold window and on the Dock icon. |
| Export to a file | The save panel was opened and cancelled, because it defaults to your Documents folder. | Choose File > Export Visible Text and save somewhere. |
| VoiceOver | VoiceOver was not turned on, since that is a system setting. Labels and values are set in code and were read through the accessibility interface. | Turn on VoiceOver and move through a window. It should read the visible text and then the footer. |
| Reduce Motion | A system setting, not changed. The code path is covered by a launch option and tests. | Turn on Reduce Motion. Sentences should appear without the vermilion fade and keyboard steps should not animate. |
| Services menu | Needs another app and a system menu. | Select text in Safari, choose Services > Read in Fold. |
| Sleep and wake | The machine was not put to sleep. | Sleep the Mac with a window open and wake it. |
| A second display | Both displays were connected, but moving a window between them by hand was not tested. | Drag a window to the other display and press ⌘3. |
| Leaving full screen | Entering full screen was tested on the large display. The test tools could not press the menu item again while the window sat on its own Space. Quitting in full screen and relaunching was tested and comes back as a window. | Press ⌃⌘F twice. The window should return to its earlier size with the text refolded. |
