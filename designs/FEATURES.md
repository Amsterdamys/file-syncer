# File Syncer implementation checklist

The approved 11 December 2026 design covers Android, iPhone, iPad, macOS and Windows. Its two sending actions are **Send file** and **Send text**. Use the [mobile guide](mobile/GUIDE.md) and [desktop guide](desktop/GUIDE.md) for platform walkthroughs. The [review board](review/index.html) gives each reference image a stable ID and accepts notes on individual controls.

Each feature below has an implementation box and a verification box. Check the first when the behavior works through the normal app entry point. Check the second after exercising the named case and recording the build, platform, observed result and any outstanding native checks. Approval of an image establishes a design target. Native verification requires the running app. Run native checks on test copies using the [project instructions](../AGENTS.md) and [device recipes](../docs/lessons.md).

**What changes in the app.** Devices become directly selectable on home, editing the next selection can coexist with a running transfer, Activity can reopen file details, and desktop preferences get their own destination. Preserve persisted device identities, existing pairing and transfer compatibility, numbered file copies and the platform-specific receiving behavior. The older native interface uses **Done** to commit device choices. The approved home commits each toggle immediately. [Existing behavior and compatibility decisions](../docs/decisions.md)

<a id="recipients"></a>

## Choose recipients on home

Show the other devices discovered with this code under **Send to**, plus remembered selected devices missed by the last search. Every row exposes its full name, checked state and any availability message. Use the same device symbol when discovery supplies only an ID and name. Tapping anywhere on a row toggles it immediately. **Select all** checks the rows currently listed. Preserve an explicit empty selection, keep established rows in place during discovery and append new arrivals unchecked. A checked device that disappears keeps its row and gains **Not found in last search**. A quiet empty state offers another search and the same-Wi-Fi and same-code checks. An explicit choice persists across app launches. Read the existing saved selection, including older single-device settings. [Selection and discovery](../app/lib/src/send_controller.dart) · [Saved device settings](../app/lib/src/settings.dart)

- [ ] **Implement** the inline controls on phone and desktop, keep both sending actions disabled with zero recipients, and keep the next selection editable after hiding an active batch.
- [ ] **Verify** that clicking a device or pressing Space updates the count once. Uncheck all, refresh, relaunch, then select a device and let it disconnect and return. Check row position, focus, selection and the active batch's original recipients. [Empty selection](review/index.html#android-home-empty) · [Missing recipient](review/index.html#windows-recipient-missing)

<a id="files"></a>

## Pick and review files

**Send file** opens the platform picker. Android, macOS and Windows support choosing several files. iPhone and iPad offer **Photos and videos** and **Files**. While iOS prepares its selection, Cancel abandons the draft. If some items cannot be prepared, tell the user how many and offer the remaining files. The review lists all recipient names, each filename and size, the file count, and total selected bytes. With several recipients label that size **per device**. Removing the last file dismisses the draft. Cancel leaves source files intact. Only the final **Send** commits the displayed snapshot. A confirmed file batch can queue behind another transfer. [Phone entry](../app/lib/src/home_screen.dart) · [Desktop entry](../app/lib/src/window.dart) · [Draft and queue](../app/lib/src/send_controller.dart) · [iOS picker](../app/ios/Runner/Phone.swift)

- [ ] **Implement** the native picker, cancellation, preparation feedback and editable pre-send review.
- [ ] **Verify** that cancelling never sends, removing a file updates the count and byte total, and the confirmed file/recipient set survives subsequent checkbox changes. Try an unreadable item and cancellation during iOS preparation. [iOS sources](review/index.html#iphone-source) · [File review](review/index.html#mac-review)

<a id="text"></a>

## Compose and send text

Show the recipient names above the message field. Accept typing and paste. Disable submission for an empty or whitespace-only draft. The composer’s **Send text** commits its recipients and message. Report delivery in the home status or Activity. Honor the current one-MiB UTF-8 limit and preserve text that could not reach every recipient. A retry targets the selection in the reopened composer, so a previously successful recipient can receive the message twice. Preserve newer failed drafts if overlapping work completes out of order. [Composer and validation](../app/lib/src/sheets.dart) · [Delivery and failed drafts](../app/lib/src/send_controller.dart)

- [ ] **Implement** a single confirmation in the composer with accurate recipient names and a recoverable failed draft.
- [ ] **Verify** a blank message, a multiline message, a message over the byte limit and a partial delivery. Reopen the draft, uncheck the successful peer and retry. [Phone composer](review/index.html#iphone-compose-landscape) · [Desktop composer](review/index.html#windows-compose)

<a id="progress"></a>

## Follow an outgoing transfer

Each batch has named recipient rows with distinct statuses. The sender tries devices seen in the last search first, sending to one recipient at a time. Up to three files can be in flight to that receiver when its capabilities allow it. Initially expand the active receiver. On narrow screens put its files inside its row. From 600 logical pixels of transfer-detail width, the selected receiver and its files can occupy adjacent panes. Use measured bytes, percentage, speed and estimated time when available. A queued file has a queued label. Mark a file sent after acknowledgment. The receiver can show a different intermediate percentage. [Transfer runner](../app/lib/src/send_runner.dart) · [Rate and time estimates](../app/lib/src/transfer.dart) · [Shared detail layout](mobile/transfers.css)

- [ ] **Implement** per-file and per-recipient progress with a clear connection between each bar and its owner. Keep the status and controls anchored to their batch and direction.
- [ ] **Verify** different-sized files with two receivers, then hide and reopen the active transfer. A completed peer, changing file percentages and the next queued peer must be distinguishable using text alone. [Phone progress](review/index.html#android-sending) · [Wide iPad progress](review/index.html#ipad-transfer-wide)

<a id="waiting"></a>

## Wait, hide, resume or stop

Use separate states for waiting for a turn, an unavailable peer, a busy receiver, and a human decision. The unavailable or busy device is retried about every three seconds for up to ten minutes per device, measured from the most recent send queued for it. Queued work that could not run by expiry gets its final attempt. Waiting for approval lasts up to about one minute. An explicit refusal ends that recipient’s attempt. A broken upload is terminal for that attempt. **Hide** leaves work running and its Activity entry can reopen the details. **Stop sending** stops all unfinished recipients of this batch. **Stop all waiting sends** clears queued waits, with the currently running transfer continuing. Keep the 600 ms protection against a second tap at the transition from Send to progress. [Queue and stop operations](../app/lib/src/send_controller.dart) · [Popup lifecycle](../app/lib/src/popups.dart)

- [ ] **Implement** named wait causes and scoped actions. Keep a hidden wait visible on home, show the earliest deadline across waiting peers, and retain earlier successful deliveries.
- [ ] **Verify** an offline peer returning while a later peer is available, receiver busy, approval accepted/declined/timed out, and two batches waiting while a third transfers. Exercise Hide, batch Stop and queue Stop separately. [Offline wait](review/index.html#android-waiting-device) · [Approval](review/index.html#mac-waiting-approval) · [Hidden queue](review/index.html#android-hidden-wait)

<a id="results"></a>

## Read delivery results

An all-success file detail closes automatically after about two seconds. Keep its latest result accessible from home. Partial, failed and stopped batches retain an explicit dismissal. Name each recipient, show confirmed counts and explain the outcome. For example, “Connection lost · 1 of 3 sent” describes the peer for which acknowledgment stopped. Final group counts can survive after exact per-file outcomes for that peer are unavailable. Display the count that the sender can prove. Activity represents ongoing work and the latest result. It has no persistent transfer history. [Result composition](../app/lib/src/text.dart) · [Current batch model](../app/lib/src/send_controller.dart)

- [ ] **Implement** full success, expired, stopped and mixed outcomes, preserving the distinction between delivered devices and acknowledged files.
- [ ] **Verify** a failure after one confirmed file with another recipient already complete. The finished recipient stays complete, the failed recipient keeps its reason/count and requires explicit dismissal. [Partial result](review/index.html#android-mixed-result) · [Stopped batch](review/index.html#windows-stopped)

<a id="receive-files"></a>

## Approve, receive and save files

With **Ask me first**, present the sender, count, total size, filenames when provided and destination before **Save** or **Decline**. Approval applies to the batch. With automatic saving, skip the approval prompt. Open receiving detail when files start arriving. **Hide** continues the request. **Stop receiving** ends this receiver’s request, keeps already saved files and allows the sender to continue to other recipients. On connection loss, show how many files were actually saved. Handle a duplicate visible filename by choosing the next free numbered copy. The Mac approval panel may appear above other apps without taking keyboard focus. Windows presents it inside the app window. [Receiving controller](../app/lib/src/controller.dart) · [Saving and collisions](../receiver/lib/src/free_name.dart) · [Desktop shells](../app/lib/src/window_shell.dart)

- [ ] **Implement** approval, automatic saving, progress and terminal receipts using the receiver’s local file results.
- [ ] **Verify** Save/Decline and two incoming files with the same name. Interrupt a batch after one local save, open the destination and confirm the saved file is present. [Incoming request](review/index.html#iphone-incoming-offer) · [Stopped receiving](review/index.html#windows-receive-stopped)

<a id="receive-text"></a>

## Read, copy or save incoming text

Show the sender and received message immediately, including when files require approval. Present one message at a time. **Copy** writes the text to the clipboard. **Save as file** writes a visible text file into the configured receiving folder. **Close** dismisses the message. Report a successful action accurately and preserve recovery on failure, including showing the message again if Copy fails. Mac uses a separate nonactivating panel. Windows uses the app window. Android can also expose Copy from a notification. [Incoming text actions](../app/lib/src/controller.dart) · [Mac panel](../app/macos/Runner/Shell.swift) · [Windows in-window actions](../app/lib/src/window_shell.dart)

- [ ] **Implement** all three actions with the platform’s clipboard and file APIs and the same incoming message identity.
- [ ] **Verify** two messages arriving in order, Copy, Save, Close, and a failed clipboard action. On Mac, keep typing in another application as the panel appears. [Mac text panel](review/index.html#mac-received-text) · [Android text](review/index.html#android-received-text)

<a id="notifications"></a>

## Handle Android notifications

When background receiving is enabled, Android can show its listening notification, an incoming approval prompt, saved-file feedback or a text notification. Wire Save, Decline, Open and Copy to the owning request. Preview the message while unlocked. Hide its words on the lock screen and when the screen is off. The Copy action remains available against the pending message. If notification permission is unavailable, surface the existing recovery hint. iOS receives while File Syncer is visible. Windows uses in-window activity. Mac uses its platform panel and notification behavior. [Android notices](../app/android/app/src/main/kotlin/dev/screensync/screensync/Notices.kt) · [Background service](../app/android/app/src/main/kotlin/dev/screensync/screensync/ReceiveService.kt)

- [ ] **Implement** Android listening, approval, text and saved states using native notification actions.
- [ ] **Verify** locked/unlocked transitions, direct Copy with the app in the background, and approval answered once from either the app or a notification. [Unlocked notice](review/index.html#android-notifications) · [Locked notice](review/index.html#android-notifications-locked)

<a id="pairing"></a>

## Set up or change a device code

On first use, offer **Create a code** or **I have a code**. Show a created six-digit code in two groups of three and explain that the same code goes on the other devices. Enable Save after six valid digits. Settings allows entering a replacement or generating one. Cancelling leaves the configured code intact. After a committed change persist the code and refresh discovery/announcements with the new value. The artwork uses the public sample code. Keep real user codes out of logs and reports. [Setup views](../app/lib/src/parts.dart) · [Settings and announcements](../app/lib/src/controller.dart)

- [ ] **Implement** creation, entry, validation and later changes on all five platforms.
- [ ] **Verify** creating on one test device, entering that code on another and discovering the peer. Check incomplete input, Cancel and a changed code with no matching devices. [Create](review/index.html#mac-created) · [Enter](review/index.html#iphone-enter-code) · [Change](review/index.html#android-change-code)

<a id="device-settings"></a>

## Identify and rename this device

Settings shows the current device name and code. A name is shown to peers and remains associated with the device’s stable ID. Start the edit field with the saved name. Save a valid name, persist it and refresh what discovery advertises. Use the existing name normalization and 30-character limit. Blank input or cancellation preserves the previous name. Keep long names readable and distinguish two simultaneously found peers that share a display name. Preserve the controller’s existing rules for reconciling a reinstalled device. [Identity and persistence](../app/lib/src/controller.dart) · [Discovery reconciliation](../app/lib/src/send_controller.dart)

- [ ] **Implement** the device settings entry and rename editor with focus restored when it closes.
- [ ] **Verify** that renaming a selected peer updates its name while retaining the selection after rediscovery. Check two simultaneously visible peers sharing a name. [Phone settings](review/index.html#iphone-settings) · [Windows rename](review/index.html#windows-name)

<a id="receiving-settings"></a>

## Set receiving preferences and folders

Settings controls automatic saving versus asking first. A folder choice applies to future requests. Android uses its storage permission and native folder chooser. iPhone/iPad open the app’s public folder in Files and receive while on screen. Desktop exposes the chosen folder, Change and reveal in Finder or Explorer. Mac can notify or show saved files in Finder. Windows defaults to revealing items in Explorer and can leave the result in the app instead. Honor existing saved preferences and folder permissions. On write failure, identify the problem and offer the applicable folder or permission recovery. [Phone settings](../app/lib/src/phone_settings.dart) · [Desktop settings](../app/lib/src/window.dart) · [Receiving settings controller](../app/lib/src/controller.dart)

- [ ] **Implement** the platform-appropriate folder controls, receiving mode, after-save behavior on desktop and background switch on Android.
- [ ] **Verify** a changed folder on the next request, a cancelled picker, a folder that cannot be written, and reveal on each desktop. On iOS verify that Files exposes saved content. On Android verify both foreground and background receiving modes. [Android permission](review/index.html#android-access) · [Windows receiving preferences](review/index.html#windows-settings-receiving)

<a id="general-settings"></a>

## Choose language and startup behavior

Support System default, English, Russian and Serbian Latin. Apply a language choice to the visible interface and persist it. Show the OS login-start setting on desktop. Keep the existing platform registration and saved preference in sync, including on failure. Android background receiving has its own setting. Desktop General groups language, startup, updates and the Windows Quit action. [Localized strings](../app/lib/src/l10n.dart) · [Login registration](../app/lib/src/login_item.dart) · [Persisted settings](../app/lib/src/settings.dart)

- [ ] **Implement** the language selector and desktop startup preference. Localize status, error and accessibility strings using the shared string table.
- [ ] **Verify** all supported languages and System default after relaunch. Check localized controls at compact widths and verify the real desktop startup registration in an isolated test account. [Language choice](review/index.html#android-language) · [Desktop General](review/index.html#mac-settings-general)

<a id="updates"></a>

## Check for and apply an update

On supported published builds, Settings exposes the version, a manual update check and an automatic-check preference. The existing automatic check interval is two hours. The offer shows the app version, available version and the release’s localized changes. **Not now** dismisses it. Android and Windows use the existing verified download and native installation flow, waiting for transfers to finish before installation. Preserve progress, cancellation while available, and actionable failure states. On Mac the user opens the download page. iPhone/iPad omit the in-app updater. The example version numbers and successful update in the browser are fixtures. [Update state machine](../app/lib/src/updater.dart) · [Update UI](../app/lib/src/update_parts.dart) · [Release notes](../tool/whats_new.json)

- [ ] **Implement** the supported platform’s checking, current, available and failure states, keeping the existing release metadata and installation verification.
- [ ] **Verify** a manual check with automatic checks disabled, dismissal of an offer, a failed download, and acceptance during an active transfer. Exercise Mac’s download-page action separately. [Android offer](review/index.html#android-update) · [Mac offer](review/index.html#mac-update)

<a id="window"></a>

## Navigate, resize and reopen the workspace

Desktop home opens to recipients, **Send file**, **Send text** and **Activity**. A title-bar Settings entry opens device, receiving and general preferences. In a compact window stack Activity below sending. At 680 logical pixels of home content width, use two columns. At 760 logical pixels, desktop Settings moves from top navigation to a sidebar. Keep an expanded workspace centered and retain selected recipients, drafts, scroll and active work while resizing. The 420 × 540 compact target requires revising today’s 460 × 720 minimum. Mac close hides its main window and the menu bar offers a way back. Windows close minimizes, a second launch brings the existing window forward, and explicit Quit ends the app. [Mac window](../app/macos/Runner/MainFlutterWindow.swift) · [Windows size and startup](../app/windows/runner/main.cpp) · [Workspace shell](../app/lib/src/window.dart)

- [ ] **Implement** the separate Settings destination and responsive home, Activity and transfer detail on the existing app controllers.
- [ ] **Verify** 420 × 540, 810 × 620, wide and maximized layouts. Resize through both breakpoints during a transfer, then test hide/reopen, explicit Windows Quit and keyboard navigation. [Compact Mac](review/index.html#mac-compact) · [Maximized Windows](review/index.html#windows-maximized)

<a id="assets"></a>

## App and status icons

Use the approved phone-in-front-of-monitor launcher mark. The standard artwork has the indigo/violet/pink background. The iOS master supplies opaque edge-to-edge artwork so the system can apply its icon mask. Use the one-color status symbol for the Mac menu bar and Android small notification icon, with platform tinting. Keep the vector masters alongside platform raster exports. [Standard master](mobile/assets/app-icon.svg) · [iOS master](redesign/assets/app-icon-ios.svg) · [Status master](redesign/assets/status-symbol.svg)

- [ ] **Implement** each icon in its existing platform asset catalog, preserving the approved silhouette and native treatment.
- [ ] **Verify** launcher icons at actual home-screen, taskbar and Dock scales, the opaque iOS asset, and the monochrome mark on light and dark surfaces. [Launcher](review/index.html#asset-app-icon) · [iOS](review/index.html#asset-ios-icon) · [Status symbol](review/index.html#asset-status-symbol)

## Shared visual and accessibility checks

Use the approved app area for visual measurements. The browser’s screen catalog, simulation controls and pin editor belong to the design handoff. Sample progress numbers are illustrative. [Mobile styles](mobile/mobile.css) · [Desktop styles](desktop/desktop.css)

| Role | Light | Dark |
| --- | --- | --- |
| Mobile page / surface / primary text | `#F7F7F4` / `#FFFFFF` / `#181C26` | `#181A21` / `#21242D` / `#F3F2F8` |
| Desktop page / surface / accent | `#F7F7F5` / `#FFFFFF` / `#4D43AC` | `#191A21` / `#22242E` / `#B2A7FF` |
| Mobile accent / saved / waiting / stop or error | `#5046BD` / `#097256` / `#87500B` / `#AF323C` | `#B0A6FF` / `#83DBB9` / `#F1C278` / `#FF9CA6` |

- [ ] Translate app text in the shared string table. Use platform UI typefaces, clear numeric units, visible focus and text or icon labels for every status. Keep picker, permission and notification controls native. [App design primitives](../app/lib/src/design.dart) · [Localization](../app/lib/src/l10n.dart)
- [ ] Test 320-wide phone, landscape keyboard, split-width iPad, compact desktop and maximized desktop in light and dark. Check long device names and filenames, Russian and Serbian labels and enlarged platform text. Keep scrollable content clear of fixed action footers.
- [ ] Verify touch, keyboard and screen-reader operation on an isolated build. Announce major state changes once, name each progress bar by recipient or file, return focus after dismissal, and retain identity and focus when discovery refreshes. Record native evidence in the platform check report. [Device test recipes](../docs/lessons.md)
