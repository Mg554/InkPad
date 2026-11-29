# iPad test guide — new features

Installed on `Mohammad?s iPad (2)` (`FB9997CE-4771-5D00-8F3D-1C300CD8ABBE`)
from the device build of `InkPad.swiftpm`, bundle `com.mg554.inkpad`, and
launched once. The free Personal Team signature lasts 7 days; reinstall with
the same commands after that.

## 1. Properties and Boards

1. Sidebar → **Boards** (under Workspace).
2. Tap **+**, name the board `Reading`, choose **Kanban**, **Group By → Status**, **Save**.
3. Long-press a note card → **Edit Properties…**; set `Status = To Read`, `Subject = Physics`, `Week = 3`, `Confidence = 4`, **Save**.
4. The card moves into the `To Read` column. Edit the board and switch **View** to Cards or Table to see the same notes in the other layouts.
5. Edit the board again: **Filter → Property = Subject**, **Contains = Physics**. Only matching notes remain.

## 2. Note composer

Long-press a handwritten note in the library → **Compose Note…**.

- **Split**: pick `After page 1`, set a title such as `Part 2`, tap **Split**. The original keeps the earlier pages; the new note opens from the library with the later pages. Check the handwriting is still editable and no strokes were lost.
- **Extract**: tick pages 2 and 3, tap **Extract**. A new note holds copies; the original is unchanged.
- **Merge**: choose another handwritten note, tap **Merge**. All pages are appended at the end of the target. The source note stays in the library (no destructive merge).

Use a note with a PDF page too, and confirm the PDF page and bookmarks survive the move.

## 3. Bookmarks

- Long-press a note → **Bookmark Note**; tap it in **Sidebar → Bookmarks** to open the note.
- Open a note, use the `…` menu → **Bookmark This Page**; the bookmark name ends with `· Page N`. Tapping it returns to that page.
- In Bookmarks, **+** → **Search**, type a term such as `handwriting`, **Save**. Tapping the saved search opens ⌘K with the term already typed.
- Swipe a bookmark to delete it.

## 4. Web Research

1. Sidebar → **Web Research**.
2. Type a site such as `example.com` and tap **Go**.
3. Toolbar → **Clip to Note → Clip Page Text**. Check the preview, then **Save**. A text note appears with `Source: https://…` and the page text.
4. Select a sentence in the web page, then **Clip to Note → Clip Selection**; only the selected text is saved.
5. Check a heavy page loads without freezing scrolling. If a site refuses to load in the embedded browser, that is a site restriction, not a library problem.

## 5. Meeting Notes

1. Sidebar → **Meeting Notes**. Enter a title, tap **Start Recording**, allow microphone access.
2. Say a sentence, then a line such as “Action item: send the slides tomorrow”.
3. Tap **Stop and Transcribe**. Status shows on-device listening; the transcript appears when it finishes.
4. **Open Note** shows the recording saved with the note, as with normal InkPad recordings.
5. With an AI service connected and the note allowed by the **AI Firewall**, a `Summary: …` text note is created and each `- ` line becomes a task in **Planner → To-Do**. If AI is off or the note is protected, the status explains why and no text leaves the iPad.

Note: on-device transcription needs the speech model installed on the iPad. If it is missing, the recording is still saved; use Settings → Recording to choose the fallback.

## 6. Saved workspaces with page positions

1. Open a note, use **Open Beside…** to put another note or PDF next to it.
2. Scroll both sides to different pages.
3. `…` menu → **Save as a Workspace**.
4. Close both sides, then in the sidebar under **Workspaces** tap the saved name.
5. Both notes should reopen side by side, each at the saved page and in the saved split direction.

## 7. Earlier Versions preview

1. Turn on automatic backups in the backup screen if they are not already on.
2. Long-press a note → **Earlier Versions…**.
3. Tap **Preview**. The sheet shows the version's title, edited date, backup date, page count, audio/PDF flags and a comparison with the current note (page delta, title/audio/PDF changes).
4. **Restore as Copy** creates the older version as a new note next to the original; nothing is overwritten.

## Language check

Settings → Language → Arabic. All new labels (Boards, Bookmarks, Web Research, Meeting Notes, Compose, properties, version preview) should be translated; note titles and the owner's own text stay as written.

## Follow-up fixes (23 Nov 2026)

### Quick Note

- Tap the floating note button on the left of the library to open it; tap `✕` or the same button to close. The panel now animates in and out with your chosen motion.
- Inside the panel, **Window Motion** offers `Snappy`, `Glide`, `Pop` and `Lift`. Try each and keep the one that feels best; the choice is saved.
- **What it does:** it is a scratchpad that follows you around the library and survives being closed. **Save to Today** appends the words to your Daily Note. Study example: while reading a PDF chapter you write “Ask: why does the CPU need a TLB?” in Quick Note; later you tap Save to Today and the question waits in your daily note for review instead of being lost while you switch notes.

### Back to All Notes

- Open any handwritten note. A `‹ All Notes` button now sits at the top left; tap it to close the note and return to the library. It also appears when a note was opened from a folder or tag.

### Focus

- The upper toolbar now has a **Focus** button. Tap it to start a session; tap it again while running to reopen the Focus window.
- In the Focus window set **Focus Length** (Open Ended, 15/25/45/60/90 min, or a custom 5-minute step). While running, the note's HUD and the Focus pill show elapsed time and time left to the goal.
- **Sound** now adds Mountain Stream, Night Crickets and Campfire to the existing rain/ocean/noise choices.
- Focus Garden → tap a plant → **Focus on This Plant** starts a new session that resumes that plant's logged time and grows it toward the next stage after the session.

### Graph

- **Arrange** now has **Constellation** (golden spiral, newest in the middle) and **Link Layers** (hubs left, links fanning right). Nodes settle with a softer spring instead of snapping.
- **Customize → Nodes** now offers **Diamonds**, **Hexagons** and **Stars** besides glow dots, bubbles, cards and small dots.

### Today / Daily Note `[[links]]`

- In a text note, type `[[Physics]]` and tap the purple link while still in the editor — it opens the `Physics` note (and creates it if it does not exist). Tapping it in Preview works the same way.
- Today's recently edited list now keeps a short ID list instead of re-sorting on every redraw, and its rows slide in smoothly.

## Latest polish (29 Nov 2026)

- **Graph:** drag a note with your finger — it should follow the finger without the old trembling. Switch arrangements (Constellation, Link Layers) and confirm dots and lines travel together and settle softly.
- **Focus bar:** inside a note, drag the bar by its background to place it anywhere; tap `⌃` to fold it into a small clock, and tap the clock to unfold it. Its place and folded state are remembered.
- **Distraction:** open a thought in the jar and use **Shape** to choose `Auto`, `Paper Ball`, `Pebble`, `Leaf`, `Star`, `Cloud` or `Drop`. The token in the jar changes at once and keeps that shape after restart.

## Second pass (quick check)

- **graph:** drag dots again; they now follow the finger with no easing at all, so there is no tremor. Dragging a dot no longer pans the canvas. Arrangement changes apply directly.
- **distraction:** the Distraction Box now shows a shape strip at the top. Tap a shape to apply it to every waiting thought; new thoughts use the same choice from the Catch sheet.

## Infinite Canvas (postponed roadmap mission)

1. Sidebar → **Infinite Canvas** under Workspace. A board named `My Canvas` opens with a dotted field.
2. Pinch to zoom and drag the empty field to pan. Tap **+ Add Card** and try `Text Card`, `Handwriting`, `Note Card`, `Picture`, `PDF Page` and `Link`.
3. Drag a card to place it; tap it to select and open it (notes and PDF pages open the note, links open the URL).
4. Tap **Layers** to open the drawer. Add a layer, rename it, hide it with the eye, lock it with the lock, and drag layers to reorder back-to-front.
5. Select a card and use **Layer** in the drawer to assign it, and the stepper to rotate it. Hidden layers disappear; locked layers cannot be dragged.
6. Rename the board from the toolbar pencil. Everything is saved in `workspace.json` and included in backups.
7. Tap **Export PDF** and save the file to Files. Cards are packed whole into rows; if a card would cross the bottom of a page, it starts on the next page instead of being cut in half. This is the content-aware page-break mission from the roadmap.

## Reinstall command after 7 days

```bash
cd /Users/macos/Documents/InkPad/InkPad.swiftpm
xcodebuild -scheme InkPad -destination 'id=00008112-001E213A1E93A01E' -allowProvisioningUpdates build
APP=/Users/macos/Library/Developer/Xcode/DerivedData/InkPad-dvomxtkpcpbxglavhnwnblqiyjgz/Build/Products/Debug-iphoneos/InkPad.app
xcrun devicectl device install app --device FB9997CE-4771-5D00-8F3D-1C300CD8ABBE "$APP"
xcrun devicectl device process launch --device FB9997CE-4771-5D00-8F3D-1C300CD8ABBE com.mg554.inkpad
```
