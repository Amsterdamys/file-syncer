# The tutorial video inside the app: design

Asked by the owner on 2026-12-13. Status: approved by the owner on 2026-12-13 ("Yes, alright"), with the sound button added.

## Why

A new user does not know the steps of 2.0: one first device, **Add a
device**, six digits, then sending. A 75-second film that shows them
exists in English, Russian and Serbian (`designs/video/`, made by other
agents; playback copies in `app/assets/tutorial/`, with captions, a
poster and eight chapters each, listed in `manifest.json`). The owner
wants it offered at the first start and always one click away.

## Goals

- The film is inside the app and plays with no internet (the owner's
  choice: "The video lives inside our app").
- It is offered on the first start, reachable from the main screen at
  any time, and from the settings.
- On a phone it plays in landscape, filling the screen (the owner's
  wish).
- The three films together add about 10 to 12 MB to a download, not 32:
  they are exported smaller, and the owner compares stills of before
  and after ("if it will look the same ... then it's fine").

## Not now

- A mention of a video after an update. The owner: for the future, when
  there are films about single features. The update question is shown
  by the old app, which cannot hold the new film.
- Films per device pair. The one film (Android to Windows) is shown on
  every device.

## Must not happen

- The film starts by itself, or its sound plays without the user asking.
- A phone stays in landscape after the player is closed.
- The app reaches for the internet for the film.
- An arriving file's question is hidden behind the film.

## Approaches

1. **Flutter's `video_player` with a Windows add-on (chosen, the
   builder's call).** Uses each system's own decoder; adds almost
   nothing to the app's size; reads the WebVTT captions itself.
2. `media_kit` (libmpv): one player everywhere, but about 25 MB of
   libraries per app. Against the size goal.
3. Write the file out and open it in the system's player: no code to
   speak of, but it leaves the app, cannot turn the phone, and has no
   steps or captions switch.

## What is built

- **The files.** `designs/video/export.mjs` gets a smaller setting for
  the playback copies (the builder picks the numbers: target 3 to 4 MB
  each at 1280 x 720, music at a lower rate), run with `npm run assets`
  so that `manifest.json` stays true. Stills at the same seconds, before
  and after, go to the owner. `app/assets/tutorial/` joins the pubspec's
  assets and git; `designs/video/` and `.agents/` are committed as the
  other agents left them (masters included or not: the builder checks
  the folder's `.gitignore` and the size, and asks nothing of the owner
  unless the masters would add more than 100 MB to the repository).
- **The player page**, one widget for phone and computer:
  - the film of the app's language (`Lang` to `en`, `ru`, `sr-Latn`),
    its poster until it plays;
  - close, play/pause, a time bar, time as `0:27 / 1:15`, a captions
    switch (off at first), a **Steps** list of the manifest's chapters
    that jumps to each;
  - a sound button in the same bar: **the film starts with the sound
    off** (the owner's wish; the sound is only music), one press turns
    it on, and the choice holds until the app is closed;
  - on Android and iPhone the page turns the screen to landscape and
    hides the system bars, and puts both back when it closes, however
    it closes; on an iPad and on a computer nothing is turned;
  - it pauses when the app goes to the background, and when the app
    shows an arriving file's question (which appears above it);
  - a film that cannot be played says so in one line with a close
    button; the app goes on.
- **Where it is offered:**
  - first start: on the "Connect your devices" card, a secondary button
    "Watch how it works · 1 min", under the two choices;
  - main screen: a "?" button in the top bar beside Settings, phone and
    computer, with the tooltip "How to use File Syncer";
  - settings: a row "How to use File Syncer (video)", on the phone and
    the computer.
- **Words** in `l10n.dart` in the three languages. The chapter titles
  come from the manifest, which is already in the three languages: this
  is the one more kind of text outside `l10n.dart`, to be written into
  rule 7.
- **Tests first** for the Dart: the language choice, the manifest's
  reading, the three entry points, the orientation put back, the pause
  on a question. Playback itself is native: seen on the Android
  emulator, the iPhone simulator, the Mac copy and the laptop, and what
  was not seen goes to `docs/open-items.md`.
- **Release:** 2.1.0, after a test version on the owner's devices.
  Nothing that travels between devices changes.

## Left to the builder

The Windows add-on (which one works with the laptop's Flutter), the
exact export numbers, the look of the controls within the approved
design's style, where exactly the settings row sits.
