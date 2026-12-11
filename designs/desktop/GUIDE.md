# File Syncer desktop design

The owner approved these designs on 11 December 2026. Use the [feature checklist](../FEATURES.md) when implementing and [mark an exported screen](../review/index.html#mac-home) to attach a note to a control. Native implementation and device checks are tracked separately.

Open the [interactive desktop design](index.html) on macOS or Windows. Start with **Send to**, check one or more devices, then choose **Send file** or **Send text**. **Activity** shows the current transfer or its latest result. A single **Settings** button in the title bar opens preferences. The browser uses sample devices, files and transfer events. Reloading a sample starts it again.

## What changed from the captured app

| Observed in the December 11 captures | Approved desktop design |
| --- | --- |
| The names of three recipients share a line inside an illustrated banner. The checkboxes are in a separate chooser. [Multi-device home](../screenshots/desktop/mac-12-window-several.png) · [Device chooser](../screenshots/desktop/mac-11-choose-several.png) | Put discovered devices directly under **Send to**. Make the whole row selectable. A checked box and the selected count show exactly where the next send will go. |
| The device code, receive directory, startup, language and update settings occupy most of the main window. An offline wait at its foot covers the last setting. [Waiting on home](../screenshots/desktop/mac-21-waiting-status.png) · [Russian home](../screenshots/desktop/mac-28-window-russian.png) | Move setup and preferences into Settings. Give transfer activity its own space on home. Keep the folder visible at the decision where it matters, such as saving incoming files. |
| Three device rows precede a separate list of the files currently transferring. On a partial result, some receivers have confirmed delivery while another reports an error. [Active batch](../screenshots/desktop/mac-16-sending-to-several.png) · [Partial result](../screenshots/desktop/mac-18-several-over.png) | Associate file progress with a specific receiver. Each recipient has its own status. Show confirmed counts when exact filenames for a failed peer are unavailable. |

The source folder contains 35 Mac captures, including the native incoming panels. Windows shares the Flutter desktop layout and has its own window behaviors. The approved Windows layouts use its implemented window behaviors. [Capture inventory and method](../screenshots/README.md) · [Windows shell](../../app/lib/src/window_shell.dart)

## Window layout

- **Compact, 420 × 540 in the reviewer.** Place recipients and both sending actions first. Stack Activity underneath. Let lists and long content scroll. Pin the action footer in transfer details so **Hide**, **Stop**, and **Close** stay reachable.
- **Standard, 810 × 620.** At a content width of 680 px, move Activity alongside the recipient list. Keep the recipients and actions together as the window grows. Settings uses its own navigation for device, receiving and general preferences.
- **Wide and maximized.** The workspace stays centered with a maximum content width. Longer filenames and localized labels can wrap into the available space. Transfer detail uses the extra width to put the selected recipient’s files beside the device list.
- In the preview, use the **Window** selector, the green Mac control, or the Windows maximize button. Double-clicking the title bar also toggles maximize. With a mouse, drag the lower-right corner of a regular window to try intermediate widths.

The native Mac and Windows apps currently start at 460 × 760 and request a minimum of 460 × 720. Supporting the shorter compact design requires changing those limits and testing the resulting usable client area on each platform. [Mac window](../../app/macos/Runner/MainFlutterWindow.swift) · [Windows window](../../app/windows/runner/main.cpp)

## Try the flows

1. On home, click names to change the checkboxes. Try deselecting the last device. Both send actions disable. A search can add devices unchecked. Keep a chosen device visible with **Not found in last search** when it stops responding. Production should remember the chosen IDs between launches. [Mac home](index.html#mac/home) · [Unavailable recipient](index.html#windows/recipient-missing)
2. Choose **Send file**, select sample files and check both the names and recipients in review. Removing or cancelling a draft leaves the files on disk. Confirm to start. For text, the final button in the composer sends the message. [File review](index.html#mac/review) · [Text composer](index.html#windows/compose)
3. During a send, choose **Hide**, change a checkbox, and reopen the transfer from Activity. The original batch keeps its recipients. **Stop sending** ends unfinished work in that batch, including later recipients. Completed deliveries stay on their devices. The separate **Stop all waiting sends** action clears queued waits. [Active transfer](index.html#mac/sending) · [Waiting on home](index.html#windows/home-waiting)
4. Open a device wait and simulate its return. Compare this with a receiver waiting for someone to approve the files. The offline/busy wait can last about ten minutes per device. An approval waits up to about a minute. Preserve partial results when one device fails. [Device wait](index.html#windows/waiting-device) · [Approval wait](index.html#mac/waiting-approval) · [Partial result](index.html#mac/mixed-result)
5. Open Settings, change a receiving preference, then return home. A sample pairing code and receive folder live in Settings. The per-transfer save prompt also shows its destination folder. [Receiving settings](index.html#mac/settings-receiving) · [Windows incoming request](index.html#windows/incoming-offer)

## Platform behaviors to preserve

| | macOS | Windows |
| --- | --- | --- |
| Incoming question or text | A small independent panel can appear above another app without taking keyboard focus. Text offers Copy, Save as file and Close. | Show the question or text in the app window. An incoming prompt can bring the window forward. |
| After saving | Respect the setting to notify or reveal the files in Finder. | Reveal in Explorer by default. Respect a saved choice to keep the result in the window. |
| Closing and quitting | Closing hides the main window. The menu bar remains the way back. | Closing minimizes the window. Preserve an explicit Quit action. A second launch brings the existing window forward. |

The title-bar chrome, folder dialogs, clipboard, system update actions, and sample transfers in the reviewer are simulations. The centered Mac receiver panel illustrates its layout. Native activation, file writes and clipboard access must be verified in the app. [Desktop decisions](../../docs/decisions.md) · [Mac receiving panels](../screenshots/desktop/mac-25-received-text.png) · [Known issues and test coverage](../../docs/open-items.md)

## Implementation and verification

- Split the shared desktop window into Send and Settings. Keep the discovery, transfer, receiving and update controllers alive across navigation. Preserve their foreground hooks. Save the chosen recipient IDs immediately after a checkbox changes. A review or running batch owns its snapshot. The home Activity example uses one most recent result and creates no persistent history. [Desktop window](../../app/lib/src/window.dart) · [Sending](../../app/lib/src/send_controller.dart) · [Popup host](../../app/lib/src/popups.dart)
- Display transfer rate and remaining time from measured progress. Give every status a text label, every checkbox a device name, and each progress bar its file or device name. Use the existing English, Russian and Serbian strings infrastructure. Check Tab, Space, Escape, dialogs, and focus restoration as the window is resized. [Shared strings](../../app/lib/src/l10n.dart) · [Progress model](../../app/lib/src/transfer.dart)
- On each native desktop, resize idle, sending, waiting, receiving and Settings views through the compact breakpoint. Test long names, dark mode and increased text scale. Verify native pickers, Finder/Explorer, partial deliveries, and stop/hide/reopen. On Mac test the independent panels with another app focused. On Windows verify Close, reopen, and explicit Quit. [Native check recipes](../../docs/lessons.md)

## Editing and export

The [screen atlas](atlas.html) links to each sample and its PNG. Edit the [main workspace](home.js), [preferences](preferences.js), [desktop shell](desktop.js) and their adjacent stylesheets. The desktop and [mobile design](../mobile/GUIDE.md) share the picker, text composer, transfer states, symbols and reviewer navigation under `designs/mobile/`. Keep both directories together when moving the design. The preview itself opens offline.

To regenerate the desktop atlas, overview, guide and images on a Mac with Node and Chrome, run from the project root:

```sh
npm install --prefix /tmp/file-syncer-design-tools --no-save playwright marked
NODE_PATH=/tmp/file-syncer-design-tools/node_modules node designs/desktop/export.cjs
```
