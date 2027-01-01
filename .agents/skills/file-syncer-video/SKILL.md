---
name: file-syncer-video
description: Maintain the File Syncer animated tutorial. Use when checking the video against changed app behavior, revising a shot, text, music or translation, or rebuilding and verifying localized masters and in-app playback assets.
---

# File Syncer tutorial

Read the repository's [AGENTS.md](../../../AGENTS.md) first. Work from the repository root. The owner wants to preserve the approved film across small corrections, new features and changes to the workflow.

## Locate the change

1. Read [the production brief](references/production.md) and [the current walkthrough](../../../designs/video/README.md). Inspect the relevant time in `designs/video/index.html` or the corresponding master. Check `git status --short` and preserve any existing edits and the last good outputs before replacing them.
2. Determine which version the user wants to demonstrate. Check the target's README, app code and labels. The current film illustrates **2.10.0 (build 25), light Iris**. A checkout can be older than the film. Compare the dates and target tag of the screenshot collection before changing controls. For a requested working-tree feature, inspect local changes too. Compare the actual UI and actions against the relevant chapters. Preserve unaffected scenes.
3. Identify each affected instruction, screen, button, cursor or tap, completion state, caption and player label. For a small edit, keep the timings. For a new flow, update the shared timeline and the dependent files listed in the brief. Use the app's translations for controls.

## Make and review the change

Run these commands in `designs/video/`. Use the existing Node canvas renderer and FFmpeg. On a clean checkout run `npm ci` with the checked-in lockfile. Keep temporary dependencies, review images and candidate exports outside the project.

| Need | Command |
|---|---|
| Check current playback files without changing them | `npm run check` |
| Inspect a changed moment in all languages | `npm run preview -- 27.3` (replace with seconds from the start) |
| Sync edited VTT tracks into the offline player | `npm run captions` |
| Rebuild just the affected rendered language | `npm run rebuild -- ru` or substitute `en` or `sr-Latn` |
| Rebuild all three movies and posters after a shared change | `npm run rebuild` |
| Refresh just one language in the playback package | `npm run assets -- ru` or substitute `en` or `sr-Latn` |
| Refresh the entire playback package from the masters | `npm run assets` |
| Verify the refreshed package | `npm run check` |
| Exercise the interactive player in Chrome | `npm run check:player` with the optional tools in the brief |

For a design-only update with unchanged timing, use `VIDEO_KEEP_AUDIO=1 npm run rebuild` and `VIDEO_KEEP_AUDIO=1 npm run assets`. These copy the approved audio from each existing file. Check that each audio hash matches its pre-edit value as described in the [video guide](../../../designs/video/README.md#keeping-the-recording-for-a-visual-change). For new music or duration, regenerate the score with the standard commands.

Preview before rebuilding. Look at the start, action and result of changed steps in each affected language. Read the exported video at phone size. The preview command prints a temporary folder with the images. A captions-only change needs caption sync and refreshed assets. A change confined to player controls needs a browser check. Shared picture or music changes need every language rendered with the same timeline and soundtrack.

`rebuild` and `assets` stage outputs before copying the selected files into the project. For a candidate-only request, use the [single render commands](../../../designs/video/README.md#edit-and-render) with explicit temporary filenames. Never use a master path for a draft. When a batch fails, fix the cause and repeat the affected batch. Check that the last good set is intact.

## Finish

- Check the changed frames and matching captions, chapter jumps, setup pauses, replay, skip and language switches. Review the audio when music or timing changed. Record actual coverage. Browser and FFmpeg checks do not establish native device playback.
- Keep [the video notes](../../../designs/video/README.md) current with the target version, changed steps, timing, locales, checks and remaining limitations. When the owner approves a new production preference or the workflow changes, update this skill or the brief in the same change.
- Keep the [editable film](../../../designs/video/) and [device package](../../../app/assets/tutorial/) separate. Flutter bundling, the native player, installation and releases are separate work. Avoid live settings, pairing codes and private screenshots. Report the outputs and their verification. Follow the repository rules for commits and publishing.
