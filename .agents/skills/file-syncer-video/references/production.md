# Production brief

## Owner-approved direction

The 13 December 2026 baseline illustrates File Syncer v2.0.0. Use these decisions for continuity. Follow the owner's newer instructions and the actual target app when either changes.

- Open with the illustrated man photographing the orange cat. Keep the approved landscape phone, screen facing the viewer, live cat preview, right thumb on the shutter and four fingers together behind the phone. Preserve the natural grip and use the same cat photo in the picker, transfer and result.
- Show both devices connected to the same Wi-Fi immediately after the photo and before setup. Use the same fictional network name on both devices, two connections to one router and visible success marks.
- Keep the five numbered steps easy to follow. Show one action at a time, with a steady layout, a top progress strip, a checklist on the left and one highlighted control on the right. Keep warm cream, violet, orange focus and green completion colors. Leave time to read each action. Avoid long cinematic transitions.
- Either device can go first. Show phone **or** computer, then use Windows as the example. Only one device chooses “This is my first device”. The other joins it. Keep initial setup separate from everyday sending. Show which device displays the code and which enters it. End with where the file arrived and what to repeat next time.
- Keep the 2D editable artwork, original motion, positions and shot lengths across languages. Adapt line breaks and type sizes for Russian and Serbian Latin. Keep literal filenames, product names, installer names and URLs. Use the repository's public examples only. The sample pairing digits are `483 920`.
- Keep the original instrumental “Sunny Side” unless asked to replace it. It uses real sampled Kawai grand piano, plucked double bass and restrained strings. The lively pulse comes from the playing. Avoid arcade tones, bright electronic beeps, repetitive drums, hiss, swishes, clicks and a sleepy ambient feel. No narration in this cut. Music provenance and CC0 source links are in the video README.

## Verify the target

Read the app version in `app/pubspec.yaml`. Use `git show v2.0.0:app/lib/src/l10n.dart` to inspect the illustrated release without switching branches. Substitute the requested tag or read the target working files directly. Read only relevant paths. For changes since the baseline a useful starting point is `git diff v2.0.0 -- README.md app/lib/src`.

| Question | Source in the target revision |
|---|---|
| Supported languages, script, displayed buttons, Windows overrides | `app/lib/src/l10n.dart` and `app/lib/src/widgets.dart`, especially `Lang`, `stringsOf`, `localeOf` and `languageChoices` |
| Installation, public downloads and permissions | `README.md`, `docs/releasing.md`, phone startup and permission screens |
| First device, join, code timeout and success | `app/lib/src/circle_screens.dart`, `desk_settings.dart`, `phone_settings.dart` |
| Recipient selection, review and sending | `app/lib/src/home_screen.dart`, `desk_home.dart`, `send_page.dart` and `send_controller.dart` |
| Receiving, default folder and exceptions | Receiver code, desktop settings, `docs/how-it-works.md`, `docs/decisions.md` and `docs/open-items.md` |

Treat screenshots and design handoffs as references. The illustrated UI simplifies the OS dialogs and assumes default saving. Check defaults and actual screen order again after logic changes.

## Editing map

Paths below are in `designs/video/`. The animation uses Node, `@napi-rs/canvas` and FFmpeg with libx264, AAC and FFprobe. The baseline was produced on macOS with Avenir Next, Helvetica Neue and Arial. Font substitutions can change layout. The app icon lives at `../redesign/assets/app-icon-1024.png`. Rendering works offline once dependencies are installed.

| Edit | Where to work |
|---|---|
| Character, phone grip, cat, title and shared photo | `studio.mjs` |
| Layout, colors, text measurements, highlights and pointer | `draw.mjs`. The stage is 1600 × 900 and scales to the export resolution. |
| Steps, tasks, Wi-Fi animation, timing and recap | `film.mjs`. Check the conditional hints, completed states and the first-device choice. |
| Phone, PC, app controls, file picker and transfer | `devices.mjs`. Match focus bounds, cursor and pulse times to each action. |
| Languages and app text | `locale.mjs`. Many translations are keyed by the **exact English string**. Renaming the English text without updating its key silently falls back to English. Check the paragraphs, step count and locale-specific widths too. |
| Chapters, duration, frame rate, music | `chapters.mjs`, `render.mjs`, `sound.mjs`, `acoustic.flac` |
| Captions, localized player and navigation | `File-Syncer.*.vtt`, `index.html`, `check-player.cjs` |
| Rebuild, validation and device exports | `workflow.mjs`, `export.mjs`, `package.json` |

### Small changes

Use `npm run preview -- 40.5` to see the join screen, for example. Check adjacent states. If a change only affects Russian on-screen text, update the Russian strings, VTT and matching player text as needed. Run `npm run captions` after editing VTT, then `npm run rebuild -- ru`, `npm run assets -- ru` and `npm run check`. This verifies the other languages against the existing manifest and leaves their files untouched. Use `npm run assets` for a first export or changes across all languages. If the AAC check shows that a different encoder changed the soundtrack, use the same toolchain for all three masters. Keep the music identical.

### New steps, timing and languages

- The current film is 75 seconds at 30 fps, with 2,250 frames, eight chapters and 25 aligned cues per language. These are baseline values. Use the new behavior to decide the scope of future changes. The current timeline is in `chapters.mjs` and the video README.
- When retiming, also move absolute scene cuts, action and progress times, hotspot pulses, animated digits, the recap and the poster capture time (currently 5.1 seconds). Keep chapter cuts on frame boundaries. The score uses 35 bars at 112 BPM in 4/4. Its length check ties the chart to the film duration. Rework the melody, harmony and closing phrase together when changing length.
- For a different number of steps, update the progress strip, checklist indices and completion times, title, localized step counters, recap and the HTML player. Check the chapter buttons and time labels, pause boundaries, next/skip behavior, duration, captions and the player test's shortcut assumption. The shortcut currently starts the last two transfer steps.
- Use the same cue times and placement in every VTT, including the high caption over the bottom Send button. Keep the tracks continuous. The player needs embedded copies for local playback. Run `npm run captions` after edits.
- The app resolves system default to an existing language. English uses `File-Syncer.mp4`, Russian uses `File-Syncer.ru.mp4`, and the app key `sr` uses `File-Syncer.sr-Latn.mp4`. For a new language, update `appLocales`, localized helpers and text, every necessary font and width, VTT, player options, language routing, messages, embedded captions and tests. Check the app's script and fallback behavior.

## Review and delivery

- Review the English and localized masters and the exported MP4s. Look for clipping, mistranslations, changes to the grip, incorrect device roles, hidden controls and insufficient reading time. Sample moments around 1.9, 5.1, 11, 23, 27.3, 30, 36, 40.5, 44.7, 50, 56, 59, 65, 67, 69 and 73 seconds in the baseline.
- The offline player starts in English. Try `?lang=ru`, `?lang=sr` and `?lang=sr-Latn`. It should hold after Wi-Fi and steps 1–4, preserve position and captions during a language switch, and allow continuous play. The standalone MP4 plays continuously.
- For an automated player check, use Chrome and an isolated Playwright Core installation. The default Chrome path is the standard macOS app. Set `CHROME_PATH` to an alternate executable when needed. From `designs/video` use an existing tools directory or create a temporary one.

```sh
tools_dir=$(mktemp -d)
npm install --prefix "$tools_dir" --no-save --ignore-scripts playwright-core@1.65.2
NODE_PATH="$tools_dir/node_modules" npm run check:player
```

- Masters are 1080p. Each `app/assets/tutorial/<locale>/` has a 720p H.264 fast-start MP4, JPEG poster and VTT. The manifest uses app keys `en`, `ru`, `sr` with paths relative to the manifest. Keep these paths stable for the eventual player. `npm run check` checks the media and caption files, chapter times, audio equality and manifest. Compare visuals separately.
- For a standalone candidate package, run `node export.mjs /path/to/new-folder` with a fresh output path outside `designs/video` and an existing parent. Check it with `node export.mjs --check /path/to/new-folder`. The design-handoff ZIP has its own explicit allowlist. Keep tutorial delivery separate from that archive.
