# Lessons: what went wrong, and the way out

Everything here was met while building File Syncer. Each entry says what
happens, why, and what to do. The last part has the recipes for checking a
build on real devices without disturbing the owner's own set-up.

## When a device is "not found"

Check in this order; it is the order of how often each was the cause.

1. **A VPN is on.** A VPN app on the phone sent traffic for the home
   network into its tunnel: the phone reached the internet but not the Mac
   or the router. Mac to phone worked, phone to Mac timed out. The app now
   notices a tunnel interface (`tun`, `tap`, `ppp`, `wg`, `ipsec`) and says
   so. Fix for the user: turn the VPN off, or exclude File Syncer in the
   VPN's split-tunnelling settings.
2. **The devices do not share the key** (since 2.0): one was never added,
   or one of them started over or joined other devices. Add it again with
   **Add another device**. Or one device still has version 1: a 2.0 device lists
   it as "update File Syncer there" when it had the same code, and does
   not find it otherwise.
3. **The app is not running there.** On the Mac: is the menu bar icon
   present. On the phone: is "Ready to receive" among the notifications.
4. **macOS has not been allowed to use the local network**
   (System Settings › Privacy & Security › Local Network).
5. **The network does not carry announcements.** Reported by a user on
   2026-12-07: a Windows PC on a cable and phones on Wi-Fi, nothing
   listed in either direction, while the addresses reached each other.
   Announcements are multicast, and some routers keep that from crossing
   between cable and Wi-Fi. Since that day the app also asks every
   address of the home network directly (`docs/how-it-works.md`,
   "Finding each other"), which needs the new version on both devices.
   Not confirmed on that user's network (`docs/open-items.md`).
6. **The network itself.** Once, for about three minutes after an update,
   the phone got no announcement answers from the Mac and one connection
   timed out, while ping worked both ways. It then worked with no change.
   Cause never found. Another time the first two requests to the phone
   after an update got no answer and the next eight did. If it recurs,
   capture the exact error before retrying.
7. **The device's app was installed afresh.** It made itself a new id,
   and the devices that had chosen it keep the old one, which is never
   found again: the list showed the same name twice, once "not found"
   (the owner's Xiaomi, one of their phones, 2026-12-10). The phone's
   own record of the first install gives the day:
   `adb shell dumpsys package dev.screensync.screensync | grep firstInstallTime`.
   From 1.6.0 a search puts the found device in the old one's place by
   itself (`docs/decisions.md`, "a device that comes back under a new
   id"); before, untick the old one and tick the new.

How to see what is announced, from a Mac:

```sh
dns-sd -B _screensync._tcp            # lists device ids that announce
dns-sd -L <device id> _screensync._tcp  # shows the port and name=… v=2 circle=…
```

Two devices of 2.0 see each other only when their `circle=` values are
equal (and then only once each has proved the key over TLS). A `code=`
value and no `v` is a device of version 1.

How to see whether a device listens: since 2.0 it speaks only TLS, with
a certificate no system trusts, so `curl -k https://<address>:8765/who`
answers with its id, its name, `v` and its `circle` tag (and `join` while
**Add another device** is open), without a bearer. Any other unknown path is
`404`, and a known one without the circle's bearer `401`. A device of
version 1 answers plain `http://` only. The tag is not secret; the key
and the bearer are, and no command here may print them.

## macOS

- **A changed app icon stays the old one in notifications for a while.**
  After the icon turned blue (2026-12-25) the app in Applications had
  the new icon (`sips -s format png "<app>/Contents/Resources/AppIcon.icns"`
  shows it), and a banner still showed the violet one: macOS keeps its
  own copy. Tried: `touch` on the app, `lsregister -f` on it, and
  `killall NotificationCenter` (it starts again by itself). Whether
  that was enough was not seen; signing out and in is what is left.

- **A second `flutter build macos --release` over the first breaks the
  app's seal** (2026-12-19). It puts the new parts in and leaves the
  signature of the whole as it was: `codesign --verify --deep --strict`
  says "nested code is modified or invalid". Seen before it was installed
  anywhere. `install_mac.sh` and `package_mac.sh` delete the old build
  first and look at the seal afterwards; whoever builds by hand does the
  same: `rm -rf "build/macos/Build/Products/Release/File Syncer.app"`.
- **A window that never appears means Dart never starts.** Flutter starts
  its engine when the view first shows. An app started hidden (at login)
  would do nothing. The app starts the engine itself in `AppDelegate`.
- **An unanswered notification banner counts as "denied"** after about 30
  seconds, and macOS remembers it per bundle id, also across rebuilds. The
  window shows a hint; the user fixes it in System Settings › Notifications.
- **A rebuilt app is a new app to the privacy system.** With ad hoc
  signing, every build has a new signature, and macOS asks again about the
  Documents folder. Until the user answers, any file call into that folder
  blocks. The receiver once swept the folder at start with a blocking call,
  which froze the whole app behind the prompt (black window, not
  listening). The sweep is asynchronous now. Do not add blocking file calls
  on the start-up path.
- **Starting a build copy disturbs the installed app.** A copy run from the
  build folder made macOS ask the Documents question again, also for the
  installed app, and repointed "Start at login" to the copy. Spotlight
  lists a build copy as a second "File Syncer". `tool/install_mac.sh`
  deletes the build copy after installing; do the same after a test.
- **Starting any copy silences the copy that is already running.** At its
  start the app removes announcers left by a crash with
  `pkill -f 'dns-sd -R … _screensync._tcp'`, which also ends the announcer
  of a copy that is alive. So a test copy cannot run beside the installed
  app, not even under another bundle id or home folder: the installed app
  would stop being found until it is restarted. Stop the installed app
  first and open it again afterwards, with the owner knowing.
- **Quitting by signal leaves the announcer running.** The Mac announces
  through a `dns-sd` child process. `pkill` ends the app without its
  clean-up, and the child stays, announcing a device that is gone. The app
  removes stale announcers at its next start. After testing a copy, check
  with `pgrep -fl "dns-sd -R"`.
- **Only one copy can listen.** Port 8765 belongs to whichever copy started
  first; the second shows "Port 8765 is in use".
- **A background app cannot bring Finder forward** by selecting files in
  it. "Show them in Finder" selected the files behind the user's current
  app. The fix: also open Finder with activation.
- **A click on a notification activates the app,** which would show the
  window through the "reopen" handler. The notification click must not show
  the window.
- **The "ask" panel must not take the keyboard.** A normal window took
  focus, and Return meant Save: a file could be saved without the user
  meaning it. It is a non-activating panel with no default key, shown above
  other apps.
- **Stopping the app from a script:** `pkill -x "File Syncer"`. An
  AppleScript "quit" needs the Automation permission and can start the app
  it is asked to quit.
- **Mac builds use Swift packages,** no CocoaPods needed.
- **A screenshot of a covered window can be a stale frame.** A captured Mac
  window once showed the wrong radio button: an animation frozen while the
  window was hidden. Bring the window forward before capturing.
- **Light-mode screenshots on a Mac in dark mode** need both launch
  arguments: `-AppleInterfaceStyle Light -NSRequiresAquaSystemAppearance YES`.

- **A Flutter app's window cannot be read or pressed from a script on
  this Mac.** To the accessibility interface the window is the title
  bar's three buttons and one empty group, also after
  `AXEnhancedUserInterface` is set on the app, which is how a screen
  reader asks. A click handed to the app alone (`CGEvent.postToPid`,
  which leaves the pointer where it is) is ignored. A real click takes
  the owner's pointer and keyboard: not done. A picture of the window
  works (`screencapture -l`). **From inside the app it works:** a
  throwaway build presses its own buttons and draws its own window
  ("Take pictures for `designs/`", below).
- **Reading an app through the accessibility interface, start at its
  windows** (`kAXWindowsAttribute`), not at the app: the app's first
  child is the menu bar, and the Apple menu in it lists the user's
  recent documents and apps. Keep such output out of documents.
- **An app that came through a browser is marked by macOS as
  downloaded** ("quarantine"), the app and every file in it: `xattr -p
  com.apple.quarantine <app>` shows the mark, and it is what makes
  macOS refuse the published app until **Open Anyway**. `xattr -dr
  com.apple.quarantine "/Applications/File Syncer.app"` takes it off
  everything inside, and the app then opens like one built here (done
  on the owner's Mac at their word on 2026-12-08, for the published
  1.3.0). `spctl --assess` goes on saying "rejected" for an app without
  an Apple Developer ID: that is what it says of every such app, and
  without the mark nothing asks it.

- **The Mac copy's native panels can be pressed through
  Accessibility:** `AXPress` on a button of the panel (System Events, or
  a small Swift tool with `AXUIElementPerformAction`), with the Terminal
  allowed under Privacy & Security › Accessibility. The native pass of
  2026-12-12 pressed **Save**, **Decline**, **Copy** and **Close** of a
  hidden copy's panels so. Find the copy's window by its process id, not
  by name: the owner's app has the same name.

### A share extension, and a title bar that does nothing (2026-12-26)

- **An app without an Apple certificate can have a Share extension.** It
  must be in a sandbox and signed after its Info.plist is final; signed
  "to run locally" is enough. `pluginkit -m -v -i <id>` shows it: `+` is
  switched on, nothing before the id is off, which is how it starts.
  `pluginkit -e use -i <id>` switches it on.
- **`kLSAppDoesNotClaimTypeErr` ("sandboxed callers only")**: the
  extension may open the app with files only if the app claims such files
  in `CFBundleDocumentTypes`. The rank "None" is enough.
- **Try it without a click:** `NSSharingService.sharingServices(forItems:)`
  lists what the menu would, and `perform(withItems:)` runs it, from a few
  lines of Swift. Use a copy of the app with another bundle id for app and
  extension, or macOS mixes it up with the installed one. A copy in a
  temporary folder is not found by itself: `pluginkit -a <the .appex>`,
  again after each `lsregister -f`. Afterwards `pluginkit -r` and
  `lsregister -u`.
- **`log show` prints `<private>` for `NSLog`** of an extension: use
  `Logger` with `privacy: .public`. In zsh `log` is a builtin:
  `/usr/bin/log`.
- **`titlebarAppearsTransparent` takes the double-click away** from the
  title bar (macOS 27): the window handles it itself.
- **The Edit menu takes ⌘V before Flutter hears of it.** A key that a menu
  has must be answered in Swift too; a menu item that is off makes the key
  do nothing at all.
- **Keys and clicks inside a copy, without the owner's keyboard or
  clipboard:** a small library loaded with `DYLD_INSERT_LIBRARIES` into a
  debug build, which sends `NSEvent`s to the window and swaps
  `NSPasteboard.general` for a private one.
- **On Windows, keys sent with `SendKeys` ("^v") from PowerShell do not
  reach Flutter as Ctrl+V**: use `keybd_event` with the scan codes too.
- **An `await` on a method channel inside `testWidgets` can hang** until
  the test's ten minutes are over: test a channel in a plain `test`.

## Android

- **`flutter install` uninstalls first** and wipes the app's data. Always
  `adb install -r`.
- **Two fingers, or two quick taps, do not come from `adb shell input`:**
  it has one finger and takes too long between two taps. On an emulator
  with `adb root`, write the touches straight to the screen's device with
  `sendevent` (type B protocol: a slot and a tracking id for each finger),
  all in one script sent at once. `getevent -pl` names the device and the
  largest coordinates.
- **`permission_handler` 13 needs compileSdk 37.** The app is pinned to
  `^12.0.3`, which works with Flutter's defaults.
- **All-files access cannot be granted in package mode from the shell.**
  For the emulator: `adb shell appops set --uid dev.screensync.screensync
  MANAGE_EXTERNAL_STORAGE allow`. (For versions up to 2.7.0. Since
  2026-12-22 the app asks for no access to all files, and there is
  nothing to grant: "Without access to all files" below.)
- **The permanent notification must be posted again once notifications are
  allowed.** On first launch it is posted before the permission exists and
  is dropped.
- **Android groups the app's notifications on its own.** The permanent one
  has its own group so that it does not fold together with questions. A
  question uses the big-text style so its sentence is not cut off.
- **A received file is invisible to the gallery** until it is handed to the
  media index.
- **Leaving the app does not stop a Flutter app's server by itself.** After
  Home and 30 seconds, a test app still answered. "Receives only while on
  screen" (the switch off) therefore needs an explicit stop; and stop and
  start must take turns, because a phone leaves and returns faster than a
  port closes.
- **A device sees its own announcement** when it browses. It must be left
  out by id.
- **The emulator finds the Mac through Bonjour**, and reaches the Mac's
  loopback at `10.0.2.2`. To reach the emulator's app from the Mac, forward
  a port: `adb forward tcp:<local> tcp:8765` (remove it afterwards).
- **After an update from a very old version the app may not start by
  itself.** The version before background receiving never stored the
  switch, so nothing started until the app was opened once.
- **Xiaomi phones stop background apps by their own rules.** If the phone
  stops being found: Settings → Apps → File Syncer → Autostart on, Battery
  saver → No restrictions. Whether this is needed on the owner's phone
  after a restart is not confirmed (see `docs/open-items.md`).
- **HONOR freezes the app about five seconds after it leaves the screen,**
  foreground service or not. Measured on Android 17 on 2026-12-01, with the
  app only sent to the background, still in the recent apps: the process
  stays alive and the permanent notification stays, but the process's
  `cgroup.freeze` turns to 1 and the receiver answers nothing, not even
  after 20 seconds, until the app is opened again. All permissions were
  granted. An exemption from battery optimisation changed nothing. The
  suspected way out is the phone's own switch, which adb cannot read or
  set: Settings → Apps → App launch → File Syncer → manage manually, with
  "Run in background" on. **Confirmed on 2026-12-23** (MagicOS 11,
  Android 17): with it the app stays unfrozen and answers with the
  screen off, and is gone from `ProxyJobList`.
  The same on 2026-12-07 with version 1.2.0 (MagicOS 11): frozen between
  4 and 8 seconds after Home. The phone's own power manager shows that
  it has the app in hand: `adb shell dumpsys pgservice` lists it under
  `ProxyJobList`. The frozen flag is read with the process's numbers
  from `adb shell 'ps -A -o PID,UID,NAME | grep screensync'`.
- **Who ended the app, and when:** `adb shell dumpsys activity exit-info
  dev.screensync.screensync` keeps the last sixteen ends with their
  reasons. On the HONOR `iAwareR[LowMem](fg-service)` is the phone's own
  memory manager ending the app, foreground service and all; nothing
  starts it again. A frozen app shows in `adb shell netstat -ltn` too:
  the listening port has a number in its second column, the connections
  that wait and are never taken.
- **How to see whether a phone's receiver is alive,** without the token:
  `adb forward tcp:18765 tcp:8765`, then `curl -m 3 -s -o /dev/null -w
  '%{http_code}' http://127.0.0.1:18765/x`. `404` means the receiver
  answers; `000` means it is frozen or gone. For the freeze itself:
  `adb shell cat /sys/fs/cgroup/apps/uid_<uid>/pid_<pid>/cgroup.freeze`.
  Remove the forward afterwards.
- **The phone is held sideways too.** Two real defects came from that: the
  status line was cut off, and the Send text box was squashed to nothing by
  the keyboard. The main screen scrolls now and the box shrinks.
- **The phone drops off USB now and then.** Check `adb devices` before
  every install.
- **Installing over Wi-Fi works as well as over the cable.** On the phone:
  Developer options → Wireless debugging on, same Wi-Fi as the computer. A
  phone that was paired with this computer before (`adb pair`, once) is
  found by adb by itself: `adb devices` lists it under a name that ends in
  `_adb-tls-connect._tcp`. Then `adb install -r` as usual; 53 MB took a
  few seconds.
- **`adb` may not be on the PATH.** It is in the Android SDK:
  `~/Library/Android/sdk/platform-tools/adb` on a Mac.
- **An app that installs its own update goes through three of Android's
  screens the first time** (seen on Android 15, emulator; `Update.kt`
  uses a `PackageInstaller` session). A dialog: "your phone currently
  isn't allowed to install unknown apps from this source", with
  **Settings**. Then the page "Install unknown apps" with one switch.
  The moment the switch is turned on, Android itself comes with "Do you
  want to update this app?" over that page: no Back is needed, and a
  Back there, like a tap beside the dialog, counts as no. After
  **Update** the app is replaced and the user is left on that settings
  page.
- **Once that switch is on, Android 15 updates the app without any
  question** when the session asks for it (`setRequireUserAction` with
  `USER_ACTION_NOT_REQUIRED` and the permission
  `UPDATE_PACKAGES_WITHOUT_USER_ACTION`): the app just closes. Android
  promises this to no app; expect the question.
- **Android ends the app when it replaces it,** whichever way. The
  broadcast `MY_PACKAGE_REPLACED` then starts the app's process again
  and with it the service that receives (`BootReceiver`); the screen
  stays closed until the user opens it.
- **A no to Android's install question comes back as
  `STATUS_FAILURE_ABORTED`** to the session's `PendingIntent`. That
  intent must be mutable (Android fills in how it went) and name the
  receiver's class.
- **An emulator's clock can be moved** to see what an app does a day
  later: `adb root`, `adb shell settings put global auto_time 0`,
  `adb shell date MMDDhhmmYYYY.SS`. Put it back afterwards
  (`auto_time 1`, the Mac's time, `adb unroot`).
- **`run-as` does not work on a release build** ("package not
  debuggable"): its private files cannot be looked at.
- **Android shows what a notification says on the lock screen, by
  default** (seen on Android 15: "show sensitive content when locked"
  is on). `VISIBILITY_PRIVATE` with a public version hides the words
  only on a phone whose user turned that off. An app that must not
  show words on a locked phone has to leave them out itself: ask
  `KeyguardManager.isKeyguardLocked` and `PowerManager.isInteractive`
  when it posts, and post again (with `setOnlyAlertOnce`, or it rings
  twice) when the screen goes off and when the phone is unlocked.
- **"The user unlocked the phone" (`ACTION_USER_PRESENT`) does not reach
  a receiver registered as not exported.** It is sent by Android's lock
  screen, which is another app to Android; `SCREEN_ON` and `SCREEN_OFF`
  come from the system itself and do arrive, which makes it look as if
  the receiver worked. Register it exported: all three are words only
  Android may say, so nothing else can reach it. Found with one log
  line that printed each word as it arrived.
- **A button of a notification that sends a broadcast works on the lock
  screen without unlocking,** and from an app that has no screen. It
  cannot open a screen (Android 12 and later refuse that from a
  receiver), which is right for a button that must leave the user where
  they are.
- **An app without a screen may write the clipboard, not read it.**
  `ClipboardManager.setPrimaryClip` from the application's context
  worked with the app swiped out of the recent apps (Android 15).
  Android 13 and later show their own note of what was copied; not on
  the lock screen.
- **Flutter's own clipboard needs the screen.** `Clipboard.setData` is
  answered by the part of Flutter that belongs to the activity. With no
  activity (the engine kept by a service) Flutter's Android code
  returns without answering, so the Dart call never ends: read in the
  compiled class (`javap -c` on `PlatformChannel$1`: "handler is null →
  return"), not tried. Copy through the app's own channel instead.
- **A phone without a cable: Android's wireless debugging.** Settings →
  Developer options → Wireless debugging (Russian: «Для разработчиков» →
  «Беспроводная отладка»), with the phone on the Mac's Wi-Fi. A phone
  that had allowed this Mac over a cable before needed no pairing: `adb
  devices` listed it by itself within seconds of the switch (a HONOR
  with Android 17, 2026-12-10), and `adb install -r` worked as over the
  cable. `adb mdns services` says whether a phone offers it at all. A
  phone that is only "on Wi-Fi" is not reachable: say so to the owner
  at once, with the switch's name. A phone that never allowed this Mac
  must be paired once (**Pair device with pairing code**, then
  `adb pair`). **The switch as a tile** in the quick settings panel, so
  that the owner turns it on and off in one tap: the small app in
  `tool/wireless_debug_tile/`, with its README.
- **"App not installed" and nothing more, on a Samsung** (One UI 8.5,
  the published 1.3.0, 2026-12-07). Android's box for every failed
  install: it names no reason. Check the published file first
  (`apksigner verify`, `aapt2 dump badging`, `zipalign -c -P 16 4`, and
  the size on the phone against the release's). It was sound. Samsung's
  **Auto Blocker** (Settings → Security and privacy; on by default on
  newer phones) stops every app that comes from no store, and an app it
  let in once cannot be updated while it is on. The owner was told so,
  and later said only that it installed after downloading again: which
  of the two helped is not known. With the phone on a cable, `adb
  install -r` names the real reason (`INSTALL_FAILED_…`).

- **An app's one task is known to Android by the intent that made it.**
  A task that an activity of the app made with another intent than the
  launcher's (a share passed on with an action of its own) was a second
  File Syncer in the recent apps once the first had no screen left: the
  recent apps fold entries only when action, categories and component
  are the same (`Intent.filterEquals`; extras and flags do not count).
  Start the app's screen with `MAIN` and `LAUNCHER`, as the launcher
  does, and carry what is new in extras. Seen with `adb shell dumpsys
  activity recents`.
- **Leave to read a shared address can be passed on.** The leave a
  sharing app gives ends with the activity that was handed the intent.
  That activity can start another with the same addresses in the
  `ClipData` and `FLAG_GRANT_READ_URI_PERMISSION`: Android gives the
  leave on, because the giver holds it (seen on the emulator: a picture
  that could not be read without leave was read after it was passed on
  so). Without holding it, `startActivity` is said to throw
  `SecurityException` (read in Android's source, not seen): the app
  catches it and starts without the flag.
- **`am start --grant-read-uri-permission` gives leave only for the
  intent's own address (`-d`)**, not for one in an extra: a real app's
  `startActivity` copies `EXTRA_STREAM` into the `ClipData`, `am` does
  not. To play a share with leave from the shell, name the address
  twice: `-d <uri> --eu android.intent.extra.STREAM <uri>`. `am` has no
  way to put several addresses into one extra: several things are
  shared from the emulator's Files app (long press, taps, the share
  sign), with `adb shell uiautomator dump` to find where to tap.
- **Android tells Dart things before Dart is ready for them.** A call
  on a method channel made while the Dart side has no handler yet is
  kept by Flutter and handed over when the handler is set. For a share
  that started the app this was, by all signs, before the settings were
  read: the share was held as if no device were ticked, though one was.
  Ask for what waits when the app is ready, and take it once.
- **Leave to read an address seems to open the file's path too**
  (Android 15, emulator): with all-files access taken away, a picture
  shared with leave was listed with its size and no copy was made of
  it, so it was read by its path in the shared storage; without leave
  neither the path nor the address could be read.
- **Taking all-files access away with `appops` seems to end the app's
  process**: the app was as after a new start afterwards, and what it
  had held was gone.
- **A stream with no path, to see a copy being made:** a contact as a
  card, `content://com.android.contacts/contacts/as_vcard/<lookup>`
  (make a contact with `content insert`, read `lookup` with `content
  query`). Pictures and downloads all have paths.

- **Android's per-app language** (Settings › Apps › File Syncer ›
  Language, or `adb shell cmd locale set-app-locales
  dev.screensync.screensync --locales ru`) is how the native pass
  changed the language the app sees. Up to the fix of 2026-12-12 the app
  read the system's languages once, when it built, and took a change
  only after leaving with Home; since then it follows a change while it
  runs (`didChangeLocales`). A change in Android's own Settings by a
  person was not tried.

### Without access to all files (2026-12-22)

Seen on the emulator (Android 15) and on a Xiaomi (MIUI), with the
permission for all files taken out of the app.

- **An empty folder may be Android's fault, not the folder's.** On the
  HONOR on 2026-12-24 a rule said "Up to date" while new files lay in
  its folder: the system's service for folders
  (`com.android.externalstorage`) listed every folder as empty, without
  an error. The quick proof is the system's folder chooser itself
  (**Folders** on Home opens it): "No items" at the top of the phone
  means the service, not the app. `adb shell content query` on the
  children of a folder proved nothing: it was empty on that HONOR and
  gave an error on the Xiaomi, and what it gives on a healthy HONOR is
  not known. `dumpsys activity exit-info
  com.android.externalstorage` tells when the phone ended the service.

- **What a path still does.** The app makes files of every kind, and
  folders, in `Download` and `Documents` and in the folders inside
  them. In `DCIM` and `Pictures` it makes only pictures and films: a
  half file (`….screensync.part`) is refused there, so nothing can be
  received into them. A folder of its own beside those, at the top of
  the storage, it cannot make.
- **Whose file it is decides the rest.** The app opens, changes and
  deletes only what it made itself. Of another app's file it sees that
  it is there and how large it is (`stat`, so `existsSync` is true),
  and opening it fails. Listing a folder shows only the app's own files
  in it.
- **A file of "another app" for a test** is one that `adb push` brought:
  it belongs to `com.android.shell`. Who owns a file:
  `adb shell content query --uri content://media/external/file
  --projection _display_name:owner_package_name --where
  "_display_name='<name>'"`.
- **A leave from a chooser belongs to the screen that asked,** and goes
  with it: swipe the app out of the recent apps in the middle of a send
  and nothing more can be read. `adb shell dumpsys activity permissions`
  lists what the app may read, the address on one line and under it
  `mode= owned= global= persistable= persisted=`: `owned` is the
  screen's, `global` is what the app gave to itself
  (`grantUriPermission` to its own package: it lasts until the phone
  restarts, or until `revokeUriPermission`), `persisted` outlasts a
  restart (`takePersistableUriPermission`). A picked folder gives leave
  for all that lies in it only with `FLAG_GRANT_PREFIX_URI_PERMISSION`.
- **Swiping the app away, from the shell:** `adb shell am stack list`
  names the task's id, `adb shell am stack remove <id>` takes it away as
  the swipe does: the service and Dart go on. `input swipe` over the
  card in the recent apps did not dismiss it on the emulator.
- **"None" is not "not known yet".** At its start the app told the
  phone which folders auto-sync copies from before the rules were read:
  an empty list, and the phone let go of every folder's leave. Each
  rule then said **Folder access lost** after every restart. What is
  told at the start must wait until it is known
  (`SyncManager.sourcesIfKnown`), and a leave is let go only for a
  folder that was one of them before (`followSyncFolders`).
- **Look for everything that reads a file by its path** when a
  permission goes. Sending and the check for duplicates were plain to
  see. These were not: the small picture in a list (`FileImage` of a
  file that cannot be opened ends in `errorBuilder` and says nothing:
  the list just shows signs), the large one on a record of Activity
  (`Image.file`), opening with another app, and the server of a shared
  link, which runs in another isolate.
- **A method channel from another isolate** needs
  `BackgroundIsolateBinaryMessenger.ensureInitialized` with the
  `RootIsolateToken` of the main isolate, taken there
  (`RootIsolateToken.instance`) and sent along when the isolate is
  made. Such an isolate no longer ends by itself: what listens for the
  answers keeps it alive. End it with `Isolate.exit`.
- **`adb shell monkey -p … 1` did not start the app** on the emulator;
  `adb shell am start -n dev.screensync.screensync/.MainActivity` does.
- **The settings of the emulator's app can be changed in place** on a
  debug build, to see what a state of an older version does (a
  receiving folder that takes nothing): `adb shell run-as
  dev.screensync.screensync sed -i …` on `files/settings.json`, with
  the app stopped. Print nothing of that file: the key is in it.

## iPhone and iPad

Learned on 2026-12-02, all of it in the simulator; no real device yet.

- **`flutter create --platforms=ios .` does more than add `ios/`.** It
  also wrote `test/widget_test.dart` (a test of a counter app, which
  fails), replaced "android" by "ios" in `.metadata`, and moved one
  package to a newer version in `pubspec.lock`. Delete the first and
  restore the other two.
- **No CocoaPods is needed.** With Flutter 3.47 every plugin the app uses
  builds for iOS through Swift Package Manager.
- **The method channel is set up in `didInitializeImplicitFlutterEngine`,**
  from `engineBridge.applicationRegistrar.messenger()`. Flutter's current
  template uses scenes, and the engine does not exist yet in
  `didFinishLaunching`.
- **`getTemporaryDirectory()` on iOS is `Library/Caches`,** not `tmp`.
  Swift puts the copies of picked files there, in `picked/`, which is
  what Dart empties at start.
- **The device's name is "iPad" or "iPhone"** for every app without a
  special entitlement (since iOS 16). The simulator gives its model's
  name instead ("iPad Air 11-inch (M4)").
- **The photo picker hands over "the current version", not "the
  original".** A HEIC photo arrived byte for byte. A JPEG whose date had
  been changed in the library arrived written anew by Photos (smaller,
  other metadata). That is what the user sees in their library, so it is
  right; do not promise identical bytes for photos. A video and files
  from the Files app did arrive byte for byte.
- **The photo picker shows its own spinner on its Done button** while it
  gets the picked items ready, and only then tells the app. In the
  simulator the app's own copying then took no time, so the app's sheet
  "Getting the files ready…" (since 2026-12-12 "Getting your selection
  ready…") was never seen on a screen, only in tests.
- **A picker pulled down does not always tell its delegate.** `Phone.swift`
  also listens to the presentation controller; that delegate must be set
  after `present`, which is what creates the controller.
- **`shareddocuments://<path>` opens the Files app.** For a folder it
  shows the folder's parent with the folder in it; for a file it opens
  the file. And the Files app leaves out an app's folder that is empty
  (its picker lists it, with "0 items").
- **An icon with transparency is refused,** also a fully opaque picture
  that still has the channel. `tool/make_ios_icon.sh` writes them
  without it.
- **A text of `Info.plist` is translated in `*.lproj/InfoPlist.strings`.**
  The files count only if the Xcode project lists them: a variant group
  in `project.pbxproj`, a line in the Resources phase, and the languages
  in `knownRegions`.
- **An Apple account in Xcode's settings does not sign anything yet.**
  The build stops with "Signing for "Runner" requires a development
  team", and the team's ID is nowhere on the Mac to read: a team has to
  be chosen once in the project (the Runner target, **Signing &
  Capabilities**, **Team**). That choice makes Xcode create the
  certificate and the device's permission (its "profile") at once.
- **Xcode writes the chosen team into `project.pbxproj`,** in three
  places, and re-sorts the entries that were added by hand. The team
  belongs in `app/ios/Flutter/Signing.xcconfig` (not in git): copy it
  there and `git checkout` the project file. As long as Xcode has the
  project open it writes the team back, so check `git status` again
  after Xcode is closed, and never commit that file with a team in it.
- **A free Apple ID gives seven days.** The dates are in the built app:
  `security cms -D -i Runner.app/embedded.mobileprovision`. **A new
  build inside the seven days does not start them again:** Xcode signs
  with the permission it already has, and the app stops opening on the
  old day (seen on 2026-12-05, three days into the first seven).
- **`Signing.xcconfig` can be lost** (it is not in git; on 2026-12-05 it
  was gone from the Mac, nobody knows since when). The team is still in
  an earlier build: the key `TeamIdentifier` of the same
  `embedded.mobileprovision`, or of a file under
  `~/Library/Developer/Xcode/UserData/Provisioning Profiles`. Write it
  back with a script that does not print it:
  `DEVELOPMENT_TEAM = <the ten characters>`.
- **A freshly installed app does not open until its account is trusted
  on the device** (Settings › General › VPN & Device Management). Until
  then `devicectl device process launch` answers "its profile has not
  been explicitly trusted by the user"; that message is not a signing
  fault.
- **A phone held sideways is as wide as a small tablet** (874 points for
  an iPhone, 744 for an iPad mini upright). "Tablet" is decided by the
  shorter side (600 or more), never by the width alone.
- **In a widget test a `Completer` made in `setUp` is never completed as
  far as the test can see:** it belongs to another zone than the test's
  clock, and `pumpAndSettle` then waits until it times out. Make it
  inside the test body.

## A Windows build computer

Reached from the Mac over SSH, on the home network. Its address, name,
account and key stay out of this repository.

- **Its address changes** when it is switched off and on. Find it every
  time before connecting: look for port 22 on the Mac's own network and
  read each greeting (`nc -w 2 <address> 22 </dev/null | head -1`). The
  Windows computer says `OpenSSH_for_Windows`. Asking mDNS for the name
  behind the address gave no answer.
- **Tie its identity to a name, not to the address:** connect with
  `-o HostKeyAlias=<a name>`. Then a new address needs no new approval,
  and another machine at that address is noticed.
- **Do not guess the account name.** After five refused logins the
  computer dropped every further connection from the Mac for a while.
- **ssh refuses a private key that others can read.** `chmod 600` it.
- **It needs no GitHub key to get the code.** The repository is public:
  clone it over HTTPS. Keep keys that can write to GitHub off it.
- **Clone with `-c core.autocrlf=false`.** Git for Windows otherwise turns
  every line end into CRLF on checkout. With it off the files are the
  Mac's, byte for byte. (A precaution: what CRLF would break was not
  tried.)
- **Set the commit address in the new clone** before anything else (rule
  11): a fresh Windows git has none, and the first commit would ask for
  one.
- **PowerShell stops a script at a program's first harmless note.** With
  `$ErrorActionPreference = 'Stop'` and `2>&1`, whatever a program writes
  to its error channel is an error: a Flutter build ended at "Nuget.exe not
  found, trying to download or use cached version" (2026-12-19). Let `cmd`
  join the two: `cmd /c "flutter … > build.txt 2>&1"`, then look at
  `$LASTEXITCODE`.
- **The shell at the other end is `cmd`.** Several commands are joined with
  `&`; PowerShell is `powershell -NoProfile -Command "…"`.
- **Windows shows no window for a program started over SSH,** and a
  program there cannot see the windows on the screen either: their titles
  come back empty. Whatever must be at the screen is started as a
  scheduled task of the signed-in user (`New-ScheduledTaskPrincipal
  -LogonType Interactive`), run once and removed again; it writes what it
  found to a file that the SSH side reads. The owner must be signed in.
  See "Look at the Windows app from the Mac".
- **In `cmd`, a `.bat` called without `call` ends the line:** after
  `flutter.bat build windows & echo done` nothing more runs. Write
  `call`, or put the batch last.
- **Windows asks its firewall question at the app's first listen and
  blocks until it is answered.** It makes two Block rules for the program
  (TCP and UDP), for the kind of network the computer is on; "Allow
  access" turns them into Allow. Many home networks are "Public" to
  Windows. Meanwhile the device is still announced (Windows does that
  itself), so the others list a computer they cannot reach: `curl` to its
  port runs into its time limit. Look with `Get-NetFirewallApplicationFilter`
  for the program's path and `Get-NetFirewallRule`; an administrator's SSH
  session may change the rules.
- **A branch that is not on GitHub travels as a file.** On the Mac
  `git bundle create x.bundle <the commit the other computer has>..<branch>`,
  copy it over with `scp`, there `git fetch x.bundle <branch>:<branch>`
  and `git checkout <branch>`. Nothing is pushed anywhere.
- **Updating the installed app from the Mac takes four steps** (done on
  2026-12-04, the owner signed in at the laptop): build over SSH
  (`flutter build windows --release`); run the installed
  `screensync.exe --quit` as a scheduled task in the owner's session, so
  that the running copy leaves as its own Quit does, and wait until the
  process is gone; run `tool\install_windows.ps1` over SSH, which then
  only copies (it says "Not started"); start the installed program, again
  as a scheduled task in the owner's session. The program's place does
  not change, so the firewall's Allow rules still fit and Windows does
  not ask again.
- **A window started minimised is first shown when Flutter has drawn
  its first frame** (`SetNextFrameCallback` in `flutter_window.cpp`,
  with the show command `main.cpp` chose). Whatever asks for the window
  before that (`BringForward`) is undone there: the window appears and
  is minimised a moment later, with the pop-up or the question inside.
  `BringForward` therefore also sets the show command back to an
  ordinary window. Found with the updater on 2026-12-07; it showed only
  when the pretend server answered at once.
- **A pretend server on the same computer answers in milliseconds;
  GitHub takes a second.** Try both. `python3 -m http.server` is the
  fast one; a few lines around `SimpleHTTPRequestHandler` that sleep
  before `update.json` are the slow one. What happens at an app's start
  depends on which of the two it is.
- **A port of the Mac reaches the laptop without the Mac's address in
  anything:** `ssh -N -R 8899:127.0.0.1:8899 <laptop>` makes the
  laptop's own `127.0.0.1:8899` lead to the Mac's. An app in the
  owner's session there can use it.
- **`Try` is a word of PowerShell,** in any capitals: a function of that
  name does not parse ("The Try statement is missing its statement
  block").
- **A script that is given another root can be tried apart:**
  `tool\package_windows.ps1` finds everything from its own place, so a
  copy in a folder with a made-up `protocol\lib\token.dart` and mark
  file shows what its key check accepts and refuses, without the real
  key and, with `-Flutter no-such-flutter`, without building.
- **A search for the computer by its greeting can take two minutes when
  it is switched on.** `nc … | head -1` has the greeting at once, but
  `nc` stays until the Windows computer hangs up, which it does after its
  time limit for signing in. Let each probe write what it found to a file
  and read the file, instead of waiting for the probes to end.

## Windows: Explorer and whose turn the keyboard is

Found on a Windows 10 laptop on 2026-12-02, while making arrived files
show in Explorer (`app/windows/runner/reveal.cpp`).

- **`explorer.exe /select,<file>` opens one more window every time,** also
  when a window of that folder is open, and selects one file only. Its
  exit code is 1 when all went well.
- **`SHOpenFolderAndSelectItems` used again a window it had opened itself,
  and put a second one beside a window that was there before.** With no
  items it opens the folder *above* and selects the folder. It wants the
  files as the last part of their parsed paths (`ILFindLastID`).
- **To use whatever window is open:** go through `IShellWindows`, turn
  each `LocationURL` into a path (`PathCreateFromUrlW`) and compare
  without regard to capitals; then `IUnknown_QueryService(…,
  SID_STopLevelBrowser)`, `QueryActiveShellView`, `IShellView::SelectItem`.
  All of it works from another process.
- **A file that arrived a moment ago is not in Explorer's list yet,** and
  selecting it does nothing and says nothing. Ask the list which file has
  the mark (`IFolderView::GetFocusedItem`, `IShellFolder::CompareIDs`)
  and try again.
- **A program that is not in use does not get the keyboard for the asking**
  (`SetForegroundWindow`). Seen: refused while letters were typed into
  another program; given when nobody was typing, and when the asking
  program was the one in front. A refused window is not lifted either: it
  opens behind and its taskbar button flashes.
- **Lifting a window without the keyboard:** `SetWindowPos` to
  `HWND_TOPMOST` and at once to `HWND_NOTOPMOST`, both with
  `SWP_NOACTIVATE`. It works on another program's window too.
- **Watching it from a script:** `(New-Object -ComObject
  Shell.Application).Windows()` gives every Explorer window with its
  folder (`Document.Folder.Self.Path`), its `HWND` and what is selected
  (`Document.SelectedItems()`); `EnumWindows` gives the windows from the
  top one down. The script must first put another program in front, or it
  is itself the program in use and everything is allowed. A person typing
  is played with `SendKeys`, sent only while the script's own Notepad has
  the keyboard.

## Windows: the announcement listener

- **A window that Windows calls "not responding" has its own thread
  standing still.** Since Flutter joined the two, Dart runs on that
  thread too: a plugin call that never comes back, or Dart that never
  lets go, both look like this. A hang that uses no processor is a
  wait; one that uses a whole core is a loop. Nobody looked at which
  it was on 2026-12-18.
- **`bonsoir_windows` 7.3.1 can stand still when a search is stopped**
  (read in its source, `bonsoir_discovery.cpp`, not caught in the act).
  `stop()` runs on the window's thread, holds a lock and cancels every
  open "resolve"; the callback of a resolve that ends at that moment,
  on the system's thread, wants the same lock, and the cancel waits for
  the callback. It also keeps the cancel handle of a resolve whose
  service was announced again meanwhile (the entry is looked up by the
  newer object), and cancels that finished request at the next stop.
  And the list of services is changed from two threads with no lock.
  All three need a device that answers or announces itself just as a
  search stops, which is what a phone that comes back does while a
  send for it tries every three seconds. The way out taken: Windows
  does not browse at all (`Search.onSystem`); see `docs/decisions.md`.
  Do not put browsing back on Windows without a listener that is
  started once and never stopped, or another plugin.

## Asking many addresses at once

- **An app started by macOS may hold 256 open files, connections
  included** (`launchctl limit maxfiles`; a terminal usually has far
  more, so a test there proves nothing about it: run it under
  `ulimit -n 256`). The search by asking asks 64 addresses at a time on
  Apple's systems, not all 253, to stay well below that. Whether 253 at
  once would really fail was not seen: in the one try most addresses
  were refused at once by the system, so few connections were open
  together.
- **Most addresses of a home network belong to nobody, and each takes
  the whole time limit:** 249 of 253 on the owner's network. The time a
  search takes is therefore the limit times the number of rounds: half a
  second times four. A second search right after the first is much
  faster, because the system remembers for a while which addresses did
  not answer.
- **A limit for "nobody is there" must end when somebody takes the
  connection.** Ours counted the TLS handshake too, and an app that had
  just started, busy for half a second, gave up devices that had taken its
  connection long before (2026-12-19). The log of the app shows it:
  "Check of …: no answer" in one start and "proved" in the next, at the
  same address. Count a dozen starts (`am force-stop`, `am start`) of both
  versions before believing a change made it better or worse.
- **An address that never answers, for a test:** `127.0.0.2` on a Mac.
  Nobody has it, and nothing sent there leaves the computer (other
  systems answer it as `127.0.0.1`). A server with a full queue is none:
  macOS resets what comes after.
- **To try such code on the real network without touching the owner's
  app:** a throwaway test file under `app/test/` whose name does not end
  in `_test.dart`, run with `flutter test <file>` and deleted afterwards.
  A plain `test()` there has the real network; inside `testWidgets`
  every `HttpClient` answers 400. Start the receiver on port 0, never on
  8765, and print counts and times, not addresses. **The announcements
  cannot be compared there:** `bonsoir` is a plugin and does nothing
  under `flutter test`, so `browse` brings up no device; use
  `dns-sd -B` for that side.
- **To see the search by asking in the Android emulator:** the emulator
  reaches the Mac's own `127.0.0.1` as `10.0.2.2`, which lies in its
  block. So a device played on the Mac (`Receiver.start` with a `tag`,
  on the loopback address, port 8765, the sample code) and **not**
  announced is found by asking alone. Port 8765 is the Mac app's: stop
  the Mac app first and start it again afterwards.
- **That a device takes a connection says nothing about its app.** A
  HONOR phone that has frozen the app still takes the connection at
  once (the system does that) and then never answers. `curl`'s
  `time_connect` looks fine there; ask for the status of `/who` with a
  time limit instead.

## Speed

- **The app shows megabytes; internet plans are sold in megabits.**
  42 MB/s is 338 Mbit/s. And the internet line plays no part: the file
  goes from device to device inside the home.
- **Between two Wi-Fi devices a file crosses the air twice,** to the
  router and from it, on the same channel when both are on the same band.
  About two thirds of the link rate is usable, and two hops halve that: a
  link of 720 Mbit/s gave 42 MB/s. A cable for one of the two devices
  takes one hop away.
- **The Mac's link rate:** `system_profiler SPAirPortDataType`, "Transmit
  Rate", "PHY Mode" and "Channel" of the current network.
- **The app's own ceiling** is measured with the receiver and the app's
  sender in one Dart process on `127.0.0.1` and a file made with
  `truncate`: about 800 MB/s on the build Mac. If a real transfer is far
  below the Wi-Fi's share of the link rate, look at the app; otherwise
  don't.

## "The file arrived but will not open"

- **Look at the file on the sending device first.** On 2026-12-02 an
  8.6 GB film sent from the Mac would not open on the phone. The film was
  broken on the Mac already: its first 20 MB held only zeros, where a
  video file says what it is. A torrent program had made the file at its
  full size and not filled that part yet. The app had copied it as it
  was.
- **How to see it:** `xxd -l 16 <file>` shows the first bytes (a Matroska
  film starts `1a45 dfa3`, an MP4 has `ftyp` at byte 4, a JPEG starts
  `ffd8`); `ffprobe <file>` says "Invalid data" for a file no player will
  take. A file that a download program is still filling has its final
  size from the start, so the size says nothing.
- **What the app itself makes sure of:** a file is saved only when
  exactly as many bytes arrived as were announced; a transfer that broke
  off leaves no file. It does not compare the content at both ends. To
  check that by hand: send a file of random bytes through the receiver
  and the app's sender in one Dart process and compare `shasum -a 256` of
  both (done that day with 1.5 GB: the same).
- **Whether the phone froze the app during a long transfer** can be seen
  from the Mac without adb: ask the phone's app every two seconds for the
  state of a request that does not exist, and read the Mac's sent bytes
  from `netstat -ib`. That day it answered every time and the Mac sent
  steadily.

## Publishing

- **`gh` may be signed in as somebody else.** A computer can hold several
  GitHub sign-ins, and an environment variable can put another one in
  front. `gh api repos/<owner>/<repo> -q .permissions.push` says whether
  the one in use may write. To act as another stored account for one
  command without changing which is active:
  `GH_TOKEN="$(gh auth token -h github.com -u <account>)" gh …`.
- **Inno Setup's own "close the application" does not end this app:** its
  close button only minimises. The installer runs `screensync.exe --quit`
  and waits for the app's mutex to go (`tool/windows/installer.iss`).
- **Inno Setup installs for one user with `/CURRENTUSER`,** into
  `%LOCALAPPDATA%\Programs\Inno Setup 6`. Its download is linked from
  jrsoftware.org and lives on GitHub; check the file's signature
  (`Get-AuthenticodeSignature`) before running it.
- **An installer started over SSH cannot ask the app to quit** (it is in
  another session). To try it, run it inside the signed-in session
  ("Look at the Windows app from the Mac"), with `/VERYSILENT
  /SUPPRESSMSGBOXES /LOG=<file>`.
- **A Flutter app for Windows needs three files of the C++ runtime**
  (`msvcp140.dll`, `vcruntime140.dll`, `vcruntime140_1.dll`). A PC with
  Visual Studio has them and hides the lack; they are taken from Visual
  Studio's `VC\Redist\MSVC\<version>\x64\Microsoft.VC143.CRT`.
- **`apksigner` and `aapt2` need `JAVA_HOME`** set to the JDK that
  `flutter doctor -v` names. `apksigner verify --print-certs <apk>` shows
  which key signed a file; `aapt2 dump badging <apk>` its version and the
  lowest Android.
- **A disk image without extra tools:** a folder with the app and a link
  to `/Applications`, then `hdiutil create -srcfolder`. `ls | grep -c
  "File Syncer.app"` also counts the `.dSYM` folder beside it.
- **A check that compares two things read the same wrong way always
  passes.** The release scripts read the built-in key with a pattern
  that wanted name and value on one line; `dart format` had moved the
  value to the next. They read nothing, and the mark they compared with
  had been made the same way: the mark of nothing (`e3b0c44298fc`, the
  start of the SHA-256 of an empty text, worth knowing by sight). When
  you write such a check, try it once with a wrong value and see it
  refuse; and make it refuse when it can read nothing.
- **`dart format` reflows `protocol/lib/token.dart`** like any other
  file. Nothing that reads it may count on its lines.
- **From GitHub an eleven-megabyte installer takes about a second,**
  long enough to see the progress bar (the signed answer itself took
  0.6 to 1.2 seconds, the three files 0.7 to 1.5 seconds each, on the
  owner's line).
- **Since the apps update themselves, a bad release reaches everybody
  by itself.** Try the installer and the app by hand before publishing,
  as before, and try the updating too ("Try the updater without
  publishing").
- **A new field in `update.json` must not stop the apps people have.**
  Their code is fixed: before adding one, read `UpdateInfo.parse` at
  the tags of the published versions, and run it (`git show
  v1.4.0:app/lib/src/update_info.dart` into a folder outside the
  project, a few lines of Dart beside it, `dart
  --packages=app/.dart_tool/package_config.json`) over a file made by
  the new tool. Done so on 2026-12-09 for the lines of what is new.
  What the old code reads strictly (the version, the number, every
  entry under `files`) can never be changed; a new top-level field is
  not looked at.
- **Watch a real update on Android without a phone.** Before
  publishing, put the published file of the version before into the
  emulator (there an uninstall is allowed) and type the sample code.
  After publishing, open the app's settings and tap **Update to the
  latest**: an app that has already looked that day does not ask again
  by itself. Done so for 1.4.0 and 1.5.0. After **Allow from this
  source**, leave Android's page by its own arrow: both times the app's
  settings came back without Android's question, and a second tap on
  **Update to the latest** installed without one. Keep the files of the
  version before aside before the packaging scripts write over `dist/`:
  they are also what the new file's certificate is compared with.
- **No release without the Windows PC.** `update.json` names all three
  files of a version, so a version cannot be published with the
  installer of the one before: an app that updated to it would still
  call itself the old version and be offered the update again, for
  ever. When the laptop is off, build and check the other two, and
  wait.
- **Right after publishing, "latest" can still be the version before.**
  For 1.5.0 the README's links gave the new files at once, while the
  app's own code, asked from the same Mac seconds later, was still told
  "1.4.0" four times in two minutes, and "1.5.0" three minutes after
  the release was made. GitHub turns `releases/latest/download/…` into
  the newest release's address, and not every answer does so at once.
  Ask again for a few minutes before taking it for a fault. An app that
  looked in those minutes finds the version at its next look.
- **What looks for a device must also try where the list has it.** On a
  network that lets no announcement through (the log of the Windows
  laptop: "0 announced, 3 answered directly") `Search.find` finds nobody
  for half a minute after any search, and a window that comes to the
  front begins one. A send goes to the last address as well; **Get the
  rest** did not, and said "doesn't answer" about a phone that was there
  (2026-12-26, found on the real laptop only: in the emulator the
  announcements come through).
- **Press a button on every kind of device before a release,** not only
  where it is easy to press.
- **While a page moves (a progress bar), `uiautomator dump` gives
  nothing:** use pictures and `input tap`.
- **The laptop's test version and the release check get in each other's
  way.** The Windows check of a release runs the new installer over the
  installed app, and that is the test version which should find the
  release by itself afterwards. Copy the test installer out of
  `dist\try\` before packaging, run the check, then put the test
  version back with the same silent install. Done so for 1.5.0.
- **The date of `screensync.exe` does not say which build is
  installed.** The program file is linked again only when the C++ or
  the version changes; the Dart code is `data\app.so` beside it. A
  test version built again under the same number keeps the old program
  file and gets a new `app.so`: look at that file's date.

## Flutter and Dart

- **On Windows a film that cannot be read is opened without an error**
  (`video_player_win` 3.3.2, 2026-12-19): `initialize()` ends well, the
  value has no error, no length and no size, and `play()` does nothing. Ask
  `isInitialized` and the size as well (`filmTrouble`).
- **A provider that asks the system is asked again at every redraw** when
  the question stands in a `build` or an `itemBuilder`. Ask in `initState`
  and keep the answer.
- **The first Mac build after SQLite came in needs the internet.** The
  package `sqlite3_flutter_libs` brings SQLite to a Mac as a Swift
  package: Xcode fetches `CSQLite` from GitHub during
  `flutter build macos`, once, and writes two `Package.resolved` files
  under `app/macos/` that pin its revision (they are in git). Without a
  connection that build fails. Android gets `libsqlite3.so` from Gradle
  the same way it gets everything else.
- **Two `flutter test` started at the same moment break each other**
  ("Failed to code sign binary … objective_c.dylib: No such file"): both
  write `build/native_assets/macos` while they start. Start the second
  some seconds after the first (once its first test runs); from then on
  they do no harm to each other. So the whole suite in three parts beside
  each other takes about three and a half minutes instead of eight.
- **What is told when a thing closes must be told after it closed.**
  `Receiver.close()` said which files had arrived and only then ended the
  connections: a file whose last byte had just come was still being put
  in its place, and was neither in the notification nor in Activity,
  although it was saved. It showed as a test of auto-sync that failed
  once in three runs (2026-12-19). A test that closes the receiver from
  inside the event "the last byte is here" hits that moment every time.
- **`flutter test` needs no SQLite of its own on a Mac.** The tests open
  databases with the system's library. What a test needs of SQLite is in
  `app/test/store_helpers.dart`; a system without the library says so
  there.
- **"NoSuchFileException … .gradle/caches/…/transforms/…jar" at once,
  in under a second, is a Gradle daemon that remembers a cache which is
  gone.** It was started by another build and is not yours to stop.
  `GRADLE_OPTS="-Dorg.gradle.daemon=false" flutter build apk --release`
  builds in a process of its own (about three minutes instead of one).
- **`pumpEventQueue()` is no wait for a file or the network.** It lets a
  fixed number of turns pass; a file written or read for real finishes
  when the system is done, which under load is later. Two send tests
  now and then checked or stopped a send before it had even begun, when
  the whole suite ran beside them (a device that answers 5 ms later, or
  a text written 5 ms later, made them fail every time). A test waits
  for what it means: `eventually(() => peer.signal != null)`, the upload
  has begun.
- **Widget tests use a wider font than the real Mac.** A layout that fits
  the real 460 × 760 window overflows in a test of that size. The window
  tests pump 460 × 820 and say why. Check the real build by eye as well.
- **The wide test font also hides a control that stops short of its
  row's edge.** From 1.3.0 to 1.5.0 the link **Update to the latest**
  in a computer's window began in the middle of its row instead of
  ending at the right edge: the version beside it was `Expanded`, which
  takes a whole half whatever it holds, and the link, `Flexible`, began
  where that half ended. No test saw it, and neither did the builder in
  a picture of the real window; the owner did. At the window's own
  width the test font makes the link's words as wide as their share of
  the row, so the link ends at the edge wherever it starts: the test
  for it pumps a wider window and says why. A row whose two sides
  should end at its edges is built as `DeskRow` is: both sides
  `Flexible`, the row `spaceBetween`.
- **No overflow is not enough: a word can be cut in two, and the test
  font does not show it.** Flutter breaks a word that is longer than its
  line anywhere, without a hyphen ("Останови|ть отправку" on the phone in
  Russian at text ×2, found on the emulator in 2.0). Nothing overflows,
  so no test failed. `fit.wordsWhole` in `app/test/fit.dart` lays every
  paragraph on the screen out again in Roboto, which Flutter ships under
  `bin/cache/artifacts/material_fonts`, at the width it was given, and
  fails where a line ends inside a word (names may break anywhere: pass
  them, or they are among `fit.sampleNames`). It needs
  `setUpAll(fit.loadWordFont)`. A layout that decides by measuring its
  words (`wordsFit` in `design.dart`) decides in the test font near
  twice as wide as a device does, so in tests it takes the roomy layout
  far more often: Russian "Отправить" is too long for half a 320 wide
  phone in the test font at any size. A test that must see what a device
  decides pumps its screen in Roboto with `fit.inWordFont(theme)`; the
  home and window tests' `pump` take `wordFont: true` for that, and so do
  those of the send page, the arrival page, the popups and the phone's
  settings, whose large-text tests run in both fonts.
- **Right after a key, a text field scrolls its page for a moment, and a
  page that scrolls takes no tap.** After a key, a `TextField` brings its
  caret into view with a scroll of about 100 ms (`showOnScreen`), and
  while a `Scrollable` animates, what it holds ignores the pointer (its
  `DrivenScrollActivity` says `shouldIgnorePointer`). A test that types,
  pumps one frame and hit-tests a button finds nothing there: the first
  start's Join at 320 × 568 in Russian at text ×2, drawn in Roboto,
  looked unreachable for that reason (2026-12-12), and was hit once the
  scroll had ended, 6 points further down. `fit.reachable` now lets a scroll
  under way end before it hits, as a user's tap comes after it.
- **A note at the end of a row needs a way down.** A row of a name and
  a short note beside it ("not found") overflowed with the system's
  text twice as large, because the note was a plain `Text` in a `Row`
  and takes what its words need. The two are now in a `Wrap` inside
  `Expanded`, `spaceBetween`: the note stands at the end of the name's
  line, and under the name when they don't fit side by side. The tests
  at double text size found it; they open every sheet, so a new row
  type is covered only if such a row is in the sheet when they run.
- **A search lists devices by name,** not in the order they answered
  (`collect` in `finder.dart`). A test that expects "the order of the
  list" expects the alphabet: three test devices named Mac, PC and iPad
  come out as iPad, Mac, PC.
- **A test that only waits for "something waits" can look too early.**
  `SendController.waiting` counts every send that is queued and not in
  front, also one whose turn simply has not come. A test of a send to
  several devices waits for "nothing in front" (`!send.running`) as
  well, or it reads the state between two devices.
- **The Mac window has overflowed five times,** each time a row was added
  or a language got longer. The settings now scroll above the status line,
  buttons are `Flexible`, and long button labels shrink to one line. When
  adding a row, run the window tests in Russian and Serbian.
- **A text field with a length limit rejects typing when full,** also in a
  test: empty it first.
- **`eventually(() => …)` returns at once when the condition holds for a
  single microtask.** A test of the waiting queue polled for "two sends
  wait" and passed on a state that was gone before the next line ran: a
  new send was counted as waiting until its first try began. The test
  was right to fail on the following line; the code now puts such a send
  in front the moment it is made. When a poll passes and the next
  `expect` sees something else, look for a state that should not have
  existed.
- **A wait that tests must be able to cut short needs two clocks.** In
  `SendController` the time of a send comes from the injected `now`,
  which a test moves by hand, and the pause between tries is a real
  timer, which a test sets to a millisecond. One clock for both would
  either make tests wait or let the loop spin.
- **`.timeout(onTimeout: () => null)` on a `Future<Never>` throws a type
  error** and loses the original error. Wrap the call in an `async`
  function with the wanted return type.
- **A name field saves twice** (Enter, then losing focus) unless it
  remembers what it last handed over.
- **Records and maps do not compare with `==`** the way a test wants;
  compare the fields.
- **Dart's HTTP server reads away an unread request body itself, with no
  time limit.** A rejected large upload still gets its answer, and no
  draining code is needed; but the answer waits until the body has ended,
  and a body that never ends (headers with `content-length: 100`, then
  silence) held the connection for good, for 401, 404 and even
  `GET /who`. The receiver gives every answer `HttpResponse.deadline`
  (its `idleTimeout`): an answer not out by then destroys its connection.
  That deadline cuts the server's own reading-away too: a refused file of
  the user's own device whose body took longer than 10 s was cut off, the
  sender saw a broken connection and stopped the whole send. A refusal
  that must reach a sender still sending reads the body itself, to its
  end, and answers after (`_refuseUpload` in `receiver.dart`).
- **Dart closes a TLS socket only once the other side has read what is
  still to be sent.** `close()` and `destroy()` on a TLS socket both end
  in `RawSecureSocket.close()`, which first hands over its buffer: a peer
  that never reads keeps the socket, and its file descriptor, for good.
  The cap counted such a connection as gone at the close, and a stranger
  who asked "who is there?" and never read took a receiver from 11
  descriptors to 331 while it counted at most 64 connections. The answer
  cannot simply be dropped instead, because Dart's server closes a
  connection right after its last answer, a 408 included, while that
  answer may still be in the buffer. `_TlsSocket.destroy()` keeps the
  graceful close and ends the connection 5 s later if it has not ended
  by then (the next lesson says how); the place is freed only when the
  socket is closed.
- **A TLS socket closed while what the other side sent still waits in it
  unread never ends, and keeps its TLS state, outside Dart's memory, for
  good.** Dart frees that state (the native filter, with the socket about
  100 KB) only at the socket's own end, `_close()` in
  `io/secure_socket.dart`. `close()` shuts the read side, so requests the
  other side sent in one go stay in the buffers; closing the plain socket
  under it then ends it only if those buffers were empty at Dart's last
  pass over them (`_doneHandler`). The filter keeps handles to the
  socket's callbacks, so the object is not even collected: 3,840 such
  closes took a receiver's footprint from 103 MB to 489 MB, and a minute
  later it was still 489 MB. The one input that ends a TLS socket whatever
  it holds is an error from the plain socket under it (`_reportError`). So
  this code hands Dart's TLS a plain socket of its own, which passes
  everything through (`_Plain` in `protocol/lib/tls_socket.dart`), and
  raises an error on it when it must end the connection: at the end of the
  5 s above, and when a handshake is given up. Dart's TLS accepts any
  `RawSocket`: it looks into its own kind only for a subscription handed
  over with the socket, and for the owner that its own `SecureSocket`
  sets. The tests learn of a TLS socket's end (`openTlsSockets`,
  `tlsEnded`) from the close of that plain socket, which Dart's TLS makes
  only in `_close()`, the place where it frees its state, and on which
  the future of `RawSecureSocket.close()` waits; the error or the end on
  the TLS socket's stream comes before `_close()` and proves nothing.
  Measure such things with the physical footprint
  (`footprint -p <pid>`, or `vmmap -summary <pid>`), of a program
  compiled with `dart compile kernel` and run with `dart`: under
  `dart run` the compiler in the same process swells the memory, and
  macOS leaves compressed pages out of the RSS. Seen on the Mac only.
  All of this is dart:io's inside, not its promise, read and checked on
  Dart 3.13.5 (Flutter 3.47.6), and `app/pubspec.yaml` takes any later
  Dart 3. After a Flutter or Dart upgrade, run
  `protocol/test/tls_socket_test.dart` again (its groups on a TLS
  socket's own end, and on the reset of the next lesson), and the
  footprint waves: a receiver compiled as above, 60 waves of 64 strangers
  who ask "who is there?" 10,000 times and never read, closed at the
  answer's deadline (1 s, a linger of 1 s); its footprint must rise and
  return with no growth over the 3,840 closes.
- **A socket closed on a peer that holds its end open without reading
  keeps what it had to send, in the system, with no end.** The closed
  socket waits in FIN_WAIT_1 with its send buffer (about 147 KB each on
  this Mac) for as long as the peer's window stays shut, and
  `net.inet.tcp.max_persist_timeout` is 0 on this Mac: no limit. The
  process sees none of it: its descriptor is gone, and its count of
  connections is back at 0. Eight waves of 64 left 512 such sockets with
  75 MB. Look with `netstat -an -p tcp`, state FIN_WAIT_1 and its
  Send-Q, on the port. The way out is an abortive close: `SO_LINGER` on
  with 0 s, set just before the close, which sends a reset and frees it
  at once; it throws away what was not sent yet as well, so it is for a
  connection given up only (`resetOnClose` in
  `protocol/lib/tls_socket.dart`). Through `RawSocket.setRawOption`, at
  `RawSocketOption.levelSocket`: on macOS and iOS option 0x80 with the 8
  bytes of `struct linger {int l_onoff; int l_linger;}` set to {1, 0};
  on Linux and Android option 13 with the same 8 bytes; on Windows
  option 0x80 with the 4 bytes of `{u_short l_onoff; u_short l_linger;}`
  set to {1, 0}, not seen working until the laptop check (Task 11 of the
  encryption plan). All of them are little-endian. A peer in the same
  process sees the reset as an error, and dart:io closes a socket on any
  error: a test that counts the process's descriptors sees both ends go,
  and a test socket that has written finds the reset in its `done`, which
  it must listen to. A small receive buffer does not make such a peer:
  on this Mac one set to 256 bytes before connecting still took a
  576-byte answer whole, and the socket closed on it waited in
  FIN_WAIT_2 with nothing unsent, which this Mac ends after 60 s
  (`net.inet.tcp.fin_timeout`). Only a network stack of the peer's own
  keeps a window shut from the start.
- **A server can be made to take a connection that is already gone:
  hold its isolate while another one resets it.** macOS hands over a
  connection reset between the system's queue and the program's accept,
  and Dart then cannot read its other end's address (`remotePort`
  fails), so `RawSecureSocket.secureServer` throws before its TLS socket
  exists, and no `_close()` will ever come for it. A test makes that
  happen at will: the receiver's isolate is held in a synchronous `sleep`
  while a stranger in an isolate of its own connects and resets
  (`SO_LINGER` 0), and a file the stranger writes tells the held isolate
  when it is done (`resetBeforeTaken` in `receiver/test/helpers.dart`).
  A client never meets this: dart:io has read its local port while
  connecting, and its address is the one it dialled.
- **Dart's `HttpServer` loses a connection that was reset before it
  listens to it.** The first thing it does with a socket is
  `setOption(SocketOption.tcpNoDelay, true)`. On a Mac that throws for a
  connection the other side has reset ("Invalid argument", errno 22, or
  "Socket has been closed"), the error ends in the zone, and nobody
  closes the socket: its descriptor, and its place in a listener that
  counts, are gone until Dart's garbage collector finds it, or for good.
  `HttpClient` does the same to a connection it has just made. So a
  socket handed to either must not throw there: ours end themselves and
  answer `false` (`_TlsSocket` in `protocol/lib/tls_socket.dart`,
  `_Visitor` in `receiver/lib/src/link_server.dart`). In a test, connect
  and reset before anything listens to the listener (it keeps what it
  accepted): then it happens every time, not once in thirty.
- **`HttpServer` takes a megabyte of headers and has no setting for it.**
  Many short ones, each with another name, take ten to fifty times their
  size in memory. The only place to stop them is the socket under it:
  count what comes between two requests (the two places above).
- **A TLS socket written to after the other side reset it throws a
  `StateError`, not a `SocketException`.** A reset that reaches Dart's
  TLS socket between two writes ends it (`_close()` in
  `io/secure_socket.dart` closes its stream). The next write then finds
  the socket closed and means to say "Writing to a closed socket" on
  that stream, and `write` throws `Bad state: Cannot add event after
  closing` instead. Dart's own `SecureSocket` passes that on as the
  write's error, and so did `_TlsSocket`, which follows it; a reset that
  comes while a write waits fails that write with the reset's
  `SocketException`. The app's sender takes only network exceptions for
  a broken upload, so a Stop on the receiving device showed "Something
  went wrong" on the sender about once in thirteen runs of the
  end-to-end test "Cancel on the receiving device in the middle…" (5 of
  64 on the Mac, 2026-12-12). `_TlsSocket._write` now throws the
  `SocketException` Dart meant (`protocol/lib/tls_socket.dart`). Found
  by printing, in a throwaway copy, what the sender caught, with its
  stack and the order of the socket's events. The test that makes the
  moment at will (`protocol/test/tls_socket_test.dart`) resets the
  connection as soon as TLS is up, waits until the client's TLS socket
  has ended (`tlsEnded`), and writes.
- **`HttpClientRequest.abort()` does nothing once the answer's head has
  come.** A `Future.timeout` around a request leaves the request and its
  connection open; `abort()` ends it while the answer has not begun, and
  after that only cancelling the subscription to the answer's body
  closes the connection. `askWho` in `direct_search.dart` does both at its
  deadline, and aborts a request that is made only after it.
- **Counting `/dev/fd` can throw while sockets close.** Listing it while
  another descriptor is being closed fails with "Bad file descriptor";
  list again (`openDescriptors` in the tests).
- **A test that counts the process's open files counts the other test
  files' too.** `dart test` runs a package's test files side by side, in
  isolates of one process. On 2026-12-12 the protocol's test "a
  connection that is destroyed with bytes still to send to a peer that
  never reads…" failed in every full run on a busy Mac, and passed alone
  and with `dart test -j 1`. A test added before it had moved its count
  by some 30 ms, onto 3 descriptors that another file held open for an
  instant. The count went 25, then 22, before its own socket was even
  destroyed. Found by logging the count at each step of the test in a
  throwaway copy. `protocol/dart_test.yaml` now runs one file at a time
  (`concurrency: 1`): 15 s instead of 12. The receiver's tests count the
  same way (`receiver/test/helpers.dart`), and one of them, "one that
  its stranger resets…", failed in 6 of 20 full runs side by side and in
  none of 20 one file at a time: `receiver/dart_test.yaml` has the same
  setting since 2026-12-12 (about 40 s instead of 28).
- **A connection closed with bytes still unread is reset, and the reset
  can overtake the answer.** A 408 to a body that kept trickling in was
  lost on the client when the receiver stopped reading first (cancelling
  the request's stream). The read now runs on, throwing away what comes,
  until the server closes the connection after the answer. A sender that
  keeps sending may still miss the answer; one that has stopped hears it.
- **A TLS handshake cannot be given up on Dart's own sockets.**
  `SecureSocket.secureServer`, `.secure` and `.startConnect` take the
  socket over for the handshake; from then on `destroy()` on it does
  nothing and `ConnectionTask.cancel()` stops only the TCP connect. A peer
  that never answers keeps the connection open for good: 300 silent
  connections took a receiver from 18 file descriptors to 318, and a
  client that gave up still held its socket. `protocol/lib/tls_socket.dart`
  runs the handshake on a `RawSocket` it holds, so closing that ends it,
  and hands the result over as a `SecureSocket` made the way Dart makes
  its own (Dart makes one from a `RawSecureSocket` only for itself): the
  receiver listens through `TlsListener` (a deadline on each handshake, a
  cap on connections) and the app connects through `startTlsConnect`.
  Same speed as Dart's own over loopback, about 150 MB a second each way.
- **`HttpServer.listenOn` leaves its socket to you.** Closing the
  `HttpServer` neither closes the socket it listens on nor stops listening
  to it: close that socket too, and end its stream, or a connection handed
  over afterwards lands in a closed server and stays.
- **A malformed path or a doubled header throws inside the HTTP server**
  (`FormatException`, `HttpException`), outside the handler's own `try`.
  The receiver catches both and has a last safety net on `listen`, or one
  bad request ends the receiver.
- **An aborted request over TLS does not end a wait for the network.**
  `HttpClientRequest.abort()` ends a pending `flush()` at once on a plain
  connection, but not on a TLS one that the other side stopped reading:
  Cancel then came through only after the whole stall limit (10 s).
  `PeerClient.upload` waits for "the network took the piece" or "the send
  was stopped", whichever comes first. A stop while the answer is awaited
  ends at once over TLS as well.
- **Which certificate `badCertificateCallback` is handed is not
  promised.** Dart gives it one certificate of the chain the server sent.
  On the Mac (Flutter 3.47) it was the server's own each time, also for a
  chain whose first certificate named the circle's as its issuer, but a
  stranger who puts the circle's certificate (which every device shows)
  behind its own would pass a check of another one. So `circleClient` in
  `peer_client.dart` opens the TLS socket in `HttpClient.connectionFactory`
  and checks `peerCertificate`, always the server's own, before the
  socket goes to the client and any byte of a request goes out.
- **A `connectionFactory` needs `findProxy` set to `DIRECT`.** `HttpClient`
  hands a proxy from the environment (`https_proxy`) to the factory, and
  then runs its own tunnel through the socket the factory made.
- **What a request is checked against and what it carries are read
  together, once.** A send read the circle's identity to make its
  connection, and the bearer only after `await openUrl`: when the key
  changed in between (Start over while a device held its handshake back),
  the new key's bearer went to a device checked against the old key, which
  a lost phone could have used against every device added since.
  `PeerClient` takes both from one callback (`access`) at the start of each
  request and keeps them to its end; a request whose key changed while it
  was connected is dropped before it sends a byte; and a new key stops the
  send under way (`SendController`).
- **A test server that must get past the TLS handshake is a
  `SecureServerSocket`.** Against a plain `ServerSocket` that never answers
  or never reads, a TLS client waits in the handshake up to its connect
  limit, and the test times the handshake instead of what it is about (a
  stalled upload, a stop).
- **`PeerClient` waits for each piece of a file, so a test of the sockets'
  own waiting must not go through it.** It flushes after every piece, and
  that alone keeps a file out of memory, whatever the socket does: a
  socket that kept everything handed to it passed a memory test made
  through `PeerClient`. Hand the whole file over at once (`addStream` on a
  request of `circleClient`) to see the socket's own waiting.
- **`dart format` touches neighbouring files.** Format before committing,
  and expect whitespace changes in files you did not edit.
- **A piped `flutter analyze | tail` hides a failure.** Use
  `set -o pipefail`.
- **Announcer start and stop can overlap.** Number each start; after
  awaiting the stop of the previous one, give up if a newer start exists.
- **A button takes its text style as it is given.** A `TextButton` whose
  style sets `textStyle` to a bare `TextStyle` loses the theme's font: the
  given style replaces the theme's, it is not laid over it. In a rendered
  test picture the label came out as blocks. Start from the theme's
  `labelLarge` and change what differs.
- **"Short" is not "held sideways".** A small phone held upright with its
  keyboard up has as little height as a phone on its side. Lay things out
  side by side only when the screen is wide as well; a first screen once
  put its buttons into a column 109 wide.
- **A tap right after a pop-up was closed lands on what is under it.** A
  closing pop-up ignores taps while it moves away. In a test, keep the
  button that opened it away from under it, or the second tap opens it
  again.
- **A sign that never stops turning never "settles".** With the search
  spinner on screen `pumpAndSettle` runs into its time limit; pump a fixed
  time instead. The spinner stands still where the system asks for less
  motion.
- **A row that a lazy list has not built cannot be scrolled to in a test**
  (`ensureVisible`: "No element"). The phone's settings build all their
  rows at once; the page is short.
- **Newer Androids draw the app behind the navigation bar and ignore the
  colour asked for it.** With three buttons instead of the gesture bar
  they lay a pale veil over the page there: a white strip under a cream
  page. `systemNavigationBarContrastEnforced: false` takes it away. The
  emulator did not show it (it has the gesture bar); the real phone did.
- **Without an `AppBar` nobody tells Android which colour its clock and
  icons should have.** They stayed light over the new light background: a
  test saw it before a device did. `LocalizedApp` now sets the colours of
  the system's bars for light and dark.
- **Very large system text and large headings.** A heading that grows as
  much as ordinary text breaks a device's name in the middle of a word at
  200 %. Headings take `headingScaler`, which stops at a third more.
- **Two flexible children split the free room in halves.** A row of a
  `Flexible` label and an `Expanded` value gives each half of what is
  left, and a short label does not hand its unused half over: every value
  ended somewhere in the middle of its row. Two `Flexible`s with
  `spaceBetween` put the value at the edge. The test compares the value's
  right edge with the row's, not just "right of the label".
- **A rule of the design's stylesheet may be overruled further up.**
  `.m-desc` asks for 10 above a dialog's description, but
  `.m-root :is(h1,h2,p,hr) { margin: 0 }` is stronger, so the browser
  draws none. When a number from the stylesheet and the design's picture
  disagree, the picture is what was approved: measure it.
- **A picture taken right after a key press can show an unfinished
  animation.** A text field's frame seemed to keep the keyboard's focus
  after Tab had moved on: the test had pumped no time. Pump a few hundred
  milliseconds before the picture.
- **A hover or focus effect of an `InkWell` is painted on the nearest
  `Material`,** which may lie under an opaque box and never be seen. The
  Mac's selects and switch draw their own frame and ring (`HotFrame`).
- **A golden comparison that fails leaves a `test/failures/` folder.**
  Delete it; it is not in git.
- **A frame with sides of different widths cannot have round corners.**
  The bar down the side of a received text is a box of its own, clipped by
  the frame.
- **A `Material`'s shape border takes no room; a `BoxDecoration`'s
  border does.** The first is drawn inside the widget's size, the second
  is added to its padding. The computer's small window kept 2 px for the
  border of each card, which were never drawn, and the room it kept for
  the Select all link was a full button's (26 high), while the footer
  draws it low: its words and 3 over them. What was kept and not drawn
  stood empty under the send cards. A test that compares the room kept
  with the height drawn must ask for equality: one that asks only "not
  higher than kept" let both pass (`window_test.dart`, the send buttons'
  room; `recipients_test.dart`, the room a small window keeps for a list
  of two).
- **An upload that waits for the network does not notice a flag.** The
  sender's loop looks at its stop signal between two pieces of a file,
  but while `request.flush()` waits on a network that takes nothing it
  looks at nothing, for up to the 10 seconds of the stall limit.
  `request.abort()` ends the wait at once; the stop signal therefore
  calls it, and the errors that follow are read as "cancelled" when the
  signal is set.
- **A file that is arriving is stopped by putting an error into its
  stream.** The receiver feeds the request's body through a stream of its
  own; an error put into it ends the write like any broken upload, and
  the half file is deleted in one place.
- **Ending the reading of a request drops its connection, and no answer
  gets out.** When the write to disk stops listening (stopped, stalled),
  Dart's server destroys the connection at once. The `408` and `409`
  written afterwards reach nobody; tests that read the raw socket showed
  it. That suits the sender (its upload fails at once instead of waiting
  out its 10 seconds), but nothing may be built on such an answer.
- **`await sink.close()` in a `finally` after a failed `addStream` throws
  "File closed" and replaces the real error.** The failure has closed the
  file already. For as long as the app existed, every broken upload was
  logged as `500 FileSystemException: File closed`, which reads like a
  bad disk. Found on the emulator's log on 2026-12-02; the close after a
  failure now swallows its own error.
- **Dart's server reads a request to its end before it answers one that
  nobody listened to.** Refusing an upload with a plain `409` therefore
  costs the sender the whole file: it pushed 16 GB to hear "no" twice.
  To refuse without reading, listen to the request and throw the pieces
  away, then answer: the answer goes out at once and the connection is
  closed after it.
- **An event that is sent "when it is over" must wait for what is still
  finishing.** Cancel told the app "over" while a file was being put in
  place; "file saved" came afterwards and the status stuck on
  "Receiving…". The end is now told when nothing is in flight any more.
- **Show that a new end-to-end test can fail.** The one for "the next
  film is not pushed" passed at once, because the fix was already in. It
  was run once more with the fix switched off (one constant) and failed
  with the expected number, then the file was restored.
- **Loopback is too fast for "in the middle".** The app's code moves
  about 230 MB a second on one Mac, so a timer cannot hit a transfer half
  way. The tests cancel from inside the progress callback, at a byte
  count, with a sparse file made by `truncateSync` (any size, at once, no
  disk used until the receiver writes).
- **`ExcludeSemantics` around a whole view hides a button inside it.**
  The status is one labelled live region; its Cancel is reachable because
  only the texts and the sign are excluded, each for itself. And
  `tester.getSemantics(find.byType(X))` walks up from X's first render
  object: X's own `Semantics` has to be its outermost widget, or the test
  reads a parent's node.
- **Numbers that change several times a second do not belong in a live
  region's label,** or a screen reader reads every change. The numbers of
  a transfer are a node of their own, read only when one goes to them.

- **Two listeners can be given the same port number.** A server that
  listens on IPv4 and IPv6 at once (`anyIPv6`, port 0) may get a port
  that a server on `127.0.0.1` alone already holds, in the same test run
  or another one. A request to `127.0.0.1:<port>` then reaches the other
  server: one test in about twenty-five failed with an answer from a
  receiver it had not started. A test that needs such a server takes a
  port that is free on `127.0.0.1` first (bind there, read the port,
  close) and starts its server on that port.
- **A record with a matcher inside never matches:**
  `expect((saved, ok), (2, isTrue))` fails with "Expected: (2,
  Instance of '_IsTrue')". Write the values: `(2, true)`.
- **A route with a barrier takes the page under it out of what tests
  and screen readers find:** `find.text('Send file')` still finds the
  widget, but a label search (`find.bySemanticsLabel`, a UI driver)
  does not. For a label of a part that is only a sign, wrap it in
  `Semantics(container: true, label: …)`, and in the test hold
  `tester.ensureSemantics()` and dispose it inside the test body.
- **A record with a list inside is not equal to another with an equal
  list:** `expect(calls, [('open', ['x'])])` fails, printing the same
  thing twice. Compare the fields.
- **`TestWidgetsFlutterBinding.ensureInitialized()` anywhere in a test
  file takes the real network from every test of that file,** also from
  plain `test()`s in other groups: every request then answers 400. Keep
  tests that need a real server on `127.0.0.1` in a file without it
  (`update_install_test.dart` and `update_install_android_test.dart`
  are two files for that reason).
- **A test server does not notice that the client hung up:** adding to
  an `HttpResponse` whose client is gone neither fails nor waits. To
  prove that a client stops reading, let the server go on for as long
  as the test runs: only a client that stops by itself comes back.
- **A server closed in a test has no port any more**
  (`server.port` throws). Take its address when it starts.
- **A plain Dart script inside the Flutter app runs with `dart run`**
  (`cd app && dart run tool/update_file.dart …`) as long as it imports
  nothing of Flutter: so the code it shares with the app must not
  either (`update_info.dart`).
- **Ed25519 in plain Dart:** the package `cryptography`, class
  `DartEd25519` (`package:cryptography/dart.dart`). `verify` throws on a
  key or signature of the wrong length: check the lengths first.
- **A widget test that awaits an answer that never comes does not fail:
  it hangs,** for many minutes, and `--timeout` does not end it. So a
  test written before the code (where the answer cannot come yet) must
  not `await` the future it is about. Collect instead:
  `unawaited(future.then(got.add))`, pump, then `expect(got, [...])`
  (`answers` in `phone_shell_test.dart`). The run then fails in
  seconds. A hung run leaves `flutter_tester` processes behind: end
  them before the next run.
- **Cut a text for showing between whole signs:**
  `text.characters.take(n).string` (`characters` comes with Flutter).
  Cutting a `String` by index can halve a flag or a family. In a file
  that a `dart run` tool shares with the app (`update_info.dart`: plain
  Dart, no Flutter) `characters` is not there without a new line in the
  pubspec, which the laptop's Flutter then locks otherwise: cut by
  `runes` there (never inside a sign of two halves; a family can still
  be cut), and let the tool refuse what is too long.
- **A page or box is disposed only once it has finished going away:**
  150 ms for a computer's box, longer for a phone's page. What leaving
  means (stop joining, close Add another device) done in `dispose()` came too
  late: a key that arrived meanwhile was kept after Cancel, and Add a
  device opened again at once was closed by the old box. Do it in
  `PopScope(onPopInvokedWithResult: (didPop, _) { if (didPop) … })`,
  which runs as the route is popped, whatever popped it, and keep
  `dispose()` as the fallback for a route removed without a pop
  (`pushAndRemoveUntil`). Close only what that box opened. A test
  catches it by acting one frame after the tap: `pump()`, not
  `pumpAndSettle()` (`widgets_test.dart`, the join box and the adding
  box).

- **basic_utils writes a certificate's dates as UTCTime,** whatever the
  year: a validity past 2049 wraps to the 1900s and the certificate is
  then not yet valid. The circle's certificate is valid from 2020-01-01
  to 2049-12-31 for that reason (`protocol/lib/certificate.dart`). Moving
  the end past 2049 needs GeneralizedTime, which that package does not
  write.
- **pointycastle's ASN.1 parser reads past the end of a view** it is
  given: a truncated or padded DER still parses. `holdsCircleKey`
  therefore checks that the declared length fits the input exactly
  before it compares anything. Any new parse of bytes from the network
  needs the same check.

## Shell and tools

- **A path with a space in `adb shell`** needs both kinds of quotes:
  `adb shell 'rm "/sdcard/Download/File Syncer/x.txt"'`. With one kind
  the phone's shell splits it, removes nothing and says so quietly.
- **Count devices, do not list them.** Three commands put private values
  on the screen although their output was passed through a mask
  (2026-12-05 and 2026-12-07): `xcrun devicectl list devices` (an older
  iPad's identifier is 40 hex characters in one piece, not the dashed
  form the mask knew), `adb devices -l` (a phone on wireless debugging
  is listed under a name that holds its serial number) and `pgrep -fl`
  for the Mac app (its `dns-sd` child has the device's id, its name and
  the code's tag as arguments). A mask only knows the shapes one thought
  of. Ask for a number (`| grep -c …`) or for one named field, and keep
  identifiers inside the script that needs them.

- **`… | grep -q` under `set -o pipefail` can say "no" to a "yes".**
  `grep -q` leaves at the first find and closes the pipe; a program that
  still writes then ends with an error (141), and with `pipefail` the
  whole test counts as failed. `tool/allow_mac.sh` asked `xattr -r "$app"
  | grep -q com.apple.quarantine` this way: on a small folder it worked,
  on the real app (228 lines from `xattr`) it answered "Nothing to do"
  and left all 114 marks, so `make allow` did nothing on a downloaded
  2.10.0 (2027-01-01). Count instead (`grep -c`, which reads to the end),
  and after changing something look again whether it changed. A script
  like this is tried on a copy of the real thing, not on a folder of
  three files.
- **In zsh `log` is the shell's own command,** not macOS's: `log show …`
  ends with "too many arguments". Write `/usr/bin/log show --start … --end
  … --info --predicate 'process == "Finder"'`: that is how to see
  afterwards whether Finder was asked to show a folder at a given second.
- **zsh does not split variables into words.** `E="-s emulator-5584";
  adb $E shell` fails with "-s requires an argument". Use
  `export ANDROID_SERIAL=…` or a function: `a(){ adb -s <serial> "$@"; }`.
  It fails silently where the program takes one long argument: with
  `more="--build-name=1.5.9 --build-number=6 …"`, `flutter build $more`
  made a Mac app of version "1.5.961.5.9" (2026-12-10). Use a list:
  `more=(…)` and `"${more[@]}"` (`docs/releasing.md`).
- **`adb shell` reads the rest of a script's input.** Inside a heredoc or
  a loop it swallows the following lines and the script stops silently.
  Add `</dev/null` to every `adb` call in a script.
- **`adb shell` loses inner quotes.** Wrap the whole remote command in one
  pair of double quotes: `adb shell "run-as <package> sh -c '…'"`.
- **An unquoted `--include=*.dart` fails in zsh** ("no matches found").
  Quote the pattern.
- **`pgrep -f <name>` finds the shell that asks,** when the name stands
  in that shell's own command line: a helper then looks alive for ever.
  Write the pattern so that it does not match itself (`[s]lowmac`), or
  look for the port the helper listens on.
- **`kill $!` after starting a shell function in the background ends the
  function's shell, not the program it started.** A `dart` run begun
  that way went on listening. End it by name (`pkill -f`), and check
  that its port is free.
- **A multi-file edit script that stops halfway leaves half the edits.**
  After a failed script, check every file it was meant to change.
- **With several agents in one checkout, whatever is staged goes into the
  next commit, whoever makes it.** `git rm` stages at once: six files
  removed for one task ended up in another task's commit, which then does
  not build on its own. Stage nothing ahead of time. Remove files with
  plain `rm`, `git add` a new file only right before the commit, and name
  the paths in the commit itself, which leaves out whatever else is
  staged: `git commit -m "…" -- path1 path2`.
- **A scripted tap right after starting the app can be lost.** Wait until
  the screen's content is there, then tap. When matching the screen's
  content, match the exact attribute (`content-desc="Send text"`), not a
  word that also appears in the title.
- **Android's folder chooser refuses some folders itself:** the top of
  the storage and `Download` as a whole ("Can't use this folder"); a
  folder inside them is fine. It opens at the top when the folder it was
  asked to open at does not exist yet, as on a new phone before the first
  file. What it returns is a tree id of the same form as a document's
  (`primary:Documents/Received`), and it asks the user once more ("Allow
  File Syncer to access files in …?") although the app writes by path.
- **`adb shell` splits a quoted value again.**
  `adb shell settings put global device_name "Pixel 8"` stores "Pixel":
  the phone's shell sees two words. Quote twice: `'"Pixel 8"'`.
- **`uiautomator dump` right after a tap may keep the old screen's file**
  when the screen is still moving. Wait, dump, and check that the dump
  holds what was expected before tapping by it.
- **There is no `am task remove`.** Swipe the app away through the recents
  screen.
- **`uiautomator dump` waits until the screen stands still.** While a
  progress bar moves it hands back the screen from before or after. For
  a moving screen take a picture (`adb exec-out screencap -p`) and tap
  by coordinates read from a still screen.
- **`adb forward` moves about 250 MB a second** between the Mac and the
  emulator: a file must be several GB for a transfer to last long enough
  to look at. A sparse file (`truncate`) costs the Mac nothing; the
  emulator has about 8 GB free.

- **`(cd dir && program & echo $! > pid)` writes the id of the
  subshell,** not of the program: killing it leaves the program running,
  and the next run finds its port taken ("Address already in use").
  Start the program at the top level of the script after a plain `cd`,
  and end it by pattern as well (`pkill -f name.dart`).

## Recipes

### Try a Mac build without touching the owner's settings

The app reads its home folder from `HOME`, so a copy started with another
`HOME` has its own settings, folder and log.

```sh
cd app && flutter build macos --release
pkill -x "File Syncer"          # only one copy can hold port 8765
HOME=/path/to/a/temp/home \
  "build/macos/Build/Products/Release/File Syncer.app/Contents/MacOS/File Syncer"
```

Afterwards: stop the copy, check for a leftover `dns-sd -R` process, delete
the build copy and the temporary home, and open the installed app again:
`open "/Applications/File Syncer.app"`. A copy with a temporary home starts
as a new device without a key and shows the first start (**This is my
first device**, **Join my devices**; since 2.0, not published).

To start the copy as a device that is set up, write
`Library/Application Support/dev.screensync.mac/settings.json` into the
temporary home first, with the sample values: `id` (sixteen hex digits),
`name`, `folder` (outside the project), `showOnReceive` false, and a
`key` that no real device has: `CircleKey.random().encode()` from a few
lines of Dart, written straight into the file and never printed (rule
1). Copies and played devices that are to find each other get the same
key. (Before 2.0 the `code` `483920` with `codeChosen` true did this.)
A picture of its window: the window's number from
`CGWindowListCopyWindowInfo` for the copy's process (a few lines of
Swift), then `screencapture -l <number> -o -x <file>`. Files
are sent to it by a played sender; its window cannot be pressed from a
script ("macOS" above).

### Run two or three Mac copies against each other

Done so on 2026-12-15 for auto-sync and the order of the devices, with
the owner's app running the whole time. One throwaway `main` outside
the repository ("What needs a click in the Mac window", below), built
once with `flutter build macos --debug -t <that file>` and copied out
of `app/build`; each copy is that one app started with `--background`,
its own `HOME`, and its own two ports from the environment (the app's
and the command port's). What made it work:

- **`AppController(port:)` and the announcement carry any port,** and
  the copies find each other through Bonjour on the same Mac. Give
  each a sample name of its own through the shell's `deviceName`, pass
  no login item, and leave out the `pkill` of announcements.
- **One circle the real way:** press **Set up my first device** on one
  copy, **Add another device** there, **Join my devices** on the next,
  and let the script read the six digits from the first copy's screen
  and type them into the other without printing them. (A mask for
  what is printed must allow the space in "123 456".)
- **The shell is a subclass of `ChannelShell`** whose choosers hand
  over a path the script named, and whose `notify` and `showInFinder`
  write down that they were called: one line for a batch is then
  counted, not guessed from a banner. `allowNotifications` answers yes
  without asking, or macOS asks under the owner's app's name.
- **A timer that forces a frame every 40 ms** keeps a hidden window
  moving; without it a page pushed by the app itself (the question of
  auto-sync) is not there when the script looks.
- **Find things by their keys** (`ValueKey<String>`), tooltips and
  texts, and count only what a hit test at its centre reaches: the
  pages under the top one are still in the tree. A text is a poor
  handle where a sentence holds the same words as a button.
- **Tiles are off until a device is ticked:** a tap on Folders with
  nobody chosen does nothing, and says nothing.
- **A debug build writes a layout that does not fit** into
  `FlutterError.onError`: collect it, and a walk through every page in
  Russian is also a check for overflow.
- **A played mouse:** a hover, a down with `buttons: kPrimaryButton`,
  moves and an up of `PointerDeviceKind.mouse` through
  `GestureBinding.instance.handlePointerEvent`; holding before the up
  gives time for a picture of the lifted tile.
- **Quit through the command port** (auto-sync's `close`, the
  controller's `close`, `exit`): the announcement ends with it, and a
  "receiver that is closed" is then really gone. Afterwards delete the
  copy, the homes and `app/build/macos/Build/Products/Debug/File
  Syncer.app`, which is the throwaway and not the app.
- **zsh: a script variable named `path` empties `PATH`.** The helper
  then finds no `curl`.

The emulator beside them: its app lists the Mac copies by itself and
sends to them. The other way round needs help, because a Mac cannot
reach the emulator: `adb forward tcp:<a> tcp:8765`, a small Dart
program (the `protocol` package alone) that listens on every address
of the Mac at port `<b>`, passes each connection on to `127.0.0.1:<a>`,
and starts `dns-sd -R <the phone's id> _screensync._tcp local <b>`
with what the phone would say (`name`, `v`, `circle` from a copy's
settings read inside the program, `folders`, `checks`, `sync`,
`type`); then **Search again** on the copy. Pause the phone's own
rules first: when the phone speaks to a copy, the copy lists it where
it spoke from, at port 8765, which on the build Mac is the owner's
app. The phone's id is the key of its tile on a copy's Home. A finger
that holds: `adb shell 'input motionevent DOWN x y; sleep 1; input
motionevent MOVE …; input motionevent UP …'` (`input draganddrop`
holds too short for 650 ms).

### Activity and its retries between the emulator and two Mac copies (2026-12-15)

Run so for Activity, with the recipe above ("Run two or three Mac
copies against each other") and the emulator joined to the copies'
circle. What was learned:

- **`ChannelShell.ask` brings the window forward.** A copy that is to
  stay hidden answers the question in its shell (`ask` overridden to
  return what the script set); with **Ask me first** on the receiving
  copy and the answer "no", the sender gets a real decline.
- **Pages pile up on a copy that receives**: every arrival and text has
  its page. Press **Done** / **Close** until Home is back before
  looking for a key of Home; a tap that finds nothing says "not found".
- **A send to a device that is switched off ends after ten minutes**
  (`waitFor`), not before: start it, work on the other device, come
  back. Quitting a copy through its command port is "switched off".
  That is the way to a real "Not sent" and "Retry for … only".
- **A stopped transfer needs something slow.** Six files of 500 MB
  between two copies on one Mac take about ten seconds each in a debug
  build: wait for "1 of 6 sent", then **Stop sending**. `mkfile -n`
  makes them at once; they are deleted with the temporary homes.
- **Keep the sample files inside the copy's home**: a path outside it
  is written in full in a record, with the name of the user's folder
  in it, and a picture of that cannot be shown to anybody.
- **A page that lies over Home must look for devices itself.** Home
  searches while it is on the screen; under the review of a retry it
  does not, and a device that came back was not noticed for as long as
  the review was open (found in this run; `lookEvery`).
- **Do not close windows with AppleScript.** The first `osascript -e
  'tell application "Preview" …'` asks the user for leave to control
  the app and waits two minutes for the answer. A file opened for real
  (`open`) leaves its Preview window: say so in the report.
- **`pgrep -f 'dns-sd -R'` shows the owner's app too** (port 8765).
  Only the announcements with the copies' ports are yours.
- **`adb devices` may list real phones** (wireless debugging). Every
  command goes through a helper that picks the serial whose `emu avd
  name` is `fs_redesign`, and nothing else.
- **A made-up PDF (a few bytes) opens and closes at once** in
  Android's viewer, which looks like "nothing happened". Make a real
  one (`magick picture.jpg file.pdf`). The log line "Unable to check
  Uri permission because caller is holding WM lock" at every start is
  the system's own and means nothing.

### Open a file from Android without a FileProvider (2026-12-15)

Another app cannot read a path. For a file in the shared storage,
`MediaScannerConnection.scanFile(context, [path], null) { _, uri -> }`
answers with the media store's `content://media/…` address of it
(indexing it first if need be); `ACTION_VIEW` on that with
`FLAG_GRANT_READ_URI_PERMISSION` lets the viewer read that one file
(seen: Photos for a JPEG, the PDF viewer for a PDF, API 35). The answer
comes on another thread and may never come: answer the channel once,
from the main thread, with a time limit. A folder opens in Android's
Files with `ACTION_VIEW` on
`DocumentsContract.buildDocumentUri("com.android.externalstorage.documents",
"primary:Download/Trip")` and the type
`DocumentsContract.Document.MIME_TYPE_DIR`; `startActivity` needs no
`<queries>` entry for it, and throws `ActivityNotFoundException` on a
phone that has nothing for it.

### A widget test of a list at the foot of the screen

The test font is wider than a phone's: at 396 wide All / Sent /
Received stand under each other, and the list begins lower than on a
device. Rows of a `ListView.builder` below the edge are not built, so
`find` does not see them, and `scrollUntilVisible` leaves the row at
the very edge. Print the rows with their places once
(`tester.getTopLeft` of every `RichText`), then drag by a number.

### Try the phone app without the real phone

Use an Android emulator (API 35 was used). If the computer has none:
`sdkmanager "emulator" "system-images;android-35;google_apis;arm64-v8a"`,
then `avdmanager create avd`, with `JAVA_HOME` set to the JDK that
`flutter doctor -v` names (the SDK's tools do not find it themselves).
Start it with `-no-window` and take pictures with
`adb exec-out screencap -p`. With a real phone also connected, set
`ANDROID_SERIAL=emulator-5554` first so that nothing reaches the phone. A
new install has no key, so the emulator's app and the owner's devices do
not see each other; keep it so with **Set up my first device** (or by
adding it to played devices), never by adding it to the owner's. Install a debug or release
build (it needs no permission for files since 2026-12-22), and put a test
picture onto it to send. Uninstall the app and remove the test files
afterwards. Things the emulator showed correctly: discovery,
sending both ways, questions, notifications, background receiving, a
restart, forced Doze.

**The media picker does not see what `adb push` brought** (nor did
Recent files, which the phone had up to 2.7.0)
until Android looks over its storage:
`adb shell content call --method scan_volume --uri content://media --arg external_primary`.
What the app receives is there at once: it tells Android of each file
itself (`scanFiles`).

To send from the emulator's app, play the other device on the Mac: the
`receiver` package on a port of its own, listening on every address of
the Mac (not only the loopback: the emulator comes in over the Mac's
Wi-Fi address), announced with `dns-sd -R` with `v=2` and the tag of a
throwaway key, and serving that key's certificate. The app then lists
it once it shares that key: give the emulator's app the same throwaway
key by adding it to the played device (a played host with **Add a
device** open), or play a device that holds the key the emulator made. In Android's file chooser a long press takes the
first file (`adb shell input swipe X Y X Y 900`), a tap each further
one, **Select** ends it (one file alone: a tap on it). Find the places
to tap in a screenshot: a tap on a button found by its description did
not always land.

Several devices are played the same way, each copy with an id, a name
and a port of its own (2026-12-10: two of them, to try a send to
several devices). Let the program that plays the device start `dns-sd`
itself with the tag of its key, so that the key is never on a
command line or in a log; stop the announcement with the program. A
device that is "off" is the program not running: start it late to see
what waited go. **The emulator's network can break a long transfer by
itself:** in one run its sign changed from Wi-Fi to mobile data, a
transfer crawled at about 3 MB a second and then ended as a lost
connection; the next one ran at full speed. Try again before looking
for the fault in the app.

Background checks that were run: app on screen; Home pressed; swiped away
from recents; never opened after an update; after a reboot; forced Doze
(`adb shell dumpsys battery unplug`, screen off,
`adb shell dumpsys deviceidle force-idle`; undo with
`adb shell dumpsys battery reset`).

### Try a notification's button in the emulator

Done so on 2026-12-07 for **Copy** on a text's notification. The app in
the emulator with the sample code, `adb forward tcp:<local> tcp:8765`,
and a sender played from the terminal ("Play the sender from the
terminal"; for a text: one file, `kind: OfferKind.text`).

- **Another app in front:** `adb shell am start -a
  android.settings.SETTINGS`. Its search field is also where to paste.
- **See the notification:** a picture within a few seconds of sending
  shows the banner; `adb shell cmd statusbar expand-notifications`
  opens the shade (`… collapse` closes it). Find the button in the
  picture and tap it with `adb shell input tap X Y`.
- **Is it on the clipboard?** Tap a text field, `adb shell input
  keyevent 279` (paste), take a picture. An old clipboard pastes too:
  send a text that differs each time.
- **Did the app come to the screen?** `adb shell dumpsys activity
  activities | grep topResumedActivity` names the app in front.
- **No screen:** `adb shell input keyevent 187` (recent apps), swipe
  the app's card up; `dumpsys activity activities` then has no
  `MainActivity` of the app while `pidof` still finds its process.
- **A locked phone:** `adb shell locksettings set-pin 1234`, then
  `input keyevent 223` (screen off) and `224` (on, at the lock screen).
  Unlock: `input keyevent 82`, `input text 1234`, `input keyevent 66`.
  Afterwards `locksettings clear --old 1234`.

### Try the updater without publishing

The updater looks at GitHub and trusts one key, so a real update can
only be seen after a release. To see everything else, play GitHub on the
Mac and give two builds other values (`docs/how-it-works.md`, "Updates").
Done so on 2026-12-07 for Android. Everything lives in a folder outside
the project.

1. **A try-out key,** never the real one:
   `cd app && dart run tool/update_file.dart key --key=<folder>/try.key`
   prints its public half.
2. **Two builds** that look at the Mac and trust that key. The "old" one
   is the app as it is; the "new" one says it is a later version:

   ```sh
   common="--dart-define=FS_UPDATE_FROM=http://10.0.2.2:8899/releases/ --dart-define=FS_UPDATE_KEY=<public half>"
   flutter build apk --release $common                      # the old one
   flutter build apk --release $common --build-name=1.3.0 --build-number=4 \
     --dart-define=FS_VERSION=1.3.0 --dart-define=FS_BUILD=4   # the new one
   ```

   `10.0.2.2` is the Mac as the emulator sees it. Copy each file away
   before the next build: both are written to the same place.
3. **What GitHub would serve,** as files:
   `<folder>/site/releases/download/v1.3.0/FileSyncer-android.apk` (the
   new one) and, made by the tool from a folder that holds the three
   release files (the other two may be any small files),
   `site/releases/latest/download/update.json` and `update.json.sig`:
   `dart run tool/update_file.dart sign <dist> --key=<folder>/try.key --trust=<public half> --version=1.3.0+4`.
4. **Serve it:**
   `python3 -m http.server 8899 --bind 127.0.0.1 --directory <folder>/site`.
   Its log shows what the app asked for.
   With `--news=<a list like tool/whats_new.json>` the pretend version
   says what is new; `--news=none` signs it without. Only the "old"
   build and these two files are needed to see the question; the new
   file only when **Update** is to go through.
   **To let hours pass,** set the emulator's clock: `adb root` (this
   emulator allows it), `adb shell settings put global auto_time 0`,
   then `adb shell "date @<seconds>"` with the emulator's own `date +%s`
   plus the hours. Stop the app before, start it after: it looks when
   it starts. Put `auto_time` back to 1 afterwards. The pretend
   server's log says whether the app looked, which a picture cannot. A
   format with a space in it (`date '+%d.%m %H:%M'`) does not survive
   `adb shell`: use one without.
5. **In the emulator** install the old one (`adb install -r`), allow
   all-files access, open it. To see the question again the same day,
   `adb shell pm clear dev.screensync.screensync` (the emulator only:
   it wipes the app's settings) and grant the two permissions again; to
   see it in another language without tapping through the settings,
   `adb shell cmd locale set-app-locales dev.screensync.screensync
   --locales ru` (or `sr-Latn-RS`, `en`) before starting the app. To look at the first time again, take the
   switch back: `adb shell appops set dev.screensync.screensync
   REQUEST_INSTALL_PACKAGES default`. Android's own dialogs are found in
   a picture; tap only what a picture showed (a blind Back cancelled the
   update twice).

For a Mac the same with `http://127.0.0.1:8899/releases/` and a copy
with a temporary home ("Try a Mac build without touching the owner's
settings"). For Windows, `tool\package_windows.ps1 -TryArgs "<the
arguments>"` makes the installer in `dist\try`, built with
`http://127.0.0.1:8899/releases/`; the laptop reaches the Mac's server
through `ssh -N -R 8899:127.0.0.1:8899`. Done so on 2026-12-07: back up
the laptop's `settings.json` first, install the "old" installer over the
app inside the signed-in session and start it, also once with
`--minimized` as at login; afterwards install the published installer
again (it lies in the laptop's `dist`; compare its SHA-256 with the
release's `SHA256SUMS.txt`), put the settings file back, start the app,
and delete `dist\try`. On the laptop's own network the download is over
before a picture can be taken: the progress bar was not seen there.

A try-out build must never be given to anybody: it trusts a key that
lies in a temporary folder.

### A column in which one child gives way, with layout builders inside

Learned 2026-12-14 on Home. "The cards stay at the foot and the grid
shrinks first" cannot be asked of a `Column` with `Expanded` inside a
scroll view (the height is unbounded there), and intrinsic heights fail
as soon as a child holds a `LayoutBuilder`. `FitColumn` lays the fixed
children out first and gives the one that gives way what is left; the
grid inside decides its rows in a `LayoutBuilder` from that. Two traps:

- **What the grid decided is known only after layout.** The line under
  it ("1–3 of 12") is built before; the list notes the rows after the
  frame and builds once more. A test of a low screen needs one more
  `pump()` before it reads that line.
- **A grid that snaps to rows undoes a scroll to a part of a tile.**
  `ensureVisible` on a word inside a tile puts that word at the top; the
  snap then moves to the nearer row, which may be the next one. Tests
  scroll to the tile itself and by a row at a time.

### The stores (2026-12-28)

- **In `build.gradle.kts` the word `java` is Gradle's own**, not the
  package: `java.util.Base64` does not compile there ("Unresolved
  reference 'util'"). Import the class at the top of the file.
- **Flutter hands every `--dart-define` to Gradle** as the project
  property `dart-defines`: the pairs `NAME=value`, each in base64,
  joined by commas. So one word can decide in Dart and in the manifest
  together.
- **A manifest laid over the main one can take things out**:
  `tools:node="remove"` on a permission or a receiver, in a file given
  to a build type's source set
  (`sourceSets.getByName("release").manifest.srcFile(…)`). No product
  flavour is needed, and no build command changes.
- **The manifest inside an app bundle is not text, but its names are**:
  `unzip -p app.aab base/manifest/AndroidManifest.xml | grep -a NAME`
  finds a permission. For an APK, `aapt2 dump permissions`.
- **16 KB pages**: `zipalign -c -P 16 -v 4 app.apk` must end with
  "Verification successful", and `llvm-objdump -p lib.so | grep LOAD`
  must show `2**14` or more for the 64-bit libraries (the 32-bit ones
  may have `2**12`).
- **A version of the same number goes over the installed app and back.**
  To try a build on the phone and then return to the published one,
  build it with the published version's number: Android refuses a
  lower number without removing the app.
- **For some seconds after a start every device is "Offline"** on Home.
  A picture taken four seconds after the start showed seven offline;
  at twelve seconds four were online. Wait before judging.
- **A file added to the iOS project by hand** needs four lines in
  `project.pbxproj`: the file, its place in the group, the build file,
  and its line in the Resources phase. `plutil -lint` reads the project
  file too. Whether it worked: the file is inside
  `build/ios/iphoneos/Runner.app` after a build.
- **What a built iPhone app calls** that Apple wants a reason for:
  `nm -u <binary> | grep -E "_(stat|fstat|lstat|statfs|fstatfs)$"` on
  the Runner and on each framework in `Runner.app/Frameworks`. The
  database of Activity (`CSQLite`) asks for dates and for free space
  and says nothing itself; the app's file does.
- **In the simulator, a tap that leaves the app** shows "◀ File Syncer"
  at the top left of the next picture; Safari needs some seconds more
  for its first page.

### Try the iPhone and iPad app in the simulator

Nothing shows on the Mac's screen: the simulator runs without a window.

```sh
xcrun simctl list devices available        # pick an iPad and an iPhone
xcrun simctl boot <id> && xcrun simctl bootstatus <id> -b
(cd app && flutter build ios --simulator --debug)
xcrun simctl install <id> app/build/ios/iphonesimulator/Runner.app
xcrun simctl launch <id> dev.screensync.ios
xcrun simctl io <id> screenshot <a path outside the project>.png
tool/ios_drive/drive.sh <id> <a folder outside the project> "tap=Set up my first device|wait=3|shot=home|dump=home"
```

(Before 2.0 the first start asked for a code:
`tap=I have a code|tap=Six-digit code|type=483920|tapx=Save`.)

- **`tool/ios_drive`** taps, types, rotates, goes to the home screen and
  writes pictures and a list of everything on the screen with its label
  and place (`dump`). It finds Flutter's parts and the system's pickers
  by their words; inside a picker, read the places from a dump and use
  `tapat=x,y`. Its steps are at the top of `Drive.swift`.
- **The simulator shares the Mac's network.** The app finds a played
  device ("Look at the Windows app from the Mac": the `receiver` package
  on another port, announced with `dns-sd -R` and a throwaway key) and
  sends to it with the owner's Mac app running. But **port 8765 belongs
  to the Mac app**: the simulated app then says "Port 8765 is in use" and
  cannot receive. For the receiving checks stop the Mac app for those
  minutes (first make sure it holds no connection), play the sender
  against `http://127.0.0.1:8765`, and start the Mac app again with
  `open -g`. Two simulators cannot both receive either. The native pass
  of 2026-12-12 instead built throwaway copies of the iOS app with the
  port changed (one port per simulator), which receive beside the
  owner's running app; such a copy is a test build only.
- **Starting the Mac app ends the announcement of a played device** (it
  removes every `dns-sd -R`): start the played device again afterwards,
  or the simulator finds nothing.
- **To read the status line of a send, stop the Mac app too.** With the
  port taken the simulated app shows "Port 8765 is in use" where the
  status is, and a problem hides what a send says.
- **A device that sleeps is played by stopping the played device** (its
  `dns-sd -R` must end with it) and starting it again: the simulated app
  then waits ("Waiting for MacBook Pro. Open File Syncer there.") and
  sends by itself about a second after the played device is back.
- **Files to send:** `xcrun simctl addmedia <id> <file>` puts a photo or
  video into the library (six sample photos are there already). A file
  for the Files app goes into the folder `File Provider Storage` under
  `~/Library/Developer/CoreSimulator/Devices/<id>/data/Containers/Shared/AppGroup/`.
- **What arrived** is in `Documents` under
  `xcrun simctl get_app_container <id> dev.screensync.ios data`;
  the clipboard is read with `xcrun simctl pbpaste <id>`.
- **Dark mode:** `xcrun simctl ui <id> appearance dark`.
- Afterwards: `xcrun simctl uninstall <id> dev.screensync.ios`, remove
  the test files by name, `xcrun simctl shutdown <id>`.
- **A new run of `drive.sh` puts the app behind the driver's own for a
  moment.** A transfer that is under way then stalls, and ten seconds
  later the app says "The connection was lost." (seen twice on
  2026-12-03, and taken for a defect of the app at first). Start the
  transfer inside the run that looks at it, with `activate` as the first
  step and `wait=` between the steps; start a played sender from the
  shell a few seconds after the run (`(sleep 13; …) &`).
- **A popup that stays open hides the screen under it from the driver:**
  `tapx=Send file: not found`. A send that did not go keeps its popup
  until **Close**; close it before the next steps.
- **Make a transfer slow enough to look at.** On one computer a photo is
  through before a picture can be taken. Put a slow wire in front of the
  played device: a few lines of Dart that listen on the announced port
  and hand the bytes on to the played device's real port, a piece at a
  time with a pause (250 kB a second for each connection showed three
  bars moving for ten seconds). Requests are small and pass almost at
  once. The same wire in front of port 8765 slows a played sender.
- **A played sender must first ask who answers.** A request names the
  device it is for (`to`); with a made-up id the app answers "another
  device", which the sending code reads as "wasn’t found". Send a
  request for one file, take `who.id` from the answer, end it with
  `done`, then send to that id.
- **A folder for the folder picker:** put it into the app's own
  `Documents` (under `get_app_container … data`); the picker opens in
  "On My iPhone › File Syncer". On 2026-12-14 the picker listed that
  folder as empty although it held one; **Open** there picks the folder
  that is open, which was enough to see a folder with folders inside
  copied and listed. Tapping a folder's picture by its words or its
  place did not go into it; **Forward** and **Back** in the picker did.
- **A device to send to without a second device:** stop the app, add
  `{"id": "sample-mac-0001", "name": "MacBook Pro"}` to `targets` in
  `Library/Application Support/settings.json` of the app's container
  with a script that prints nothing of the file, start the app. The
  tile is there, away and ticked, and the cards are on.
- **What the simulator cannot show:** the local-network question (it
  never asks), real Wi-Fi, what iOS does to the app off the screen, how
  long a big video takes to come out of the library, signing.

### Put the app on a real iPhone or iPad

Done once, on 2026-12-02, with an iPad (7th generation, iPadOS 18) and a
free Apple ID. The device on a cable, unlocked, trusted, Developer Mode
on; the team in `app/ios/Flutter/Signing.xcconfig` (see "iPhone and
iPad" above for how it gets there).

```sh
xcrun devicectl list devices                       # the real one says "physical"
xcrun devicectl device info details --device <id>  # system version, Developer Mode
(cd app && flutter build ios --release)            # signs by itself; four minutes
xcrun devicectl device install app --device <id> app/build/ios/iphoneos/Runner.app
xcrun devicectl device info processes --device <id> | grep Runner.app   # is it running?
```

- Installing again over the app keeps its settings and files. **Never
  uninstall it:** the key, the name and the received files go with it.
- An install ends the running app. Start it again, with the device
  unlocked: `xcrun devicectl device process launch --device <id>
  dev.screensync.ios`. Which version is there:
  `xcrun devicectl device info apps --device <id> | grep screensync`.
- **`devicectl list devices` prints the real device's identifier.** Keep
  it out of everything that is committed.
- The device's id and name are personal: they stay out of the documents.
- From the Mac, `dns-sd -B _screensync._tcp` lists the devices that are
  announced (by their ids), and `dns-sd -L <id> _screensync._tcp` says
  which host one is. Its answer also holds the tag made from the key:
  not a secret, but it marks the owner's devices; do not paste it into
  anything that is committed.
- **After the seven days have run out, the next build gets seven new
  ones by itself** (2026-12-27, ten days after the end): `flutter build
  ios --release` signed with a permission of that minute. But the trust
  the owner gave on the device is gone with the old one: the app does
  not start until they trust their Apple ID again (Settings › General ›
  VPN & Device Management). `devicectl device process launch` says
  "RequestDenied" until then, and "Launched application" after.
- **Is the device locked?** `xcrun devicectl device info lockState
  --device <id>`: `passcodeRequired: true` means it is.
- **What the app received can be read over the cable,** for an app this
  Mac signed: `xcrun devicectl device info files --device <id>
  --domain-type appDataContainer --domain-identifier dev.screensync.ios
  --subdirectory Documents` lists the folder, and `devicectl device copy
  from` with the same domain, `--source Documents/<name>` and
  `--destination <file>` brings one file back, to compare its checksum
  with what was sent. So a transfer to a real iPad can be checked
  without anybody reading its screen.

### Writing for Windows on the Mac

Most of the Windows app is Dart and is tested on the Mac with fakes for
what Windows does (the dialogs, `reg`, Explorer, the window). What that
cannot show is listed in `docs/open-items.md`. Traps met on the way:

- **A list inside a record is compared by identity.** `expect(calls,
  [('reg', ['add'])])` fails with two lines that read the same. Compare
  the record's fields one by one.
- **The test type is as wide as it is high.** A test that says "this
  sentence fits on one line" fails for any sentence of ordinary length,
  whatever the layout. Measure the layout (who gets how much room), and
  judge line breaks in a rendered picture ("Look at a screen without a
  device").
- **The six digits are black boxes in a rendered picture**: the
  test has no Menlo or Consolas. That is the picture, not the app.
- **`flutter pub get` on the Mac rewrites the Windows plugin lists** under
  `app/windows/flutter/` when `app/windows` exists: commit them, or the
  first build on Windows changes them.
- **A Windows icon file without a picture library:** `tool/make_ico.py`
  reads PNGs (made with `sips -z`) and writes the `.ico`, small sizes as
  plain bitmaps. Check an entry by packing it alone and turning it back
  into a PNG with `sips -s format png`.
- **Windows PowerShell 5 reads a script without a mark as the system's
  own alphabet.** Keep `.ps1` files plain ASCII.
- **The Mac app kills every `dns-sd` announcer when it starts**, so a test
  copy must never run beside the owner's installed app (it would take
  that app's announcement down for a few seconds). Stop the installed app
  first, as the recipe above says, or do not run a test copy.

### Look at the Windows app from the Mac

With the owner signed in at the laptop, a PowerShell script run as a
scheduled task in their session ("A Windows build computer") can do what
a person at the screen does. What worked on 2026-12-02:

- **A picture of the app's window alone,** not of the screen: find the
  window by its class `FILE_SYNCER_WINDOW` among the windows of the
  process (`EnumWindows`, `GetWindowThreadProcessId`), then
  `PrintWindow(hwnd, hdc, 2)` into a bitmap. It also works while another
  window covers it. Call `SetProcessDPIAware()` first, or the sizes are
  wrong on a scaled screen. Copy the PNG back with `scp`.
- **A click:** put the window on top (`SetWindowPos` to topmost, then to
  not topmost), then `SetCursorPos` and `mouse_event` at the window's
  corner plus the point read from the picture. A click on the title bar
  first makes it the window in front.
- **Typing:** `[System.Windows.Forms.SendKeys]::SendWait`, with each of
  `+ ^ % ~ ( ) { } [ ]` put in braces. Refuse to type unless a window of
  `screensync.exe` is in front, so that nothing goes into the owner's
  other programs.
- **Windows' own dialogs** belong to the app's process (class `#32770`).
  In "Open", a full path and Enter picks the file. In "Select Folder",
  Enter after the path only goes into the folder; a second Enter picks
  it.
- **The task's own hidden PowerShell window is in front when the script
  starts,** so "is the app in front?" cannot be answered from a later
  run. A dialog box of the app comes to the front with a click on its
  own title bar; only then is typing accepted.
- **Home's rows move between the picture and the click.** After a
  transfer the list puts the device last sent to first, and a result
  ("Files saved") lies over the top of Home for some seconds and then
  goes, which moves every row up. On 2026-12-27 two clicks meant for
  the owner's Mac and phone ticked two other devices of the list; a
  picture taken before **Files** was pressed showed it, and nothing was
  sent. Tick, take a picture, and only then go on; the Review page
  names every device once more before anything leaves.
- A big file to send is made at once with
  `fsutil file createnew <path> <bytes>`.
- The other device is played from the Mac: "Play the sender from the
  terminal" against the laptop's address; and, for the laptop to find
  something, the `receiver` package started on another port with a
  throwaway key and announced with `dns-sd -R <an id> _screensync._tcp
  local <port> name=<encoded name> v=2 circle=<tag>`. End only that
  `dns-sd` afterwards.
- Put the app back as it was found: quit it, delete the test files by
  name and the test `settings.json`, start it again.
- **Once the laptop is one of the owner's devices,** a throwaway key no
  longer reaches it, and only one copy of the app can run. A sender
  script then reads the key from the Mac app's settings file inside the
  script and prints nothing of it (with 1.x it read the code the same
  way). Give the test files a name of their own
  (`fs-test-…`) and remove exactly those from the owner's folder
  afterwards; leave the owner's settings alone.

### Try new pages in a Windows window, apart from the app (2026-12-19)

The installed app cannot be used to look at a page that lists the owner's
files, and a second copy ends at once: `main.cpp` allows one. What worked,
without anything seen or asked on the laptop's screen:

- **A throwaway `main`** outside the repository, built with `-t`. It makes
  an `AppController` with settings in a test folder and a `WindowShell`
  whose `recentFiles` looks into a folder of samples, and it never calls
  `start()`: nothing listens, so Windows' firewall asks nothing, and
  nothing is announced. `LocalizedApp` around an empty page, and the page
  to be tried opened by a command.
- **In the build tree, for this build only:** another name for "one copy
  only" in `main.cpp`, another window class in `win32_window.h`, the window
  at 6000 to the right, shown with `SW_SHOWNOACTIVATE`. A script changes
  the files, builds, copies `Release` away under another name of the
  program, and puts the files back with `git checkout`.
- **The command port is on 127.0.0.1**, reached from the Mac with `ssh -N
  -L`. The same commands as in a Mac copy ("What needs a click in the Mac
  window", below); drawings come back over it. Films are in them.
- Frames go on although the window is off the screen, so nothing has to be
  forced.

### Play the sender from the terminal

To see what the phone app does when something arrives, without a second
device: a throwaway file under `app/test/` whose name does not end in
`_test.dart`, with one plain `test()` that uses the app's own `PeerClient`
and does what `SendRunner` does: `offer`, `check` once a second while the
answer is "asking", `upload` each file with its `index`, `done`. Run it
with `flutter test <file>` (plain `dart` cannot: `PeerClient` takes
Flutter's `Listenable` since 2.0), against
`adb forward tcp:<local> tcp:8765`, and delete it afterwards. It needs the
emulator's key: add the emulator to a second copy of the Mac app (or the
other way round) and read the key from that copy's `settings.json`. Make
`CircleIdentity.of(key)` **once** and give `access` the same object every
time: a new one each time counts as a changed key, and every answer is
thrown away (`offer` gives `null`, though the phone said yes). Print
states only ("asking", "accepted", "saved"), never the key, the bearer or
a header. Remove the forward afterwards.

The check for duplicates can be played the same way (`presence`, then
`same`): its check id must be 16 hex characters, or the answer is as if
nobody were there (`unreachable`). And the key need not come from a
second copy: on a debug build the throwaway file can read the
emulator's own `settings.json` itself, with `Process.run` of `adb shell
run-as dev.screensync.screensync cat files/settings.json`, and print
nothing of it.

### Check a shared link

What the other person sees is a page in a browser, which no test of the
app runs. Two tools do:

```sh
cd app && dart run tool/link_page.dart [--minutes 10] [--host h] file…   # shares from a terminal
node tool/check_link_page.mjs [folder for pictures]     # the page in a real Chrome, half a minute
node tool/check_link_page.mjs --link 'http://…#…' --code '418 205' [folder of the originals]
```

- **The second** shares files of its own and uses the page as a person
  would: a wrong code, the right one, every download compared byte for
  byte, a line that is cut and one that stands still, five wrong codes,
  three languages, light and dark; and that nothing secret is in any
  request. Run it after every change of `page.html`, `link_web.dart` or
  the server.
- **The third** opens the link of a real device and downloads all its
  files.
- **The emulator's link** cannot be reached from the Mac: `adb forward
  tcp:18766 tcp:8766`, and put `127.0.0.1:18766` in the place of the
  address. To read the link, press **Copy link and code** and paste it
  into a search field of Android's settings (`input keyevent 279`), then
  `uiautomator dump`; from the simulator, `xcrun simctl pbpaste <id>`.
- **What Android says of it:** `dumpsys activity services
  dev.screensync.screensync | grep isForeground`, `dumpsys power | grep
  FileSyncer:link`, and the notification in `dumpsys notification`. On
  2026-12-19 all three were there while a link was open, with the screen
  off, in forced doze and with the app swiped away, and gone after **Stop
  sharing** with **Receive when closed** off.
- **A link works on one computer with several browsers,** also with an
  iPhone in the simulator (`xcrun simctl openurl <id> <link>`).
- **The Chrome without a window saves without asking;** a person's asks,
  and then behaves otherwise (`docs/decisions.md`, "A file that has come
  is saved by itself only when …"). So look at the page in a phone's
  Chrome too, after a change of how it saves. On the emulator, without
  its welcome page and the terms that it wants agreed to: `echo '_
  --disable-fre --no-default-browser-check --no-first-run' >
  /data/local/tmp/chrome-command-line` and `am set-debug-app --persistent
  com.android.chrome`; `pm clear com.android.chrome` makes it forget its
  answers (it remembers **Allow** for an address, and a second try then
  shows nothing). `adb forward tcp:9333
  localabstract:chrome_devtools_remote` opens the page to the same
  debugging as on the Mac, to read what it says; press with `adb shell
  input tap`, because a click from a script counts as no touch. A link
  from the Mac is reached at `10.0.2.2` (`link_page.dart --host`). Compare
  the files with `adb pull`: what the page says is no proof.
- **Firefox and Safari's engine:** Playwright brings both
  (`npm i playwright`, `npx playwright install firefox webkit`, with
  `PLAYWRIGHT_BROWSERS_PATH` in a folder of its own: about 600 MB), and a
  script of 150 lines does there what `check_link_page.mjs` does in
  Chrome. Start the browser with `HOME` and `CFFIXED_USER_HOME` set to an
  empty folder that has `Library/Application Support`, or Firefox ends
  with "Could not find profile folder". Playwright's `screenshot` adds a
  stylesheet, which WebKit reports as refused by the page's policy: that
  one is not the page's.

### Check two devices against each other from the terminal

- Same key? Compare the `circle=` values from `dns-sd -L` (above).
- Listening? `curl -k https://<address>:8765/x` gives `404`.
- Accepting? A small script reads the key from the settings, makes the
  bearer and the checked client as `circle.dart` and `peer_client.dart`
  do, calls `GET /offer/x`, and prints only the status: `200` with state
  `gone` means accepted, `401` means refused, a handshake error means
  another key. The script must not print the key, the bearer or any
  header.

### Update both of the owner's devices

1. `adb devices`: the phone must be listed.
2. `cd app && flutter build apk --release`
3. `adb -s <serial> install -r build/app/outputs/flutter-apk/app-release.apk`
4. `tool/install_mac.sh`
5. Check that both announce the same `circle=` value.

Update both in the same sitting whenever what travels between them changed.

### Look at a screen without a device

Flutter can paint the real screens into pictures on the build computer. A
throwaway test (named so that the suite does not pick it up, such as
`test/preview.dart`, and run by its path) loads the Roboto fonts from Flutter's own cache
(`bin/cache/artifacts/material_fonts`) with `FontLoader`, pumps the screen
with the fake controllers of `app/test/fakes.dart` at the size of a phone
or of the window, and ends with
`expectLater(find.byType(MaterialApp), matchesGoldenFile('<a path outside the project>/home.png'))`,
run with `flutter test --update-goldens`. Open the pictures beside those in
`designs/redesign/screens/`. This shows layout, colours, long words and the
dark appearance; it does not show the system's own parts (status bar,
keyboard, notifications, the Mac's title bar and native panels), and
without its fonts loaded a text is painted as blocks. Do not commit the
test.

### Try the update from version 1

A device of version 1 is listed by a 2.0 device as "update File Syncer
there" only when it announces the tag of the same code **made with the
same token**. So a 1.5.9 copy built for the test needs the token of the
2.0 build beside it; with another token its devices are strangers, not
outdated, and the hint is never seen. Install the old build, choose the
sample code, then install the new one over it (`adb install -r` on the
emulator: the name stays, the first start shows, and `oldTag` comes from
the kept code).

### Take pictures for `designs/`

Phone: the emulator, with sample names, and a key of its own made with
**Set up my first device** (since 2.0 there is no code; a fresh copy
has no `key`, so its first start shows **Connect your devices**, which is
itself a picture). Mac: a copy
with a temporary home (above), the light-mode arguments, the window brought
forward, then `screencapture -l <window id>`; or, for anything that needs
a click, a throwaway build that presses and draws itself (below). Never
the owner's own names, folder, key or digits. What `designs/screenshots/` needed
on 2026-12-11, for the pictures of 1.5.9 that are now in the history
(what 2.1.0's needed two days later is at the end of this recipe):

- **What needs a click in the Mac window: press and draw it from
  inside.** A throwaway `main` (outside the repository) starts the app
  as `_macMain` in `desktop_main.dart` does, with three changes:
  - a `ChannelShell` whose `chooseFiles` hands over sample files;
  - `port:` other than 8765, so the owner's app keeps running;
  - no `pkill` of the announcements.

  It also opens a command port on 127.0.0.1 that:
  - finds a text on screen (every `RichText` element, with
    `localToGlobal`);
  - presses it (`GestureBinding.instance.handlePointerEvent`, a touch
    down and up at its centre);
  - types (`EditableTextState.userUpdateTextEditingValue`);
  - draws the window (a `RepaintBoundary` around the app, `toImage` at
    the view's pixel ratio).

  Build it with `flutter build macos --profile -t <that file>`, with the
  test version's three build arguments. A profile build leaves the
  release in `app/build` alone and draws as a release does. Started
  with `--background`, the copy never comes forward: frames are drawn on
  request (`SchedulerBinding.instance.scheduleForcedFrame`), so its
  window can stay hidden while the owner works on the Mac.
- **Two traps of the forced frames.** `endOfFrame` never completes while
  the window is hidden unless a frame is forced, and a command waiting
  for it blocks every later one: answer each command on its own and give
  every wait a time limit. A spinner never stops moving: draw a search's
  state at once, without waiting for the window to be still, but half a
  second after the box opens, or the window behind is still darkening.
- **The title bar is the Mac's, not the app's:** put the top 64 pixels
  of one real picture of the same window on each drawing, and that
  picture's transparency for the rounded corners (`magick \( bar.png
  drawn.png -append \) mask.png -alpha off -compose CopyOpacity
  -composite`). Its colours match the drawing to within one step once
  the real picture is converted to sRGB. In dark, leave the bar off.
- **A build that believes it is older**
  (`--dart-define=FS_VERSION=1.4.0 --dart-define=FS_BUILD=5`) is offered
  the published version by GitHub, signature and all: the update
  question without a pretend server or key. Its `openPage` was made to
  do nothing, so no browser opens.
- **Stopping a copy with `pkill` leaves its announcement running:** the
  app ends its `dns-sd` child only when it quits normally. Afterwards
  list the sample id's announcements, printing only the process number,
  id and port (`pgrep -fl 'dns-sd -R c0ffee' | awk '{print $1, $4,
  $7}'`), and stop exactly those.

- **A tidy status bar:** Android's demo mode, `adb shell settings put
  global sysui_demo_allowed 1`, then `adb shell am broadcast -a
  com.android.systemui.demo -e command <c>` with `enter`, `clock -e hhmm
  0941`, `battery -e level 100 -e plugged false`, `network -e wifi show
  -e level 4 -e fully true`, `network -e mobile hide`, `notifications -e
  visible false`. Restarting the app can bring the notification icons
  back: send the last one again before a picture. In the notification
  shade, swipe the emulator's own notices away ("Set a screen lock",
  "Serial console enabled").
- **States that last long enough for a picture:** the played device
  ("Try the phone app without the real phone") can answer a request
  only after some seconds (its `decide` returns a `Future`), which
  shows "Waiting for an answer…", and can put a slow wire in front of
  its port, which keeps a bar on the screen. Stopping it in the middle
  of a transfer gives "The connection was lost". A played sender sends
  to the phone through a slow wire in front of `adb forward`.
- **The order of a send to several** is the order of the list, which is
  by name: make the first device in the list the fast one, the second
  the slow one, to see "Sent", "Now" and "Waits its turn" at once.
- **The Mac copy's settings decide what its window shows** without a
  click: one device or several chosen (`targets`), the language,
  "Ask me first" (then a played sender brings the question panel), and
  the first start (no `key`; before 2.0, `codeChosen` false). Start the
  played devices after the copy: it ends every announcement when it
  starts.
- **A dark window on a light Mac:** `-AppleInterfaceStyle Dark` makes
  the app dark but leaves the title bar light, which no user sees: cut
  the title bar off (64 pixels at 2×).
- **The Mac's pictures carry the display's colour profile and the
  time:** convert to sRGB and strip
  (`magick <in> -profile "/System/Library/ColorSync/Profiles/sRGB
  Profile.icc" -strip <out>`), then `xcrun pngcrush`.
- **Painting a view the window cannot be clicked to** ("Look at a screen
  without a device"): `debugDisableShadows = false` at the start of the
  test, or a popup's shadow is a thick grey frame (set it back to true
  at the end), and wait on a real clock
  (`tester.runAsync(() => Future.delayed(...))`) before the picture, or
  the card's background picture is missing.
- **`pgrep -fl dns-sd` prints the announcements' values,** the owner's
  own device among them. List only the ids you started, or cut the
  values off before printing.

What the pictures of 2.1.0 needed on 2026-12-13, when most of them
were painted ("Look at a screen without a device") because the disk had
no room for a throwaway Mac build and no devices were played:

- **Paint with the system's fonts, and the pictures look like the
  app.** Load them by the names Flutter asks for: `Roboto` (Flutter's
  own copies) for the phone, `.AppleSystemUIFont` from
  `/System/Library/Fonts/SFNS.ttf` for the Mac, with
  `debugDefaultTargetPlatformOverride = TargetPlatform.macOS` for the
  length of the test. The phone at the emulator's size: 1080 x 2400 at
  2.625, with 132 and 65 pixels of padding at the top and the foot.
- **A test has no emoji font and falls back on none.** The fruit of
  Check connection is drawn only when the theme's text names a
  fallback: load `NotoColorEmoji.ttf` (pulled from the emulator's
  `/system/fonts`) or the Mac's `Apple Color Emoji.ttc` under a name,
  and build the app with `textTheme.apply(fontFamilyFallback: [...])`,
  in a copy of `LocalizedApp`'s few lines.
- **A text whose style names no font is painted as blocks,** whatever
  is loaded: the test's own font cannot be replaced. One text is so,
  **Cancel** at the top of Send text. Before the picture, give such a
  `RenderParagraph` a span with the font's name (walk the render tree,
  set its `text`).
- **The status bar of a painted phone picture:** cut the top 140 and
  the last 70 pixels out of a capture, make the page's colour in them
  transparent (`magick … -fuzz 1.5% -transparent <colour>`), and lay
  them on each painted picture; one pair for light, one for dark.
- **Check connection is never captured on the build Mac's network.**
  The emulator's app reaches the Mac's port 8765 through the host's
  address, so the owner's Mac would be listed by name. Paint it, with
  a `ConnectionCheck` that hears what the test says.
- **`xcrun pngcrush -reduce` writes files that do not open** (seen
  with these pictures: "bad adaptive filter value"). Use `-rem alla`
  alone, and decode every result (`magick <file> null:`).
- **Find the emulator by its name before every use,** and again after
  a pause: on this day `emulator-5584` was another session's AVD, and
  taps meant for File Syncer landed in its app.
- **`designs/package_handoff.py` takes the pictures from the `<img>`
  tags of the pictures' page,** by the pattern of their names: keep
  both in step when the names change.

What the pictures of 2026-12-24 needed, when all were painted (a
small `Stage` and scenes that run as widget tests, the phone's bars
drawn by the stage itself):

- **A photo's small picture needs several turns of real clock and
  frame.** `FileImage` reads its file in steps: one
  `tester.runAsync` with a pump leaves the drawn sign. Five or six
  rounds show the photo; the picture cache then carries over to the
  later scenes of the same file. A film's picture comes from
  `FakeShell.pictures` and is there at once.
- **A language of `null` in the settings is the build Mac's own:**
  name `'en'` in every scene.
- **`tester.ensureVisible` scrolls its target to the top** even when it
  is in sight, and every later picture is shifted: call it only for
  what lies under the fold.
- **An iPhone's texts ask for `CupertinoSystemText` and
  `CupertinoSystemDisplay`:** load the Mac's `SFNS.ttf` under both
  names, or every word is blocks.
- **Pages that find the auto-sync engine need `AutoSyncScope` inside
  `home:`,** with a `Navigator` of its own, when the stage builds the
  `MaterialApp`.
- **A device's picture comes from `app.sawDevice(peer, type: …)`,**
  "12 min ago" from `FakeSend(app, now: app.now)`, the card **Missing a
  device?** from `connection: quietTools()`, the Mac's drop box from
  `fakeShell.drops`, and a Mac is a Mac only with
  `Settings.deviceType` set to `DeviceType.pc`.
- **Two scene files that write one picture name overwrite each other
  silently:** paint each file into a folder of its own and compare the
  names before merging.
- **Ask how many pictures are wanted before painting.** Every state of
  every page came to 972; the owner wanted one of each page, 38.

What the pictures of 2026-12-14 needed, when all but eight were painted
(two hundred of them, in a quarter of an hour of test runs):

- **Flutter's Roboto has no arrow.** "Settings → Setup" was painted
  with boxes: Android takes "→" from Noto Sans Symbols. Pull
  `NotoSansSymbols-Regular-Subsetted.ttf` from the emulator's
  `/system/fonts` and name it as a second fallback, after the emoji.
- **One file of scenes for both platforms:** a small `Stage` that
  knows whether it is the phone or the window (size, fonts, target
  platform, name prefix), and scenes that tap their way on with the
  widgets' keys (`setup-add`, `segment-<tab>`, `copies-<id>`,
  `tile-<name>`). `find.bySemanticsLabel` finds nothing in such a test;
  find a button without a key by its widget and label.
- **Dark is a setting:** `Settings.appearance = Appearance.dark`, and
  the test's root passes `themeModeOf(...)` on.
- **A picture of the foot of a page** is worth taking only when the
  page scrolled: let the helper that scrolls to the end say whether it
  moved, or the picture is a twin of the one before. `ensureVisible`
  before a tap can also leave the page a few points down: tap without
  it where the target is in sight.
- **The overlays of the status bar must be the transparent ones.** The
  opaque strips paint a band of another colour over every page that has
  the purple wash; it shows only when the pictures are looked at.
- **Captures cost one release build and ten minutes** and gave eight
  pictures; two of them (the page that asks for access, the first
  start) were laid beside their painted twins and matched. `adb shell
  am start -a android.intent.action.SEND -t text/plain --es
  android.intent.extra.TEXT "…"` brings Android's chooser up with File
  Syncer in it; pass the whole command as one quoted argument to `adb
  shell`, or the spaces in the text arrive with backslashes.
- **The emulator's app was set up as a first device and removed
  afterwards** (`adb uninstall`, on the emulator only), and its folder
  `Download/File Syncer` was deleted there.

### A widget test that reads an asset twice gets the first test's copy

`rootBundle` caches what it loaded. A test that opens the tutorial page
after another test loaded the manifest never finishes loading: call
`rootBundle.clear()` first (`fakeFilm()` in `app/test/fakes.dart` does).


### A list that scrolls alone inside a page (2026-12-14)

What was learned when the review, the question and the pages of a
transfer got lists that scroll by themselves:

- **"Fill what is left, but never less than this, else scroll the
  page" needs no second pass.** Put the fixed part in a
  `SliverToBoxAdapter` and the list in a `SliverFillRemaining(
  hasScrollBody: false)`. That sliver asks its child how high it would
  be, and a list (a viewport) throws at that question, as does a
  `LayoutBuilder`: wrap the list in `LeastHeight` (`tide_page.dart`),
  which answers with a fixed number. `IntrinsicHeight` round a page
  with a `LayoutBuilder` in it cannot be used for the same reason.
- **Choosing between two forms by what fits** (three files that move,
  or one with "and 2 more") cannot be done in `build`: the heights are
  not known there. `RoomyOrTight` (`transfer_detail.dart`) lays both
  out and draws one; its element leaves the other out of
  `debugVisitOnstageChildren`, or a test's finders would see both.
- **A finder does not see the rows a lazy list keeps ready outside
  what is shown**, nor what lies under the fold of a page: only what is
  drawn. Count rows in sight, or pass `skipOffstage: false`; and a row
  far down is not made at all until the list is scrolled there. The end
  of a long list is a guess until it is reached: jump to
  `maxScrollExtent` a few times.
- **What fits is decided by the font.** The test font is near twice as
  wide as a phone's, so a panel's words take two lines and three rows
  no longer fit: tests that ask *which* form is shown use
  `wordFont: true` (`pumpHost`) or `fit.inWordFont`; tests that ask
  that nothing overflows keep the test font, which is the harder case.
- **Keep one tree whatever the data says.** The first try built another
  tree when no file moved; the panel lost its state and its bar jumped
  instead of gliding (the test "a bar and a fill glide" caught it).
- **To keep a row in place while rows above it come and go**, move the
  list before it is drawn (`ScrollPosition.correctBy` in
  `didUpdateWidget`, which tells nobody) and set it right after the
  frame. `jumpTo` was not used there: it tells listeners, in the
  middle of a build.

## A phone calls the app power-intensive: what it holds (2026-12-22)

HONOR's System Manager said "File Syncer is draining battery by
frequently refreshing in the background". The processor was not it.
Two `adb` commands showed what was:

- `adb shell dumpsys batterystats --charged` and the app's own block
  (`u0a` and the app id minus 10000, from `dumpsys package
  dev.screensync.screensync | grep appId`): processor time, wake locks,
  "WiFi Multicast Wakelock", Wi-Fi bytes and packets sent.
- `adb shell dumpsys wifi | grep -A4 "Multicast Locks held"`: who holds
  one right now. `bonsoirMulticastLock` was the announcing library's,
  held all the time the phone was ready to receive; `NsdService` was
  Android's, held with it.

A lock that a plugin takes cannot be given back from outside: our own
copy of the plugin (`app/third_party/README.md`) was the way.

## Driving a phone while the owner holds it (2026-12-22)

An update that File Syncer downloads ends in the phone's own installer
dialog (on the Xiaomi: a security scan, then "Install" or "Cancel and
don't install"). That dialog is the phone's, and the owner may answer it
in their hand at the same moment. A swipe sent with `adb` that starts on
it presses a button; a restart of the app from the Mac while it scans can
cut the install short. Before driving such a step, say so to the owner,
and read the dialog (`uiautomator dump`) before any tap or swipe.

The test phone is not one session's alone either. In the middle of a
check (2026-12-22) MIUI's box "Install via USB" came up for an app of
another session, and the phone had been turned from lying to upright,
so every place to tap had moved. `adb shell input tap` goes to whatever
is in front: before each tap on a shared phone look at a fresh picture
(or `dumpsys window | grep mCurrentFocus`), and leave a box that is not
yours unanswered.

**No picture of a phone while Add another device may be open there.**
The page shows the six digits, which are a secret while it is open. On
2026-12-27 the page was opened for the owner by a tap without a
picture; a Back key sent later did not leave it, and the picture taken
after that showed a fresh code. It was cancelled at once (**Cancel**
ends the code) and the picture deleted. Press **Cancel** at its place
on the page, then the Back key, and only then take a picture.

### A wider tap area is cut off by the box around it

`HitSlack` (`parts.dart`) lets a small button take a finger beside it.
But a touch reaches a widget only when every widget around it says the
touch is inside it, so in a row or a column as high as the button the
extra room does nothing, and nothing warns. Put `HitSlack` round the
outermost box that is only as large as the button, or make the button
itself higher on a phone. A test must tap **beside** the drawing
(`tester.tapAt`), not its middle.

### Several `flutter test` at once: start them one after another

Runs that are started in the same second fail while they build the
native parts (`build/native_assets`). Start the next one when the one
before already runs its tests ("+1"); then four side by side take the
app's whole suite in about four minutes, not a quarter of an hour. Under
that load two tests of `system_pictures_test.dart` failed once and pass
alone: run a failure again by itself before you look for its cause.

### Large text: look at pictures, not only at the tests

The tests of the pages at 200 % passed while the sign to drag files on a
computer's Home was 53 too high for its frame, because no test had that
sign in a low window with large text. Every page painted at twice the
text (the scripts of the pictures, with the scale set) showed it at
once: a picture run fails on an overflow.
