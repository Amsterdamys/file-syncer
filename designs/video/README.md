# From phone to PC

[Watch the tutorial and switch languages](index.html)

For future edits, use the project skill [`$file-syncer-video`](../../.agents/skills/file-syncer-video/SKILL.md).
Its [production brief](../../.agents/skills/file-syncer-video/references/production.md) records the owner's choices, screen and timing dependencies, and review procedure.

An Android user takes a photo and sends it to a Windows laptop over home Wi-Fi. The walkthrough uses the light Iris interface from File Syncer 2.10.0, build 25.
All three editions run for 75 seconds at 1920 × 1080 and 30 fps, with H.264 video, the same stereo AAC music and eight chapters. Each video includes localized on-screen instructions and app controls. The matching WebVTT captions are optional.

| App language | Full HD | Captions | Poster |
|---|---|---|---|
| English (`en`) | [Video](File-Syncer.mp4) | [VTT](File-Syncer.en.vtt) | [PNG](File-Syncer-poster.png) |
| Русский (`ru`) | [Видео](File-Syncer.ru.mp4) | [VTT](File-Syncer.ru.vtt) | [PNG](File-Syncer.ru-poster.png) |
| Srpski, latinica (`sr`) | [Video](File-Syncer.sr-Latn.mp4) | [VTT](File-Syncer.sr-Latn.vtt) | [PNG](File-Syncer.sr-Latn-poster.png) |

These are the three entries in [Lang](../../app/lib/src/l10n.dart). [localeOf](../../app/lib/src/widgets.dart) selects Latin script for Serbian. The system default resolves to one of these languages. The review player accepts `?lang=ru`, `?lang=sr` and `?lang=sr-Latn` and starts in English otherwise.

Open `index.html` in a browser to follow along offline. The player pauses after
the Wi-Fi check and after each of the first four steps. Use **Replay** to see the
current step again or turn off **Pause after each step** for continuous playback.
The MP4 itself plays continuously. If your devices are already paired, check that
they are on the same Wi-Fi and skip to step 4.

| Time | Action |
|---|---|
| 0:00 | Take the photo. |
| 0:06.5 | Before you start, connect both devices to the same Wi-Fi. |
| 0:13 | **1. Install File Syncer.** Get the [Windows and Android installers](https://github.com/Amsterdamys/file-syncer#download) and allow notifications if Android asks. |
| 0:25.5 | **2. Set up your first device.** Start on your phone or PC. Choose **Set up my first device** on just one. In this example, choose **Settings → Devices → Add another device** on Windows. Keep the code visible. |
| 0:39.5 | **3. Pair the other device.** On the phone, choose **Join my devices**, enter the six digits from the PC and choose **Join devices**. Choose **Done** on both. |
| 0:51.5 | **4. Choose a photo.** Tap the laptop under **Send to** and look for the checkmark. Tap **Media**, select the photo and confirm with **Add (1)** in the illustrated Android picker. |
| 1:01.5 | **5. Send the photo.** File Syncer checks for duplicates. Verify the laptop and filename, then tap **Send 1 new file**. On Windows, open the photo in **Downloads → File Syncer**. |
| 1:12 | For your next photo, repeat steps 4 and 5. |

## What the viewer sees

The illustrations follow the [current app references](https://github.com/Amsterdamys/file-syncer/tree/6cdf3611/designs/screenshots), [setup flow](https://github.com/Amsterdamys/file-syncer/blob/6cdf3611/app/lib/src/circle_screens.dart), [localized labels](https://github.com/Amsterdamys/file-syncer/blob/6cdf3611/app/lib/src/l10n.dart) and [file review](https://github.com/Amsterdamys/file-syncer/blob/6cdf3611/app/lib/src/review_page.dart). Windows uses the same desktop controls as the Mac inside a Windows frame. The Android phone offers Files, Text, Media and Folders. Computers offer Recent, Files, Text and Folders.

Android 11 and later skip the old file access screen. The notification prompt illustrates an Android 13 or later first launch. The prompt depends on Android version and previous permission choices.

The devices use the public sample names and pairing digits. Leave the code open on your first device and use the six digits it displays.

The walkthrough assumes a first install, one computer, one new photo, automatic saving and the default Windows folder. The download page, system dialogs, permissions and picker are simplified. The Android confirmation label can vary. If the file is already present, the review and final action can differ from the example. For installation warnings, see [Install](https://github.com/Amsterdamys/file-syncer#install). The movie uses editable illustrations. No live device recordings or transfers were used.

## Edit and render

On macOS, use Node.js, npm, FFprobe and an FFmpeg build with libx264 and AAC. The lettering uses Avenir Next, Helvetica Neue and Arial. Keep the [app icon](../redesign/assets/app-icon.svg) in its existing relative location. The baseline used Node 26.11.1, npm 11.20.0 and FFmpeg 9.0.2. The Iris refresh used FFmpeg 9.1.

Run `npm ci` here on a clean checkout. Then choose the command for the task.

| Task | From `designs/video/` |
|---|---|
| See the three translations at the same second in a temporary folder | `npm run preview -- 27.3` |
| Update the embedded player captions from the VTT files | `npm run captions` |
| Replace one master and its poster after a translated visual change | `npm run rebuild -- sr-Latn` |
| Refresh the matching playback files and manifest while preserving the other languages | `npm run assets -- sr-Latn` |
| Replace all localized masters and posters after a shared change | `npm run rebuild` |
| Refresh [the project's playback package](../../app/assets/tutorial/manifest.json) | `npm run assets` |
| Check caption timing and compare the device files against the masters and manifest | `npm run check` |
| Check the offline browser player with Playwright Core and Chrome | `npm run check:player` |

### Keeping the recording for a visual change

For a visual revision with the same duration, first preserve the existing masters and playback copies. From this folder run the following commands. The two rendering commands reuse the original AAC streams at their respective bitrates. This keeps the exact performance, chords and mix even if the FFmpeg encoder has changed.

```sh
npm run captions
VIDEO_KEEP_AUDIO=1 npm run rebuild
VIDEO_KEEP_AUDIO=1 npm run assets
npm run check
```

Verify each old and new pair by comparing the output of `ffmpeg -v error -i movie.mp4 -map 0:a:0 -c:a copy -f hash -hash sha256 -`. Omit `VIDEO_KEEP_AUDIO` when changing the score or duration.

For a draft, provide your own output filenames. These examples leave the current masters in place.

```sh
npm run render -- preview.mp4
VIDEO_LANG=ru npm run render -- preview.ru.mp4
VIDEO_LANG=sr-Latn npm run render -- preview.sr-Latn.mp4
node render.mjs --still 5.1 preview.png 1280
VIDEO_LANG=ru node render.mjs --still 5.1 preview.ru.png 1280
VIDEO_LANG=sr-Latn node render.mjs --still 5.1 preview.sr-Latn.png 1280
```

The renderer replaces its output file. Without a filename it writes the selected language's master from the table above. The still command takes seconds, an output path and an optional width. Use a width divisible by 16.

- [chapters.mjs](chapters.mjs) defines the video duration, step labels and MP4 chapter times.
- [locale.mjs](locale.mjs) contains translations, line breaks and the video language setting.
- [film.mjs](film.mjs) draws the Wi-Fi diagram and the five checklists, and controls scene timing.
- [studio.mjs](studio.mjs) draws the photographer, room, cat and reusable photo.
- [devices.mjs](devices.mjs) draws the phone, laptop, app screens and touch targets.
- [draw.mjs](draw.mjs) supplies typography, color and drawing helpers.
- [sound.mjs](sound.mjs) contains the arrangement and mix. Run `node sound.mjs soundtrack.wav` to hear the music on its own.
- [render.mjs](render.mjs) streams frames to FFmpeg. No frame directory is required.
- [workflow.mjs](workflow.mjs) stages rebuilt movies or device files before updating the matching project files. [check-player.cjs](check-player.cjs) tests the offline player with an isolated browser.

When changing timing, keep the video chapters, score, captions and player chapter buttons together. The player reads WebVTT over HTTP and embeds a copy of each track in the corresponding `offline-captions` script for local playback.

## Device exports

The [device package](../../app/assets/tutorial/) contains one 1280 × 720 MP4 per language, with a keyframe at every chapter. [The exporter](export.mjs) uses the v2.2.0 playback profile (H.264 High 3.1, CRF 28, AAC-LC stereo at 96 kb/s). It preserves captions and chapter timings and generates a JPEG poster for each language. To make an independent package without replacing the project files, run `node export.mjs ../tutorial-export` with a fresh output folder. Verify it with `node export.mjs --check ../tutorial-export`.

Look up the selected app language code in `manifest.json`. The keys are `en`, `ru` and `sr`. Paths are relative to the manifest, including the `sr-Latn` folder for `sr`. Each entry includes chapter times in milliseconds, byte size and the MP4 SHA-256 checksum. [The app](https://github.com/Amsterdamys/file-syncer/blob/6cdf3611/app/pubspec.yaml) bundles these paths. Earlier checkouts can predate the native player. Check the target before building. A media refresh alone does not update installed apps.

The historical V03 walkthrough in the design checkout also contains an English playback copy. Where that folder exists, first verify that its archive matches the approved files. After refreshing English, copy the three files from `app/assets/tutorial/en/` into `designs/latest/assets/`, sync the embedded caption track with `node build.cjs --pages` in `designs/latest/`, then run `python3 package.py` and `python3 package.py --check` there. Review the changed entries and keep unrelated design work out of the archive.

## Revision record

**Iris · 2.10.0, build 25 · 6cdf3611** — The five steps, chapter cuts, soundtrack, cue times, opening scene and photo remain the same. The icon, device list, action cards, setup screens, review and progress now follow the Iris design. Two instructions changed within their existing shots. Notifications replace the obsolete file access request on current Android phones, and the first Settings tab is Devices.

**14 December 2026 · v2.2.0** — Light scheme in all three languages. Updated permissions, both setup roles, code entry, the selected device tile, the four phone actions, the system photo picker, the duplicate check and progress on both devices. Retained the opening photograph, same-Wi-Fi check, five steps, original score, eight chapters and 25 aligned cues. The native player still needs a playback check with the refreshed files.

Reviewed frames from the Full HD masters and playback copies at phone size. Verified all three masters against the original soundtrack, checked the playback manifest and chapter keyframes, and tested the offline player in Chrome on macOS. The five pauses, language changes, replay, skip, continuous playback and narrow layout passed. The English handoff copy passed playback and caption checks in both a light phone preview and a dark desktop preview. The film stays light in both.

**13 December 2026 · v2.0.0** — Approved Android-to-Windows example with the screen-facing phone, the shared Wi-Fi check, five steps and the choice of either device first. All three languages use the same animation and score. Checked all masters and device exports, synchronized captions, localized chapters, audio identity, offline language switching, pause points and narrow browser layout on macOS. The Flutter asset list was left unchanged.

## Music

“Sunny Side” is a 35-bar instrumental in D major at 112 BPM. The piano and plucked double bass carry the rhythm. Cellos and violins fill out the longer phrases.

[acoustic.flac](acoustic.flac) contains the individual instrument notes used to perform the score. The Kawai grand piano comes from the [Versilian Community Sample Library](https://github.com/sgossner/VCSL/tree/c1ea7bcc3c7309650ab0da9d15c9cd1fbc4a4c7e). The bass, cellos and violins come from [Versilian Studios Chamber Orchestra 2 Community Edition](https://github.com/sgossner/VSCO-2-CE/tree/440300901dfe9275fd84e0b7763af1f8443ae62e). Both libraries provide these recordings under [CC0](https://creativecommons.org/publicdomain/zero/1.0/). The notes were trimmed, leveled and resampled to stereo at 32 kHz. Each occupies a four-second slot in the order listed in `registers` in the score. Rendering needs no network access.
