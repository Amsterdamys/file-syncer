# Pictures of the apps as they are

One picture of each page of the app, as it is on the branch `tutorial`
on 27 December 2026 (what was built after 2.9.0: the Iris colours, with
the line drawings and the list of devices of 25 December): 19 of the
Android phone and 19 of the Mac, in the light look and in English.
The sets before this one (the same pages in the blue of Cobalt on
25 December 2026, in the first violet on 24 December 2026, and 227
pictures with every state on 14 December 2026 and earlier) are in the
repository's history.

**Every picture is painted:** the app's own screens, drawn into a
picture on the build Mac by widget tests, with sample devices and files
from the tests' fakes. Nothing was sent or received for them. The
phone's clock, its signs and the handle at its foot are drawn by the
test; the Mac's pictures begin under the title bar.

Not pictured: the dark look, Russian and Serbian, the other states of
each page (errors, questions, empty lists), the notifications, the
systems' own choosers, Windows (its window holds what the Mac's holds,
in Windows' own frame) and the iPhone and iPad (they look like the
phone). Every state was painted the same day (989 pictures) and not kept.

To paint them again: from `app/`, `OUT=<a folder> FONTS=<a folder with
Android's NotoColorEmoji.ttf and NotoSansSymbols-Regular-Subsetted.ttf,
pulled from a phone's /system/fonts> flutter test test_pictures/`, then
copy the 38 files of the same names from `<OUT>/mobile` and
`<OUT>/desktop` over these. It takes about two and a half minutes.

## The phone

| | |
|---|---|
| <img src="mobile/android-first-start.png" width="240"> | **Connect your devices:** the first start, with **Set up my first device**, **Join my devices** and the film. |
| <img src="mobile/android-add-device.png" width="240"> | **Add another device:** the six digits to type on the new device, and how long they are good for. |
| <img src="mobile/android-join.png" width="240"> | **Join my devices:** where the six digits of the other device are typed. |
| <img src="mobile/android-home.png" width="240"> | **Home:** **Send to** with a row for each device (its drawing, a green dot and "Online" or a red ring and "Offline", a tick for the chosen ones), **What to send** with its cards and **By link**, and the row that opens **Auto-sync folders**. |
| <img src="mobile/android-review.png" width="240"> | **Review before sending:** what is new, what the other device already has, and the two links **Share by link** and **Auto-sync this folder**. |
| <img src="mobile/android-sending.png" width="240"> | **Sending:** a tile for each device, the quiet panel that says how far the one in front is, the files that move and those that wait. |
| <img src="mobile/android-incoming-offer.png" width="240"> | **Save incoming files?** Who sends, each file, and where they would be saved. |
| <img src="mobile/android-compose.png" width="240"> | **Send text:** who gets it, the box, and **Paste**. |
| <img src="mobile/android-received-text.png" width="240"> | **Received text,** with **Copy** and **Save as file**. |
| <img src="mobile/android-settings.png" width="240"> | **Settings · Devices:** adding and joining devices, **Check connection**, this device's name and type, **Auto-sync folders**. |
| <img src="mobile/android-settings-receiving.png" width="240"> | **Settings · Receiving:** save or ask first, **Incoming folders**, the folder, and what happens after saving. |
| <img src="mobile/android-settings-app.png" width="240"> | **Settings · App:** the look, the language, **Activity history**, **Logs**, the version and its updates, and **Privacy policy** at the foot (since 2026-12-28). |
| <img src="mobile/android-check-connection.png" width="240"> | **Check connection:** whether this device is ready, the three pictures to compare, and who is on the network. |
| <img src="mobile/android-autosync.png" width="240"> | **Auto-sync folders:** each folder with its devices and how it stands. |
| <img src="mobile/android-autosync-folder.png" width="240"> | **One auto-sync folder:** what is copied, to which devices, **Check now**, **Pause** and **Stop sync**. |
| <img src="mobile/android-activity.png" width="240"> | **Activity:** what was sent and received, day by day, with the search and the filters. On the Mac the record that is chosen stands beside the list. |
| <img src="mobile/android-activity-record.png" width="240"> | **One file of the history:** where it is, how it went, **View file** and **Show in folder**. |
| <img src="mobile/android-link.png" width="240"> | **Share by link:** the code and the address for somebody who has only a browser, the files, and **Stop sharing**. |
| <img src="mobile/android-help.png" width="240"> | **How to use File Syncer:** the four steps, the film, and how to arrange the devices. |

## The Mac

| | |
|---|---|
| <img src="desktop/mac-first-start.png" width="400"> | **Connect your devices:** the first start, with **Set up my first device**, **Join my devices** and the film. |
| <img src="desktop/mac-add-device.png" width="400"> | **Add another device:** the six digits to type on the new device, and how long they are good for. |
| <img src="desktop/mac-join.png" width="400"> | **Join my devices:** where the six digits of the other device are typed. |
| <img src="desktop/mac-home.png" width="400"> | **Home:** **Send to** with a row for each device (its drawing, a green dot and "Online" or a red ring and "Offline", a tick for the chosen ones), **What to send** with its cards and **By link**, and the row that opens **Auto-sync folders**. |
| <img src="desktop/mac-review.png" width="400"> | **Review before sending:** what is new, what the other device already has, and the two links **Share by link** and **Auto-sync this folder**. |
| <img src="desktop/mac-sending.png" width="400"> | **Sending:** a tile for each device, the quiet panel that says how far the one in front is, the files that move and those that wait. |
| <img src="desktop/mac-incoming-offer.png" width="400"> | **Save incoming files?** Who sends, each file, and where they would be saved. |
| <img src="desktop/mac-compose.png" width="400"> | **Send text:** who gets it, the box, and **Paste**. |
| <img src="desktop/mac-received-text.png" width="400"> | **Received text,** with **Copy** and **Save as file**. |
| <img src="desktop/mac-settings.png" width="400"> | **Settings · Devices:** adding and joining devices, **Check connection**, this device's name and type, **Auto-sync folders**. |
| <img src="desktop/mac-settings-receiving.png" width="400"> | **Settings · Receiving:** save or ask first, **Incoming folders**, the folder, and what happens after saving. |
| <img src="desktop/mac-settings-app.png" width="400"> | **Settings · App:** the look, the language, **Activity history**, **Logs**, the version and its updates, and **Privacy policy** at the foot (since 2026-12-28). |
| <img src="desktop/mac-check-connection.png" width="400"> | **Check connection:** whether this device is ready, the three pictures to compare, and who is on the network. |
| <img src="desktop/mac-autosync.png" width="400"> | **Auto-sync folders:** each folder with its devices and how it stands. |
| <img src="desktop/mac-autosync-folder.png" width="400"> | **One auto-sync folder:** what is copied, to which devices, **Check now**, **Pause** and **Stop sync**. |
| <img src="desktop/mac-activity.png" width="400"> | **Activity:** what was sent and received, day by day, with the search and the filters. On the Mac the record that is chosen stands beside the list. |
| <img src="desktop/mac-link.png" width="400"> | **Share by link:** the code and the address for somebody who has only a browser, the files, and **Stop sharing**. |
| <img src="desktop/mac-help.png" width="400"> | **How to use File Syncer:** the four steps, the film, and how to arrange the devices. |
| <img src="desktop/mac-recent.png" width="400"> | **Recent files** (computers only): the newest files of the usual folders, to tick and send. |
