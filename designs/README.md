# File Syncer · designs

## The look since 25 December 2026: line icons, a list of devices, and since 27 December the Iris colours

On 27 December 2026 the owner took **Iris** (the violet scheme of the
same page) in place of Cobalt, after seeing twelve screens of the
Xiaomi in both: `docs/decisions.md`, "Iris in place of Cobalt". The
page below still opens on Cobalt; its bar shows Iris.

[`cobalt/index.html`](cobalt/index.html) is the page the owner chose
it from: three colour schemes, three icon styles and three layouts of
Home, drawn on Home and on one more screen, in light and dark, with a
bar that mixes them. It opens on what was chosen (Cobalt, Line, List)
and starts with Home in the states it already had. The owner then
asked for quiet panels of transfers, which the page shows too.
`docs/decisions.md`, "Cobalt, line icons and a list of devices", says
what was decided, what changed an earlier decision, and what was drawn
and not built. Only Home, the page of a transfer and Auto-sync folders
were drawn; every other page has the new colours and icons from the
app's palette, with no drawing of its own.

## The design before it: V03 Soft Colors (14 and 15 December 2026)

Everything but the colours, the pictures and Home's list still follows
it.

It is **not in this repository**: with its pictures, its interactive
preview and its packages it is about 800 MB. It lies in the owner's
copy of this repository, in `designs/latest/`, which `.gitignore`
names (open `index.html` there), with one
package each for Activity, auto-sync folders, the order of the devices,
the check for duplicates and the tutorial. It was made before sharing
by link, Recent files and the list of texts were built: those have no
design, only the app.

The desktop pictures there are the Mac's. Of Windows it keeps only the
14 that the Mac has no twin for or that its pages link to: the others
were the Mac's picture under a Windows title bar and were removed on
2026-12-24.

## In this folder

| Folder | What |
| --- | --- |
| [`screenshots/`](screenshots/README.md) | Pictures of the apps as they are, with a page that says what each shows and how it was taken. |
| [`video/`](video/README.md) | The tutorial film: its editable source, the Full HD masters and the offline player. |
| `redesign/assets/` | The three drawings every icon is made from (`tool/make_icons.sh`), the 1024 pixel app icon and the picture of the first start. |

## What was removed on 2026-12-24

At the owner's word only the latest of everything is kept.

- **The design of 11 December 2026** (`mobile/`, `desktop/`, `review/`,
  `FEATURES.md`, the handoff ZIP) and **the first study**
  (`redesign/`, but its `assets/`): in this repository's history.
- **The Tide design and the studies of colours and transfers**
  (`archive/`, `explorations/`): they were never in git, and are gone
  for good once the build Mac's Trash is emptied.
