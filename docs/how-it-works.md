# How File Syncer works

For the rules and the list of other documents, see `AGENTS.md` in the
project's root.

## The idea in five sentences

Every device runs the same app and is both a sender and a receiver. A device
announces itself on the Wi-Fi and listens on port 8765. To send, a device
finds the other one by its announcement, asks "may I send 3 files?", waits
for the answer, and uploads the files one by one. Nothing that is sent
goes through the internet or a server. Since 2.0 one secret decides who
may talk to whom: a key that all of one person's devices share, and
every connection between them is TLS that only that key opens.

The one thing the app does use the internet for is to look for a newer
version of itself: [Updates](#updates).

## The parts

| Part | What it is | Depends on |
|---|---|---|
| `protocol/` | Constants and small functions every device must agree on; the key and what is made from it (`circle.dart`), the circle's certificate and its check (`certificate.dart`), adding a device (`join.dart`, `spake2.dart`), and the TLS sockets both sides use (`tls_socket.dart`). Pure Dart. | `crypto`, `pointycastle`, `basic_utils` |
| `receiver/` | The receiving side: HTTP server, saving, asking, time limits. Pure Dart, no Flutter. | `protocol` |
| `app/` | The Flutter app: screens, sending, finding, settings, the native glue. | both |

The split is deliberate: `protocol` and `receiver` can be tested with plain
`dart test`, quickly, with no device.

### Inside `app/lib/src`

| File | What it does |
|---|---|
| `desktop_main.dart`, `phone_main.dart` | Start-up for a computer and for a phone: build every object and connect them. The computer's has a Mac part and a Windows part and a shared tail; the phone's an Android part (`phoneMain`), an iPhone and iPad part (`iosMain`) and a shared tail. |
| `computer.dart` | What differs between a Mac and a Windows PC and is plain Dart: the app's places on Windows (`windowsPlaces`), quitting in the right order (`quitApp`). |
| `file_names.dart` | What is said of a file's or a folder's name, with no part of the app behind it: a folder as the window shows it (`shortFolder`) and the kind of a file by its ending (`fileKind`). The shell and the pages both use it, so neither needs the other. |
| `controller.dart` (`AppController`) | Everything besides drawing and sending: settings, the receiver, announcing, questions, received texts, the status of receiving, and what the popup of an arrival shows (`arrival`). |
| `send_controller.dart` (`SendController`) | The sending side as the screen sees it: which devices are around, which of them are chosen (`targets`, `recipients` with `online` and `lastSeen`, `toggle`, `selectAll`, `clearAll`, the counts; `checkChosen`, which asks the ticked devices whether they are there), the list of chosen files that is not sent yet (`prepare`, `sendPrepared`), the queue of what was sent and is not over yet (one send for each chosen device, tied together), the send in front and how far it is, what waits for its device (`Waiting`), the ways to stop either, the unsent text, and what the popup of a send shows (`shown`). |
| `send_runner.dart` (`SendRunner`) | One try of one send from start to end: find the device, ask, wait, upload (up to three files at once; a file over 200 MB goes alone, `kAloneOver`), finish, and say how it went. It reports how many bytes of all the files are through and how each file stands, and can be stopped at every step. |
| `peer_client.dart` (`PeerClient`) | The HTTP requests of a send, with their time limits; the name a file is sent under (`fileName`). An upload counts what the network has taken and ends at once when its `CancelSignal` is set. A new key closes every connection of the key before at once (`keyChanges`, the app's settings). |
| `transfer.dart` | `Transfer`: how far a transfer is, how fast it goes and how long it still takes, as the screen shows it. `Pace` works the speed out of the last five seconds. `FileView`: one file of a send or an arrival as a popup shows it. Used for both directions. |
| `popups.dart` | `Steady` (buttons that have just appeared wait a moment before they act), `LeaveScope` and `Leaving` (the system's way back out of a page a controller owns: where leaving takes the page away the system may take it away itself, so the swipe from the edge of an iPhone works and Android shows the page behind; the page is drawn as it was while it goes, and the controller hears a frame later; not during the settle of a `Steady`, and not for a step inside a page), and `PopupHost` (it knows the user's `home` folder), which puts the review of a list (`SendPage`), the page that follows a send and an arrival (`TransfersPage`: one route for both; at **Send** it replaces the review's route, so home is not seen in between) and the update's popup on the screen and takes them away as the controllers say. Each of its pages stands in a `Leaving`; a page the system took away while its controller still has something for it is opened again after that frame. |
| `arrival_page.dart` | `ArrivalDetail`: files coming in, inside `TransfersPage`: the sender's panel with how far it is, the files that come in now over one list of the others (Receiving now; then Up next, Not received, Saved), **Stop receiving** (asks first) and **Hide**; once over, **Done** and, where the system can, **Show in Finder** / **Open in Files** (`AppController.showSaved`), with where the files are (`Arrival.folder`: the receiving folder, with the one top folder the files came in, under the name it got here). The controller keeps `incoming` (what comes in now, page shown or not), `lastArrival` (kept until the next one ends; `showLastArrival` opens it again) and `textReceipt` (what was done with the last text: set by Copy and Save as file, cleared by Close). Home's panels say the arrivals (`home_panels.dart`); the text receipt is kept by the controller and shown nowhere since the home of "Tide".dart`) above the card on a phone and in its place on a computer. |
| `review_page.dart`, `send_page.dart`, `compose_page.dart`, `tide_page.dart`, `transfer_parts.dart` | The page of a send, a full page. First the review, `SendPage` in `review_page.dart` ("Review before sending"): who it is for (`ReviewHead`), what was chosen with **Edit files**, and for each device of `SendView.check` what the check found (`ReviewCards` of `PlanCard`, `CopiesChoice`, `CheckingBlock`, `UnverifiedBlock`, `ReviewNote`; side by side for several devices in a wide window), the sum and the button's words (`ReviewFoot.of`), Cancel and Send (`SendController.confirmChecked`). The cards open lists that are states of the same page, not routes: the new files (with **Sort by**, `SortRow`; the order is `ReviewOrder` in `review_sort.dart`, kept by the page and never told to what sends), the files a device has (read only), those that could not be checked, and **Edit selection** (a checkbox for each file by its place in the list as picked, `FileView.index`; **Review N files** is `SendController.keepOnly`). Back and Escape lead from a list to the review, from the review out. Only the rows of a list scroll, in their card. A list with no file says "Nothing selected" with **Choose more files** (`SendView.source`). Then, on the page of the transfers, the send itself. The page where a text is written (`showComposer`): the field in a card with **Paste**, which reads the clipboard only when pressed, and the count of characters. `tide_page.dart` holds the frame of these pages and of the question and a received text, as the design "Tide" draws it: `TidePage` (the bar with the way back, the title, a column at most 610 wide, the foot with the buttons, over the keyboard), `ButtonRow`, `Envelope` (the **To** / **From** bar), `CountLine`, `FileList` (the card the rows scroll in, made as they come into view) with `FileRow` and `FileThumb` (drawn pictures by the file's kind; in the review a picked picture is decoded small from its own file, `FileView.source`), `SortRow`, `FolderHead`, `StatusNote`, `offerRows` (the tree of a question). A `TidePage` with a `list` keeps everything but the list in place; where that would leave the list less than about three rows, the whole page scrolls (`LeastHeight`). `send_page.dart` also holds `SendDetail`, a send as `TransfersPage` shows it: tiles for the devices (`DeviceView.id`, `.files`: each device's own files with their stages), the panel of the device that is looked at (`_inspect`; `null` follows the send), its files (`fileGroupsOf` gives a `QueueView`: what moves now, which stays in sight, and the groups of the one list under it), **Stop sending** (asks first, `confirmStop`), **Hide**, and **Done** once over. `transfer_detail.dart` holds what both directions are drawn with: `RecipientTiles`, `TransferHero`, `ActiveFiles` (the files that move, fixed under the panel), `FileQueue` (the one list of the others, with the headings that lead to its groups; it holds the first row in sight in place while files change their group), `FileLine`, `TransferBar`, `DetailSlot` (heading, summary, the files that move and the foot stay; the list takes the rest; one or two columns; the live region that tells a screen reader what changed; `RoomyOrTight` shows all the files that move or, where they would leave the list no row, the first with "and N more"; with less room still the page scrolls as a whole). A text's page has no files and scrolls as a whole. `transfers_page.dart` holds `TransfersPage`: one direction alone, or both: two tabs on a phone and under `kTransfersSplit` (780), side by side from there; each detail keeps its state through a `GlobalKey`. `transfer_parts.dart` keeps `StepScaffold` (the iPhone's source and preparing pages), `TxCard`, `TxRows`, `TxButton`. `pageRoute` and `showPage` are in `sheets.dart`. |
| `version.dart` | The app's version and its number as the app knows them (a test holds them equal to `pubspec.yaml`), and `isPublishedBuild`: whether the app carries the key of the published apps. Only such an app looks for updates. |
| `update_info.dart` | The small signed file that names the newest version (`UpdateInfo`, `UpdateFile`, the strict `parse`), its signature (`signedBy`, `sign`), the public half of the signing key (`kUpdateKey`) and the addresses on GitHub. Plain Dart: `app/tool/update_file.dart`, which writes and signs the file for a release, uses the same code. |
| `update_source.dart` (`UpdateSource`) | The one part of the app that talks to the internet: `latest` (the newest version, believed only with a fitting signature) and `download` (a file that is kept only with the signed size and SHA-256). Whatever goes wrong comes out as `null`. |
| `updater.dart` (`Updater`) | The rules of updating: the check the app makes by itself, at most once a day (`check`), the settings' button (`checkNow`), **Yes** (`accept`), **No** and Cancel (`dismiss`), what the pop-up shows (`shown`) and what the settings say (`note`). Everything from outside is handed in. |
| `update_install.dart` | What an update needs from each system: starting the Windows installer (`installOnWindows`), handing the file to Android (`installOnAndroid`), opening the download page on a Mac (`openOnMac`); and `makeUpdater`, the updater as the app puts it together. |
| `update_parts.dart` | The page of an update (`UpdatePopup`: the offer with what is new and a row for each skipped version, the stages after yes, and "You're up to date" after an update) and the words of a check's result (`updateNoteText`); the row itself is in `settings_page.dart`. |
| `help_page.dart` (`HelpPage`) | The short guide the question mark opens: four numbered steps, **Watch how it works** (opens `TutorialPage`) and **Add another device** (the same words as the button it opens, since 2026-12-24; only on a device that has its key). The third step names the cards this device has (`Shell.sendsFolders`, `sendsMedia`). The first start's link still opens the film itself. |
| `awake.dart` (`Awake`) | Keeps a computer from falling asleep while files travel in either direction. On the Mac through the system's `caffeinate`; Windows has none yet. |
| `finder.dart` | Browsing for announcements and turning one into a device with an address; `both`, which makes one search of the announced and the asked. |
| `direct_search.dart` | Finding devices without announcements, by asking every address of the home network who is there (`DirectSearch`, `askWhoTelling`, `askWho`), which addresses those are (`neighbours`, `homeNetwork`), and `Search`, the two ways together as the app uses them, which lists an announced device only once it has proved the key, checking at most 16 at a time, and asks one device one quick question (`isThere`). |
| `journal.dart`, `logs_page.dart` | The log the user can copy (**Settings → App → Logs**). `Journal` keeps every line `EventLog` writes (through `EventLog.sink`, lines of `_detail` included, which the report of **Check connection** does not get) in one file a day, in `log/` beside `settings.json`, for eight days; `read` gives the lines of the last hour, 24 hours or week. `StallWatch` writes down when the app stood still. `attachJournal` starts it from `desktop_main.dart` and `phone_main.dart`. |
| `announcer.dart` | Announcing this device: `DnsSdAnnouncer` (Mac) and `BonsoirAnnouncer` (phone, Windows). |
| `joiner.dart` (`Joiner`) | The new device's side of adding: looks for the devices that have **Add another device** open, runs the handshake with up to three of them per typing, retries a busy one, counts the tries of each six digits, and hands the key it got to the controller (`JoinResult` says how it ended). See "Adding a device". |
| `local_store.dart` (`LocalStore`) | The app's SQLite database beside the settings file: opening it, its schema number and steps, moving a damaged file aside, and the table of known devices. See "The database and the known devices". |
| `known_devices.dart` | `KnownDevices`: the devices of the circle that were reached, in memory and written through to the database; it goes on without one. `seenAgo`: how long ago a device was seen, as a kind and a number, with no words. |
| `settings.dart` | The settings file and its defaults, with what a kind of device sets: files shown on arrival at first (Windows), one fixed folder and no background (iPhone, iPad). |
| `shell.dart`, `phone_shell.dart`, `ios_shell.dart`, `window_shell.dart` | The doors to the system: file choosers, pop-ups, notifications. One per system: the Mac's (through Swift), the Android phone's (through Kotlin), the iPhone's and iPad's (`IosShell`, through Swift), Windows' (`WindowShell`: Dart, with Windows' own dialogs through the package `file_selector_windows`, and `WindowControl` for what only the runner can do). |
| `content_file.dart` (`ContentFile`) | A file of an Android phone that the app cannot open by its path: a `File` that the phone's own part reads for it, a piece at a time. See "An Android phone's files". |
| `in_app.dart` (`InApp`) | The question about incoming files (`OfferPage`: the sender, the count and the size, every file the sender listed, in a card the rows scroll in, with "and N more" for what it sends without a name, the folder, **Decline** and **Save**; Android's Back declines once the page has settled, Escape does not answer) and a received text (`ReceivedTextPage`: **Copy** and **Save as file** act through callbacks of the controller and the page stays, with a line that says how it went; a newer text lies over an older one, and the controller takes a page away through `gone`: `AppController.putAwayOldTexts`), shown inside the app as whole pages on every system: the phone, the iPhone and iPad, Windows, and since 2026-12-14 the Mac. |
| `window.dart` | The computer's one window: the bar, the switch between home and Settings, Escape, and the way to Settings from the keyboard (⌘, on a Mac, Ctrl+, on Windows) and from the Mac's app menu (`Shell.onOpenSettings`). `desk_home.dart` is the bar (`DeskBar`) and home (`DeskHome`: the panels of what runs across the top, then the devices with their ticks and the cards of what can be sent, beside each other from 760 of width). `desk_settings.dart` puts the settings (`SettingsBody`) in the window; over them the bar holds the way back and "Settings" (`DeskBar.title`, `onBack`), on every system. The first start has the same bar on Windows as on a Mac. |
| `home_screen.dart`, `phone_settings.dart` | The phone's two screens, also an iPhone's and an iPad's: `PhoneSettings` is the bar with the way back and the settings (`SettingsBody`) under it. |
| `settings_page.dart` | The settings of every system (`SettingsBody`): the control **Devices · Receiving · App** (`SettingsTab`; the first is `SettingsTab.setup` in the code and was called Setup until 2026-12-24) and the section it chose. The section is the widget's own state: it stays while a page opened from it is in front, and settings that are opened again start on Setup. **Setup**: this device with **Rename**, the two cards **Add another device** and **Join my devices** with their pictures, **Check connection**, and the row to **Encryption & recovery**. **Receiving**: ask or save, the folder (shown by its parts, `folderWords`; the whole path as a tooltip and for a screen reader), a computer's **After saving**, Android's **Receive when closed**, an iPhone's **Open in Files**; a phone's hint that notifications are off stands at its top. **App**: the language (`showLanguagePage`), a computer's **Start at login** (with a line when the system refused it, `AppController.setStartAtLogin` returning `false`), the version with the check for updates (the version alone where there is no updater: an iPhone, an own build), and on Windows **Quit File Syncer**. |
| `prefs_parts.dart` | What the settings and the pages of pairing are built of: `Segmented` (the control with segments; they stand one under the other where a word would not fit), `PrefsCard`, `PrefsHeading`, `PrefsLine`, `PrefsSwitch`, `PrefsLink`, `PrefsNote`, `NoticeBox`, and `CodePath`, the picture of two devices with the arrow the way the digits go, drawn in code. |
| `widgets.dart` | Pieces both use: the page **Rename this device** (`showNameBox`) and the field (`fieldDecoration`), `OnFront`, the choice of language, and `LocalizedApp`, which wraps the app in its language, its colours and the kind of device. |
| `circle_screens.dart` | The screens for adding and joining devices, on both: the first screens (`IntroPage`, and `CircleSetup` with **Set up my first device** and **Join my devices**), joining (`showJoinDevices`; the six digits typed with `CodeFormatter`; the warning that this device leaves its devices stands on the page), **Add another device** (`showAddDevice`: the digits, then Connected, Code expired or Too many attempts, the last two with **Show a new code**), **Encryption & recovery** (`showRecovery`, `RecoveryPage`: the explanation, the question before **Reset encryption**, and "New key created"). All are pages in the frame of `TidePage`, on a computer too. `confirmBox` stays for the questions of home's panels. |
| `recipients.dart` | The devices to send to, as home shows them, for a phone and a computer: `RecipientList` (the heading with the count and **Select all**, the list of devices, one to a row in one card, the line under it with **Search again**; the card that stands for no devices: on Home **No devices yet**, how one is added and **Add another device** as its main button, and only **No devices nearby** where nothing can be added from it; `under`, what a computer's Home puts under the devices), `RecipientTile` (a device's row: its line drawing, its name, under it its presence in a word with a green dot online and a red ring offline, so that the two differ by shape too, and at the end a ring that a tick fills; a device of one's own that still runs version 1 says "update File Syncer there" and cannot be ticked), `SendActions` (**What to send**: the cards **Files**, **Folder**, **Media** and **Text**, of which a system has three or four: `Shell.sendsFolders`, `Shell.sendsMedia`). |
| `design.dart` | The colours, "Iris" since 2026-12-27 (a violet without pink, on plain greys; for two days before it the blue of "Cobalt", and before that the violet and pink of "V03 Soft Colors"), for light and dark (`Palette`: one pair for a phone and a computer; besides single colours it holds the gradients of Home's ground, of a chosen row and of a card that sends, and the card's shadow of its look), the shapes (`Tide`: the radii, the heights of buttons; the name is the earlier design's) and the theme made of them. `PageGround` is the one place that draws Home's wash (the phone's Home, and a computer's window while it shows Home, bar included; with `wash: false` the plain page); `SoftPainter` and `cssGradient` draw a gradient at a CSS angle with a rim or a border. `veilOf`, `dangerFillOf` and `pdfBadgeOf` are the few colours that depend on the look and are not in the palette. Which look is shown is `Settings.appearance` (`Appearance`: system, light, dark), turned into `MaterialApp.themeMode` by `LocalizedApp` (`widgets.dart`, `themeModeOf`): a change repaints in place, the pages and their state stay. `wordsFit` and `textWidths`: whether the longest word of a text fits a width as it is drawn, and how wide it is, for the layouts that give a word room rather than cut it (`docs/decisions.md`, "a word is never cut in two"). |
| `symbols.dart` | The design's own icons, the app's mark in one colour (`BrandMark`) and the app's icon on its violet square (`AppIcon`), drawn from path data. |
| `line_art.dart` | The line drawings of what is sent and of the devices (`LineArt`, `LineArtIcon`): one colour, a 24-unit grid, in the hand of the top bar's icons; the lines are 1.5 to 2.25 wide on the screen whatever the drawing's size (`lineArtStroke`). A shape that lies in front takes away what is behind it, so a drawing reads on any ground. Since 2026-12-25, in place of the pastel pictures of the cards and the glossy devices. |
| `art.dart` | The pictures of Home's cards (`ActionArt`, `ActionKind`: recent, files, text, media, folders): each its line drawing in the accent. `SendArt` is an earlier line picture; nothing in the app draws it. |
| `device_art.dart` | The picture of a device (`DeviceArt`): its line drawing by type (`deviceLineArt`: a laptop for a computer, a laptop with a phone for a type that is not known), in the accent, or in the quiet colour for a device that is not there. |
| `once.dart` | What moves a single time when it appears and then rests (`Once`), and the two devices that meet on a Home without devices (`DevicesMeet`). At its end from the start where the system asks for less motion. |
| `sheets.dart` | `Device` (phone or computer), the pop-up (`Panel`: a sheet from the bottom on a phone, a box in the middle on a computer) and the buttons. |
| `parts.dart` | The parts of the phone's main screen: the top of the page and the page's frame. Also what every top bar is made of, a computer's too: the icon with the name (`BarBrand`), the square button (`BarButton`) and the button that changes the look (`AppearanceButton`: a moon or a sun before Help, on Home's bar). And the two boxes that give a finger its 48 on a phone without moving anything: `TapRoom` (a bar's button is drawn 44 square at its edge of the bar and answers on 48 by 48, the room it gains lying in the gap beside it, which `BarButton.gap` makes 4 narrower) and `HitSlack` (a line with a link 40 high answers 4 further up and down; `HomeLink` has it on a phone, and `HomeLink.slackOf` gives it to the line that holds a link; with `beside`, to the sides as well; `HitSlack.onPhone` gives it on a phone only, as the segments of the settings, the choices of Activity's filter, the tabs of the transfers' page and the sign that opens a file have it. It reaches only into the padding and the gaps of what it stands in, so one is often needed round the row as well as round each button). A link of the settings (`PrefsLink`) is simply 48 high on a phone, and the buttons that sort a list are 42 there. `Openable` is what opens when pressed and is no button: a tap or a click, and Enter or Space once Tab has reached it, with a ring (the row of a saved file, the picture of a record). |
| `settings_parts.dart` | The six digits of **Add another device** with how long they still work (`CodeTicket`), and the titled group that other pages still use (`SectionTitle`, `SettingsGroup`). |
| `l10n.dart` | Every text, in three languages. Each language has a second table for Windows (`stringsOf(lang, windows: true)`), in which the sentences that name the Mac and Finder name the PC and Explorer, and one each for an iPad and an iPhone (`stringsOf(lang, apple: 'iPad')`), in which the sentences that name the phone name it. |
| `home_panels.dart` | What home shows about transfers, above the devices: `homePanelsOf` picks the panels (`HomePanelView`), `HomePanels` draws up to two of them with **View all N transfers** for the rest, `HomePanel` is one, and `ProblemStrip` is the amber line of a problem above them all. |
| `sync_store.dart`, `sync_scan.dart`, `sync_manager.dart`, `sync_incoming.dart`, `sync_wiring.dart` | The engine of auto-sync folders ("Auto-sync folders" below): the tables in the database (`SyncStore`), one look into a folder (`scanSyncFolder`), the rules of this device at work (`SyncManager`), what this device receives by itself with its questions (`SyncIncoming`), and `AutoSync.attach`, which makes both, ties them to the controller, the client and the list of devices, and gives the receiving side its way to tell of a saved batch. |
| `link_share.dart` (`LinkShare`, `SharedLink`), `link_page.dart`, `link_door.dart`, `link_web.dart` | Sharing files by link with somebody who has only a browser ("Sharing by link" below): the one link there is, from its files to its end; its page in the app; the server behind it, which runs in an isolate of its own; and the page that the other person's browser gets, put together from `app/assets/link/`. |
| `recent_files.dart`, `recent_page.dart`, `recent_system.dart` | **Recent files** ("Recent files" below): what counts as recent and the look into a computer's folders (`lookForRecent`, `recentOfRows`), the page with its ticks (`RecentPage.choose`), and what is asked of macOS and Windows by FFI: when a file came (`cameHere`) and which folders are the user's (`macRecentFolders`, `windowsRecentFolders`). |
| `view_page.dart`, `film_parts.dart` | A file in full size (`ViewPage.open`): a picture, a film, a document's first page, or the sign of its kind with **Open in another app**. `film_parts.dart` holds the buttons and the bar a film is played with, which the tutorial uses too. |
| `system_pictures.dart`, `windows_picture.dart` | The small picture of a file in every list ("Small pictures" below): `FilePicture` draws it, `SystemPictures` asks the system for it, `windowsPicture` is how Windows is asked. |
| `activity_store.dart`, `activity.dart`, `activity_recording.dart` | Activity, the history of what was sent and received ("Activity" below): its tables in the database and their reads (`ActivityStore`), what the app and the pages talk to (`Activity`: `record`, the pages of operations, the days, the filters, `clear`), and how what arrives gets into it (`ArrivalRecorder` for requests by hand, `syncArrivalRecord` and `syncBatchRecord` for auto-sync, `attachActivity` for the start-up). |
| `activity_page.dart`, `activity_parts.dart`, `activity_detail.dart`, `activity_privacy.dart` | Activity's pages: the list with its search, filters and the pane of a wide window (`ActivityScreen`, `ActivityFilterPage`), what they are made of, one record read in full (`ActivityRecord`, `ActivityTransfer`, `ActivityRecordPage`), and Settings → App → Privacy → Activity history (`ActivityPrivacyPage`). |
| `sync_arrival.dart` | What is done after a batch of an auto-sync folder was saved: `ShellArrivalSink` (one notification, one look into the folder, or one line in the app, by `ArrivalWay`), and `SyncNews`, the last batch the app itself tells of. |
| `sync_parts.dart` | What the pages of auto-sync are drawn with and how they find the engine: `AutoSyncScope` (an `InheritedWidget` above the whole app; a page reads `manager`, `incoming`, `news` from it and never gets them handed down), the marks and lines of a rule and of a device (`ruleMark`, `destMark`, `destLine`), `SyncLine`, `SyncNote`, `SyncOpenRow`, `SyncRadioCard`, `AfterChoice` (what a system offers after files arrive: `afterChoices`), `SyncNewsLine`, and `SyncWatching` (tells the manager that a page is open). |
| `sync_pages.dart` | The sending side's pages: `openAutoSync` (the editor the first time, else the list), `SyncListPage`, `SyncEditorPage` with `SyncDevicesPage` and the review, `SyncRulePage` (a folder's details) with the pages for the earlier files, one device and **Stop**. `setUpFolder` is the one way into the editor, also from the review of a send. |
| `sync_incoming_pages.dart` | The receiving side's pages: `AllowSyncPage` (**Allow auto-sync?** and **Include earlier files?**), `IncomingFoldersPage`, `IncomingFolderPage`, and `SyncHost`, which puts a new question before the user. |
| `vpn.dart` | Notices a VPN by its network interface name; for **Check connection**, whether that is certain (`VpnState`), and this device's addresses with the kind of network each is on (`localAddresses`, `NetKind`). |
| `census.dart` | **Check connection**'s own hearing: every File Syncer on the network whatever its key (`Census.hear`: announcements, and `askAnyone` at each address), what each is to this device (`kindOf`), and the three fruits (`fruitsOf`). Read-only: nothing here feeds the list of devices to send to. |
| `events.dart` | The last hour of what happened with the network, in memory only (`EventLog`, held by `AppController.events`): searches, checks, sends and arrivals by count and size, the VPN, addresses, listening, **Add another device**, the key. One method for each kind, and `scrub` over every line: no key, digits, file name or text gets in. |
| `connection_check.dart`, `connection_page.dart` | **Check connection**: the model (`ConnectionCheck`: the VPN first, then this device, who is heard, the pictures, the user's answer, and `report`) and the page that draws it. Opened from both settings and from "No devices found". |
| `login_item.dart` | "Start at login" (`StartAtLogin`): on the Mac a LaunchAgent file, on Windows an entry under the user's Run key in the registry, written with `reg`. |

### The design as built: pages, home and the window

- **`pageRoute` and `panelRoute`** (`sheets.dart`). `pageRoute` is a page
  that fills the screen: it comes in as the system's pages do on a phone,
  and fades in over 150 ms in a computer's window. `panelRoute` is a box:
  a sheet from the bottom on a phone, a box in the middle on a computer.
  Every step of a transfer uses `pageRoute` (review, sending, receiving,
  the composer, the question and a received text on every system, the
  update offer on a phone, the iPhone's sources and preparing).
  `panelRoute` stays for the update offer on a computer and for the
  questions of home's panels. The name, joining, **Add another device**,
  **Encryption & recovery** and the languages are pages on a computer
  as on a phone. `PopupHost` (`popups.dart`) opens and
  removes the routes of a send, an arrival and an update as the
  controllers say.
- **Home's devices** (`recipients.dart`, `SendController.recipients`).
  - A tile is a device found now, or one this device has reached before
    and that is away (`DeviceChoice.online`, `lastSeen`): it says
    **Online**, or **Offline** with "Last seen 12m ago" (`SeenAgo`: short
    on a phone, in words on a computer; the exact time is in the tooltip
    and for a screen reader). An offline device can be ticked: a send to
    it waits, and the note under the grid says for how long.
  - The order is kept in memory: a device found later goes to the end,
    and a ticked device reinstalled under the same name and a new id
    takes its old place and its tick (one tile, not two).
  - Two devices of one name each add "ID ending XXXX".
  - A device of one's own that still runs version 1 says "update File
    Syncer there" in place of its presence: it cannot be ticked, and a
    tick from before can be taken off.
  - A tick calls `toggle`, which saves at once. A running send keeps the
    devices it was made with. The tiles are keyed by the device's id, so
    a tile keeps its focus when the order changes.
  - The devices are a list, one to a row, since 2026-12-25 (before:
    tiles, three to a row on a phone and two on a computer). Where a
    word of a name would be cut (large text, a narrow window), the
    rows' pictures make way (`wordsFit`). A phone shows four rows
    (`RecipientList.phoneRows`), fewer where it has less room; a
    computer's wide window as many as it has room for
    (`RecipientList.deskRows`), its small window three, two under one
    panel and one under two. More devices scroll inside the list, the
    link "1–4 of 12" jumps to the next set and back to the top, and
    nothing else on the page moves.
  - **Search again** searches; while a search that was asked for runs it
    reads "Searching" with three dots (still with reduced motion). The
    searches the app starts by itself show nothing. A phone also
    searches on a pull down that starts anywhere but on the list of devices (`NoPull`). With no device there is a card with **Add a
    device** (the same flow as in the settings), and **Check
    connection** stands beside **Search again**.
  - The cards under **What to send** are off with no device ticked that
    can be sent to (`SendController.sendable`: not one the last search
    found with version 1) and while `send.running`; the heading over the
    devices then reads **Next send**.
  - A device the last search found with version 1 is never sent to nor
    waited for: its send ends at once (`SendEnd.outdated`, in `_enqueue`),
    and a send that waits for a device that a search then finds so ends
    then (`_endOutdated`, and in `_try`). A device not found at all is
    waited for as before: it may be a device of version 2 that is off.
  - On a computer the width of the window decides (`kDeskWide` 760,
    `kDeskBroad` 1100): under 760 one column with the cards at the
    foot, without their heading; from 760 the cards beside the devices
    with a hairline between, the devices' side the narrower (44 of 100;
    half with the system's text much larger) and on a ground of its
    own; from 1100 roomier. The page is at most 1100
    wide and scrolls as a whole when the window is too low.
- **What to send** (`SendActions` in `recipients.dart`). Which cards a
  system has: Android **Files**, **Folder**, **Media**, **Text**; an
  iPhone and iPad **Files**, **Text**, **Media**, **Folders**; a Mac
  and Windows **Files**, **Text**, **Folders** (no Media: `sendsMedia`
  is false in `MacShell` and `WindowShell`, and `DeskHome` has no such
  card). A phone's four stand two by two (lower than
  wide, so the devices keep their room); three stand in one row; a
  computer's stand in one row with **Recent** as the first, in every
  window, since 2026-12-25; where a
  word would not fit, fewer stand in a row, down to one. **Media** is
  `Shell.chooseMediaToSend`: on Android the channel's `pickMedia`
  (`MainActivity.pickMedia`: the system's photo picker,
  `MediaStore.ACTION_PICK_IMAGES`, from Android 13 and on 11 and 12
  with the system's extension; on older phones the one Google Play
  services bring, when it is there; otherwise the chooser of documents
  showing only `image/*` and `video/*`), answered like `pickFiles`. On
  a Mac **Folder** is the native folder chooser that also chooses the
  receiving folder (`chooseFolder` with no folder to start in); the
  Mac's file chooser still takes folders too.
- **`homePanelsOf`** (`home_panels.dart`) picks the panels, in this
  order: a line that has no send behind it (`SendController.notice`,
  gone on a tap or with the next send); the send on the wire (or the
  one that waits to be accepted there); files arriving; a send that
  ended with something unsent (`SendController.undelivered`, until its
  page was opened and closed; for a text, until its draft was opened);
  an arrival that broke off, until its page was opened and closed; the
  sends that wait and are not part of the send on the wire
  (`waitingApart`); files that were saved, for `resultStays`. A send
  that went well leaves nothing. Home draws two; **View all N
  transfers** opens the third. A problem (`AppController.problem`), or
  on a computer the notifications hint when there is no problem, is not
  a panel: it is the strip above them (`ProblemStrip`).
- **The window** (`window.dart`). Content size 810 x 620 at start, 420 x
  540 at the least; the native side adds the Mac's title bar or Windows'
  frame. The Flutter bar (`DeskBar`, 44 high) is on home and Settings
  only; on a Mac the title bar takes its colour and shows no title.
  Settings from the keyboard or the Mac menu does nothing while a page or
  box is in front, or before the computer has its key, and keeps the
  section when Settings is already open.
- **Channel `screensync/shell`, as the design's work changed it** (Mac):
  - `openSettings`, from Swift to Dart, when the app menu's
    **Settings...** or the key is used.
  - `ask`, from Dart to Swift, now carries the files and the folder:
    `title`, `meta`, `fromTitle`, `from`, `filesTitle`, `files` (up to
    four, each with `name`, `size` and `kind`), `more`, `saveToTitle`,
    `folder`, `save`, `decline`.
- **Icons** are made from three masters in `designs/redesign/assets/` by
  `tool/make_icons.sh`.

### Native code

Mac, `app/macos/Runner/`:

- `AppDelegate.swift`: starts the Flutter engine itself (so the app works
  when started hidden), owns the menu bar icon, handles a click on a
  notification, removes announcers left by an earlier run. The app menu's
  **Settings…** (⌘,) shows the window and tells Dart `openSettings` on the
  channel, and the Help menu's **File Syncer Help** (⌘?) `openHelp`
  (`Shell.onOpenHelp`; the window opens the guide). `setMenu` puts the
  menu bar icon's lines, Settings… and every other item of the Mac's own
  menus into the app's language: the words come as `titles`
  (`Strings.macMenu`), each item by the name of its action, each menu as
  `menu:` and its English title, which the item keeps as its
  `representedObject`. The menus themselves are `Base.lproj/MainMenu.xib`:
  Window has **Close Window** (⌘W, `performClose:`), and Edit only what
  works in the app. macOS names the app's own menu and Enter Full Screen
  itself.
- `MainFlutterWindow.swift`: the window. Its content opens at 810 × 620
  and can shrink to 420 × 540; resizable. The title bar shows no title
  and has the colour of the app's bar under it. Closing it hides it; the
  app keeps running.
- `Shell.swift`: answers the channel `screensync/shell`: folder and file
  choosers, copying, notifications, showing files in Finder, and
  `showWindow`, which brings the window forward as the menu bar's "Open
  File Syncer" does (`AppDelegate.showMainWindow`). The question about
  incoming files and a received text are no longer panels of macOS:
  since 2026-12-14 they are pages inside the window (`InApp`, through
  `ChannelShell`, which is given the app's navigator), and the Swift
  that drew the two panels is gone. `Tint.bar`, the colour of the
  window's title bar, is what is left of their palette: it is the
  colour of the app's page in each look. `setAppearance` gives the
  whole app (`NSApp.appearance`) the look chosen in the settings, so
  that the title bar, the menus and the system's dialogs have it too;
  "system" follows macOS again. The controller sends it at the start and
  at every change (`Shell.setAppearance`; nothing on the other systems).

The Mac app is not sandboxed and is signed ad hoc (identity `-`), so no
Apple developer account is needed.

iPhone and iPad, `app/ios/Runner/` (new on 2026-12-02; run only in the
simulator so far):

- `AppDelegate.swift`: registers the plugins and `Phone` once Flutter's
  engine is there (`didInitializeImplicitFlutterEngine`; the project uses
  the scene life cycle of Flutter's current template).
- `Phone.swift`: answers the channel `screensync/phone`, the same channel
  the Android app uses, with the calls iOS has an answer to:
  - `model`: "iPad" or "iPhone".
  - `deviceName`: the system's name for the device.
  - `pickFiles` with `from` `photos` or `files`: the system's photo picker
    (`PHPickerViewController`, without library access, nothing converted)
    or document picker (`UIDocumentPickerViewController`, files only,
    handing over copies). It answers with `paths`, the copies under
    `Library/Caches/picked` (one folder per file), and `failed`, how many
    picked items iOS could not hand over. Before it copies photos out of
    the library it calls `preparing` back.
  - `cancelPick`: stops that copying, removes what was copied and answers
    the pick with nothing.
  - `hold` with `on`: begins or ends a background task, the short extra
    time iOS gives an app that left the screen.
  - `openFolder` with `path`: opens `shareddocuments://<path>`, the Files
    app's address.
- `Info.plist`: the name, `NSLocalNetworkUsageDescription` and
  `NSBonjourServices` (finding devices), `UIFileSharingEnabled` and
  `LSSupportsOpeningDocumentsInPlace` (the Files app shows the app's
  Documents folder). The local-network sentence is in English, Russian
  and Serbian in `*.lproj/InfoPlist.strings`: it is the one text iOS
  reads from the app's bundle and not from `l10n.dart`.
- The plugins are built through Swift Package Manager; there is no
  Podfile. The icon is drawn by `tool/make_ios_icon.sh` from
  `designs/redesign/assets/app-icon-ios.svg`.
- Bundle id `dev.screensync.ios`. The signing team is read from
  `app/ios/Flutter/Signing.xcconfig`, which is not in git.

On the Dart side an iPhone or iPad is the phone's app (`iosMain` in
`phone_main.dart`: the same controllers and screens) with three things of
its own:

- `IosShell` (`ios_shell.dart`) instead of `PhoneShell`. The card
  **Files** opens the Files app's picker and **Media** the photo
  library's (`pickFiles` with `from` `files` or `photos`; until
  2026-12-14 one card asked which); there is no **Folder**. While `preparing`
  was said and `pickFiles` has not answered, a sheet says "Getting your
  selection ready…", the device is kept awake (`busy`), and the sheet's one
  button, **Cancel**, calls `cancelPick`. When `failed` is not zero a sheet
  says how many items could not be read and why that may be, before the
  others are sent. Picked files are `temporary`: deleted after the send.
  No notifications, no folder chooser, no background.
- A `SettingsStore` with `fixedFolder` and without `canBackground`: the
  folder is the app's Documents folder of this start, whatever the file
  says (iOS moves the app's folders between installs), and `background`
  is always off, so the existing rule "off the screen means not
  receiving" (`leftScreen`, `backOnScreen`) does the rest.
- `AppController.apple` ("iPad" or "iPhone"), which picks the words
  (`stringsOf(lang, apple: …)`) and tells `PhoneSettings` to leave out the
  background switch and to show the folder as the Files app has it.

On a tablet the phone's pages keep a width of 720 in the middle of the
screen (`pageGutter` in `parts.dart`); a phone held sideways is not a
tablet (its shorter side is under 600). The settings are narrower: 620
(`kPrefsWidth`).

Android, `app/android/app/src/main/kotlin/dev/screensync/screensync/`:

- `Engine.kt`: one Flutter engine for the whole process. The screen attaches
  to it instead of owning one, so Dart keeps running with the screen gone.
- `ReceiveService.kt`: a foreground service (type "connected device") that
  keeps the process alive, with the permanent notification.
- `Background.kt`: whether background receiving is on; `BootReceiver`, which
  starts the service after a restart of the phone and after an app update;
  `Awake`, which holds the processor and Wi-Fi only while a request is open.
- `Notices.kt`: the notifications for files, texts and questions;
  `NoticeReceiver` for **Decline** and **Save** on a question;
  `CopyReceiver` for **Copy** on a text. A text's notification shows the
  beginning of the text only while the phone is unlocked and in use:
  `Notices` hears the screen go off and the unlocking, and puts the
  notification up again without or with the words.
- `MainActivity.kt`: answers the channel `screensync/phone`: the file
  picker, the picker of photos and videos (`pickMedia`), the folder chooser (`pickFolder`: it answers with the picked
  folder's provider and id, and Dart turns those into a path,
  `pickedFolder`; with `keep` the leave for the folder outlasts a
  restart, with `read: false` none is held), the phone's own name,
  telling the gallery about new files. A picked document is described
  with its address, name, size and time (`describe`).
- `Documents.kt`: reads what the app cannot open by a path, with the
  leave the user gave in a chooser: `docStat`, `docOpen`, `docRead`,
  `docClose`, `docList`, `docLetGo`, `docFolders` on the same channel.
  See "An Android phone's files".
- `ShareActivity.kt`: the app's entry in Android's share sheet
  (`ACTION_SEND` and `ACTION_SEND_MULTIPLE`, `*/*`). No screen. It reads
  the addresses (`EXTRA_STREAM`, `ClipData`) and the text
  (`EXTRA_TEXT`), starts `MainActivity` with the launcher's intent
  (`MAIN`, `LAUNCHER`, `FLAG_ACTIVITY_NEW_TASK`), the share in the
  extras `dev.screensync.screensync.share.uris` and `….share.text`, and
  the addresses again in the `ClipData` with
  `FLAG_GRANT_READ_URI_PERMISSION`; then it ends. `MainActivity` takes
  the share in `onCreate` (only when made anew) and `onNewIntent`,
  keeps it in `Engine` and tells Dart `shared`. Why so:
  `docs/decisions.md`, "Sharing into File Syncer on Android".
  - Channel `screensync/phone`: `shared` (to Dart, nothing with it);
    `takeShare` (from Dart; answers once with `items`, each as
    `pickFiles` describes a document, `unreadable`, how many it refused,
    and `text`; nothing when no share waits); `cancelCopy` (ends the
    copy `copyToCache` is making, which then fails).
  - In Dart: `PhoneShell.takeShared` turns the items into files
    (`_fileOf`, the road of `pickFiles`; a path only under `/storage/`)
    and gives a `Shared` (`shell.dart`: files, or a text).
    `SendController.listenForShared`, called when the app has started,
    takes what waits and listens (`Shell.onShared`); `share` lists the
    files for review (`prepare`), or asks for the box for texts
    (`sharedText`, which `HomeScreen` takes and opens the composer
    with), or holds the share (`held`, a `Held`): `HomeScreen` then
    draws `SharedPanel` (`shared_panel.dart`) in place of `SendActions`,
    with `reviewHeld` and `dropHeld` behind its buttons. A computer has
    this too (below); an iPhone and an iPad answer nothing.
- `Update.kt`: hands a downloaded newer version to Android
  (`installUpdate` on the same channel): a `PackageInstaller` session,
  which Android answers with its own question to the user, or without
  one where it lets an app update itself. `UpdateReceiver` shows that
  question and tells Dart (`updateEnded`) when Android did not replace
  the app.

Windows, `app/windows/runner/` (C++, the runner `flutter create` makes,
changed in five places):

- `main.cpp`: one copy only (a mutex named for the session). A second
  start restores and raises the first copy's window and ends; started with
  `--quit` it asks the first copy to quit instead; with `--minimized`
  (start at login) no window comes up, only the icon next to the clock. Its content is created
  at 810 x 620 and may not get smaller than 420 x 540, at the screen's
  scaling (`win32_window.cpp` adds the frame and the title bar).
- `flutter_window.cpp`: the close button, Alt+F4 and the taskbar's "Close
  window" only hide the window, until the app itself asked to quit; an
  icon in the notification area (`Shell_NotifyIcon`) brings it back and
  has a menu (open, quit), put back when Explorer starts again. Answers
  the channel `screensync/window`: `show` (restore, bring forward, flash
  the taskbar button when Windows will not hand over the keyboard),
  `quit`, `tray` (the words of the icon's menu) and `reveal` (a folder
  and file names: show them in Explorer).
  Tells Dart `quit` on the same channel when another copy asked for it.
- `reveal.cpp`: shows arrived files in Explorer, on a thread of its own.
  It looks for an Explorer window that already shows the folder
  (`IShellWindows`), selects the files in it (`IShellView::SelectItem`,
  tried for three seconds, because a file that arrived a moment ago may
  not be in the list yet) and lifts the window over the others. With no
  such window it asks Windows for one (`SHOpenFolderAndSelectItems`) and
  lifts that. `WindowShell.showInFinder` calls it for arrived files; for
  the folder alone, and where the runner does not answer, it starts
  `explorer.exe` as before.
- `win32_window.cpp`: the window's own class name (`FILE_SYNCER_WINDOW`,
  by which a second copy finds the first), sizes meant as the size of the
  content, the smallest size.
- `Runner.rc`, `resources/app_icon.ico`: the name "File Syncer" and the
  design's icon. The icon file is made by `tool/make_ico.py` from pictures
  of the sizes Windows asks for.

The program file is `screensync.exe` (the project's name, frozen); every
name a user sees is "File Syncer".

Android permissions the app declares: notifications, foreground service,
start at boot, wake lock, network, for updating itself
`REQUEST_INSTALL_PACKAGES` and `UPDATE_PACKAGES_WITHOUT_USER_ACTION`,
and up to Android 10 only (`maxSdkVersion="29"`) `WRITE_EXTERNAL_STORAGE`.
No access to all files since 2026-12-22 ("An Android phone's files").

The Windows installer (`tool/windows/installer.iss`) is also what updates
the app: started with `/RELAUNCH=1` and without its windows it asks the
running app to quit, replaces it and starts it again.

### Icons

Three drawings in `designs/redesign/assets/` are the masters: `app-icon.svg`
(the app icon; its tile fills 928 of its 1024), `app-icon-ios.svg` (the
iPhone and iPad icon) and `status-symbol.svg` (the Mac's menu bar symbol,
drawn with `currentColor`).
`tool/make_icons.sh` draws every picture from them, from the repository root or any folder:

- Mac `AppIcon.appiconset` (7 sizes, 16 to 1024): the drawing at 910/1024 of
  the size, centred on a transparent square, so the tile stands at about
  826 of 1024.
- Mac `MenuBarIcon.imageset` (18 and 36): the symbol in black on
  transparent, a template the system colours.
- Android `mipmap-*/ic_launcher.png` (48 to 192, Android 7 and older): the
  drawing as it is.
- Windows `app_icon.ico` (16, 20, 24, 32, 40, 48, 64, 256), packed by
  `tool/make_ico.py`.
- iPhone and iPad: `tool/make_ios_icon.sh`, from `app-icon-ios.svg`, which it
  runs last.

Not drawn by the script: Android 8 and later draw the launcher icon from
`drawable/ic_launcher_background.xml` and `ic_launcher_foreground.xml`
(through `mipmap-anydpi-v26/ic_launcher.xml`) and the notification from
`drawable/ic_notice.xml`. Their paths are the masters' own (compared by
reading, 2026-12-11); when a master changes, change them by hand. Running
the script again rewrites the pictures with tiny resampling differences
(the committed ones were made with other tools; no more than a pixel in
place), so keep the committed files unless a drawing really changed.

## Who may talk to whom

Since 2.0 (version 2.0.0, a hard cut: it does not talk to version 1):

- **The key** (`CircleKey` in `protocol/lib/circle.dart`): 32 random
  bytes, one per person's devices (the "circle"), kept in the settings
  under `key` as base64url without padding. **Set up my first device**
  and **Reset encryption** make one (`Random.secure()`);
  **Join my devices** (on the first start and in the settings; the
  first start's was called **Join my devices** up to 2.1.0) receives one from a
  device that has it (see "Adding a device"). It never travels otherwise,
  and it is never shown, logged or put in test output.
- **What is made from it**, each with HKDF-SHA256 (`hkdfSha256`, empty
  salt) and its own `info`:
  - the **tag**, `file syncer tag`, 8 bytes in hex: what a device
    announces (TXT `circle`) and answers to `GET /who`. A device lists
    only the devices of its own tag, and only once they have proved the
    key (see "Finding each other"). The tag is public: it tells which
    devices belong together, and nothing more.
  - the **bearer**, `file syncer bearer`, 32 bytes in hex. Every request
    of a send carries it as `Authorization: Bearer …`, and the receiver
    compares it with its own in constant time (`sameBytes`), asking for
    the current one at every request, so a new key applies at once. The
    requests without it are `GET /who` and the two of adding: who makes
    them has no key yet, or cannot know yet whether the other has the
    same.
  - the **certificate**, `file syncer certificate`, 40 bytes reduced to a
    P-256 private scalar (mod n−1, plus 1). `CircleIdentity.of` makes a
    self-signed certificate of it (CN `File Syncer`, valid from
    2020-01-01 to 2049-12-31), the same on every device of the circle.
    Every device's receiver serves it (`serverContext`: TLS 1.2 or newer,
    no trusted roots).
- **Every connection is TLS.** A device's client (`_tlsClient` in
  `peer_client.dart`, `circleClient`) trusts no root and takes only the
  certificate whose public key is the circle's (`holdsCircleKey`: the
  SubjectPublicKeyInfo compared in constant time, with a declared length
  that must fit the input exactly), and checks the leaf once more after
  the handshake. A proxy the system names is never used. So a connection
  reaches only a device that holds the key, and the bearer travels only
  inside it. The new device's side of adding uses a client that takes any
  certificate (`anyCertificateClient`), and sends nothing secret through
  it.
- **The token** (`kToken` in `protocol/lib/token.dart`, made once by
  `tool/make_token.sh`, compiled into every app of one build, the same in
  every published app) no longer decides who may talk. It is left with
  two uses: whether this is the published app, which alone looks for
  updates (`isPublishedBuild`), and the hint for the user's devices that
  still have version 1: `oldTag` is `codeTag(token, code)` of the code
  version 1 used, when that code was chosen (`Settings.codeChosen`). A
  version 1 device that announces it (TXT `code`) is listed as
  "update File Syncer there", cannot be ticked, and is never sent to.

A device that has no key (the first start, or settings from version 1)
neither listens nor announces, and shows only the first start: **This
is my first device** and **Join my devices**. The first start comes
back because there is no key, not because `codeChosen` is false
(builder's call; the spec had the second). `codeChosen` and `code` stay in
the settings for the hint alone.

What this protects against, and what not, is in `docs/decisions.md` under
"Security".

## Finding each other

- Service type `_screensync._tcp`, port 8765.
- The instance name is the device's id: 16 lowercase hex characters, made
  once and kept in the settings. Anything announcing another kind of name is
  ignored (`isDeviceId`).
- TXT attributes (`announcement` in `announcer.dart`): `name` (the
  device's name, percent-encoded, see `encodeName`), `v` (`2`), `circle`
  (the tag), `join` (`1`) only while **Add another device** is open on
  it, and, since the version after 2.1.2, `folders` (`1`,
  `kFoldersKey`): the device saves a file in the folder it comes with.
  Beside it, since the same version, `type` (`kTypeKey`): what the
  device is, `phone`, `tablet` or `pc` (`DeviceType` in the protocol;
  `Settings.deviceType`, chosen in **Settings → Devices → Device type**,
  announced again at once by `AppController.setDeviceType`). The answer
  to `GET /who` carries it as the string `"type"`. Only a device with
  its key says either. Absent, or another word, is `DeviceType.unknown`:
  the neutral picture. It decides nothing but the picture
  (`device_art.dart`).
  The answer to `GET /who` says the same as `"folders": true`. A device
  from before reads the keys it knows and passes this one by. A device
  that says nothing of it is "not known": 2.1.2 keeps folders without
  saying so, older ones do not keep them. `FoundDevice.folders` carries
  it; the sending side remembers, while the app runs, which devices
  said so (`SendController._keepsFolders`), and the review of a folder
  names the chosen devices that did not (`SendView.mayLoseFolders`).
  Version 1 announced `name` and `code` (its tag of the code) and no `v`.
- The Mac announces through a child process: `dns-sd -R …`. The phone
  announces through the `bonsoir` package, whose Android part is our own
  copy (`app/third_party/bonsoir_android`, `dependency_overrides` in
  `app/pubspec.yaml`): announcing holds no Wi-Fi multicast lock
  (`app/third_party/README.md`). Both browse through `bonsoir`; a Windows computer
  announces through it and does not browse at all: it only asks
  (`Search.onSystem`, since 2026-12-18).
- From an announcement, `foundFrom` drops this device itself, devices with
  another tag or without `v=2` (but for the version 1 hint: `code` equal
  to `oldTag` passes as outdated), and addresses that cannot be connected
  to (loopback, link-local IPv6), and prefers IPv4. `joiningFrom` is the
  new device's: every device with `v=2` and `join=1`, whatever its
  circle.
- **A second way, since 2026-12-07, beside the announcements: asking.**
  Announcements travel as multicast, and some routers do not carry that
  between their cable side and their Wi-Fi side, while ordinary
  connections pass. So a device also asks every address of its home
  network directly: `GET /who` on port 8765, over TLS, with no bearer. A
  device answers `200` with `{"v": "2", "circle": "<tag>", "who": {"id":
  …, "name": …}}`, and `"join": true` while **Add another device** is open:
  what it announces and nothing more. The question goes through the
  client that checks the certificate (`circleClient`), so only a device
  that holds the key gets as far as answering; who asked keeps the
  devices of its tag at version 2 (`askWho`, `askWhoTelling`). The new
  device asks with the client that takes any certificate and keeps the
  devices that are adding (`askJoining`). A version 1 device has no TLS
  and is not found this way.
  - **Which addresses** (`whereToAsk`): for each of the device's own IPv4
    addresses in a home range (`10.…`, `172.16.…` to `172.31.…`,
    `192.168.…`), the other 253 of its block of 256, for at most four
    blocks. Only network interfaces that may be the home network count
    (`homeNetwork`): by name on a phone, a tablet and a Mac (`wlan0`,
    `en0`, `eth0` and the like, so never the mobile network or a
    tunnel); on Windows, whose names are words in the user's language,
    all but those of virtual machines and tunnels.
  - **How fast:** so many addresses at the same time as the system lets
    a program hold connections (64 on Apple's systems, 128 on Android,
    256 on Windows), each with half a second to take the connection.
    One that has taken it is somebody: it has the rest of the question's
    two seconds (`kQuestionTime`) for the TLS handshake, the
    certificate's check and the answer. (From 2.0 to 2.5.0 the half
    second covered the handshake as well: `docs/decisions.md`, "A device
    that is there and slow is not offline".) One block took 2.0 seconds
    on a Mac, with version 1.
  - **When:** for the list (`DirectSearch.all`) at once, every time. For
    a send (`forSend`) only when the announcements have not brought the
    device up after 0.7 seconds, and not when the last asking began less
    than 30 seconds ago: a send that waits tries every few seconds.
  - **The two as one** (`both` in `finder.dart`, `Search` in
    `direct_search.dart`): a device found by either is one entry. One
    that answered when asked keeps that address, whatever is announced
    for it afterwards: an announcement may name an address that cannot
    be reached, the one that answered can.
  - **An announced device proves itself first** (2.0, since 2026-12-12):
    the tag is public, so anyone can announce it. `Search` passes an
    announced device on only once it has answered `GET /who` at the
    address it announces, through the client that checks the
    certificate (`DirectSearch.askChecked`, with a `circleClient` that
    gives it the whole two seconds, as it says that it is there), with
    the id it announces, and passes it on under
    the name it gave there, not the announced one. A device that has
    proved itself is kept as such, with that name, for its id and
    address while the key stays, so that is one question per announced
    device and address, per key; the proofs go when the key changes, and
    one goes when a send cannot reach the device at that address
    (`SendRunner.unreached`, `Search.unreached`). A device announced
    under another name than the one it gave, as after a rename, is
    asked again, and the name it gives then is kept. While it does not
    answer, its proof and name stand; they go when someone else answers
    there: a certificate without the key or no TLS (`askWhoTelling`
    throws the `HandshakeException` for both, where `askWho` says only
    that no device of the circle is there), or a device of the circle
    with another id. A name that the announcement had to cut
    (`encodeName`) counts as the one it gave. One that failed is
    asked again by the next search. What the direct search finds counts
    as proved. A send (`find`) checks only what is announced for its own
    device, and takes the first address that proves itself. A version 1
    device is passed on as outdated without a question. `joining()` is
    unchanged.
  - **At most 16 checks at a time** (`Search.checksAtOnce`), in all
    searches together, the list's and the sends': each holds a
    connection for up to 2 s. The rest wait: first the devices the user
    has chosen (`saved`, the ids of `settings.targets`) and the device a
    send looks for, then the others in the order they were announced. A
    device that has proved itself (under the name announced, or that
    name as an announcement cuts it), and a version 1 device, take no
    place.
    The checks that a search still waited for when it ended are not
    asked.
- A search lasts 3 seconds. Nothing is chosen by it: only the user
  ticks a device (until 2026-12-14 a device that was found alone, before
  the first choice, was ticked by itself). Each device of the circle
  that it finds is written down as seen at this moment
  (`AppController.sawDevice`, "Known devices" below).
- Several devices can be chosen: the **Send to** list on home
  (`RecipientList`) has a tick box in each row and **Select all**. Its
  rows are `SendController.recipients`: what the search found, each
  chosen device it did not find (which says so), each known device of
  the circle it did not find (offline, with `lastSeen`) and each one
  touched since the last search ended. Those that are online come
  first, then the others; each part in the order its rows were first
  listed in.
  A tick applies at once (`toggle`, `selectAll`) and is saved in the
  order of the rows; there is no **Done**. **Select all** ticks every
  row but a device that still has version 1 and is not ticked. It is
  offered when there are two such rows and one of them is not ticked
  (on a phone it stays, greyed out, once all are), and only then does
  the room a small window keeps for the list count it.
- A device is known by its id, which each install of the app makes for
  itself (`newDeviceId`) and keeps in its settings: an app installed
  afresh has a new one, and the old one is never found again. So each
  search also looks at every chosen device it did not find: when
  exactly one found device has the same name, that is taken to be it
  under its new id, and stands in its place among the chosen, or the
  old one is dropped when the found one is chosen already. Not when two
  found devices share the name, nor beside a device that is found under
  its own id (`_doSearch`).
- Each chosen device is saved with the address where it last answered. A
  send first looks for the announcement and, failing that, tries the last
  address. An answer always says who is answering, so a stranger at an old
  address is noticed.
- The saved address is brought up to date without a word: by a search
  when the app starts, when this device's key changes, and each time it
  comes to the front
  (`SendController.cameToFront`, told by `HomeScreen` on a phone and by
  `OnFront` around the window on a computer, when Flutter says
  `resumed`), by the search of the **Send to** box, and by every send
  that reaches the device. A device that sleeps is reached only at that
  address, so it has to be the one the device has now.
- The list of devices is what the last search found, nothing more: a
  device's name, type, folders flag and whether it is there change on
  the screen only with a search. So while a phone's app is on the
  screen it searches again every 60 seconds, without showing "Searching"
  (`SendController.onScreen` and `searchEvery`; told from the lifecycle
  by `HomeScreen`, `onScreenIn` in `widgets.dart`: `resumed` and
  `inactive` are on the screen, `hidden` and `paused` are not). Not
  while a send is under way or waits, and not before the device has its
  key. A computer's window does not repeat: it searches when it comes
  to the front (`OnFront`) and on **Search again** (since 2026-12-22).
- **Between two searches a device can be taken out of the found**
  (`SendController._unreachable`; the decision is in
  `docs/decisions.md`, "A device that cannot be reached is shown
  offline at once"). That happens when a try of a send ends with no
  connection (`SendEnd.notFound`, once each time the device falls
  silent), and when the device does not answer one direct question:
  `Search.isThere(id, address)` asks `GET /who` at the address the
  device was found at, through a client of its own with 2 seconds for
  the connection (`DirectSearch.askOnce`), and hands back the device as
  it answered, or `null` (then the device's proof at that address is
  dropped too). The question is asked after a send broke in the middle
  of a file, after a check for duplicates got no answer
  (`DuplicateCheck.onUnreachable`, `_askWhetherThere`), and for every
  ticked device that is listed as online when the user chooses what to
  send (`checkChosen`: called by `chooseFilesToSend`,
  `chooseMediaToSend` and `chooseFolderToSend` in `widgets.dart`, by
  the card **Text** of `HomeScreen` and of the window, by `share` and
  by `reviewHeld`; all at once, nothing waits for it, never for a
  device that has a send in the queue). A device taken out is kept in
  `_lost` as it was found; its row is offline, with `lastSeen` and its
  tick as they were, and a search starts at once in silence (when one
  is under way, one more follows it, and what the one under way heard
  of that device is not taken). It is back among the found when a
  search finds it, when a send reaches it (`_reached`), when it answers
  the question, and when `AppController.sawDevice` writes a new moment
  for it (its files arrived here). The answer to `checkChosen` also
  replaces the device among the found, so its name and type are those
  it has now.
- **The big panel of a transfer under way is laid out by its widest
  numbers** (`docs/decisions.md`, "The numbers of a transfer's panel
  stand still"). `deviceHero` and `arrivalHero` give their `HeroView` a
  `HeroSteady` (`HeroSteady.of`: the meter with the largest numbers in
  three sets of units, the line of the files when all are through, the
  shapes of the time left). `TransferHero` widens their digits
  (`widestDigits`), and `steadyLines` (`design.dart`) says where the
  lines end: one line where every sample fits, else each part cut where
  a sample must be, with the lines of a part that is not there yet kept
  empty. Each line is a `Text` of its own (`hero-info-0`, …) that never
  wraps; a screen reader hears the whole as one. `_steadyUnder` does the
  line under the bar. A panel without `steady` (waiting, over, a text)
  is laid out as before.
- **A device that speaks to this one is online** (`docs/decisions.md`,
  "A device that talks to us is online"). The receiver calls
  `onHeard(from, address)` (a parameter of `Receiver.start`; without it
  nothing is told) for a request to send that is meant for this device,
  for each upload of the open request, and for a `POST /join/finish`
  that handed the key over (the device that began that session). The
  address is the connection's (`HttpRequest.connectionInfo`), as plain
  IPv4 when the listener for both kinds hands it over inside an IPv6 one
  (`plainAddress`); it is never logged. `AppController._heard` passes on
  only a sender with a device id, as `https://address:8765`
  (`askBackAt`: the fixed port; `null` for an IPv6 link-local address),
  to `onHeard`, which `SendController` sets to `heardFrom`, and writes
  "last seen" at most every 5 seconds. `heardFrom` takes the device out
  of `_lost`, lists it among the found at that address (what was known
  of its type and folders stays), saves the address with its tick when
  it is ticked, and asks it once who it is (`isThere`); the answer
  replaces it among the found, no answer changes nothing. When nothing
  about it changed (the next file), it does nothing. `_doSearch` keeps a
  device it did not find when it spoke while that search looked
  (`_heardInSearch`) or is talking now (`AppController.receivingFrom`:
  the device whose request the user is asked about, or whose files
  arrive). All of it runs inside the request's handling without waiting
  for anything; what throws there is caught by the receiver.
- A send that waits takes the address its device is saved at, at every
  try (`_whereNow`), as long as that device is still one of the chosen:
  a search or a new choice made meanwhile lets it go.

### A device that is not set up

A device without a key listens on the port all the same
(`AppController._listenBare`, `Receiver.start(setUp: false)`). It
announces `setup=0` in place of `circle`, and answers `GET /who` with
`{"v": "2", "setup": false, "who": {…}}` behind a certificate made from
a key nobody keeps. Every other request is a 404. Only **Check
connection** reads this (`census.dart`); the searches for sending pass
it by.

## Adding a device

Two devices take part (since 2.0): the **host**, a device with the key
and **Add another device** open, and the **new device**, which has no key yet
(**Join my devices** on the first start) or another one (the same
button in its settings). They run SPAKE2 (RFC 9382, on P-256: `spake2.dart`,
`join.dart`) with the six digits as the password. The key goes over only
after both have proved that they know the digits; listening gives no way
to the digits or the key.

**The host** (`JoinHost` in `protocol/lib/join.dart`; in the app
`AppController.openAdding`, `closeAdding` and `adding`):

- **Add another device** draws six new digits each time it opens (`newCode`,
  `Random.secure()`). They are shown, never logged, and open nothing once
  it has closed.
- While it is open the device announces `join=1`, answers `"join": true`
  to `GET /who`, and is kept awake: always while the app is on the
  screen, and off it only while a phone receives in the background
  (`_tellAwake`).
- **It closes** after five minutes (`kJoinOpenFor`, by the wall clock:
  `DateTime.now`, read by each request and by `tick()` every second),
  once the key is handed over, at the third counted failure
  (`kJoinTries`), with **Cancel**, or when this device's key changes.
- **What counts:** every handshake that does not end with the key handed
  over, once: a wrong proof, a share that cannot be used, a finish for
  a session that is not the running one, and a handshake not finished
  within 20 s (`kJoinStepTimeout`), so a dropped one too. One handshake
  runs at a time; a start meanwhile is refused as busy, and that is not
  counted. The count lives in memory only: a restart closes **Add a
  device**, and opening it again gives new digits and three new tries.

**The two requests.** Both are answered before the bearer, as the new
device has none; their bodies are JSON of at most 4 KB, and every answer
also carries `who`.

1. `POST /join/start` with `{"from": {"id": …, "name": …}, "share":
   "<65 bytes>"}`: the new device and its share. The answer is
   `{"session": …, "share": "<65 bytes>"}`, the host's share.
2. `POST /join/finish` with `{"session": …, "confirm": "<32 bytes>"}`:
   the new device proves first. Only when that proof is right does the
   host answer `{"confirm": "<32 bytes>", "nonce": "<12 bytes>",
   "sealed": "<48 bytes>"}`: its own proof, and the key sealed with
   AES-128-GCM under the handshake's Ke, with a random nonce and the
   additional data `file syncer key`. The new device checks the proof
   before it opens the seal.

Bytes travel as base64. Refusals: `404` when **Add another device** is not
open, `410` closed, `409` busy (another handshake runs), `403` no match,
`400` a body that is none of these. The receiver counts them on its
lines ("refused while adding a device"); the digits and the proofs never
appear there. The password is `w = HKDF-SHA256(digits, info "file syncer
join password", 40 bytes) mod n` (`joinPassword`): not a memory-hard
hash, on purpose (`docs/decisions.md`, "Security").

**The new device** (`Joiner` in `app/lib/src/joiner.dart`):

- It looks for 5 s for devices that are adding, by their announcement
  (`joiningFrom`) and by asking (`askJoining`, through the client that
  takes any certificate). A candidate is an id at an address, so a host
  with two addresses is two candidates.
- It runs the handshake with at most three candidates per typing
  (`kJoinHostsToTry`), one after another. A busy host is asked again
  every second for up to 20 s; that costs no try. One typing runs at a
  time.
- It counts its own proofs of each six digits for five minutes, and after
  three it answers `newDigits` ("These digits were tried too often…")
  without trying: the host has closed by then.
- It gives up after 60 s (`kJoinGiveUpAfter`). **Cancel** stops it and
  keeps no key.
- How it ended (`JoinResult`): `added`, `noMatch` (a `403`: "The code
  didn't match…"), `nobodyAdding` (no candidate, or only closed ones),
  `failed`, `newDigits`, `cancelled`.

Both then say "Added: <the new device's name>"; the host knows the name
from `from`.

**A new key on a device** (`_useKey` in `controller.dart`: the first
start, a key taken by joining, **Reset encryption**): **Add another device** closes
first, the key is saved (`settings.json`, written whole and atomically),
the receiver listens again with the new certificate and bearer, the
announcement takes the new tag, every connection of the old key is
closed (`keyChanges` in `peer_client.dart`), a send whose try was under
way stops ("Stopped: this device has a new key."), what waits is tried
again under the new key, and a search starts at once. A key that cannot
be saved is not used: the device goes back to the one in the file.

## A send, on the wire

All requests are HTTPS to port 8765 (TLS 1.2 or newer, the circle's
certificate, checked as "Who may talk to whom" says) with the bearer
described there. Each file's upload is a connection and a TLS handshake
of its own. (The question "who is there?" is not part of a send:
"Finding each other". Neither are the two requests of adding: "Adding a
device".)

1. **Ask.** `POST /offer` with JSON
   `{"count": 3, "bytes": 4200000, "kind": "files", "from": {"id": …, "name": …}, "to": "<receiver's id>", "files": [{"name": "a.jpg", "bytes": 1200000}, …]}`.
   `kind` is `files` or `text`; any other kind is answered `400`.
   `files` (since 2026-12-03, for files only) lists them in the order of
   their places, from 0. The receiver uses the list only when it has
   exactly `count` entries with usable names whose sizes add up to
   `bytes`; otherwise it goes on as if there were none. An entry of a
   file that was sent with a folder also has `"folder": "Trip/Day 1"`
   (since the version after 2.1.2; `kOfferFolderKey`): the same words as
   the upload's `x-folder`, not URL-encoded. The question shows the
   folders from it; nothing is saved by it (the upload's header decides
   where a file goes). A receiver from before reads `name` and `bytes`
   and passes any other key by, so it shows plain names as ever; a
   receiver of today shows plain names for a sender from before. A
   folder that could not be a folder on the receiver (`safeFolderPath`,
   at most `kMaxFolderDepth` parts) is dropped from the list, and its
   file stays in it. When the folders make the request longer than
   `kMaxOfferBytes`, the sender lists names and sizes alone. The body may be
   at most 256 KB (`kMaxOfferBytes`); the sender leaves the list out
   when the body would be bigger.
2. **Answer.** `200` with JSON `{"state": …, "id": …, "who": {"id": …, "name": …}, "atOnce": 3}`.
   `atOnce` (since 2026-12-03) is how many uploads of this request the
   receiver takes at the same time; a sender never runs more than
   `kUploadsAtOnce` (3).

   | `state` | Meaning |
   |---|---|
   | `accepted` | Send the files, naming this request's `id`. |
   | `asking` | The user is being asked. Check again. |
   | `declined` | The user said no. |
   | `busy` | Another sender's request is open. |
   | `unavailable` | The receiving folder cannot be written to. |
   | `other` | The request names another device than the one that got it. |
   | `gone` | The request is over, or was never known. |

3. **Wait.** While `asking`, the sender calls `GET /offer/<id>` every second
   for up to 60 seconds.
4. **Upload.** `PUT /upload/<file name>` with the headers `x-offer: <id>`,
   `x-taken-at: <modified time in ms>` and, since 2026-12-03, `x-file:
   <the file's place in the list>`, and `Content-Length`. The answer
   `200 saved` comes only once the file is in place. An upload outside an
   accepted request gets `409 no offer`. Up to `atOnce` uploads of one
   request run at the same time, each on its own connection; a file
   over 200 MB goes alone (the sender's choice, 2.1.2). Since 2.1.2 a
   file of a folder that was sent as a folder also carries `x-folder:
   <the folder it lies in, from the sent folder's name down, as one URL
   component>`: the receiver saves it there, under a top folder name
   that nothing has yet (or, for a request with a plan, in the folder
   of that name that is there: "The check for duplicates"); a receiver
   that does not know the header saves the file beside the others.
   Since the version after 2.1.2 the answer `200 saved` has the header
   `x-saved-as: <the name it was saved under, with its folder, as one
   URL component>`; a sender from before passes it by. An upload whose connection broke off is
   sent again from its start while `GET /offer/<id>` says `accepted`
   (asked every second for up to 40 seconds, three times a file); the
   receiver keeps the request open for 30 seconds after such a break.
5. **Finish.** `POST /offer/<id>/done`.

**Devices from before the list (version 1.0.0) on either side** (between
versions 1.x only: version 2.0 reaches no device of version 1 at all):

- An old receiver ignores `files` and `x-file`, and its answer has no
  `atOnce`: the sender then sends one file at a time, as before. It
  refuses a request over 4096 bytes with `400`; the sender then asks
  once more without the list (to a busy old receiver that is two
  requests at every try).
- An old sender lists nothing and names no places: the receiver gives
  each upload the next free row, and its popup shows a file from the
  moment it starts.
- This was tried on 2026-12-03 with the new sender against the receiver
  code of the tag `v1.0.0`: a short list, a list over 4096 bytes, a text.

A **text** is a request of kind `text` followed by one upload named like a
`.txt` file. The receiver keeps it in memory (at most 1 MB, else `413`),
shows it, and writes nothing.

Other answers: `404` for an unknown path (checked before the bearer), `401`
for a missing, wrong or doubled `Authorization` header, `400` for a
malformed path, name, body or size. The receiver asks no certificate of
the client, so anyone can make the TLS connection; without the key there
is no bearer, and every request of a send gets `401`.

An upload that stalls (no bytes for 10 seconds) or is stopped on the
receiving device **gets no answer: its connection is closed**, and the
half file is deleted. The receiver's code prepares a `408` or `409` for
it, but ending the reading of a request makes Dart's server drop the
connection first. The sender therefore reads a broken upload as "lost",
and asks how the request stands to learn more (below).

### The check for duplicates

Since the version after 2.1.2; `protocol/lib/check.dart` has every name
and limit, `receiver/lib/src/presence.dart` the looking and the reading,
`app/lib/src/duplicate_check.dart` the sender's side. All of it is
added: a device from before answers these paths with `404`, never says
that it can check, and is sent to exactly as before.

- **A device says that it can check**: `check=1` in its announcement,
  `"check": true` in its answer to "who is there?" (`kChecksKey`), read
  and remembered like `folders` (`FoundDevice.checks`,
  `KnownDevice.checks`).
- **Which files are there?** `POST /check` with
  `{"check": "<16 hex, the sender's id for this check>", "items": [{"i": 0, "name": "Coast.mov", "bytes": 600, "folder": "Trip"}, …]}`,
  at most 500 items and 256 KB a request (`kMaxCheckItems`,
  `kMaxCheckBytes`); a longer list goes in several requests. The answer:
  `{"place": "<token of the receiving folder>", "items": [{"i": 0, "is": "same", "copy": "Coast (2).mov"}, …], "who": …}`.
  `is` is `absent`, `size` (a file of that name with another size),
  `same` (that name and that size: the contents decide) or `unknown`
  with `why`: `access`, `path`, `conflict`, `unstable`. `copy` is the
  name a copy would get now, as an example. Nothing is read for this
  and nobody is asked.
- **Are they the same?** `POST /check/same` with the same shape, each
  item also with `"sha256": "<64 hex>"`, the sender's digest; at most
  100 items. The answer's `is`: `match`, `differs`, `absent`, `wait`
  (still being read: ask again with the same request) or `unknown`
  (`why` as above, or `busy`). The request holds its answer for up to
  3 s (`checkHold`).
- **The check is over.** `POST /check/<id>/done`: what the device still
  reads for that check is given up.
- **The plan.** A request to send that was checked carries
  `"plan": {"place": "<the token>", "skipped": 5, "skippedBytes": 1200, "copies": 2, "copyBytes": 700}`,
  and each file of `files` that is a copy the user asked for has
  `"copy": true`. `count`, `bytes` and `files` are what is uploaded, as
  ever. A plan whose `place` is not the token of the receiving folder
  now is answered `{"state": "stale"}`: nothing is done.
- **Where a path is looked for.** Inside the receiving folder, where an
  upload with that name and folder would be saved: the name through
  `safeFileName`, each part of the folder through `safeFolderPath`
  (at most `kMaxFolderDepth`), on Windows both through
  `windowsFileName`. A link anywhere on the way is `path`; a folder in
  the file's place or a file in a folder's place is `conflict`; a name
  ending in `.screensync.part` is `path`, and a half file never counts
  as the file. Whether capitals matter is the disk's answer.
- **Reading.** `HashJobs`: at most 2 files at once, at most 16 reading
  or waiting, one given up after 15 s without a question or when its
  check ended; digests kept by path, size and time of change (20 000 at
  most). `sha256OfFile` (`protocol/lib/digest.dart`) reads in pieces
  and throws when the file's size or time changed meanwhile
  (`unstable`).
- **The sender** (`checkDevice`): pages of the first step, then for the
  candidates its own digest (`SourceDigests`: one reading for each file
  as it is, for all devices) and the comparison in batches of up to 100
  files or 64 MB, asking again every 300 ms for what waits. No answer
  three times running, or "busy" for a minute, leaves the rest
  unverified. In a review, a device that did not answer, or stopped
  answering in the middle (a finding with `CheckFailure.network`), is
  `DeviceCheckState.offline` as a whole, with no findings, and
  `onUnreachable` is told; at the start of a send what could not be
  checked is simply sent. `DuplicateCheck` holds one list's check for all its
  devices, and `SendController` owns it for the list that is reviewed:
  a new one for every change of the list, the old one cancelled (its
  answers are dropped, and the device is told `done`).
- **Send** is `SendController.confirmChecked`: each device's send keeps
  what was found for it (`_Row.act`: send, copy, skip; `_Send.place`).
  A try hands the runner only the files that go, with a `SendPlan`; a
  device that was not there at the review has `checkAtStart`, and the
  runner calls the check (`checkFirst`) at the first address that
  answers, before it asks to send. A file that is skipped has the stage
  `FileStage.skipped`, which counts as there. On the page of the send
  such files are a group of their own (`fileGroupsOf`, `skipped`), and
  a device's numbers are of what travels (`DeviceView.plannedCount`,
  `.bytes`); `DeviceView.checking` says that the device is asked at the
  start of its send.
- **In the log**: how many files were asked about and how many are to
  be compared. Never a name, a folder or a digest.

### Asking for the rest

Since the version after 2.7.0; `protocol/lib/rest.dart`. All of it is
added.

- A request to send files (not a text, not a batch of a rule) carries
  `"rest": true` (`kRestKey`): its sender can be asked. A device from
  before passes the key by; a sender from before does not say it, and is
  never asked.
- **`POST /offer/<id>/rest`** with `{"from": {…}, "to": "<id>"}` goes from
  the device that received to the one that sent, with the id the request
  had. It needs the bearer, as every request of a send. The answer's
  `state`: `accepted` (it sends what is missing, as a new request),
  `busy` (that send still runs, also to other devices), `gone` (it is not
  known any more, or no file of it can be read), `other`.
- **The receiving side:** `Offer.rest`, `Arrival.canGetRest`, the button
  in `arrival_page.dart`, `AppController.getRest`,
  `SendController.askRest` (finds the device), `PeerClient.rest`.
- **The sending side:** the receiver's `onRest`, `AppController.onRest`,
  `SendController.sendRest`: it looks among the last five sends that
  ended incomplete (`_incomplete`) for one to that device with that id
  (`_Send.requests`), and puts it into the queue as **Resend** does.

### Stopping a transfer

Nothing travels for it that did not travel before, so a device with an
older build still understands a newer one.

- **Stopped on the sending device.** The upload's connection is cut in
  the middle, then `POST /offer/<id>/done`. The receiver drops the half
  file, as it does for any upload that breaks off, and keeps the files
  that arrived whole. While the other device is still asking its user,
  `done` alone takes the request back and the question there closes.
- **Stopped on the receiving device** (`Receiver.cancel()`). The request
  goes to `declined`, the connection of the upload that is arriving is
  closed at once, and the half file is deleted. A file that is past
  stopping (all of it has arrived and it is being put in place) is kept,
  and the app is told that the request is over only when that file has
  ended. The request stays `declined` for the usual 5 seconds so that the
  sender can hear it. The sender, whose upload broke off, asks
  `GET /offer/<id>` once: `declined` means "stopped there", anything else
  is a lost connection. A sender with an older build does not ask and
  says that the connection was lost.
- **An upload that belongs to no accepted request** (the request was
  stopped, is over, or never was) is answered `409 no offer` when it is
  small (up to 64 KB). A bigger one is not read at all: its connection is
  closed. Dart's server reads a request to its end before it answers one
  that nobody listened to, and the sender would push a whole film only
  to hear "no".
- **The sender after a file that did not go through** asks
  `GET /offer/<id>` once. `declined`: stopped there, the send ends.
  `gone`: the request is over there and no later file would be taken, so
  the send ends as a lost connection. Otherwise a file that was refused
  counts as failed and the next one goes, and a file whose connection
  broke ends the send.

### A send that waits for its device

All of it happens on the sending device, in `SendController`; nothing
new travels, and `SendRunner` does not know about it.

- What the user sends goes into a queue: the files, the kind, the
  device chosen at that moment, and the time until which it waits. That
  time is the same for every send to one device: ten minutes after the
  newest of them was made.
- One loop tries the sends, one at a time. A try is one `SendRunner.run`.
- A try that ends "not found" or "busy" leaves its send in the queue.
  The device is then *away*: it is tried again three seconds after each
  try that failed, and those tries show nothing on the screen until the
  device answers an offer. Any other end takes the send out of the queue
  as before.
- Of each device only the oldest send is tried, so sends to one device
  arrive in the order they were made. Among devices, one that is not
  known to be away comes first; a try that shows nothing is stopped to
  make way for a new send to such a device, and its own send stays
  queued.
- When a try fails and the device's time is up, every send for it ends
  with what the try said ("wasn't found", with or without the VPN, or
  "busy"). A try that the user stopped ends its send as cancelled, also
  when it came back "not found".
- `homePanelsOf` (`home_panels.dart`) gives the waiting its own amber
  panel, with the time left as a clock; a click opens the sends that
  wait (`showWaiting`). What failed meanwhile has the panel of the
  unsent beside it. A problem of the device stands above the panels and
  hides nothing. `SendController.latest` keeps the last send that ended
  (files or a text); `showLatest` opens a files send's page again.
- The send *in front* is the one home's blue panel shows as being sent
  (`homePanelsOf`): a send on
  its first try, or any send from the moment its device answered, which
  the runner's `onStatus` tells (the step is what `onStage` said last).
  `running`, `active` (its page as `shown` would draw it), `progress`,
  `cancel()` are about it. Everything else in the queue is what
  `waiting` counts and `cancelWaiting()` ends.
- The device is kept awake from the first send that enters the queue to
  the last that leaves it.

### A send to several devices

Also only on the sending device: on the wire it is one send of today
for each device, so every published version receives it.

- **Send** (`_enqueue`) makes one send for each chosen device, each with
  its own rows of files, and ties them into a group (`_Group`). A send
  to one device is a group of one, and behaves as it always did.
- They enter the queue with **the devices the last search found first**,
  in the order of the list, then the others. The loop that tries sends
  is unchanged: it takes a device for away only after a try for it has
  failed, so a device that sleeps and stood first would hold the others
  back while it is looked for.
- A device that is off is waited for like any other send that waits;
  the others get theirs meanwhile. What one device does (declines, is
  busy, loses the connection, is not found) ends its own send only.
- The group is over when its last send is. Only then is there a last
  line (`_lastSent`), from `_Group.message`: who has it ("Sent 2 to
  Pixel 8 and iPad."), then each device that ended its own way with the
  sentence a send to one device has (with the device's name in front
  when that sentence does not name it), then those that were not found,
  with what to check (one device: the sentence a send to one device
  has; several: "iPad and PC weren't found." and one sentence of what
  to check, or about a VPN when one was on), then those it was stopped
  for. Stopped before anything went
  anywhere, it says what one stopped send says.
- While part of a group waits, `Waiting.have` names the devices that
  have it already and the waiting line begins with them: "Sent to
  Pixel 8. Waiting for iPad. Open File Syncer there." A text has no
  popup, so this line is the one place that says so. A device that is
  waited for itself is not among them, whatever another send gave it.
  `Waiting.count` counts groups: two devices of one send that are
  waited for are one send that waits.
- Where each device stands is said by its row (`DeviceView`, under "The
  popups"): the one in front with its step, the others waiting their
  turn, waited for, or over. No line counts the devices: the one that
  did ("Sending 1 of 2… To iPad, device 2 of 3.") was shown by no screen
  after the design, and was removed on 2026-12-12.
- `cancel()` and
  `stopShown()` (Stop sending on the send's page) end every send of the group
  that is not over (`_stop`). `cancelWaiting()` ends what waits, of
  every group, and leaves the send in front alone, as before.
- The file a text travels as is deleted when the group is over. A text
  is back in the box unless every device got it. The copies made only
  for sending (`_Group.copies`) are deleted when every device has
  everything; else they are kept while the result is on the page or in
  Home's panel, so that a file can be sent again from them, and deleted
  when it is closed, dismissed, replaced by a later one, or the app
  closes (`_release`, called with every change).
- **Sending again by hand** (`resendPlan`, `resend`, since 2026-12-14).
  Each send keeps, for as long as the group exists, where each of its
  files stands for its device (`_Row.stage`, by `FileView.index`): a
  file is there only when the device confirmed it. Once every send of
  the group is over, `resendPlan` lists what each device misses, for
  all, for one device, or for one file of one device; each file is
  opened once to see that it can still be read, and one that cannot is
  listed apart (`ResendPlan.lost`). `resend` does the same check, marks
  those files (`FileView.lost`), and puts the sends that have something
  to send back into the queue (`_admit`, the same way a new send
  enters) with `_Send.only`: the places of the files that go. A try
  then hands the runner only those files; the runner knows nothing of
  it, and on the wire it is a new request for those files, with their
  folders. Rows that are there stay as they are, rows that go start at
  nothing, the other missing rows are `failed`. When the try ends, the
  send's result is made from all its rows (`_merged`), so the tile, the
  page and Home's panel count what is missing now. Nothing asks the
  other device what it has: a file whose connection broke after its
  bytes went out counts as missing. All of this is in memory.
- A send keeps the devices that were chosen when it was made (for
  files, when the list of files was made), whatever is chosen
  afterwards.

### The popups

*Since 2026-12-12 what this section calls a popup is a full page (see "The design as built" above); the controllers' side below is unchanged.*

The popup of a send and the popup of an arrival are drawn from the two
controllers and keep nothing themselves (`popups.dart`).

- **Files**, **Folder** and **Media** hand what was chosen to `SendController.prepare`
  (`chooseFilesToSend`, `chooseFolderToSend`, `chooseMediaToSend` in
  `widgets.dart`, each straight to the system's chooser: nothing asks
  "files or a folder?" any more). That
  is the list (a draft): nothing is in the queue yet. `leaveOut` takes a
  file out, `sendPrepared` turns the list into a send like any other,
  `closeShown` on a list drops it and deletes the copies made for it.
- `SendController.shown` is what the popup shows, or `null`: the list;
  or one send, with its phase (under way, waiting for its device, over)
  and a `FileView` for each file. A send has the popup from **Send** on.
  `closeShown` puts it away, `stopShown` stops that send, `showCurrent`
  (a tap on the sending panel) shows the send in front or the oldest that
  waits; `showWaiting` (the waiting panel) the oldest that waits.
- For a send to several devices `shown` is the group as one
  (`_viewOfSeveral`): a `DeviceView` for each device (waiting its turn,
  waited for with the time left, looked for, asked about there, being
  sent to with how far, sent, or how it ended in a few words; where the
  one in front stands comes from the runner's `onStage`), the name of the device that is being
  sent to (`current`), and the files of that device. While no device is
  being sent to, and once it is over with something missing, the files
  are a plain list: which file missed which device is not kept apart,
  the device's row says "2 of 3 sent" with the reason. The phase is
  under way while one of its sends is in front, waiting while all that
  are left wait, over when all are. Since the pages of "Tide" each
  device also has its own files (`DeviceView.files`, each `FileView`
  with its `index` in the batch and its stage for that device), so the
  page says which file missed which device; `SendDetail` draws the
  devices as tiles above the files.
- The popup comes back by itself in one case: a send that waited for a
  device that did not answer, or was busy, has reached it (`waited` on
  the send, set for every send of a device whose try ended that way).
  It takes the place of a popup that only says "all went well"; behind
  a list or the popup of a send that did not go it waits its turn
  (`_wanting`, in order) until that one is closed.
- A send's page stays until `closeShown` (**Done**, **Hide**, Back),
  also when all went well: nothing closes by itself (until "Tide" a
  send that went well closed after 2 s). The same for an arrival
  (`closeArrival`). A send to several devices went well when every
  device got everything. A text has the same page (`SendView.text`).
- `AppController.arrival` is the same for the receiving side: made when
  the first file of the request that was last decided about starts to
  arrive, or at **Save** when the user was asked first, with the rows
  from the request's list, or a row for each file as it starts.
  `closeArrival` puts it away while the files go on, `showArrival` (a
  tap on the receiving panel) brings it back, **Stop** is
  `cancelReceiving`. All saved: it goes after `closeAfter`. A new
  arrival takes the place of one that stayed.
- `PopupHost` (around the home of the phone app and around the window)
  listens to both controllers and pushes or removes one route for each.
  The routes cannot be dismissed by a tap beside them. Android's Back
  and the swipe from the edge of an iPhone take a page away where
  leaving takes it away, and `closeShown` or `closeArrival` is called a
  frame later (`LeaveScope`); where it does not (two directions on the
  page, a step inside the review) the page stays and only the call is
  made. Buttons that have just appeared, and Back, act only after
  `kPopupSettle` (0.6 s). The question inside
  the app (`InApp.ask`) stays after **Save** until the page of the
  arrival has come in over it, and is then taken away unseen
  (`InApp.answer`): home never shows between the two. When no page comes
  over it by the next frame, it goes at once.
- A tap on a panel of home opens that panel's own page (`onOpen` in
  `homePanelsOf`): the files being sent (`showCurrent`); the sends that
  wait (`showWaiting`); the files arriving (`showArrival`); the send
  with something unsent (`showUndelivered`) or the last arrival
  (`showLastArrival`). A text has no page: its unsent panel opens the
  box with the draft, and a text that waits is asked about ("stop
  waiting?").
- An arrival that is cut off by `suspend` (the app left the screen on a
  phone that does not receive in the background) is ended there, with
  the files that were saved; its popup stays.
- The asking is not part of this: `Shell.ask` works as before. The
  `Incoming` it is handed carries the request's files, and `InApp.ask`
  lists them.

### How far a transfer is

Each device counts for itself; no numbers travel.

- The sender counts the bytes the network has taken from it, after every
  piece of a file (64 KB). The total is the sum of the files' sizes, the
  same number the request carries as `bytes`.
- The receiver counts the bytes that have arrived and tells the app with
  an `Arriving` event: at a file's start and then at most four times a
  second. Its total is the `bytes` of the request.
- For the popups each file is counted too: the sender's runner says how
  each file stands (`onFile`: waiting, going with its bytes, done,
  failed); the receiver sends `FileArriving` (the file's row, name, size
  and bytes so far), `FileSaved` and `FileDropped`. The same rule as for
  the whole: the sender counts what the network took, the receiver what
  arrived, so the sender's bar of a small file on a slow link is ahead.
- The speed is what moved in the last five seconds, and is not named
  before two seconds have passed. After a pause of more than two seconds
  the reckoning starts again, so the pause does not count as slowness.
  The time left is the rest at that speed. The screen is redrawn at most
  about five times a second.
- On the sender, a file that could not be sent leaves the total: the bar
  reaches its end with the files that went.
- A text shows no bar: it is through before anyone could look.

### Time limits

| Who | Limit |
|---|---|
| Sender: connecting, the TLS handshake included | 3 s, then a handshake still running is reset |
| Sender: looking for the device | 5 s |
| Sender: no bytes moving during an upload | 10 s |
| Sender: waiting for the user's answer | 60 s, checking every 1 s |
| Sender: a device that does not answer or is busy | 10 min for each send, a try 3 s after the last one ended |
| Receiver: a connection's TLS handshake | 10 s, then it is given up and reset |
| Receiver: a connection that asks nothing | closed after 20 to 40 s |
| Receiver: the body of `POST /offer` or of an adding route, from its start | 10 s |
| Receiver: the body of a refused upload of the user's own device | as an upload: no more than 10 s between two pieces |
| Receiver: an answer, from when it is given | 10 s |
| Receiver: an asked or declined request nobody checks on | 5 s |
| Receiver: a comparison of contents holds its answer | 3 s, then "wait" for what is still read |
| Receiver: a file read for a check nobody asks about | 15 s, then given up |
| Sender: one question of the check | 10 s |
| Receiver: an accepted request with no traffic | 10 s |
| Either side: a closed connection whose last bytes the other side does not read | 5 s, then it is ended, its TLS and its socket, and reset |
| Device list: one search | 3 s |
| Device list: asking one address who is there | 2 s, then its connection is closed |

A receiver holds one open request at a time. A second sender gets `busy`.
It keeps at most 64 connections open, handshakes included, and closes
one more as it comes. A connection keeps its place until its socket is
really closed: Dart closes a TLS socket only once the other side has read
what is still to be sent, so a closed connection has 5 s for that, and
then it is ended anyway: its TLS socket, through an error raised on the
plain socket under it (Dart frees what its TLS keeps for a socket only
at that socket's own end, which a socket with unread input in it never
reaches otherwise: `docs/lessons.md`), and the plain socket itself,
closed with a reset (`SO_LINGER` on, 0 s: `resetOnClose`). A plain close
there would leave what was still to be sent in the system, for as long
as a stranger keeps its end open without reading, in a closed socket
that no place counts; the reset makes the system throw it away. A
reset is only for the forced closes: the end of those 5 s, a handshake
given up at its limit, and the client's own cancel. A connection that
ends by itself, a 408 that the other side reads included, still closes
gracefully and plainly, and a handshake that fails closes as dart:io
closes it (its socket was seen in FIN_WAIT_2 for up to 60 s). So the 64
places bound the sockets a receiver holds for connections and the TLS
state with them, but not all that the system keeps after a graceful
close: what a stranger does not read stays in a closed socket that no
place counts (`docs/open-items.md`, "Connections over TLS", has the
numbers). They bound how many, not for how long: each time above bounds one stage of a connection, and a stranger
who asks again within every 20 s, or reads its answers slowly, keeps its
place. Whichever limit a connection runs into, it is closed: given up, a
connection is closed on either side, wherever it is
(`protocol/lib/tls_socket.dart`).

What anyone may make a receiver refuse is counted, not written down line
by line: one line of counts (turned away at the cap, handshakes given up,
401, 404, answers cut off at their deadline, requests to add a device
refused while **Add another device** is open) a minute after the first of them,
nothing in a quiet minute, and nothing after the receiver is closed. The
line holds no address, path, header or body.

## Receiving

- A file is written as `<name>.screensync.part` and renamed when complete.
  Leftover parts from an earlier run are removed at start, without holding
  up the start.
- Nothing is replaced: a taken name becomes `name (2).ext`.
- A request that carries a plan (its sender checked for duplicates)
  is saved into the folders that are there: the top folder is the one
  of that name when it is a folder, or does not exist; inside, names
  that are taken get a number as everywhere. When a file or a link
  stands where the top folder would be, the folder gets a free name as
  for any request; a link or a file further in refuses that upload
  (`409 bad place`). A request without a plan gets a top folder nothing
  has, as before.
- `Offer.plan` (handed to `decide`) and `OfferFile.copy` say what the
  sender confirmed; the app's `Incoming` and `Arrival` carry it on
  (`checked`, `skipped`, `copies`, their sizes, `FileView.copy`).
- A file of the user's own device (the bearer is right) that is refused
  (more bytes or files than were asked for, a name that cannot be saved,
  no length) is read to its end and thrown away before the refusal is
  answered, so that the sender hears it, counts one failed file and goes
  on; the request stays open meanwhile.
- The file's modified time is set from `x-taken-at`, so a photo keeps its
  date.
- With **Ask me first** the app is asked through `Receiver.start(decide:)`;
  a text is never asked about.
- The receiver tells the app what happens through events: `Arriving`
  (how far the files of a request are), `FileArriving`, `FileSaved` and
  `FileDropped` (one file, by its row), `BatchFinished`, `TextReceived`,
  `OfferWithdrawn`, `FolderUnusable`.
- Several files of one request may arrive at once. A file's row is the
  place its upload names (`x-file`, named once) when that place is in
  the list and not taken; otherwise the first free row that lists the
  file's name; otherwise the next row after the list.
- Each arriving file gets a half file of its own: the name is chosen
  among those nothing has (capitals aside) and the half file is made at
  once and only if none of that name exists, else the next name is
  tried. So two files of one name that arrive together become `name`
  and `name (2)`, and so do `Photo.jpg` and `photo.jpg`. A half file
  left by an earlier run is written over, as before, when nothing else
  is arriving.
- `Receiver.cancel()` stops the files that are arriving: see "Stopping a
  transfer".
- It listens on IPv4 and IPv6 at once, through `TlsListener`
  (`protocol/lib/tls_socket.dart`), which hands the HTTP server only
  connections whose TLS handshake has finished; the app's client
  connects through `startTlsConnect` in the same file. On both sides
  Dart's TLS runs over a plain socket of that file's own (`_Plain`),
  which passes everything through, can end the TLS socket over it
  whatever that still holds, and resets the connection when this code
  gives one up: at the end of its 5 s, and during its handshake (at the
  receiver's deadline, at its close, or when the sender gives it up). A
  handshake that fails is closed by Dart's TLS itself, plainly. Dart's
  TLS closes that plain socket only in its `_close()`, at the TLS
  socket's own end, where it frees its TLS state; the counts that the
  tests read (`openTlsSockets`, `tlsEnded`) are taken there. A TLS socket
  that Dart could not even begin (the stranger reset the connection
  before it was taken, so its address can no longer be read) never
  reaches `_close()`, and is counted off when its connection is given
  up.

## An Android phone's files

The app has no access to all files (`docs/decisions.md`, "No access to
all files on Android, and no Recent files there"). Since Android 11
that means: by a path it can make files in `Download` and `Documents`
and in the folders inside them, and open only the files it made itself.
Of another app's file it still sees that it is there and how large it
is (`stat`); it cannot open it, and cannot list a folder of them.
Everything else is read by the phone's own part (`Documents.kt`) with
the leave the user gave in one of Android's choosers.

- **A path stays what Dart knows a file by.** `ContentFile`
  (`content_file.dart`) is a `File` read through the channel
  `screensync/phone`, 256 KiB at a time: `docStat` (size and when it
  was changed), `docOpen` (from a place in it; answers an id),
  `docRead`, `docClose`. It names what it reads by an address
  (`ContentFile.document`: a picked document, `content://…`; its path,
  `/content/<a number>/<its name>`, is only a name, nothing lies there)
  or by its real path (`ContentFile.at`: a file in a folder the user
  gave; the phone finds the leave that covers it, `Documents.treeFor`).
  Deleting one deletes nothing: it lets go of the leave (`docLetGo`).
- **Files and Media** (`pickFiles`, `pickMedia`). `PhoneShell._fileOf`
  makes of what the phone describes a plain `File` when its path can be
  opened (a file of the app's own), else a `ContentFile.document`, else,
  when nobody says its size, a copy in the cache as before. What another
  app shares is always copied: its leave is not the app's to keep. All
  but the plain file are a `PickedFile` with `temporary`: no path of
  them is kept after the send.
- **Folders** (`pickFolder`, Android's `ACTION_OPEN_DOCUMENT_TREE`). The
  phone lists the folder (`docList`: every file under it with its
  place, size and time, or `problem`), and `PhoneShell.filesIn` makes a
  `ContentFile.at` of each.
- **Whose leave.** What a chooser gives belongs to the screen.
  `Documents.hold` gives it on to the app itself (`grantUriPermission`
  to its own package), so that a send goes on when the app is swiped
  away; `Documents.letGo` takes that back when the file is "deleted",
  as a copy would be. Only the folder of an auto-sync rule is kept over
  a restart (`pickFolder` with `keep`: `takePersistableUriPermission`).
- **Auto-sync.** `AutoSync.attach` gets `scan` (`PhoneShell.scanFolder`,
  in place of `scanSyncFolder`) and `fileAt` (`PhoneShell.sourceFile`):
  the engine lists and reads a rule's folder through the phone. No
  leave for the folder is `SourceProblem.noAccess`: the rule says
  **Folder access lost**, and its folder is chosen again.
  An empty list for a folder that had files is `SourceProblem.empty`
  (`SyncManager.doubtsEmpty`, on Android only): nothing is concluded from
  it, and the rule waits for **Check now** or **The folder is empty**
  (`folderIsEmpty`).
  `followSyncFolders` tells the phone (`docFolders`: `kept`, `gone`)
  which folders the rules copy from, whenever the rules change and
  never before they are known (`SyncManager.sourcesIfKnown` is `null`
  until then). `Documents.folders` keeps a picked folder that a rule
  names, and lets go of a kept one only when it holds a folder that is
  gone and none that is kept.
- **Receiving** is by paths, as on every system. Not every folder takes
  files: `canSaveInto` tries one (a half file, made and taken away),
  `PhoneShell.chooseFolder` refuses a folder that fails
  (`Strings.folderNotSavableText`), and at the start
  `AppController.folderUsable` (on Android 11 and newer
  `canReceiveInto`, which makes the folder first) turns the folder in
  force into the problem at once (`Strings.cantSave`).
- **A shared link** is served from another isolate. A `LinkFile`
  carries its `ContentFile` as `source`; the isolate is told how to
  reach the phone's part (`BackgroundIsolateBinaryMessenger` with the
  `RootIsolateToken`) and is ended with `Isolate.exit`, because what
  listens there for the phone's answers would keep it alive.
- **Pictures and opening.** `PhoneShell.pictureByPhone`
  (`SystemPictures.only`) says of which files only the phone can make a
  picture, a photo's too: a picked document, a file of a picked folder,
  and any file that is there and cannot be opened by its path.
  `Pictures.make` then asks Android (`ContentResolver.loadThumbnail`)
  at the address or through the folder; the record of Activity shows
  such a photo large the same way. `Files.open` lets another app read
  the document's own address, or the one a file has in the folder the
  user gave (`Documents.addressOf`); for a file of the app's own, the
  media store's, as before.
- **Android 10 and older** (seen on none): only a path leads into the
  shared storage there. `WRITE_EXTERNAL_STORAGE` and
  `requestLegacyExternalStorage` open it, and the first screen asks for
  it (`Permission.storage`). `PhoneShell.sdk` says which Android it is.

## Auto-sync folders

A device copies a folder's new files to other devices by itself, one
way, adding only. Built 2026-12-15; **nothing of it was run on a
device** (`docs/open-items.md`). The full design, with every request
and every rule of the engine, is
`docs/superpowers/specs/2026-12-15-auto-sync-design.md`; this is the
short of it.

**Who does what.** A Mac, a Windows PC and an Android phone can be a
source (`SyncManager.canSend`); an iPhone or iPad only receives. It
works while the app runs, and catches up at its start, when a device
appears, and when the app comes to the front again. A rule is one
source folder with its devices; each device is asked once (**Allow
auto-sync?**) and from then on takes that folder's files without a
question, into a folder of its own
(`<receiving folder>/<source folder's name>` unless its user chose
another).

**On the wire**, all of it added to what a send uses (same port, same
TLS, same bearer):

| Request | What |
|---|---|
| `sync=1` in the announcement, `"sync": true` in `GET /who` | The device takes auto-sync folders. One that does not say so is never sent anything of a rule. |
| `POST /sync/ask` | The question: `from`, `to`, `rule` (16 hex), `folder` (a name, no path), `scope` (`new` or `all`), `count`, `bytes`, `again`. The answer says how it stands: `asking`, `allowed` (with `scope`, perhaps `wider`), `declined`, `stopped`. No file name travels before a yes. |
| `POST /sync/<rule>/end` | The sender ended the rule. |
| `POST /offer` with `"sync": "<rule>"` | A batch of an allowed rule: taken without a question, refused as `unapproved` otherwise. Its uploads carry a delivery id. |
| `POST /sync/<rule>/known` | Which delivery ids the receiver's book has: asked after a lost answer, so that nothing is saved twice. |
| `POST /check`, `/check/same` with `"sync"` and `"from"` | The check for duplicates inside the rule's folder. |

**Where it is kept.** In the app's database (`local.db`, one step of
its schema, `sync_store.dart`): on the sender the rules, their
devices, the baseline of each folder, what waits and what was
delivered; on the receiver the record of each (sender, rule) with its
state, scope, destination and what is done after files arrive, and the
book of what was saved. The **permission lives on the receiving
device**; the sender only remembers what it was told. Leaving the
circle drops all of it; forgetting a device drops what is its. Without
a database a device does not say `sync` at all.

**The pages.** Settings → Devices has **Auto-sync folders** (not a
source on an iPhone or iPad: one line says so); Settings → Receiving
has **Incoming folders**. Home has a row that opens the same
(`HomeSyncLine` in `home_sync_line.dart`, since 2026-12-24; a row of
its own at the foot of a phone's Home since 2026-12-25, under the
devices on a computer):
**Set up auto-sync** with no folder yet, and with folders how many
there are and how they stand, in the same words as the row of the
settings (`syncStanding` in `sync_parts.dart`). It is there only on a
device that can be a source and has at least one device listed, and on
a phone not under a panel. On a phone it stands under the cards, which
keep their size, and the list of devices gives its room (`_body` in
`home_screen.dart`); on a low phone the cards are as under two panels. A new question opens as a page by itself
(`SyncHost`, in the window on a computer, over the app on a phone),
one at a time, never while the question about files sent by hand is
open (`AppController.asking`), and it stays in **Incoming folders**
when it is left. The review of a send offers **Auto-sync this
folder** when the list is exactly one whole folder with a real path
(`SendController.draftFolder`); it opens the editor and sends nothing.
Home's panels (`homePanelsOf(…, sync:)`) show a request that waits, a
batch that is copied or received, and a batch that was saved.

**After files arrive** (`sync_arrival.dart`), once for a batch that
wrote something, never naming a file:

| System | Offered | "Notify me" / "Show in app" does |
|---|---|---|
| Mac | Notify me, Open folder, Save quietly | A notification (its click shows the folder); the line in the app when macOS refuses it. |
| Windows | Show in app, Open folder, Save quietly | The line in the app. Windows posts no notification. |
| Android | Notify me, Save quietly | A notification and the line in the app. |
| iPhone, iPad | Show in app, Save quietly | The line in the app. |

**Folders.** A source is chosen with the system's folder chooser
(`Shell.chooseFolderToSync`; on Android the phone keeps the user's
leave for it and lists and reads it for the engine: "An Android
phone's files"). The Mac app is not sandboxed, so a chosen
path stays readable without a bookmark; no entitlement was added.

## Activity

A history of what this device sent and received: one record for each
thing that reached its end, with its files and how each went for each
device. Built 2026-12-15: the records, and the pages without the
retries from the history ("The pages" below). **Nothing of it was run
on a device** (`docs/open-items.md`). The full design, with every rule of recording
and what the pages can ask, is
`docs/superpowers/specs/2026-12-15-activity-design.md`; this is the
short of it.

**Nothing travels for it.** A record is made of what this device saw
itself, and never leaves it. It holds names, sizes, times, paths on this
device and devices' names; of a text only that there was one, never its
words. It is in no log, no notification and not in the Copy report.

**Where it is kept.** Three tables of `local.db` (schema step 5 → 6,
`activity_store.dart`), all inside a circle's tag:

| Table | One row is |
|---|---|
| `activity_ops` | One **Send** (however many devices), one request that arrived, one declined request, one text, or one batch of an auto-sync folder. Its `key` is given to the job when it begins, so the same end told twice is one row; `at` is when it ended, `seq` orders two of one moment; `direction`, `kind` (`files`, `folder`, `text`, `autoSync`), `result`, the count and size of its files, the folder's name, the auto-sync rule, and `retry_of`. |
| `activity_files` | One file of an operation: its place in what was confirmed (`item`, never made from its name), the name it was sent under, its folder, its size, and the name and path it has on this device when it is here (`Train tickets (2).pdf` beside `Train tickets.pdf`). |
| `activity_outcomes` | How one file went for one device: `delivered`, `alreadyThere`, `received`, `notSent`, `declined`, `stopped`, `notSaved`, with why where that is known, the device's name at that time, and the name it said it saved the file under. |

The newest 2,000 operations are kept; an older one goes in the write
that passes the limit. A new key removes the history of the circle that
was left (`LocalStore.keepOnly`); forgetting one device keeps its
records.

**Where it is written from**, always at the end of the thing, through
`AppController.activity` (set by `attachActivity` at start-up):

| What | Where |
|---|---|
| A send by hand | `SendController._finish`, when the last device of a **Send** is over. The result page's own Resend ends the same send again and brings the same record up to date. |
| Files that arrive, a declined request, a text | `AppController._decide` and `_onEvent` tell `ArrivalRecorder`, which writes at `BatchFinished`, at the user's "no", and at `TextReceived`. A request the sender gave up is no decline. |
| An auto-sync batch | Sending: `SyncManager._batch`, the files a device confirmed. Receiving: `SyncIncoming._finished`, what was written now, also when it is saved quietly. The history and the tables of auto-sync never read each other. |

A history that cannot be written never holds up a transfer:
`Activity.record` does not throw and does not wait, and says one line in
the log that names nothing. **Clear history** (`Activity.clear`) removes
the three tables' rows and nothing else; when it fails every record
stays and the caller is told. `Settings.activityThumbnails`
(`settings.json`, on unless turned off) is the preference for pictures
of photos in its lists; the pictures are made when shown and kept
nowhere.

**The pages.** The clock in Home's bar (`home-activity` on a phone,
`bar-activity` in `DeskBar`) opens `ActivityScreen` as a route over
Home, on a phone and in a computer's window alike, so Home's state
stays under it. Help left Home for the bar of Settings (`PhoneSettings`,
and `DeskBar` with `onHelp` in the window); `HelpPage` has **View
activity**.

- `ActivityScreen` (`activity_page.dart`) reads `app.activity` in pages
  of 50 (`Activity.page`, then `page.next` as the list nears its end),
  puts each transfer under `Activity.dayOf`, and counts the days with
  `Activity.days(filter)`. The list is flat (a day, a header, a file are
  rows of one `ListView.builder`), so a folder of thousands of files is
  built row by row. Open groups are two sets: those the user opened
  (`_open`), and, while a search, a device or a kind narrows the list,
  those the user closed (`_closed`): every match starts open there, and
  leaving the filter brings the first set back.
- It listens to the `Activity`. A record written while the list is
  scrolled away from its top is held back (`_stale`) until the list is
  at its top again; a clearing is read at once.
- From `kActivitySplit` (690) of width in a computer's window the list
  (41 %, at least 320) and what is read stand side by side: `_pane` is
  the chosen record with what was opened from it over it; with nothing
  valid chosen the first match is shown. Narrower, and on a phone, a
  record is a page (`ActivityRecordPage`).
- `ActivityContent` (`activity_detail.dart`) turns an `ActivityTarget`
  (a transfer, one of its files, or the whole transfer) into
  `ActivityRecord` or `ActivityTransfer`, for the page and the pane
  alike. `ActivityRecord` asks `Activity.fileState` when it is drawn and
  again before **View file** (`Shell.openFile`) and the reveal
  (`Shell.revealFile`); `Shell.opensFiles` and `Shell.revealsFiles`
  say whether this system has them (a Mac, Windows and Android both; an
  iPhone or iPad the reveal). `revealFile` is apart from
  `showInFinder`, which files that arrive are shown with and which does
  nothing on Android. Either answers `false` when nothing could be
  started, and the record says so under the place.
- **On Android** (`Files.kt`, through `screensync/phone`): `openFile`
  asks the media store for the file's own address
  (`MediaScannerConnection.scanFile`, which indexes it if need be) and
  starts `ACTION_VIEW` on it with a read grant for that one address: no
  `FileProvider`, nothing new in the manifest. A file the app cannot
  open by its path (another app's, which auto-sync copied) is opened at
  the address it has in the folder the user gave
  (`Documents.addressOf`). `revealFile` starts
  `ACTION_VIEW` on the folder's document address
  (`com.android.externalstorage.documents`, `primary:Download/…`) with
  the directory type, which Android's own Files takes; a phone with
  nothing for it answers `false`.
- **Sending again** (`activity_retry.dart`). `retryOffer` works out,
  when a record is drawn, what did not get where
  (`Activity.unfinished`), which of those devices are still the user's
  (`app.knownDevices`), which originals are here (`fileState`), who has
  everything, and who is away (`send.devices`). `ActivityRecord` shows
  **Retry for … only** / **Send again**, or **Choose original again**
  (`chooseOriginalAgain`: the shell's chooser); `ActivityTransfer`
  shows **Retry N unfinished files**. `startRetry` looks at the files
  once more and calls `SendController.prepare(files, to:, retryOf:)`:
  the review opens over Activity (`PopupHost`), Home's ticks stay.
  `SendView.retryOf` and `SendView.awaited` tell the review that it is
  a retry and who is away: `ReviewFoot` is then off, `confirmChecked`
  answers `notReady`, and the controller searches every `lookEvery`
  (5 s) until the device is found (Home, which searches otherwise, lies
  under the review). Where devices miss different files, the list is
  every unfinished file for every such device (`RetryOffer.exact` is
  `false`), and the check for duplicates leaves out what a device has.
- A thumbnail is `Image.file` with a small `cacheWidth`
  (`ActivityThumb`): decoded for the row, kept nowhere.
- What runs stands above the results as Home's `HomePanels`.

## Sharing by link

For somebody who has a browser and no File Syncer. It is apart from
everything else here: its own port, its own key, its own server, no
table in the database and nothing in the settings. What was decided:
`docs/decisions.md`, "Sharing by link".

```
 app (LinkShare)                        somebody's browser
   |  makes a pair of keys and six digits
   |  starts LinkServer (its own isolate), port 8766 or any free one
   |  shows http://<address>:<port>/#<public key>  and the digits
   |                                          opens the link:
   |  <------------------------------------   GET /            (no key in it)
   |  the page, with its policy ---------->   makes a half of its own
   |  <------------------------------------   POST /open   {code}
   |  {ok, pass, from, files, seconds} --->   shows the names and sizes
   |  <------------------------------------   POST /file   {pass, file, piece}
   |  16 bytes of salt, sealed pieces ---->   unlocks them one by one
   |  <------------------------------------   POST /got    {pass, file}
```

- **What stands in the link is half a key:** the public half of an X25519
  pair made for this link (`LinkSecret`, `protocol/lib/x25519.dart`). The
  page makes a pair for each visit and sends its public half with every
  question; both sides make the same key of the two. So whoever has the
  link can ask, the device alone can read it, and somebody else with the
  same link who listens reads neither.
- **Everything but the page is sealed** with XChaCha20-Poly1305
  (`protocol/lib/seal.dart`; in the page `@noble/ciphers`, and
  `@noble/curves` for X25519): questions and answers with the visit's
  key, files with the pass, in pieces of 256 KB that also say their place
  and which one is the last.
  `protocol/lib/link.dart` has the names, the lengths and what each thing
  is sealed for; `app/assets/link/page.html` has its own copy of that, and
  the two change together.
- **The server** (`receiver/lib/src/link_server.dart`) gives only what it
  was started with, by its place in the list, and only while the file has
  the size and the time of change it had then. A question that was not
  asked with the link, or was meant for another path (`linkAskTo`), is
  refused and counts for nothing; one that was asked before is refused as
  well. The fifth wrong code and the end of the hour close it, and what
  is on its way then may finish; it has limits for how long a question
  may take, how much is read of one visitor (24 KB), how many there may
  be, and how long a download may stand still. It never takes a file.
- **It says what happens** (`LinkEvent`): opened, a wrong code, how far a
  file is, that a page has it all (`/got`), that it broke off, that the
  file is not as it was, and that it is over.
- **In an isolate** (`link_door.dart`), because sealing a big file would
  make the app stutter. Closing the door ends the isolate with its
  sockets.
- **`LinkShare`** holds the one link there is. It looks at this device's
  address every 15 seconds and says when the link leads elsewhere now; it
  deletes copies that were made only for the link; it tells the shell to
  keep the app alive (`keepSharing`: Android's service) and `Awake` to
  keep a Mac from sleeping; it writes the record in Activity
  (`linkRecord` in `activity_recording.dart`, under the id `link` in the
  place of a device).
- **The browser page** is one document: `page.html` with the words
  (`Strings.linkPage`) and `cipher.js` put in by `link_web.dart`. The
  policy allows exactly its own script and style, by their SHA-256. A
  break is bridged by asking again from the piece that is missing. A file
  over 10 MB is let go two minutes after it was saved, so that many big
  ones do not fill the browser; **Save again** gets it from the device
  once more.
- **On Android** the link has a wake lock of its own (`FileSyncer:link`)
  and keeps `ReceiveService` running, also with **Receive when closed**
  off. On an iPhone or iPad the system takes the socket while the app is
  off the screen; `wake()` opens it again, at the same port when that is
  free.

What the page does with a file: it unlocks the pieces as they come, at
most four files at a time, puts them together in the browser and hands
the whole to it to save: by itself once for each touch of the page, else
at a press of **Save** (`touched` in `page.html`). A break goes on at the
piece it had come to.

Two tools look at it from outside: `app/tool/link_page.dart` shares files
from a terminal with the app's own page and server, and
`tool/check_link_page.mjs` uses the page in a real Chrome as a person
would, also with the link of a real device (`docs/lessons.md`, "Check a
shared link").

## Recent files

The card **Recent files** on Home (`SendActions`, only where
`Shell.listsRecent` says so) opens `RecentPage`, which asks
`Shell.recentFiles` for the 300 newest files and hands what was ticked to
`SendController.prepare`, as every chooser does. **Share by link** on a
phone opens the same page for a link.

- **An Android phone has none** since 2026-12-22
  (`PhoneShell.listsRecent` is `false`): Android shows an app which
  files there are only with access to all of them, which the app no
  longer asks for. Up to 2.7.0 it asked the media store.
- **On a computer** `lookForRecent` walks the user's folders in an
  isolate: Downloads, Desktop, Documents, Pictures, Movies, Music and the
  folder for received files. It stops after 12 seconds or 300,000
  entries with what it has by then. When a file came to the disk is
  asked of macOS with `getattrlist` (`ATTR_CMN_ADDEDTIME`, what Finder
  shows as Date Added), and on Windows it is the time of creation; where
  the folders are is asked of Windows with `SHGetKnownFolderPath`.
- **From the page to the review** the list stays on the screen until the
  review has come in over it, and is then taken away from under it
  (`RecentPage.goOn`): nothing of Home shows in between.
- **Two views:** rows (`FileRow`) or squares (`FileSquare`), by the setting
  `recentSquares`, which the button in the bar changes. The page itself
  keeps the ticks, so they stay when the view changes.
- **Full size** is `ViewPage`, opened with all files of the page and the
  place of the one that was pressed; it asks the page whether a file is
  ticked and tells it of a tick. The film is played by `FilmPlayer`, as the
  tutorial's is. `filmTrouble` says when there is nothing to play: on
  Windows the player names no error for a file it cannot read.

### Small pictures

A photo is decoded by the app, no larger than it is shown. Of everything
else the system is asked (`Shell.smallPicture`, a path and the longest
side; the answer is a picture file or nothing):

- **Android:** `ThumbnailUtils` (`Pictures.kt`) for a film the app saved
  itself; the phone's own media service reads the file. For what the
  app cannot open by a path (a picked document, a file of a picked
  folder, another app's file in a record of Activity), a photo as well
  as a film: `ContentResolver.loadThumbnail` (`Documents.picture`).
- **A Mac:** Quick Look (`smallPicture` in `Shell.swift`), films, documents
  and whatever else Finder shows a picture of.
- **Windows:** `IShellItemImageFactory` by FFI in an isolate, what Explorer
  shows. Windows 10 alone makes none for PDF, Word, HEIC and HEVC (the
  films of most iPhones).
- **An iPhone or iPad** is not asked yet: the drawn sign.

`SystemPictures`, one for the whole app (`SystemPicturesScope` in
`LocalizedApp`), asks for three at a time, the one asked for last first, and
does not ask again for a file that has none. What is drawn is kept by
Flutter's picture cache alone, never on the disk.

## Files dragged onto the window

On a computer the system's part tells the Dart side over the channel
`screensync/drops` when files are dragged over the window (`entered`,
`exited`) and let go there (`dropped`, with their paths); the Dart side
says when it takes them (`accept`). `FileDrops` (`file_drops.dart`)
holds that state, `DropZone` around Home in `window.dart` decides when
drops are taken and draws the hint, `dropToSend` lists the files. The
Mac's part is `Drops.swift`, with the window as the place to drop on;
Windows' is `drops.cpp`, an `IDropTarget` registered on the window.

The same channel carries what is pasted and shared on a computer. Dart
asks for the copied files with `copied` (Ctrl+V in `window.dart`; on a Mac
⌘V is the Edit menu's Paste, which says `paste`). What another program
hands over waits on the native side: it says `shared`, and Dart takes it
with `takeShared`, also at the start (`Shared.fromPaths`, then
`SendController.share` as on Android). On a Mac it comes from the Share
extension (`macos/Share/ShareViewController.swift`), which opens the app
with the files (`AppDelegate.application(_:open:)`). On Windows from the
paths the program is started with (**Send to**); a second copy hands them
to the first one's window with `WM_COPYDATA` (`main.cpp`,
`FlutterWindow::MessageHandler`).

A double-click on the bar: `BarArea` (`bar_area.dart`) in `DeskBar` and
`TideBar`, what it does from `WindowBar`, set for the Mac alone;
`zoomWindow` of `screensync/shell`. The system's own title bar:
`MainFlutterWindow.sendEvent`.

## Updates

The apps for Windows, Android and the Mac look for a newer version of
themselves (since the version after 1.2.0). An iPhone or iPad does not:
nothing is published for it. Nor does an app built with a key of its own
(`isPublishedBuild`): to it the published app is another app. Nor does
the Android app built for a store (`kFromStore`; "The app for a store,
and the privacy policy" below).

**What is published for it.** Every release carries two more small files
(`docs/releasing.md`): `update.json`, which names the version, its number
(`build`, the number after the `+` in `pubspec.yaml`) and, for each
system, the file with its size and SHA-256; and `update.json.sig`, the
Ed25519 signature of exactly those bytes, in base64. The private key is
on the build Mac only; its public half is `kUpdateKey` in the app.

Since the version after 1.4.0 the file can also say **what is new**:
`"news": {"en": [...], "ru": [...], "sr": [...]}`, a few lines by
language. The lines are written by version in `tool/whats_new.json`;
`app/tool/update_file.dart sign` takes those of the version it signs and
checks them strictly (`newsOf`: every language of the app, at most
`kNewsMost` lines of at most `kNewsLineLength` signs, each exactly as
the app will show it). A file without lines is written as it always
was. The apps up to 1.4.0 do not read the field.

Since the version after 2.1.2 the file also brings **the lines of the
versions before it**: `"earlier": [{"version": "2.1.2", "news": {...}},
...]`, the newest first, at most `kEarlierMost` (`earlierOf` in the
tool takes them from the same list). An app shows those later than its
own version under the newest one's, each under its number
(`UpdateInfo.earlierSince`), so that a user who skipped versions reads
all of it. The apps up to 2.1.2 do not read the field. When the user
says yes, the app asks once more for the newest version and takes that
one, and it forgets the time of its last look before it installs, so
that the app that starts afterwards looks at once.

**How the app looks** (`UpdateSource.latest`). It fetches the two files
from `releases/latest/download/` of the repository on GitHub, at most
64 KB and 1 KB. The file counts only if the signature fits the built-in
key and the file reads strictly as such a file. A version is newer when
its `build` is higher than the app's own (`kAppBuild`): a lower or equal
one is never taken, so an old signed file cannot push an app back.

**When.** By itself at most once in two hours (`Updater.every`; up to
1.4.0: twenty), counted from the last time it got an answer
(`updateCheckedAt` in the settings): at start, when the app comes to the
front, and on a computer also by a timer, every half hour, because its
app runs for days. Not while the switch is off
(`autoUpdate`), not while files are sent, received or waiting to be sent
(received from Save on, with Ask me first: `canCancelReceiving`),
and not while its pop-up is open. A check that gets no answer shows
nothing and remembers nothing; the next occasion tries again, an hour
later at the earliest. The settings' button (`checkNow`) asks at once,
whatever was asked before, and says what came of it beside itself.

**One version is put before the user once a day.** When the question
goes up, the app writes down which version it is about and when
(`updateOffered` in the settings: `updateOfferedBuild` and
`updateOfferedAt` in the file), whatever is answered, and also when
nobody answers. A later look that finds that same version within twenty
hours (`Updater.again`) says nothing and leaves the window where it is;
one that finds a higher number asks at once. The settings' button takes
the version whatever was asked, and writes it down too.

**The page** (`UpdatePopup`, drawn from `Updater.shown`, put on the
screen by `PopupHost` as a page in the frame of "Tide", on a phone and
in a computer's window; until 2026-12-14 a computer had a box). On
Windows the window is shown first (`bringForward`), as for a question
about incoming files. Under "Update available" and the two versions
("File Syncer 2.1.0 → 2.1.2") a card lists what is new
(`UpdateView.news`, the lines of the reader's language picked by
`newsFor`: that language, else English, else no list) under "What's new
in 2.1.2", and has one closed row for each skipped version that says
something (`UpdateView.earlier`, the newest first): "Also included in
2.1.1" opens that version's lines. The app reads the lines forgivingly
(`readNews` in `update_info.dart`): whatever is wrong with them, the
update is still offered. **Later**, the cross, the bar's arrow, Escape
and Android's Back close it (`dismiss`); that version is asked about
again the next day, a newer one when it is found.

**After an update** the app says "You're up to date" once
(`UpdateStage.updated`). Just before the file is handed to the system,
or the download page is opened on a Mac, the updater writes the
version's number down (`saveTarget`; `updateTargetBuild` in the
settings file). `start` reads it, forgets it, and shows the page only
when the app that runs has that number or a higher one. An update that
failed, or that the user refused in the system's own question, takes
the number away again; a start as the old version says nothing.

**Update now** (on a Mac **Open download page**, which only opens the
page):

1. The file is fetched from `releases/download/v<version>/<name>`, the
   release the signed file names, into a folder of its own, and kept
   only if it has exactly the signed size and SHA-256
   (`UpdateSource.download`). The pop-up shows how far it is; **Cancel**
   drops it.
2. While files are being sent, received or waiting to be sent, the
   update waits: installing ends the app.
3. The file is handed to the system. **Windows:** the installer is
   started apart from the app (`installOnWindows`) with
   `/VERYSILENT /SUPPRESSMSGBOXES /NORESTART /SP- /RELAUNCH=1`; it asks
   the app to quit, replaces it and starts it again. **Android:**
   `Update.kt` gives it to Android's installer in a session that asks
   for no question (`setRequireUserAction`, Android 12 and newer). The
   first time Android still asks twice: for the switch that lets the app
   install apps, then whether to update. With the switch on it may
   install without asking (seen on Android 15). Either way it closes the
   app while it replaces it; `BootReceiver` starts the receiving again
   afterwards, the screen is opened by the user. If the
   user says no there, or Android cannot install it, Dart hears
   `updateEnded`. **Mac:** nothing is fetched; the page of the newest
   release is opened in the browser (`openOnMac`).

The settings' button with a newer version there starts at step 1 without
asking first. A download that fails, or a file that does not fit, ends in
"The update didn't work"; the version is offered again the next day, not
at the next look.

**Trying it without publishing.** Four values can be given to a build
with `--dart-define`, and the packaging scripts never give them:
`FS_UPDATE_FROM` (another place than GitHub), `FS_UPDATE_KEY` (another
public key), `FS_VERSION` and `FS_BUILD` (another version than the
pubspec's). `docs/lessons.md` has the recipe.

## The app for a store, and the privacy policy

**A store's app does not update itself.** `tool/package_play.sh` builds
the Android app for Google Play with `--dart-define=FS_STORE=true`.
That one word does two things: in Dart `kFromStore` (`version.dart`)
makes `updatesItself` false, so `phone_main.dart` builds no updater and
Settings shows the version alone; in `app/android/app/build.gradle.kts`
(Flutter hands what was defined to Gradle as `dart-defines`, each in
base64) it lays `src/store/AndroidManifest.xml` over the manifest of a
release build, which takes out the two permissions of updating and
`UpdateReceiver`. Built without the word, the app is the one of the
Releases page. `docs/stores.md` has the rest.

**The privacy policy** is `PRIVACY.md`; the page people open is its
copy on the studio's site (`kPrivacyAddress`). **Settings → App → Privacy
policy** calls `AppController.openPrivacyPolicy`, which hands
`kPrivacyAddress` to `Shell.openAddress`: `/usr/bin/open` on a Mac,
`rundll32 url.dll,FileProtocolHandler` on Windows (the handler of
addresses, with no window of a command line), and the call
`openAddress` on the phone's channel, answered by `Files.browse` in
Kotlin and by `openAddress` in `Phone.swift`. Each says whether the
browser took it; when none did, the page writes the address out.

**What the iPhone and iPad app says of itself to Apple** is
`app/ios/Runner/PrivacyInfo.xcprivacy`, a file of the Runner target.

## Where the apps keep things

| What | Mac | Phone | Windows |
|---|---|---|---|
| Settings (`settings.json`) | `~/Library/Application Support/dev.screensync.mac/` | the app's private storage (on iOS: `Library/Application Support` of the app) | `%APPDATA%\File Syncer\` |
| The database (`local.db`) | the same folder as the settings | the same folder as the settings (on iOS that is not `Documents`, so the Files app does not show it) | the same folder as the settings |
| Received files | the folder chosen in the window; at first `~/Documents/phone-screenshots` | the folder chosen in the settings; at first `Download/File Syncer` | the folder chosen in the window; at first `Downloads\File Syncer` in the user's own folder |
| Log | `~/Library/Logs/screensync.log` | none | `%LOCALAPPDATA%\File Syncer\file-syncer.log` |
| Start at login | `~/Library/LaunchAgents/dev.screensync.mac.plist` | the foreground service | the value `File Syncer` under `HKCU\Software\Microsoft\Windows\CurrentVersion\Run` |
| The program | `/Applications/File Syncer.app` | the installed app | `%LOCALAPPDATA%\Programs\File Syncer\` |
| A downloaded update | none: the browser downloads it | `update/` in the app's cache | `FileSyncer-update\` in the user's temporary folder |

On an iPhone or iPad received files are in the app's own `Documents`
folder, which the Files app shows as "On My iPad › File Syncer"; it cannot
be changed, and its path is not kept in the settings file's `folder`
(which is written, but never read back there).

On Windows a received file whose name Windows cannot store is saved under
a changed name (`windowsFileName` in `receiver/`): `a:b?.txt` becomes
`a_b_.txt`. The Mac and the phones keep names as they come.

The apps that people download are built from this same code by the three
packaging scripts in `tool/` and put on the GitHub Releases page:
`docs/releasing.md`. They differ from an app that somebody else builds
with `tool/install_mac.sh` in one thing: all of them carry one and the
same token. Since 2.0 that decides nothing about who may talk (the key
does); from it the app knows whether it is the published one
(`isPublishedBuild`), and only then does it look for updates, and it
gives the hint for the devices of version 1.

The settings file holds: `id`, `name`, `key` (the circle's key, a secret:
see "Who may talk to whom"; the file is written whole to a temporary file
with only the user allowed to read it, then renamed over the old one, one
save at a time), `code` and `codeChosen` (version 1's, kept for the hint),
`folder`,
`askFirst`, `showOnReceive`, `startAtLogin`, `language`, `background`,
`appearance` (`light` or `dark`; absent for the system's look, and
anything else is read as that),
`autoUpdate`, `updateCheckedAt` (when the app last asked for the newest
version and got an answer), and
`targets` (the chosen devices, each with its last `address`, in the
order they were ticked in; always written, also when empty) and `target` (the first of them once more, which is what a
version before 1.6.0 reads; such a version writes only `target`, and a
file without `targets` is read as that one device). A value that is
missing takes its first value: `showOnReceive` is off on a Mac and a phone
and on on a Windows PC (`windowsStore` in `computer.dart`), which has no
notifications. Uninstalling the phone
app deletes its private storage: that is why rule 3 in `AGENTS.md` exists.

### The database and the known devices

Beside the settings file lies `local.db`, one SQLite file
(`LocalStore` in `local_store.dart`, through the packages `sqlite3` and
`sqlite3_flutter_libs`, with no generated code). Its schema has a number
(`PRAGMA user_version`, today 6); `LocalStore._steps` holds one function
for each step from one number to the next, and a later table is one more
step. A file that cannot be used (no database, damaged by
`PRAGMA quick_check`, or of a later number) is renamed to
`local.db.damaged-<milliseconds>` in the same folder and a new one is
started; if that fails too the app runs without a database. One line in
the log says which, without a path.

Besides the two tables below it holds the tables of auto-sync folders
(step 4 → 5, "Auto-sync folders" above) and of Activity (step 5 → 6,
"Activity" above).

| `known_devices` | |
|---|---|
| `circle` | The circle's tag (`CircleKey.tag`): the 16 hex characters every device of the circle announces on the Wi-Fi, made from the key by HKDF, one way. Never the key. |
| `id` | The device's id. With `circle` the primary key. |
| `name` | The name it had when it was last reached. |
| `last_seen` | When it last answered, UTC milliseconds; may be empty. |
| `added` | When it was first written down, UTC milliseconds. |
| `type` | Since schema 2: the type it last said (`phone`, `tablet`, `pc`); empty until it said one. A contact that says none keeps what is there. |
| `folders` | Since schema 2: `1` when it last said that it keeps folders; empty when it never did. |
| `checks` | Since schema 3: `1` when it last said that it answers the check for duplicates; empty when it never did. |

Step 1 → 2 adds the two columns to the table (`ALTER TABLE … ADD
COLUMN`); the rows stay. They give a device that is away its picture,
and keep the note about folders from showing for a device that was up to
date when it was last reached. Step 2 → 3 adds `checks` the same way.

| `device_order` | Since schema 4: the order the user gave the devices on Home. |
|---|---|
| `circle` | The circle's tag, as above. |
| `id` | The device's id. With `circle` the primary key. |
| `place` | Where it stands, counted from 0. |

Step 3 → 4 makes this table and leaves `known_devices` as it is. A
circle without rows here has no order of the user's. Only ids and
places are kept: no name, no address, no tick. A new order is written in
one transaction in place of the one before (`LocalStore.setOrder`); a
write that fails leaves the old one.

### The order of the devices on Home

Until the user moves a device, `SendController.recipients` is as it
always was: online first, then offline, each part in the order the rows
were first listed in. A move is `SendController.swapDevices(a, b)`: it
takes the ids of the list as it stands, exchanges the two, and hands
them to `AppController.saveDeviceOrder`, which writes them through
`KnownDevices.saveOrder` into `device_order` under the circle's tag.
From then on (`AppController.deviceOrder` is not `null`) `recipients`
is the saved ids that are listed now, in their order, and after them
whoever is not in it yet. In it too those that are offline come after
those that are online (since 2026-12-25), each part in the saved
order, and the ticked ones first when Home opens (`homeOpened`); only
between a move and the next opening of Home do the rows stand exactly
as they were put (`_asPut`). A device that is written down later is added to the end of the
saved order when the app next changes (`SendController._orderGrows`).
An id of the saved order that is not listed right now keeps its place.

Nothing else is touched by a move: not `targets` (the ticks), not a
draft, not a send, and nothing is said to any device. The order goes
with what is known of a circle: `KnownDevices.forget` takes a
forgotten device out of it, and `keepOnly` drops the orders of the
circles this device left (joining, Reset encryption).

`SendController.orderNotice` is what the line under the devices says of
the last move: the two ids and whether it was saved. `undoOrder`
exchanges the two again where they stand now; `retryOrder` tries a move
that could not be written once more, if both are still listed. When the
database refuses the write, `saveOrder` answers `false`, changes
nothing in memory, and uses the database again the next time (unlike
the known devices, which go on in memory alone after a failure).
Without a database the order lives in memory for this run.

The gestures are in `RecipientList` (`recipients.dart`). Each tile
(`RecipientTile` with a `TileReorder`) has two recognizers of Flutter's:
a long press of 650 ms for a finger (`RecipientList.liftAfter`; a finger
that moves before that loses to the scrolling) and a pan for a mouse or
a pen. While a tile is lifted the list keeps the order of the ids it
had (`_Drag.order`): who is there changes in place and a new device
waits. The lifted tile is a copy in the `Overlay`, which takes no
pointer and is nothing to a screen reader. Which tile it is over is
worked out from the grid's own measures (`_tileAt`), at the middle of
the lifted tile as drawn (`_targetOf`, which also keeps a tile until
the middle is half a gap out of its place), inside
what shows of the grid only. That tile is drawn at the place the lifted
one left (`_slides`: one `AnimationController` for each tile that is
drawn apart from its place, `RecipientList.travel` long; its
`TileReorder.shift`), and the lifted tile's own copy in the grid marks
where it would land (`TileReorder.slot`, the key `drop-slot`). The
places never move: only what is drawn in them. Near the top or the foot of a grid that
scrolls (`RecipientList.edgeBand`, 36) a timer moves the grid. Escape,
a pointer the system takes away, a change of the window's size, the app
leaving the front and another page over Home give the move up.
Choosing two devices by tapping is `SendController.reordering`
(`beginReorder`, `endReorder`): the hint under the devices starts it,
and so does **Reorder devices** in Help (`HelpPage`, which is handed
Home's `SendController`). Alt with an arrow is a key handler around
each tile; a screen reader gets three custom actions per tile and one
announcement per move.

Home's list of devices is `RecipientList` in `recipients.dart`: rows
(`RecipientTile`, measured by `TileStyle`) in one card, which shows
four of them on a phone and as many as fit on a computer and scrolls
inside itself a row at a time. Home puts it into a `FitColumn` (`fit_column.dart`), a column of
one screen's height in which one child gives way: the cards of what to
send are laid out first and stand at the foot, the list gets what is
left, and inside the list a second `FitColumn` gives that to the grid,
which shows as many whole rows as fit, one at the least. Only what is
still missing makes the page higher than the screen.

`KnownDevices` (`known_devices.dart`) is what the app talks to: the same
devices in memory, written through to the database when there is one.
`AppController` holds it (`knownDevices`, `sawDevice`, `forgetDevice`).
A device is written down, or its name and time are brought up to date,
in three places and nowhere else:

- a search ended and found it (`SendController._doSearch`): the search
  passes on only devices that proved the key, and those of version 1
  are left out;
- a send reached it (`onReached` in `SendController._try`): it answered
  the request as itself over the circle's TLS;
- its files were saved here, or its text arrived (`BatchFinished`,
  `TextReceived` in `AppController._onEvent`): only a request with the
  circle's bearer gets that far. A sender whose id is no device id is
  left out.

A search that does not find a device changes nothing about it. A new key
on a device that had one (`AppController._useKey`: joining, Reset encryption)
saves the settings with no chosen devices and then drops the known
devices of every other circle (`KnownDevices.keepOnly`); a first key
keeps the ticks. A chosen device that comes back under a new id (same
name, see "Finding each other") has its old id dropped
(`forgetDevice`). `seenAgo(now, lastSeen)` in `known_devices.dart` turns
a time into what the screen can word: just now, minutes, hours, days,
or the date from a week on; a time in the future counts as just now.

A phone that had the app before 2026-12-01 may also hold `sent-<id>.txt`
files in its private storage. They are the lists of the removed Sync
feature; nothing reads them any more.

## Languages

`l10n.dart` holds a class `Strings` with one table per language: English,
Russian, Serbian in Latin script. The app follows the system's language
unless the user picked one, also when the system's language changes while
the app runs: `LocalizedApp` (`widgets.dart`) hears it from Flutter
(`didChangeLocales`) and tells `AppController.systemLanguagesChanged`,
which redraws every page and puts the menu and the permanent
notification into the new language. Status lines are built in
controllers, which have no widget context; that is why the texts are
plain Dart and not Flutter's generated files.

## The phone in the background

With **Receive when closed** on (the default), the
foreground service keeps the engine alive and the Dart receiver keeps
listening: app closed, screen off, after a restart of the phone, after an
update. While the app is not on screen, what arrives becomes a
notification. With the switch off, the phone listens only while the app is
on screen.

**Copy on a text's notification** goes this way: the button sends a
broadcast to `CopyReceiver`; `Engine.copyTapped` tells Dart
(`copyTapped` on the channel `screensync/phone`); `PhoneShell` answers
the open text with Copy (`InApp.answerText`), which closes its box; the
controller then copies as after a tap in the box, with `copy` on the
same channel, which `Engine.kt` hands to Android's clipboard. The
notification carries no text, and the app is not brought to the screen.

An iPhone or iPad has no such service: there the app listens only while
it is on the screen, as an Android phone with the switch off does.

On a phone that stops apps by itself (`AppController.stopsApps`: the
maker, asked on the channel as `maker`, is HONOR) Home shows
`keep-running` once and Settings a link; both open `keep_running.dart`.

No lock is held while idle. The processor and Wi-Fi are held only while a
request is open. There is no multicast lock, so a sleeping phone may not
answer a search; the sender's "last address" covers that.
