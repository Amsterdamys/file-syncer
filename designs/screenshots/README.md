# Pictures of the apps as they are

**These pictures show the app as it is on the branch `tutorial` on
14 December 2026: what was built after version 2.1.2 and is not
published yet** (the V03 Soft Colors look in light and dark, the tiles
of the devices, the review with its check for duplicates, the pages of
a transfer, the settings in three tabs). The pictures before these
(13 December 2026, version 2.1.0, before that look) are in the
repository's history.

- [`mobile/`](mobile/): the Android phone app, 110 pictures.
- [`desktop/`](desktop/): the Mac app, 117 pictures.

The names are those of the set before where the screen is still there
(`android-home`, `mac-sending`), and made the same way for what is new
(`android-review-copies`, `mac-review-two-wide`). A name that ends in
`-dark`, `-russian` or `-serbian` is the picture of that name in the
dark look or in that language.

## How they were taken

There are two kinds of picture here. The tables say of each phone
picture which kind it is; every Mac picture is painted.

- **Capture** (8 pictures, all of the phone): a real picture of the
  Android app's screen in the emulator `fs_redesign` (Android 15), with
  Android's demo mode for a tidy status bar. The app was installed new
  from a release build of that day and made a first device with a key
  of its own. No other device was played beside it, so its list of
  devices is empty in every capture. Captured is what has no list of
  devices and gains from being real: the first start, the two pages
  with a keyboard, the settings, Android's chooser with File Syncer in
  it, and a shared text held on Home.
- **Painted** (102 pictures of the phone, all 117 of the Mac): the
  app's own screens, painted into a picture on the build Mac by a
  throwaway widget test. The screens are the real ones; what they show
  comes from the fake controllers of `app/test/fakes.dart`, which were
  told what to say: which devices are found, what the check found, how
  far a transfer is, what arrived. Nothing was sent or received for a
  painted picture. The phone is painted at the emulator's size (396 x
  840 points, 1080 x 2400 pixels), in Roboto, with the emulator's emoji
  and symbol fonts; the Mac's window at 810 x 620 (its size at the
  first start), and where the layout changes at 420 x 540 and
  1190 x 735, in the Mac's own font, with the Mac's emoji, two pixels
  to a point.

Two captures were laid beside their painted twins (the page that asks
for access to files, and the first start): everything stands in the
same place and breaks at the same word. One difference was seen: the
painted headings are a little heavier than the phone's, which draws
them with its own Roboto.

What a painted picture does not show, because the system draws it and
not the app:

- **The Mac's title bar.** Every Mac picture begins under it, at the
  app's own bar.
- **The phone's status bar and the handle at the foot** are not
  painted: on the painted phone pictures they are laid on from a
  capture (light or dark). The film's page has none: it hides them.
- **The keyboard.** The captures of the six digits and of the name
  have it; the painted Send text has none.
- **The film.** Its page is painted with the film's first picture and
  the controls; nothing plays in a test.

A painted picture shows how a screen looks when the app is in a state.
It does not show that the app gets into that state: that is what the
checks in `docs/open-items.md` are for.

Only sample names are shown: "MacBook Pro", "Pixel 8", "iPad", "Windows
laptop", "Studio", "Tablet", "Desk" (and names put together from these
where thirteen devices were needed), and "Jordan's MacBook Pro" for a
device of somebody else. The files are a made-up folder "Trip"
(Coast.mov, Sunset.mov, Beach.jpg, Lake.jpg, Route.pdf, Trail.jpg,
Town.jpg, Guide.pdf). The six digits are made up (`418 205`); the key
the emulator made for the captures is on no device: the app was removed
from the emulator afterwards. Check connection, every list of devices
and every transfer are painted: a real app on the build Mac's network
would have listed the owner's devices by name.

How to take them again: `docs/lessons.md`, "Take pictures for
`designs/`".

## Not pictured

- **Windows, the iPhone and the iPad.** The Windows window holds what
  the Mac window holds, in Windows' own frame (and **Quit** in its
  settings); the iPhone and iPad app looks like the phone, without updates.
- **On the Mac:** the title bar; the menu bar's icon and menu; the
  notification of files that arrived; the file and folder choosers.
- **On the phone:** the notifications (a question, a text, the notice
  that the app listens); Android's file chooser and photo picker, which
  are Android's; the share sheet of another app (only the plain chooser
  is pictured); the turning sign of a pull down on Home; a phone held
  sideways.
- **The update while it downloads and installs,** and the settings'
  line after a check.
- **A real transfer.** Every picture of sending and receiving is
  painted.
- **Russian and Serbian** beyond Home, the settings, sending and Add
  another device.

## The phone

### Setting up

| | |
|---|---|
| <img src="mobile/android-access.png" width="240"> | **First start.** The app asks for access to files, to save what arrives. *Capture.* |
| <img src="mobile/android-first-start.png" width="240"> | **Connect your devices:** **Set up my first device**, **Join my devices**, and the film, **Watch how it works**. *Capture.* |
| <img src="mobile/android-first-start-dark.png" width="240"> | **The same, dark.** *Painted.* |
| <img src="mobile/android-join.png" width="240"> | **Join my devices:** where the six digits come from, the picture with the arrow at this device, and the field. The same page opens from the settings. *Painted.* |
| <img src="mobile/android-join-typed.png" width="240"> | **The six digits typed,** with the keyboard for digits. *Capture.* |
| <img src="mobile/android-join-looking.png" width="240"> | **Looking for your other device…** Neither the field nor the button answers meanwhile. *Painted.* |
| <img src="mobile/android-join-none.png" width="240"> | **No device is showing a code right now.** *Painted.* |
| <img src="mobile/android-join-no-match.png" width="240"> | **That code didn’t match.** *Painted.* |
| <img src="mobile/android-join-connected.png" width="240"> | **Connected:** this device is one of the user’s devices now. *Painted.* |
| <img src="mobile/android-join-leaves.png" width="240"> | **Join my devices from the settings,** on a device that has devices already: joining takes it away from them. *Painted.* |
| <img src="mobile/android-add-device.png" width="240"> | **Add another device,** from the settings: the picture with the arrow away from this device, the six digits and how long they still work. *Painted.* |
| <img src="mobile/android-add-device-connected.png" width="240"> | **Connected,** with the name of the device that was added. *Painted.* |
| <img src="mobile/android-add-device-expired.png" width="240"> | **Code expired,** after five minutes. *Painted.* |
| <img src="mobile/android-add-device-tries.png" width="240"> | **Too many attempts,** after three wrong tries. *Painted.* |

### Home

| | |
|---|---|
| <img src="mobile/android-home.png" width="240"> | **Send to:** a tile for each device with its picture (a computer, a tablet), a green or red dot, and when a device that is away was last seen; two are ticked. Under them the four cards: **Files**, **Text**, **Media**, **Folders**. At the top the button for light and dark, the guide and the settings. *Painted.* |
| <img src="mobile/android-home-empty.png" width="240"> | **Nothing ticked:** the cards wait for a device. *Painted.* |
| <img src="mobile/android-home-many.png" width="240"> | **Thirteen devices:** two rows are shown, the label under them says which (**1–6 of 13**) and goes on to the next. *Painted.* |
| <img src="mobile/android-no-results.png" width="240"> | **No devices nearby,** with **Add another device**, **Search again** and **Check connection**. *Capture.* |
| <img src="mobile/android-searching.png" width="240"> | **Searching,** before the first search has ended. *Painted.* |
| <img src="mobile/android-recipient-missing.png" width="240"> | **A ticked device that is away** stays ticked, and the page says how long it is waited for. *Painted.* |
| <img src="mobile/android-home-active.png" width="240"> | **A send on Home,** after **Hide**: the panel with the device, how far it is and how much is left. The heading becomes **Next send**. *Painted.* |
| <img src="mobile/android-home-approval.png" width="240"> | **The other device has to accept:** the panel while it asks its user. *Painted.* |
| <img src="mobile/android-home-receiving.png" width="240"> | **Files coming in,** as a panel. *Painted.* |
| <img src="mobile/android-home-both.png" width="240"> | **Both at once:** a panel for what is sent and one for what comes in. *Painted.* |
| <img src="mobile/android-hidden-wait.png" width="240"> | **Waiting for a device that is away,** with the time left to reconnect. *Painted.* |
| <img src="mobile/android-home-mixed-result.png" width="240"> | **Delivery incomplete:** a send that left something unsent stays on Home until it is looked at. *Painted.* |
| <img src="mobile/android-home-received.png" width="240"> | **Files saved:** shown for a few seconds after files arrived. *Painted.* |
| <img src="mobile/android-share-chooser.png" width="240"> | **Sharing from another app:** Android’s own chooser lists File Syncer. (The plain chooser that `adb` brings up; the share sheet of an app shows the same entry among its own.) *Capture.* |
| <img src="mobile/android-home-shared-text.png" width="240"> | **A shared text held on Home** while no device is ticked: **Review** wakes up once one is. *Capture.* |
| <img src="mobile/android-home-shared-choose.png" width="240"> | **Three shared files held on Home,** no device ticked yet. *Painted.* |
| <img src="mobile/android-home-shared.png" width="240"> | **3 files ready to send:** with a device ticked, **Review** opens the list. *Painted.* |

### Review before sending

| | |
|---|---|
| <img src="mobile/android-review-checking.png" width="240"> | **Checking:** the other device is asked which of the files it already has. Nothing is sent meanwhile. *Painted.* |
| <img src="mobile/android-review.png" width="240"> | **Review before sending:** three new files, five that are already on the other device and will be skipped, the checkbox **Save all 5 as copies anyway**, and what **Send** will do. *Painted.* |
| <img src="mobile/android-review-copies.png" width="240"> | **Copies asked for:** the five go too, under numbered names; the button counts both. *Painted.* |
| <img src="mobile/android-review-new.png" width="240"> | **All files are new.** *Painted.* |
| <img src="mobile/android-review-all-there.png" width="240"> | **Everything is there already:** nothing needs to be sent, and **Done** closes the list. *Painted.* |
| <img src="mobile/android-review-unverified.png" width="240"> | **Couldn’t check 2 files:** **Check again**, or take them out; **Send** waits. *Painted.* |
| <img src="mobile/android-review-offline.png" width="240"> | **Two devices, one of them away:** it is checked when it connects. *Painted.* |
| <img src="mobile/android-review-two.png" width="240"> | **Two devices,** each with its own findings and its own checkbox. *Painted.* |
| <img src="mobile/android-review-new-files.png" width="240"> | **Behind the card: the new files,** with folder, size and date, and the sorting. *Painted.* |
| <img src="mobile/android-review-already-there.png" width="240"> | **Behind the card: the files that are there,** each marked. *Painted.* |
| <img src="mobile/android-review-edit.png" width="240"> | **Edit selection:** every file with a checkbox. *Painted.* |
| <img src="mobile/android-review-edit-sorted.png" width="240"> | **Edit selection, sorted by size,** one file taken out. *Painted.* |

### Sending a text

| | |
|---|---|
| <img src="mobile/android-compose-empty.png" width="240"> | **Send text:** who gets it, the box, and **Paste**. *Painted.* |
| <img src="mobile/android-compose.png" width="240"> | **A text written,** with its length. *Painted.* |

### Sending

| | |
|---|---|
| <img src="mobile/android-sending.png" width="240"> | **Sending to two devices:** a tile for each, the panel of the one in front, the files that move with a bar each, and the list of the rest. *Painted.* |
| <img src="mobile/android-sending-one.png" width="240"> | **Sending to one device.** *Painted.* |
| <img src="mobile/android-sending-three.png" width="240"> | **Three devices:** one has everything, one receives, one is next. *Painted.* |
| <img src="mobile/android-sending-other-device.png" width="240"> | **Another device’s tile tapped:** what it got, and **Follow current transfer**. *Painted.* |
| <img src="mobile/android-sending-checked.png" width="240"> | **A send that was checked:** only the new files travel; the others are listed as **Skipped**. *Painted.* |
| <img src="mobile/android-sending-text.png" width="240"> | **A text on its way.** *Painted.* |
| <img src="mobile/android-waiting-approval.png" width="240"> | **Waiting for approval:** the other device asks its user first. *Painted.* |
| <img src="mobile/android-waiting-device.png" width="240"> | **Waiting for a device** that is away, with the time left. *Painted.* |
| <img src="mobile/android-waiting-busy.png" width="240"> | **Waiting for a busy device.** *Painted.* |
| <img src="mobile/android-stop-question.png" width="240"> | **Stop sending?** The question before a send is stopped. *Painted.* |
| <img src="mobile/android-completed.png" width="240"> | **Delivered,** to both. *Painted.* |
| <img src="mobile/android-completed-checked.png" width="240"> | **Delivered, checked:** three sent, five skipped. *Painted.* |
| <img src="mobile/android-completed-copies.png" width="240"> | **The same send’s other device:** two of its files went as copies. *Painted.* |
| <img src="mobile/android-mixed-result.png" width="240"> | **Delivery incomplete:** each device missed something. **Resend** for one file, **Resend all unsent** for all. *Painted.* |
| <img src="mobile/android-resend-question.png" width="240"> | **Resend all unsent files?** Which files go to which device again. *Painted.* |
| <img src="mobile/android-resending.png" width="240"> | **Resending:** only what was missing travels. *Painted.* |
| <img src="mobile/android-not-found.png" width="240"> | **Timed out:** the device did not come back, and the page says what to check. *Painted.* |

### Receiving

| | |
|---|---|
| <img src="mobile/android-incoming-offer.png" width="240"> | **Save incoming files?** With **Ask me first**: who sends, each file, and where they would go. *Painted.* |
| <img src="mobile/android-incoming-offer-folders.png" width="240"> | **The same for a folder:** its files under the folders they lie in. *Painted.* |
| <img src="mobile/android-incoming-offer-checked.png" width="240"> | **Save 3 new files and 5 copies?** For a send that was checked: what is new, what comes as numbered copies, and that the originals stay. *Painted.* |
| <img src="mobile/android-receiving.png" width="240"> | **Receiving.** *Painted.* |
| <img src="mobile/android-received.png" width="240"> | **Files saved,** and the folder they are in. *Painted.* |
| <img src="mobile/android-received-interrupted.png" width="240"> | **Receiving interrupted:** what was saved stays. *Painted.* |
| <img src="mobile/android-received-text.png" width="240"> | **Received text:** **Copy**, **Save as file** or **Close**. *Painted.* |
| <img src="mobile/android-transfers.png" width="240"> | **Sending and receiving at once:** two tabs, here the files that come in. *Painted.* |
| <img src="mobile/android-transfers-sending.png" width="240"> | **The other tab:** what is sent. *Painted.* |

### Settings

| | |
|---|---|
| <img src="mobile/android-settings.png" width="240"> | **Settings → Setup:** this device with **Rename** and **Device type**, **Add another device**, **Join my devices**, **Check connection**, **Encryption & recovery**. *Capture.* |
| <img src="mobile/android-settings-receiving.png" width="240"> | **Receiving:** save automatically or ask first, the folder, and receiving while the app is closed. *Painted.* |
| <img src="mobile/android-settings-app.png" width="240"> | **App:** **Appearance** (System, Light, Dark), the language, the version and its updates. *Painted.* |
| <img src="mobile/android-name.png" width="240"> | **Rename this device,** with the keyboard. *Capture.* |
| <img src="mobile/android-device-type.png" width="240"> | **Device type:** the picture this device has on the others. *Painted.* |
| <img src="mobile/android-language.png" width="240"> | **Language.** *Painted.* |
| <img src="mobile/android-recovery.png" width="240"> | **Encryption & recovery.** *Painted.* |
| <img src="mobile/android-reset.png" width="240"> | **Reset encryption?** *Painted.* |
| <img src="mobile/android-reset-done.png" width="240"> | **New key created:** the other devices are added again. *Painted.* |

### Check connection

| | |
|---|---|
| <img src="mobile/android-check-connection-vpn.png" width="240"> | **A VPN is on:** the check stops here until it is off. *Painted.* |
| <img src="mobile/android-check-connection.png" width="240"> | **Check connection:** this device is ready, and the three pictures to compare with the other device. *Painted.* |
| <img src="mobile/android-check-connection-network.png" width="240"> | **On this network:** every File Syncer that is heard, yours or not. *Painted.* |
| <img src="mobile/android-check-connection-causes.png" width="240"> | **They differ:** the likely causes, most likely first. *Painted.* |
| <img src="mobile/android-check-connection-report.png" width="240"> | **Copy connection report?** What the report holds, before it is copied. *Painted.* |

### Help, the film, the update

| | |
|---|---|
| <img src="mobile/android-help.png" width="240"> | **How to use File Syncer,** from the question mark on Home. *Painted.* |
| <img src="mobile/android-tutorial.png" width="480"> | **The film’s page,** held sideways, before it plays: the film’s first picture and the controls. (Painted: the film itself is not played.) *Painted.* |
| <img src="mobile/android-tutorial-steps.png" width="480"> | **The steps,** each with its time. *Painted.* |
| <img src="mobile/android-update.png" width="240"> | **Update available:** what is new, and **Also included in …** for each version that was skipped. *Painted.* |
| <img src="mobile/android-update-earlier.png" width="240"> | **A skipped version’s lines opened.** *Painted.* |

### Russian and Serbian

| | |
|---|---|
| <img src="mobile/android-home-russian.png" width="240"> | **Home in Russian.** *Painted.* |
| <img src="mobile/android-settings-russian.png" width="240"> | **Settings in Russian.** *Painted.* |
| <img src="mobile/android-sending-russian.png" width="240"> | **Sending in Russian:** the longer words wrap, the buttons hold. *Painted.* |
| <img src="mobile/android-add-device-russian.png" width="240"> | **Add another device in Russian.** *Painted.* |
| <img src="mobile/android-home-serbian.png" width="240"> | **Home in Serbian.** *Painted.* |
| <img src="mobile/android-settings-serbian.png" width="240"> | **Settings in Serbian.** *Painted.* |
| <img src="mobile/android-sending-serbian.png" width="240"> | **Sending in Serbian.** *Painted.* |
| <img src="mobile/android-add-device-serbian.png" width="240"> | **Add another device in Serbian.** *Painted.* |

### Dark

| | |
|---|---|
| <img src="mobile/android-home-dark.png" width="240"> | **Home.** *Painted.* |
| <img src="mobile/android-home-both-dark.png" width="240"> | **Home with two panels.** *Painted.* |
| <img src="mobile/android-review-dark.png" width="240"> | **Review before sending.** *Painted.* |
| <img src="mobile/android-compose-dark.png" width="240"> | **Send text.** *Painted.* |
| <img src="mobile/android-sending-dark.png" width="240"> | **Sending.** *Painted.* |
| <img src="mobile/android-completed-dark.png" width="240"> | **Delivered.** *Painted.* |
| <img src="mobile/android-mixed-result-dark.png" width="240"> | **Delivery incomplete.** *Painted.* |
| <img src="mobile/android-incoming-offer-dark.png" width="240"> | **Save incoming files?** *Painted.* |
| <img src="mobile/android-receiving-dark.png" width="240"> | **Receiving.** *Painted.* |
| <img src="mobile/android-settings-dark.png" width="240"> | **Settings → Setup.** *Painted.* |
| <img src="mobile/android-settings-app-dark.png" width="240"> | **Settings → App.** *Painted.* |
| <img src="mobile/android-check-connection-dark.png" width="240"> | **Check connection.** *Painted.* |

## The Mac

All of these are painted, and none has the Mac’s title bar.

### Setting up

| | |
|---|---|
| <img src="desktop/mac-first-start.png" width="400"> | **Connect your devices:** **Set up my first device**, **Join my devices**, and the film, **Watch how it works**. |
| <img src="desktop/mac-first-start-dark.png" width="400"> | **The same, dark.** |
| <img src="desktop/mac-join.png" width="400"> | **Join my devices:** where the six digits come from, the picture with the arrow at this device, and the field. The same page opens from the settings. |
| <img src="desktop/mac-join-typed.png" width="400"> | **The six digits typed.** |
| <img src="desktop/mac-join-looking.png" width="400"> | **Looking for your other device…** Neither the field nor the button answers meanwhile. |
| <img src="desktop/mac-join-none.png" width="400"> | **No device is showing a code right now.** |
| <img src="desktop/mac-join-no-match.png" width="400"> | **That code didn’t match.** |
| <img src="desktop/mac-join-connected.png" width="400"> | **Connected:** this device is one of the user’s devices now. |
| <img src="desktop/mac-join-leaves.png" width="400"> | **Join my devices from the settings,** on a device that has devices already: joining takes it away from them. |
| <img src="desktop/mac-add-device.png" width="400"> | **Add another device,** from the settings: the picture with the arrow away from this device, the six digits and how long they still work. |
| <img src="desktop/mac-add-device-connected.png" width="400"> | **Connected,** with the name of the device that was added. |
| <img src="desktop/mac-add-device-expired.png" width="400"> | **Code expired,** after five minutes. |
| <img src="desktop/mac-add-device-tries.png" width="400"> | **Too many attempts,** after three wrong tries. |

### Home

| | |
|---|---|
| <img src="desktop/mac-home.png" width="400"> | **Send to** with the tiles of three devices, two ticked, and beside them the three cards of a computer: **Files**, **Text**, **Folders**. |
| <img src="desktop/mac-home-empty.png" width="400"> | **Nothing ticked:** the cards wait for a device. |
| <img src="desktop/mac-home-many.png" width="400"> | **Thirteen devices:** three rows are shown, and the label under them says which (**1–6 of 13**). |
| <img src="desktop/mac-no-results.png" width="400"> | **No devices nearby,** with **Add another device**, **Search again** and **Check connection**. |
| <img src="desktop/mac-searching.png" width="400"> | **Searching,** before the first search has ended. |
| <img src="desktop/mac-recipient-missing.png" width="400"> | **A ticked device that is away** stays ticked, and the page says how long it is waited for. |
| <img src="desktop/mac-home-active.png" width="400"> | **A send on Home,** after **Hide**: the panel with the device, how far it is and how much is left. The heading becomes **Next send**. |
| <img src="desktop/mac-home-approval.png" width="400"> | **The other device has to accept:** the panel while it asks its user. |
| <img src="desktop/mac-home-receiving.png" width="400"> | **Files coming in,** as a panel. |
| <img src="desktop/mac-home-both.png" width="400"> | **Both at once:** the two panels side by side. |
| <img src="desktop/mac-home-waiting.png" width="400"> | **Waiting for a device that is away,** with the time left to reconnect. |
| <img src="desktop/mac-home-mixed-result.png" width="400"> | **Delivery incomplete:** a send that left something unsent stays on Home until it is looked at. |
| <img src="desktop/mac-home-received.png" width="400"> | **Files saved:** shown for a few seconds after files arrived. |

### The window small and wide

| | |
|---|---|
| <img src="desktop/mac-compact.png" width="210"> | **The smallest window,** 420 x 540: the cards go under the devices. |
| <img src="desktop/mac-compact-many.png" width="210"> | **Thirteen devices in it.** |
| <img src="desktop/mac-compact-russian.png" width="210"> | **In Russian.** |
| <img src="desktop/mac-compact-serbian.png" width="210"> | **In Serbian.** |
| <img src="desktop/mac-review-two-compact.png" width="210"> | **The review of two devices:** one under the other. |
| <img src="desktop/mac-sending-compact.png" width="210"> | **Sending:** one column. |
| <img src="desktop/mac-transfers-compact.png" width="210"> | **Both directions:** tabs, as on a phone. |
| <img src="desktop/mac-wide.png" width="480"> | **A wide window,** 1190 x 735. |
| <img src="desktop/mac-wide-many.png" width="480"> | **Thirteen devices in it.** |
| <img src="desktop/mac-wide-both.png" width="480"> | **Two panels in it.** |
| <img src="desktop/mac-review-two-wide.png" width="480"> | **The review of two devices.** |
| <img src="desktop/mac-sending-wide.png" width="480"> | **Sending.** |
| <img src="desktop/mac-transfers-wide.png" width="480"> | **Both directions side by side.** |

### Review before sending

| | |
|---|---|
| <img src="desktop/mac-review-checking.png" width="400"> | **Checking:** the other device is asked which of the files it already has. Nothing is sent meanwhile. |
| <img src="desktop/mac-review.png" width="400"> | **Review before sending:** three new files, five that are already on the other device and will be skipped, the checkbox **Save all 5 as copies anyway**, and what **Send** will do. |
| <img src="desktop/mac-review-copies.png" width="400"> | **Copies asked for:** the five go too, under numbered names; the button counts both. |
| <img src="desktop/mac-review-new.png" width="400"> | **All files are new.** |
| <img src="desktop/mac-review-all-there.png" width="400"> | **Everything is there already:** nothing needs to be sent, and **Done** closes the list. |
| <img src="desktop/mac-review-unverified.png" width="400"> | **Couldn’t check 2 files:** **Check again**, or take them out; **Send** waits. |
| <img src="desktop/mac-review-offline.png" width="400"> | **Two devices, one of them away:** it is checked when it connects. |
| <img src="desktop/mac-review-two.png" width="400"> | **Two devices** side by side, each with its own findings and its own checkbox. |
| <img src="desktop/mac-review-new-files.png" width="400"> | **Behind the card: the new files,** with folder, size and date, and the sorting. |
| <img src="desktop/mac-review-already-there.png" width="400"> | **Behind the card: the files that are there,** each marked. |
| <img src="desktop/mac-review-edit.png" width="400"> | **Edit selection:** every file with a checkbox. |
| <img src="desktop/mac-review-edit-sorted.png" width="400"> | **Edit selection, sorted by size,** one file taken out. |

### Sending a text

| | |
|---|---|
| <img src="desktop/mac-compose-empty.png" width="400"> | **Send text:** who gets it, the box, and **Paste**. |
| <img src="desktop/mac-compose.png" width="400"> | **A text written,** with its length. |

### Sending

| | |
|---|---|
| <img src="desktop/mac-sending.png" width="400"> | **Sending to two devices:** a tile for each, the panel of the one in front, the files that move with a bar each, and the list of the rest. |
| <img src="desktop/mac-sending-one.png" width="400"> | **Sending to one device.** |
| <img src="desktop/mac-sending-three.png" width="400"> | **Three devices:** one has everything, one receives, one is next. |
| <img src="desktop/mac-sending-other-device.png" width="400"> | **Another device’s tile tapped:** what it got, and **Follow current transfer**. |
| <img src="desktop/mac-sending-checked.png" width="400"> | **A send that was checked:** only the new files travel; the others are listed as **Skipped**. |
| <img src="desktop/mac-sending-text.png" width="400"> | **A text on its way.** |
| <img src="desktop/mac-waiting-approval.png" width="400"> | **Waiting for approval:** the other device asks its user first. |
| <img src="desktop/mac-waiting-device.png" width="400"> | **Waiting for a device** that is away, with the time left. |
| <img src="desktop/mac-waiting-busy.png" width="400"> | **Waiting for a busy device.** |
| <img src="desktop/mac-stop-question.png" width="400"> | **Stop sending?** The question before a send is stopped. |
| <img src="desktop/mac-completed.png" width="400"> | **Delivered,** to both. |
| <img src="desktop/mac-completed-checked.png" width="400"> | **Delivered, checked:** three sent, five skipped. |
| <img src="desktop/mac-completed-copies.png" width="400"> | **The same send’s other device:** two of its files went as copies. |
| <img src="desktop/mac-mixed-result.png" width="400"> | **Delivery incomplete:** each device missed something. **Resend** for one file, **Resend all unsent** for all. |
| <img src="desktop/mac-resend-question.png" width="400"> | **Resend all unsent files?** Which files go to which device again. |
| <img src="desktop/mac-resending.png" width="400"> | **Resending:** only what was missing travels. |
| <img src="desktop/mac-not-found.png" width="400"> | **Timed out:** the device did not come back, and the page says what to check. |

### Receiving

| | |
|---|---|
| <img src="desktop/mac-incoming-offer.png" width="400"> | **Save incoming files?** With **Ask me first**: who sends, each file, and where they would go. |
| <img src="desktop/mac-incoming-offer-folders.png" width="400"> | **The same for a folder:** its files under the folders they lie in. |
| <img src="desktop/mac-incoming-offer-checked.png" width="400"> | **Save 3 new files and 5 copies?** For a send that was checked: what is new, what comes as numbered copies, and that the originals stay. |
| <img src="desktop/mac-receiving.png" width="400"> | **Receiving.** |
| <img src="desktop/mac-received.png" width="400"> | **Files saved,** and the folder they are in. |
| <img src="desktop/mac-received-interrupted.png" width="400"> | **Receiving interrupted:** what was saved stays. |
| <img src="desktop/mac-received-text.png" width="400"> | **Received text,** inside the window: **Copy**, **Save as file** or **Close**. |
| <img src="desktop/mac-transfers.png" width="400"> | **Sending and receiving at once,** side by side. |

### Settings

| | |
|---|---|
| <img src="desktop/mac-settings.png" width="400"> | **Settings → Setup:** this device with **Rename** and **Device type**, **Add another device**, **Join my devices**, **Check connection**, **Encryption & recovery**. |
| <img src="desktop/mac-settings-bottom.png" width="400"> | **The foot of Setup:** the page scrolls in a window of this size. |
| <img src="desktop/mac-settings-receiving.png" width="400"> | **Receiving:** save automatically or ask first, the folder, and what happens after saving. |
| <img src="desktop/mac-settings-app.png" width="400"> | **App:** **Appearance** (System, Light, Dark), the language, **Start at login**, the version and its updates (the page scrolls). |
| <img src="desktop/mac-name.png" width="400"> | **Rename this device.** |
| <img src="desktop/mac-device-type.png" width="400"> | **Device type:** the picture this device has on the others. |
| <img src="desktop/mac-language.png" width="400"> | **Language.** |
| <img src="desktop/mac-recovery.png" width="400"> | **Encryption & recovery.** |
| <img src="desktop/mac-reset.png" width="400"> | **Reset encryption?** |
| <img src="desktop/mac-reset-done.png" width="400"> | **New key created:** the other devices are added again. |

### Check connection

| | |
|---|---|
| <img src="desktop/mac-check-connection-vpn.png" width="400"> | **A VPN seems to be on.** A Mac cannot be sure, so the check can be told that it is off. |
| <img src="desktop/mac-check-connection.png" width="400"> | **Check connection:** this device is ready, the three pictures to compare, and every File Syncer that is heard. |
| <img src="desktop/mac-check-connection-causes.png" width="400"> | **They differ:** the likely causes, most likely first. |
| <img src="desktop/mac-check-connection-report.png" width="400"> | **Copy connection report?** What the report holds, before it is copied. |

### Help, the film, the update

| | |
|---|---|
| <img src="desktop/mac-help.png" width="400"> | **How to use File Syncer,** from the question mark on Home. |
| <img src="desktop/mac-tutorial.png" width="400"> | **The film’s page** before it plays. (Painted: the film itself is not played.) |
| <img src="desktop/mac-tutorial-steps.png" width="400"> | **The steps,** each with its time. |
| <img src="desktop/mac-update.png" width="400"> | **Update available.** On a Mac the download page opens in the browser. |
| <img src="desktop/mac-update-earlier.png" width="400"> | **A skipped version’s lines opened.** |

### Russian and Serbian

| | |
|---|---|
| <img src="desktop/mac-home-russian.png" width="400"> | **Home in Russian.** |
| <img src="desktop/mac-settings-russian.png" width="400"> | **Settings in Russian.** |
| <img src="desktop/mac-sending-russian.png" width="400"> | **Sending in Russian.** |
| <img src="desktop/mac-add-device-russian.png" width="400"> | **Add another device in Russian.** |
| <img src="desktop/mac-home-serbian.png" width="400"> | **Home in Serbian.** |
| <img src="desktop/mac-settings-serbian.png" width="400"> | **Settings in Serbian.** |
| <img src="desktop/mac-sending-serbian.png" width="400"> | **Sending in Serbian.** |
| <img src="desktop/mac-add-device-serbian.png" width="400"> | **Add another device in Serbian.** |

### Dark

| | |
|---|---|
| <img src="desktop/mac-home-dark.png" width="400"> | **Home.** |
| <img src="desktop/mac-home-both-dark.png" width="400"> | **Home with two panels.** |
| <img src="desktop/mac-review-dark.png" width="400"> | **Review before sending.** |
| <img src="desktop/mac-compose-dark.png" width="400"> | **Send text.** |
| <img src="desktop/mac-sending-dark.png" width="400"> | **Sending.** |
| <img src="desktop/mac-completed-dark.png" width="400"> | **Delivered.** |
| <img src="desktop/mac-mixed-result-dark.png" width="400"> | **Delivery incomplete.** |
| <img src="desktop/mac-incoming-offer-dark.png" width="400"> | **Save incoming files?** |
| <img src="desktop/mac-receiving-dark.png" width="400"> | **Receiving.** |
| <img src="desktop/mac-settings-dark.png" width="400"> | **Settings → Setup.** |
| <img src="desktop/mac-settings-app-dark.png" width="400"> | **Settings → App.** |
| <img src="desktop/mac-check-connection-dark.png" width="400"> | **Check connection.** |
