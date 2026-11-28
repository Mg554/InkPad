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

## Reinstall command after 7 days

```bash
cd /Users/macos/Documents/InkPad/InkPad.swiftpm
xcodebuild -scheme InkPad -destination 'id=00008112-001E213A1E93A01E' -allowProvisioningUpdates build
APP=/Users/macos/Library/Developer/Xcode/DerivedData/InkPad-dvomxtkpcpbxglavhnwnblqiyjgz/Build/Products/Debug-iphoneos/InkPad.app
xcrun devicectl device install app --device FB9997CE-4771-5D00-8F3D-1C300CD8ABBE "$APP"
xcrun devicectl device process launch --device FB9997CE-4771-5D00-8F3D-1C300CD8ABBE com.mg554.inkpad
```
