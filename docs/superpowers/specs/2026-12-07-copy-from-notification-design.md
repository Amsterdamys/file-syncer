# Copy a received text from its notification: design

Approved by the owner on 2026-12-07 (they chose the first of two ways
shown to them, "1"), from a description in the conversation. What the
owner said is marked **owner**; everything else is the builder's call and
can be changed.

## Why

**Owner:** "when there is … text arriving on the phone … there is a
pop-up notification … and right in this pop-up I would like to have
buttons copy text so I don't have to open application because I'm working
in some application. and I need this text and to copy this text now I
need to switch to [File Syncer] and copy it there manually it's super
inconvenient … It's only needed on mobile platforms, Android, iOS."

Before this, the Android notification of a text said only "Text from
MacBook Pro · Tap to open". The text and its **Copy** were in the box
inside the app.

## What it does

- **The notification of a text has a Copy button** (Android). One tap
  puts the whole text on the clipboard, takes the notification away and
  closes the text's box inside the app. File Syncer is not brought to the
  screen: the user stays where they were.
- **The notification shows the beginning of the text** (**owner**: the
  first of two ways; the other kept the text out of the notification and
  copied blind). At most 300 characters, with "…" when there is more,
  shown whole when the notification is pulled open. Copy always takes the
  whole text.
- **On a locked phone it says "Tap to open" in place of the words.**
  The owner was told so when they chose. Found while building: Android
  does not do this by itself (its own setting shows everything on the
  lock screen unless the user turned that off), so the app does it.
  While the phone is locked or its screen is off the notification has
  no words; it gets them when the phone is unlocked and loses them when
  the screen goes off again. **Copy** is there in both states.
- **Everything else stays:** a tap on the notification itself opens the
  app at the box; the box still has Copy, Save as file and Close; a text
  that arrives while the app is on the screen makes no notification.
- **Only on Android.** An iPhone or iPad runs the app only while it is on
  the screen, so a text arrives there only into the open app, where the
  box with **Copy** is already in front of the user. There is never a
  notification to put a button on. (The owner asked for both; this was
  told to them before they chose.)

## Approaches

1. **The tap goes to the app, which copies** (chosen). The button sends a
   broadcast; Android's part tells Dart "Copy was tapped"; Dart answers
   the open text with Copy, exactly as its box does, and copies. The text
   never leaves the app's memory, and the box, the notification and the
   status line cannot disagree. This is how **Decline** and **Save** of a
   question already work. Cost: if Android had killed the app's process,
   the tap finds no text and only takes the notification away (the same
   moment in which "Tap to open" finds no box today).
2. **The notification carries the text and Android's part copies it.**
   Works with a dead process, but a text can be 1 MB and what a
   notification's button may carry is far smaller; and the text would
   lie in a second place.
3. **The tap opens the app, which copies and steps back.** Not what was
   asked: the user is pulled out of their app.

## How

- `phone_shell.dart`: `noticeText` makes what the notification shows (cut
  between whole signs). `showText` sends the notification with `copy`
  (the button's word) and `hidden` (what stands in for the text). The
  channel call `copyTapped` answers the open text with Copy.
  `copyText` no longer uses Flutter's clipboard, which works only while
  the app has a screen: it calls `copy` on the phone's channel.
- `in_app.dart`: remembers the open text's route; `answerText` closes it
  with an answer, wherever it lies among the boxes.
- `Notices.kt`: the button, the long form of the text; whether the
  phone is locked or its screen off when the notification is put up,
  and a receiver for screen off, screen on and "the user unlocked",
  which puts it up again quietly with or without the words (plus the
  public version, for a phone set to hide notifications' words
  anyway); `CopyReceiver` hears the tap.
  `Engine.kt`: `copy` puts a text on Android's clipboard and reports a
  failure, so that the app shows the text again (the existing rule).
- No new words: the button is the existing **Copy**, the stand-in the
  existing "Tap to open".
- Nothing changes in what travels between devices.

## Not done, on purpose

- No "Copied" message of the app's own: the notification going away is
  the sign, and Android 13 and later show their own clipboard note.
- No **Save as file** on the notification: not asked for.
- No unlocking needed for Copy on a locked screen: what is copied there
  can be pasted only after unlocking, and nothing of the text is shown.

## Built

On 2026-12-07. What was seen and what was not: `docs/open-items.md`,
"Copy on a text's notification".
