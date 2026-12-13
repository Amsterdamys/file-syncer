# The tutorial video inside the app: implementation plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** The 75-second tutorial plays inside the app, offered at the first start, from the main screen and from the settings.

**Architecture:** The three films, captions, posters and `manifest.json` are Flutter assets. `tutorial.dart` reads the manifest; `tutorial_page.dart` is one player page that talks to a small `FilmPlayer` interface, so that the page is tested with a fake and the real one wraps the `video_player` plugin.

**Tech Stack:** Flutter 3.47, `video_player` (Android, iOS, macOS) with a Windows implementation package, FFmpeg through `designs/video/export.mjs`.

**Spec:** `docs/superpowers/specs/2026-12-13-tutorial-video-design.md`

## Global Constraints

- Every text a user sees is in `app/lib/src/l10n.dart` in en, ru, sr; chapter titles come from the manifest (the spec's one exception).
- The film never starts by itself; it starts with the sound off.
- No internet for the film.
- Test first for Dart; native playback is checked by running, and what was not seen goes to `docs/open-items.md`.
- Three suites and analyzers clean at every commit.
- Target: the three films together 10 to 12 MB.

## Review Focus

- The player closed by the system's back gesture, or by the app being stopped: a phone must not stay in landscape. Test in Task 3.
- An arriving file's question while the film plays: the film pauses and the question is on top. Test in Task 4.
- A film that fails to open (a codec the device lacks): one line and a close button. Test in Task 3.
- The app's language changed while the page is open: the next opening plays the new language (no live switch needed). Test in Task 2.
- Text at x2 in Russian on a 320-wide phone for the new button and row: no cut word. Test in Task 4 with `fit.dart`.

---

### Task 1: The files

**Files:** `designs/video/**`, `.agents/**`, `app/assets/tutorial/**` (brought from the main checkout, where other agents left them untracked, with their edits to `AGENTS.md` and `docs/open-items.md`); modify `designs/video/export.mjs`, `app/pubspec.yaml`.

- [ ] Copy the folders into this worktree; leave out `node_modules`.
- [ ] In `export.mjs`, raise the playback copies' CRF and lower the audio rate until each film is 3 to 4 MB; run `npm run assets` and `npm run check`.
- [ ] Make stills at 10 s, 30 s, 45 s and 65 s from the old and the new English copy, side by side, for the owner.
- [ ] Add `assets/tutorial/manifest.json` and the three language folders to the pubspec's assets.
- [ ] Commit. Masters (`designs/video/*.mp4`, 61 MB) go into git only if the folder's `.gitignore` does not already leave them out.

### Task 2: Reading the manifest

**Files:** create `app/lib/src/tutorial.dart`, `app/test/tutorial_test.dart`.

**Produces:**
```dart
class Chapter { final Duration start; final String title; }
class Film { final String video, poster, captions; final Duration length; final List<Chapter> chapters; }  // asset paths
String filmKey(Lang lang);                       // en, ru, sr-Latn
Future<Film> loadFilm(AssetBundle bundle, Lang lang);
String clock(Duration at);                       // 0:27
```
- [ ] Tests: `filmKey(Lang.sr) == 'sr-Latn'`; the real manifest gives eight chapters per language, the first at zero, length 75 s, paths under `assets/tutorial/`; every named asset exists on disk; `clock(Duration(seconds: 75)) == '1:15'`. RED, then code, GREEN, commit.

### Task 3: The player page

**Files:** create `app/lib/src/film_player.dart` (the interface and the `video_player` wrapper), `app/lib/src/tutorial_page.dart`, `app/test/tutorial_page_test.dart`; modify `pubspec.yaml`, `l10n.dart`.

**Produces:**
```dart
abstract class FilmPlayer extends ChangeNotifier {
  Future<void> open(Film film);           // throws when it cannot play
  bool get playing; Duration get position; String? get caption; Widget view();
  Future<void> play(); Future<void> pause(); Future<void> seek(Duration to);
  Future<void> setSound(bool on);
}
class TutorialPage extends StatefulWidget {
  const TutorialPage({required this.app, this.player, this.turn = true});
  static Future<void> open(BuildContext context, AppController app);
}
```
New l10n keys: `tutorialTitle` ("How to use File Syncer"), `tutorialSteps` ("Steps"), `tutorialSoundOn`, `tutorialSoundOff`, `tutorialCaptions`, `tutorialFailed` ("This video can't be played on this device."), `play`, `pause` if absent.

- [ ] Tests with a fake player: the poster and a play button show and `play` was not called; play calls `setSound(false)` first; the sound button toggles and the choice is kept for the next page in the same run; **Steps** lists the chapters and a tap seeks to its start; captions off at first, on shows `caption`; with `turn` on a phone, landscape and immersive are set on open and portrait and the bars put back on dispose (system-channel calls recorded); `AppLifecycleState.paused` pauses; `open` throwing shows `tutorialFailed` and a close button.
- [ ] Code; add `video_player` and the Windows package; GREEN; analyzers; commit.

### Task 4: Where it is offered

**Files:** modify `circle_screens.dart` (the first start's card), `home_screen.dart` and `ios_shell.dart` if it has its own bar, `desk_home.dart`, `phone_settings.dart`, `desk_settings.dart`, `symbols.dart` if a "?" drawing is needed, `l10n.dart`; tests beside each.

New keys: `watchTutorial` ("Watch how it works · 1 min"), `tutorialRow` ("How to use File Syncer (video)").

- [ ] Tests: each of the three places shows its control on phone and computer and a tap pushes `TutorialPage`; when `app` shows a question (the arrival page) the film pauses; the new button and row keep whole words in ru x2 at 320 wide. RED, code, GREEN, commit.

### Task 5: Seen running, documents, test version

- [ ] Android emulator (`fs_redesign`), iPhone simulator, a second Mac copy, the laptop: the film opens from each place, plays, turns the phone, sound button, steps, captions; write what was and was not seen into `docs/open-items.md`.
- [ ] `README.md` (one paragraph), `docs/how-it-works.md` (the parts), `docs/decisions.md` (inside the app, sound off, no update mention yet), `AGENTS.md` rule 7's exception and the test counts.
- [ ] Build the test version 2.0.9 (build 8) and report sizes against 2.0.0. Installing waits for the owner's word; the release would be 2.1.0+9.
