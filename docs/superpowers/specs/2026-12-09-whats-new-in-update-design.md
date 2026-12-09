# What is new, in the update question: design

Approved by the owner on 2026-12-09 ("Yes, implement it this way"),
from a short design shown to them in the conversation. What the owner
said is marked **owner**; everything else is the builder's call and can
be changed.

## Why

**Owner:** "when users on the mobile phones see the new version, can we
show what appeared there in all the languages which this application
supports, like the major features. Not a big list, but just several
items what was added."

Before this, the question said only "Version 1.4.0 is available. You
have 1.3.0." What a version brings stood on its GitHub page alone, in
English.

## What it does

- **The question "Update File Syncer?" lists what is new:** under the
  sentence with the two versions, a heading **What is new** and a few
  short lines, in the language the app is shown in.
- **At most five lines, each at most 120 characters**, in English,
  Russian and Serbian. The builder writes them at each release and
  shows them to the owner before publishing (**owner** approved this).
- **The same on a phone, on Windows and on a Mac:** it is one pop-up
  for all three (**owner** approved; they had asked about phones).
- **A version with no lines** is offered as before, without the
  heading.
- **The catch, told to the owner before they approved:** the pop-up is
  drawn by the app that is already installed. The apps up to 1.4.0 show
  the version alone, whatever is published. The first list is seen when
  an app that has this (the version after 1.4.0) is offered a later
  one.

## Approaches

1. **The lines travel in the signed file** `update.json` (chosen), as
   one more field. The app already fetches this file and believes it
   only with the author's signature, so nobody else can put words into
   the pop-up, and nothing new is asked of the internet. The apps
   people have read only the three fields they know and go on updating.
2. **The app reads the release's page on GitHub.** No new field, but
   that page is English prose, is not signed, and another address would
   be asked.
3. **The lines are built into the app** and shown after the update.
   Then they are seen one version earlier, but after the decision and
   not before it: not what was asked. Left out; the owner was told.

## How

- `update.json` gets `"news": {"en": [...], "ru": [...], "sr": [...]}`.
  Written only when there are lines, so a file without them is what it
  was, byte for byte.
- `update_info.dart`: `UpdateInfo.news`, read forgivingly. A list that
  is not as it must be never stops an update: what is no text is left
  out, a line break becomes a space, a line that is too long is cut,
  lines after the fifth are dropped. `newsIn` picks the app's language,
  else English, else nothing.
- `updater.dart`, `update_parts.dart`: the view of an offered update
  carries the lines; the pop-up shows them under the version sentence.
- `l10n.dart`: one new text, the heading.
- **Where the lines are written:** `tool/whats_new.json`, by version.
  They cannot stand in `l10n.dart` with the app's other texts: they are
  read by the apps of the version *before*, out of the signed file.
  `app/tool/update_file.dart sign` takes the lines of the version it
  signs and refuses when they are missing, when one of the app's
  languages is missing, or when a line breaks the limits (`--news=none`
  signs without, for a try-out). A test wants lines for the version in
  the pubspec, so the version cannot be raised without them.
- Nothing changes in what travels between devices.

## Not done, on purpose

- The lines are not shown again after the update, and not while a
  version taken with **Update to the latest** downloads (that button
  asks no question).
- No links and no formatting in a line: plain words.

## Built

On 2026-12-09. What was seen and what was not: `docs/open-items.md`,
"What is new, in the update question".
