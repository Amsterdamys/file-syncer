# File Syncer design guide

Approved for implementation on 1 December 2026. Open the [interactive design](index.html) and choose **Android**, **Mac** or **Icon**. The screen list lets you try an incoming request or a failed transfer directly. **Language**, **Theme** and **Size** change the preview. Each platform runs a local sample session. Device discovery, transfers, file pickers, file saves, clipboard writes, Finder and notifications are simulated. Use sample text and the fixture code `483 920` when reviewing the flows.

For a quick review, start with [Android setup](index.html#phone/access), then try [the Android sending controls](index.html#phone/home), [Mac receiving preferences](index.html#mac/home) and a [Mac file request](index.html#mac/ask). The [screen atlas](atlas.html) pairs every PNG with its interactive state. The [handoff entry point](../README.md) lists the deliverables. Production source and project-document links below resolve in the File Syncer checkout.

## Pair your first two devices

1. Open File Syncer on both devices on the same Wi-Fi. On Android, allow file access in the system settings and return to File Syncer. The phone uses this permission to save the files it receives.
2. On **one** device, create a code. On the other, choose the option to enter an existing code and type the same six digits. The large, grouped number is easy to read across two screens. You can look it up later in the phone’s settings or the Mac window.
3. Look at **Send to**. If there is one matching device and you have never selected a recipient, the app chooses it for you. Tap or click the destination to search again or change it. The check mark identifies your selection. Only devices using your code and a compatible build appear.
4. If the list is empty, bring File Syncer to the foreground on the other device, check the Wi-Fi and compare the codes. A VPN can hide the other device. The app remembers where the next send will go and checks reachability when you send.

## Use it day to day

| I want to… | Where to go | What happens |
|---|---|---|
| Send a file | Choose a destination, then **Send file** on either device. Choose one or more items in the system picker. | The status shows lookup, any wait for approval, file progress and the result. Canceling the picker returns to the app. |
| Send a note or link | Choose **Send text**, enter or paste text, then activate the send action. | A failed attempt leaves the text available next time the composer opens in this session. A successful send clears the draft. The limit is 1 MiB (1,048,576 bytes) of UTF-8 text. |
| Read a text | Open the incoming text panel, or tap its Android notification. To copy it without opening the app, tap **Copy** on that notification. | **Copy** places the text on the clipboard. **Save as file** writes a text file in the receiving folder. **Close** dismisses it. Text waits for a choice even when files are saved automatically. A failed clipboard action offers the text again. |
| Decide before saving files | Choose **Ask me first** under receiving settings. | A request names the sender, file count and size. **Save** accepts the batch. **Decline** rejects it. An unanswered request expires. Text arrives directly in its reading panel. |
| Find something received | On Android, open **Download → File Syncer** in the file manager. On Mac, reveal the receiving folder from the window or its menu bar item. | The Mac preview uses **Documents → Received** as its sample folder. Clicking a received-file notification selects the new files in Finder. A repeated ordinary file name gets a suffix such as `notes (2).txt`. |

## Read the screen

**Android.** The recipient panel shows the destination for both actions. Tap **Send file** to choose files or **Send text** to compose a message. The gear opens device name, code, file approval, language and background receiving. Background receiving starts enabled. With notification permission, Android shows its persistent service notification. Some phones can suspend the service after the app leaves the foreground even while the notification is visible. Reopen File Syncer on the receiving phone to try again.

**Mac.** Below the recipient and send actions, **This Mac** holds the local name and code. **Receiving** holds the folder, approval policy and after-save behavior. Both platforms save incoming files automatically by default. **Ask me first** enables approval *before* they arrive. On Mac the default after-save action is to notify. Enabling Finder reveal also selects the saved files in Finder. **General** holds language and startup. The app follows the system language initially. **Start at login** is on by default and starts the Mac app in the menu bar at login. Closing the window keeps the receiver running. **Quit** stops it.

**Status.** First show any problem needing attention, then an active send, then an active receive. When both directions are idle, show whichever happened last. Keep the result visible until it is superseded. The Mac can show a separate notification-permission warning below it. A partial result must retain both counts. A busy receiver, a decline and an expired request each get their own words. The sender waits up to one minute for approval. *Added in the app on 2026-12-02 and not in this preview yet:* while files travel, the status also shows a thin progress bar, a small line ("42% · 4.2 GB of 10.0 GB · 31.0 MB/s · about 4 min left") and a **Cancel** link beside the status line, on both devices and in both directions; see [the handoff](../README.md).

**Code and name.** On a fresh install the app generates a candidate code. The first-run screen asks whether to use it or enter the code from another device. A migrated installation with an existing identity can adopt the legacy code without showing this prompt. Display a chosen code as two groups of three. Use one numeric entry field with six-digit validation so paste, backspace, keyboard Done and assistive technologies work naturally. **New code** in settings stages a value until **Save**. Explain there that other devices must use the new code to find this one. Preserve the remembered destination when the code changes. Allow names up to 30 characters and retain the previous name when an edit is blank.

## Screen coverage

The numbers below identify the updated images in the [screen exports](screens/). A locale variant uses the same component and constraints as the English state.

| Source | Review surface | What to inspect |
|---|---|---|
| Phone 00, 11, 12, 13 · Mac 07 | File access on Android, code choice, created code, numeric entry | One clear next action at each gate. The existing-code path never requires creating a second code. |
| Phone 01, 02 · Mac 01 | Main screen and device chooser | Check that the recipient and both sending actions are easy to find. The device chooser shows the selection and explains an empty result. |
| Phone 03, 04 | Text composer and send result | Text stays legible above the keyboard. Whitespace alone cannot be sent. The result appears in the common status area. |
| Phone 05, 06 · Mac 04 | Settings and Russian layout | Distinguish the local device name from the destination. Changing the save policy affects the next incoming request. |
| Phone 07, 08, 09 · Mac 02, 03, 05, 06 | Text received, file approval and last arrival | The text is selectable, long content scrolls, and all three text actions remain reachable. Request and receipt have distinct headings. |
| Phone 10 · Mac menu and notification | Off-screen delivery | Android owns notification grouping, expansion, shade and action layout. The received-text notice names its sender, shows the beginning of the text and carries **Copy**, which copies without opening the app; on a locked phone "Tap to open" stands in place of the words. File-approval actions work directly on the expanded notice. |
| Icon | Launcher, menu bar and Android small icon | Keep the owner-selected phone-in-front-of-monitor motif and indigo, violet and pink launcher palette. Check the [launcher artwork](assets/app-icon.svg) and [one-color symbol](assets/status-symbol.svg) at actual launcher, menu bar and notification scale. |

## Build from the design

Show the destination name first in a navy panel. Place the two sending actions immediately below. Give **Send file** and **Send text** equal weight. Keep the name and disclosure chevron readable over the [decorative route artwork](assets/route.webp). Exclude that artwork from the accessibility tree.

Edit shared colors, appearance and preview sizing in [studio.css](studio.css). [Phone screens](phone.js) and [Mac screens](mac.js) hold the editable demo copy, states and interactions. Their [Android](phone.css) and [Mac](mac.css) stylesheets define component geometry. In production, resolve the semantic colors through system appearance.

| Component | Handoff measurement |
|---|---|
| Page, text and accent | Light paper `#F8F6F1` with `#19283B` ink. Dark paper `#19212D` with `#F3F1E9` ink. Use the accent token for action iconography. Use the muted, success and problem tokens for secondary text and feedback. |
| Phone hierarchy | Start with a 390 × 844 logical viewport. The recipient leads, followed by two equally prominent labeled actions. Use the system sans family, scalable text and room for a wrapped label. In landscape keep both actions reachable in the shorter viewport. |
| Mac hierarchy | The 460 × 760 preview frame includes its simulated title bar. The dark recipient button is at least 109 units high. Settings sit in bordered groups with row dividers. The status footer uses 12-unit type and wraps. Expanded windows give controls more room. |

| Change | Production owner | Implementation detail |
|---|---|---|
| Android home and settings | [Home screen](../../app/lib/src/home_screen.dart), [phone settings](../../app/lib/src/phone_settings.dart) | Bind the destination to the selected device. Connect **Send file** to the system picker and **Send text** to the composer. Disable both while sending or awaiting a destination. |
| Shared controls and Mac main window | [Shared widgets](../../app/lib/src/widgets.dart), [Mac window](../../app/lib/src/window.dart) | Reuse selection, code parsing, draft retention and name normalization. Tie in-flight feedback to the recipient captured when sending began. Leave space for wrapped status at the bottom as the settings region scrolls. |
| Text, state and themes | [Strings](../../app/lib/src/l10n.dart), [status selection](../../app/lib/src/text.dart), [send controller](../../app/lib/src/send_controller.dart), [app controller](../../app/lib/src/controller.dart) | Transfer sample copy into English, Russian and Serbian Latin string tables. Use localized counts, sizes and relative times. Follow system appearance and the existing system-default language setting. |
| Android prompts and notifications | [Phone shell](../../app/lib/src/phone_shell.dart), [notification bridge](../../app/android/app/src/main/kotlin/dev/screensync/screensync/Notices.kt), [small icon](../../app/android/app/src/main/res/drawable/ic_notice.xml) | Keep a pending approval attached to its request. An answer from either surface consumes it on both. Use OS permission and picker flows. Redraw only the app-owned icon and in-app surfaces. |
| Mac panels and integration | [Shell](../../app/macos/Runner/Shell.swift), [App delegate](../../app/macos/Runner/AppDelegate.swift), [native assets](../../app/macos/Runner/Assets.xcassets/) | Preserve floating, nonactivating panels above other apps and in full screen. A keystroke intended for another app must never accept a transfer. macOS owns the title bar, choosers and notification appearance. |

## Acceptance on an implemented build

- Review every locale in both appearances. Use a 30-character name, the longest status, a long folder path, and multi-paragraph text with a long unbroken URL. Let rows grow and button labels wrap or stack before reducing type size.
- Check Android portrait and landscape with the keyboard open, large system text and screen insets. Keep the active input and its submit action reachable by scrolling. Target at least 48 × 48 dp for phone actions, including icon-only controls.
- The [native Mac window](../../app/macos/Runner/MainFlutterWindow.swift) starts with a **content** size of 460 × 760 pt and permits shrinking to 460 × 720 pt of content. AppKit adds title-bar chrome. As built on 2026-12-01, the file-approval and text panels are borderless cards 425 pt wide (425 × 237 pt and 425 × 283 pt with the sample content), wider when translated buttons need it. At minimum size, confirm the settings can scroll, the result and warning remain readable, and translated button labels fit. Let the panel grow if the localized layout needs more room.
- Use TalkBack, VoiceOver and keyboard navigation. Read the destination, both sending actions, and transfer status in visual order. Announce file counts when a batch is offered or transferred. Name each icon action, retain a visible focus indicator, return focus to the opener after dismissal, and announce meaningful status changes once. Check normal text against a 4.5:1 contrast target in both appearances.
- Exercise disconnected, waiting, partial and success states. Verify that a new transfer uses the selected recipient, an unsuccessful text send retains the draft, unanswered approval withdraws the request, and received text reaches the clipboard or disk only after an explicit action.
- Exercise native delivery using the emulator and an isolated Mac copy. Check notifications with the app foregrounded and backgrounded, Finder reveal, the menu bar, and keyboard focus while another app is active. Record real-device findings separately. Current device limitations and test recipes are in [open items](../../docs/open-items.md) and [lessons](../../docs/lessons.md).

## Editing and exporting

Update the [guide source](GUIDE.md), editable screens and styles first. Edit the [launcher master](assets/app-icon.svg) and [monochrome master](assets/status-symbol.svg) for icon changes. The [export script](export.cjs) renders the sample states for the [gallery](atlas.html). Its [PNG output folder](screens/) contains the individual screens.

The exporter renders the PNGs, rebuilds the atlas and browser guide, and writes `designs/file-syncer-design-handoff.zip`. It packages the editable sources, illustrations, icons, screens and instructions with project-relative paths. To re-export on macOS, use Google Chrome, the system `zip` command and Node.js with the npm packages `playwright` and `marked`. From the repository root, the following commands keep the export dependencies in a temporary directory.

```sh
npm install --prefix /tmp/file-syncer-design-tools --no-save playwright marked
NODE_PATH=/tmp/file-syncer-design-tools/node_modules node designs/redesign/export.cjs
```
