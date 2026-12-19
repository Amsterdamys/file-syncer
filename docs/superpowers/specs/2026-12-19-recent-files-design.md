# Recent files: design

Asked by the owner on 2026-12-19, with the word to build it at once
("think where it's best to put and you can implement it straight away").
What the owner said is marked **owner**; everything else is the
builder's call and can be changed.

## Why

**Owner:** "usually when you need to transfer something, most likely
it's recent files, and it could be anything: photos, documents, files,
videos. When you open media files, currently it only shows you photos and
videos. When you open the file finder, which is the browser of the phone,
it opens you the basic screen. But what you actually need is to see just
recent files, whatever it is, and send them. … another option along with
what we have currently … and it would open our own file browser, showing
only recent files, and that's it."

## What the user sees

**On Home**, **Recent files** is a wide, low card over the others under
**What to send**: it is the one used most, and the four cards keep their
places. In a computer's small window, where the cards are one row, it is
the first of them and says **Recent**. It is off with no device ticked,
as the others are.

**It opens a page of the app's own**, not a dialog of the system:

```
 <-  File Syncer
 Recent files
 2 selected · 4.9 MB                    Clear selection
 +-----------------------------------------------+
 | Today                                         |
 | [pic]  IMG_2031.jpg                       [x] |
 |        2.8 MB · 10:24 · Camera                |
 | [PDF]  Report.pdf                         [x] |
 |        2.1 MB · 09:50 · Download              |
 | Yesterday                                     |
 | [film] VID_0007.mp4                       [ ] |
 |        48 MB · 21:15 · Camera                 |
 +-----------------------------------------------+
 [ Cancel ]   [ Review 2 files ]
```

- The newest first, whatever kind they are, under the day they came:
  the 300 newest. A picture shows itself. Under the name: the size, the
  time, and the folder it lies in.
- A tap on a row ticks it. **Review 2 files** opens **Review before
  sending**, as every other way of choosing does.
- Coming back to the app with the page open looks again and keeps the
  ticks: a screenshot that was just taken is at the top.
- **Share by link** on a phone offers it too, beside **Files** and
  **Media**.

## What counts as recent

When a file was last changed **or came to this device**, whichever is
later: a photo that another device sent keeps the date it was taken, and
is still new here.

- **Android** asks the system's media store, which knows every file of
  the shared storage, by both dates. File Syncer already has the access
  it needs ("Allow file access").
- **A computer** looks into the user's own folders itself: Downloads,
  Desktop, Documents, Pictures, Movies (Videos), Music, and the folder
  for received files; on Windows where the user has put them. A Mac asks
  once for each of Desktop, Documents and Downloads. A folder it may not
  look into is named under the list.
- **An iPhone or iPad** lets no app list files: there is no such card.

Left out: hidden files and folders, half-written and temporary files,
empty files, the backups WhatsApp writes every night, what is inside an
app or a photo library, and folders of programs' source code
(`node_modules`, anything with a `.git`), which would fill the list with
files nobody sends.

## Not goals

A browser of all folders, a search, kinds to filter by, deleting or
opening files: "showing only recent files, and that's it".

## How it works

`Shell.recentFiles()` gives the list, `Shell.listsRecent` says whether
there is one. Android: `recentFiles` on the channel `screensync/phone`.
Computers: plain Dart in an isolate (`recent_files.dart`), so that a
large Documents folder does not hold up the window. The page is
`recent_page.dart`, of the same parts as **Edit selection**. Nothing is
kept, and nothing is sent anywhere by looking.
