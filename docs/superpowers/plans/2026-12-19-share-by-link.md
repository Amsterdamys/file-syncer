# Sharing a file by link: implementation plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A person with any browser on the same Wi-Fi downloads a file from a device with File Syncer, with a link and a six-digit code, and whoever listens on the Wi-Fi reads none of it.

**Architecture:** While a link is open, a small HTTP server of its own runs in an isolate. It hands out one page; everything else is sealed with a key that stands only in the link after `#`. The page (one document) asks for the code and unlocks the files in the browser. A controller in the app holds the link's life, and the pages draw it.

**Tech Stack:** Dart and Flutter as today; `dart:io` `HttpServer`; XChaCha20-Poly1305 in our own Dart; `@noble/ciphers` 2.5.0 in the page, bundled once with esbuild.

**Spec:** `docs/superpowers/specs/2026-12-19-share-by-link-design.md`, approved by the owner on 2026-12-19, who also said to go on building without another stop.

## Global Constraints

- One hour (`kLinkOpenFor`), five wrong codes (`kLinkTries`), six digits made anew for each link (`newCode`), one link at a time, no QR code.
- Port 8766 (`kLinkPort`), any free one when it is taken. Port 8765, the circle's key and what travels between one's own devices are not touched.
- The key, the code and the passes are secrets: never logged, never in a test's output, never in the address a server sees.
- Every text in `app/lib/src/l10n.dart` in English, Russian, Serbian; also those of the page in the browser.
- The page loads nothing from anywhere and has a policy that forbids it.
- Test first for Dart. The page, Kotlin and Swift are checked by running them.
- Commits: plain words, the noreply address, no push.

## Review Focus

1. The person opens the link in a messenger's browser and then again in their own: the code must work a second time. (Task 2, `the right code opens it a second time`)
2. The phone's Wi-Fi drops in the middle of a big file: the download goes on from the piece it had. (Task 2, `a file goes on from a piece`)
3. The file is changed or deleted while the link is open: the person is told, and gets no mixture of two files. (Task 2, `a file that changed is refused`)
4. A stranger on the Wi-Fi finds the port and sends rubbish, or sends a recorded request again: no try is used up, nothing is handed out. (Task 2, `what does not open is not a try`, `the same request twice is refused`)
5. The user leaves the app to paste the link into a messenger: on Android the link goes on working. (Task 5, `the phone is told while a link is open`; on the phone, Task 7)

---

### Task 1: Sealing, and what the page and the device agree on

**Files:** create `protocol/lib/seal.dart`, `protocol/lib/link.dart`; test `protocol/test/seal_test.dart`, `protocol/test/link_test.dart`.

**Interfaces, produced:**
- `Uint8List seal(Uint8List key, Uint8List nonce, List<int> plain, {List<int> purpose = const []})` and `Uint8List? unseal(...)`: XChaCha20-Poly1305, the purpose as additional data, the 16-byte tag at the end; `null` when it does not open.
- `class PieceSealer(Uint8List key, Uint8List salt, {List<int> purpose})` with `void seal(int piece, Uint8List buffer, int length, {required bool last})`: in place, the tag after the bytes. The nonce is the 16 bytes of salt, the piece's number (32 bits, little-endian), three zero bytes, and 1 for the last piece or 0.
- `kLinkPort`, `kLinkOpenFor`, `kLinkTries`, `kLinkPiece` (256 KB), `kLinkSalt` (16).
- `class LinkKey { bytes; LinkKey.random([Random]); String encode(); static LinkKey? decode(String) }`.
- `String linkTo(String host, int port, LinkKey key)`: `http://<host>:<port>/#<key>`.
- `int linkPieces(int bytes)` (an empty file has one), `int linkStreamLength(int bytes, {int from = 0})`.
- `Uint8List sealWords(Uint8List key, Map<String, Object?> words, List<int> purpose)` (24 random bytes, then the sealed JSON), `Map<String, Object?>? openWords(...)`; `kLinkAsk`, `linkAnswerTo(Uint8List ask)`, `linkFilePurpose(int file)`.

- [ ] Tests: the vectors of RFC 8439 (2.8.2) and of draft-irtf-cfrg-xchacha-03 (2.2.1 and A.3.1); 200 random lengths from 0 to 1000 against `pointycastle`'s ChaCha20-Poly1305; a changed bit anywhere does not open; another purpose does not open; pieces sealed in place equal `seal` with the nonce written out; two pieces that change places do not open; a last piece that is said not to be the last does not open.
- [ ] Tests: a random key has neither `-` nor `_` in a thousand draws and comes back through `decode`; `decode` of anything but 32 bytes is `null`; the link's text; the pieces and lengths of 0, 1, 262144 and 262145 bytes.
- [ ] Implement, run `dart test` in `protocol/`, commit.

### Task 2: The server

**Files:** create `receiver/lib/src/link_server.dart` (exported); test `receiver/test/link_server_test.dart` with a small client in the test.

**Interfaces, produced:**
- `class LinkFile({required String path, required String name, required int bytes, DateTime? changed})`
- `sealed class LinkEvent`: `LinkOpened(int browsers)`, `LinkWrongCode(int tries)`, `LinkGiving(int file, int sent, int bytes)`, `LinkGiven(int file)`, `LinkBroken(int file)`, `LinkFileGone(int file)`, `LinkOver(LinkEnd why)`; `enum LinkEnd { stopped, expired, tooManyTries }`
- `LinkServer.start({required List<LinkFile> files, required LinkKey key, required String code, required String page, required String policy, required String from, Duration openFor, int tries, int port, void Function(LinkEvent)? onEvent, DateTime Function() now, Duration stall, Duration askTimeout, Duration progressEvery, int maxConnections})`, `int get port`, `Future<void> close()`, `Future<bool> answers()` (asks itself).
- Routes: `GET /` the page; `POST /open` `{code}` → `{ok, pass, from, files: [{name, bytes}], left}` or `{ok: false, tries}`; `POST /file` `{pass, file, from}` → the stream, or 403, 409 (changed), 410 (over). 400 for what does not open or was seen before, 404 for anything else.

- [ ] Tests: the page with its policy and no name of a server; the right code gives names, sizes and the sender; a wrong one counts, the fifth closes; spaces in the code do not matter; what does not open is not a try; the same request twice is refused; a file arrives byte for byte (0 bytes, 1 byte, one piece exactly, several); a file goes on from a piece; two at once; a file that changed is refused; a pass of another link is refused; after the hour nothing new starts and what runs ends; `close` cuts at once; the right code opens it a second time; a reader that stands still is let go after `stall`; more than `maxConnections` are closed; a body that is too long is refused; the events come in order; nothing of key, code or names in any line.
- [ ] Implement, run `dart test` in `receiver/`, commit.

### Task 3: The page in the browser

**Files:** create `app/assets/link/page.html`, `app/assets/link/cipher.js`, `tool/make_link_cipher.sh`, `app/lib/src/link_web.dart`; modify `app/pubspec.yaml` (assets), `app/lib/src/l10n.dart`; test `app/test/link_web_test.dart`, `app/test/l10n_test.dart`.

**Interfaces, produced:** `({String page, String policy}) linkWebPage({required String html, required String cipher})`: puts in the cipher and the words of all three languages (`webWords(Strings)`), and makes a policy that allows exactly these scripts and styles by their SHA-256.

- [ ] Tests: nothing in the page points anywhere else (no `src=`, no `http` but the licence's); the policy's hashes are those of the scripts and styles; every language has every word; `</script` cannot come out of the words.
- [ ] Write the page: the key from `location.hash`; the code; wrong codes with the tries left; the files with **Download**; a picture up to 25 MB shown; progress; three further tries from the piece it had when the connection breaks; the line about **Keep** for kinds Chrome asks about; light and dark.
- [ ] See it in Chrome on the Mac, on the Android phone and in the iPhone simulator. Commit.

### Task 4: The link's life in the app

**Files:** create `app/lib/src/link_share.dart`, `app/lib/src/link_door.dart`; modify `controller.dart` (`LinkShare? links`), `send_controller.dart` (`takeDraft`), `events.dart`; test `app/test/link_share_test.dart`, `app/test/link_door_test.dart`, `app/test/send_controller_test.dart`.

**Interfaces, produced:**
- `class LinkSetup` (all that `LinkServer.start` takes, as plain values), `abstract class LinkDoor { int get port; Future<void> close(); Future<void> wake(); }`, `typedef OpenLink = Future<LinkDoor> Function(LinkSetup, void Function(LinkEvent))`, `openLinkApart` (an isolate).
- `class LinkShare extends ChangeNotifier`: `LinkView? get view`, `bool get shown`, `bool get open`, `Future<void> share(List<PickedFile>)`, `show()`, `hide()`, `stop()`, `done()`, `Future<void> again()`, `leftScreen()`, `Future<void> backOnScreen()`, `dispose()`.
- `LinkView`: `stage` (`opening`, `open`, `closed`, `failed`), `end`, `problem` (`noNetwork`, `failed`), `files`, `link`, `code`, `until`, `left`, `opened`, `wrong`, `giving`, `given`, `gone`, `moved`.
- `List<PickedFile> SendController.takeDraft()`: the list that is reviewed, handed over; its check ends, its page goes, its copies stay.
- `String? linkHost(Iterable<LocalAddress>)`: the home address to put in the link: Wi-Fi, then `en…`, then cable, then the rest; only private ones; `null` without one.

- [ ] Tests: what each event makes of the view; copies made for sending are deleted once the link is done with, not before; `again` gives another key and code for the same files; another address gives another link and says so; the hour seen from the app; a device without a network says so; the door in an isolate hands a file over for real.
- [ ] Implement, commit.

### Task 5: The app's pages, and the phone in the background

**Files:** create `app/lib/src/link_page.dart`; modify `popups.dart`, `home_panels.dart`, `recipients.dart` (`SendActions.onLink`), `home_screen.dart`, `desk_home.dart`, `window.dart`, `review_page.dart`, `shell.dart` and the four shells (`bool get sharesText`, `Future<bool> shareText(String)`, `Future<void> keepSharing(bool on, Strings s)`), `phone_main.dart`, `desktop_main.dart`, `awake.dart`; Kotlin `Engine.kt`, `Background.kt`, `ReceiveService.kt`, `MainActivity.kt`; Swift `Phone.swift`; tests `link_page_test.dart`, `home_panels_test.dart`, `recipients_test.dart`, `review_page_test.dart`, `phone_shell_test.dart`, `window_test.dart`, `home_screen_test.dart`.

- [ ] Tests: Home's link opens the chooser with no device ticked and then the page; the review's row hands the list over; the page shows the link, the code and the time, copies both, and says what happened; **Hide** leaves it open with a panel on Home that opens it again; **Stop sharing** ends it; a second link asks first; a closed link says why and offers a new one; the phone is told while a link is open and when it is over; the words fit in three languages at the smallest sizes.
- [ ] Implement, commit.

### Task 6: Activity

**Files:** modify `link_share.dart`, `activity_recording.dart`; test `app/test/link_share_test.dart`, `activity_page_test.dart`.

- [ ] A link that handed something over is one record: sent, to "By link", each file downloaded or not. No **Send again** for it. Tests for both. Commit.

### Task 7: Documents and the real devices

- [ ] `docs/decisions.md`, `docs/how-it-works.md`, `docs/open-items.md`, `docs/lessons.md`, `README.md`, `AGENTS.md`.
- [ ] All suites and analyzers; a fresh reader goes over the whole change, the server and the page first.
- [ ] On the test phone, the Mac and the laptop: share from each, open in the browsers of the others, a wrong code, the Wi-Fi off in the middle, the app left while a link is open.
