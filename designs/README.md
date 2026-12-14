# File Syncer · approved design handoff

The owner approved these mobile and desktop designs on 11 December 2026 for Android, iPhone, iPad, macOS and Windows. **Send file** and **Send text** are the two ways to send. Select recipients directly on home. On desktop, home contains the sending controls and Activity, with configuration in Settings.

**Start with the [offline handoff](index.html).** To implement a feature, open the [Markdown implementation checklist](FEATURES.md) and its linked screens. To give feedback, use the [marking board](review/index.html#android-home).

| Platform | Explore | Static references | Implementation notes |
| --- | --- | --- | --- |
| Android, iPhone and iPad | [Interactive mobile preview](mobile/index.html) | [112 screen PNGs and variants](mobile/atlas.html) | [Mobile behavior and acceptance guide](mobile/GUIDE.md) |
| macOS and Windows | [Interactive desktop preview](desktop/index.html) | [77 screen PNGs and variants](desktop/atlas.html) | [Desktop behavior and acceptance guide](desktop/GUIDE.md) |
| Shared | [16 feature specifications](features.html) | [Markable overviews and icons](index.html#assets) | [Stable screen IDs, source images and feature IDs](review/catalog.json) |

## Mark a design

1. Open a screen from either atlas and choose **Mark**, or use **Mark screen** in a prototype. This opens the exported reference. The board also includes both platform overviews and the three editable icon masters.
2. Click the point you mean, or use **Add pin** and enter its position. Write the requested change or observed issue, then save the note. Each pin belongs to a stable design ID. Positions are percentages measured from the left and top of the image.
3. Use the board’s export controls to download Markdown and JSON. Markdown gives an implementer the screen, feature, pin location and note, with links back to the reference. Place the exported Markdown under `designs/review/` in a checkout to follow its relative links. Carry the JSON alongside it so another reviewer can import, edit and resolve the same pins.

Notes are local to the browser and file location. To move or share notes, explicitly export the JSON. A clean browser or newly extracted ZIP starts with a clean review. User-entered notes are separate from the approved design assets.

## Apply the handoff

- Each section of [FEATURES.md](FEATURES.md) identifies the controls, transitions, platform differences, source owners and observable outcomes. Tick **Implement** and **Verify** independently as work lands. Record the build and native device used for verification.
- Both previews use sample files and devices. The native app owns discovery, transfers, platform pickers, notifications, foreground and background behavior, and persisted settings. Implementation paths in the guides resolve when the handoff is inside the File Syncer checkout.
- The guides compare the approved design with captures of the app before 2.0 (test version 1.5.9, 11 December 2026); those are kept in the repository’s history. [Pictures of the app as built](screenshots/README.md) (14 December 2026, the unpublished state after 2.1.2) have taken their place. Approved targets are under `mobile/` and `desktop/`; `legacy.md` and `redesign/` in the repository preserve the earlier interface study. The iOS and status icon masters used by the approved design live in `redesign/assets/`.

## Move or rebuild the handoff

Copy `designs/file-syncer-design-handoff.zip` to another machine and extract it. Open `designs/index.html` in a browser. Both previews, the feature guide and the marking board work offline. Extract at a File Syncer project root to also use the native code links.

To regenerate after changing designs, use Node and Google Chrome for the screen renders. From the project root:

```sh
npm install --prefix /tmp/file-syncer-design-tools --no-save playwright marked
export NODE_PATH=/tmp/file-syncer-design-tools/node_modules
node designs/mobile/export.cjs
node designs/desktop/export.cjs
node designs/build_handoff.cjs
python3 designs/package_handoff.py
python3 designs/package_handoff.py --check
```

The platform exporters write their PNGs, atlases, guides and `screens.json` files. The handoff builder checks those inventories against the image directories and combines them with [feature IDs](review/features.json) to build the board catalog and browser checklist. To repack already rendered files, run just the final two Python commands.

## What was built, and where it differs

The app follows this handoff since 2026-12-12 (branch `transfer-design`, to go out in 2.0). Where the app differs on purpose, `docs/decisions.md`, "Approved transfer design, as built", says where and why. The main differences:

- Pages and panels: every step of a transfer is a page on a phone and fills the window on a computer.
- The phone's update row carries the installed version as its label, with "Check for updates" as its value.
- Times and sizes use the app's own words ("about 2 min left").
- The wait hint names the device ("Open File Syncer on iPad.").
- The Mac's question and text stay native panels, and the question lists files and folder.
- The handoff's six-digit code screens (Create a code, I have a code, the code in Settings) were not built: encryption replaced the code. The first start is **Connect your devices**, with **This is my first device** and **Add to my devices**, drawn in the handoff's setup style (`circle_screens.dart`). Settings has, in its first section (**This phone** on a phone, **This Mac** or **This PC** on a computer), **Add a device**, joining other devices (**Join**) and **Start over with a new key**, with the note "Only devices that share the key see each other. What they send is encrypted." `docs/decisions.md`, "Adding a device, joining, starting over", says why.
- The Mac's traffic lights keep a title-bar row of their own above the app's bar; the design puts them in the bar. A known difference; the owner was told.

The built result was seen on 2026-12-12 on the Android emulator and the iOS simulator, with a hidden copy of the Mac app; not yet on a real device or on Windows: `docs/open-items.md`, "2.0 on the emulator and the simulator".
