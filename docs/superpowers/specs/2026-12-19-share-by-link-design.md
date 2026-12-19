# Sharing a file by link: design

Asked by the owner on 2026-12-19 and approved in conversation the same
day ("Yes, let's implement it the way you recommend it. So, 1 hour max,
5 attempts, 1 time code"). What the owner said or chose is marked
**owner**; everything else is the builder's call and can be changed.

## Why

**Owner:** "one single file I want to share with another person on the
same Wi-Fi network, but those devices weren't added to my circle … I
should be able to send this link and this link would be opened through
the app or directly in the browser … person would be able to see or
download this file. Also with the pin code."

Today File Syncer sends only between the devices of one person. A friend
at the same table gets nothing from it, and asking them to install it
for one file is too much: it is in no store, and there is no published
app for an iPhone at all.

## What this changes in the owner's rules

Told to the owner before anything was built, and lifted by them for this
one feature:

- 2026-12-06: "sending by a link that a browser opens, as LocalSend has
  it, is not wanted", for the sake of security.
- 2026-12-10: "No, I don't want to send to friends."

Everything else of those rules stays: one circle per person, no list of
other people nearby, no sending between circles, no account, no server,
no internet.

## What was tried first

A throwaway page on the build Mac, opened in Chrome 159 on an Android
phone, in Chrome on the Mac and in Safari of the iPhone simulator:

- **With a certificate of our own kind** Chrome shows a whole page "Your
  connection is not private. Attackers might be trying to steal your
  information", Safari "This Connection Is Not Private … You should
  close this page."
- **Over plain HTTP** the page opens at once. LocalSend does that, and
  its protocol says why: "the unencrypted HTTP protocol is used because
  browsers reject self-signed certificates." The file then travels
  readable.
- **A page that unlocks the file itself**, with the key in the part of
  the link after `#`, opens at once too. The browser never sends that
  part: the key was in no request. The phone unlocked 400 MB in 9
  seconds, as fast as its Wi-Fi.
- Both ways over HTTP, Chrome on Android asks "File can't be downloaded
  securely: Keep or Discard?" for a PDF, a zip, a document and a HEIC
  picture, and saves a JPG, a video and a text without asking.

## Approaches

| Way | The other person sees | Can others on the Wi-Fi read it |
|---|---|---|
| A certificate of our own | a whole page of warning | no |
| Plain HTTP, as LocalSend | the page | yes |
| **The link carries a one-time key** (chosen) | the page | no, by listening |
| Only from app to app | must install File Syncer first | no |

## Goals

- A person with any phone or computer and a browser gets one or more
  files from a device with File Syncer, on the same Wi-Fi, with nothing
  to install.
- Whoever only listens to the Wi-Fi reads neither the files, nor their
  names, nor the code.
- Nothing is open by accident: what is shared is what was chosen, for an
  hour at most, and it is seen on Home while it is open.

## Not goals

- Opening the link in the app. It can come later, over the same link.
- A folder that is shared all the time. **Owner's** first idea ("copied
  to some directory, which would be publicly shared"); not built: what
  lies in it would be open long after it was forgotten.
- A QR code (**owner**: "I'm not sure about QR code though, I think just
  the code is enough").
- Sending something back to this device through the page.
- All files at once as one archive: each file has its own **Download**.

## Anti-goals

- The key of the user's own devices used for any of it.
- A change to what travels between the user's own devices.
- The code or the file's name readable on the Wi-Fi, in a log or in the
  address bar.

## What the user sees

**Getting there.** On Home, **Share by link** stands at the right of
**What to send** (a computer's small window, which has no such heading,
has it over the cards). It opens the chooser of files and then the page
below. It needs no device ticked. The same is on **Review before
sending**, as a row, for files that came from another app, were dragged
in, or were chosen first.

```
Share by link
Anyone on this Wi-Fi who has the link and the code can download it.
They need no app.

 [ photo.jpg                         4.2 MB ]

 Link   http://192.168.1.20:8766/#Jx3…          [copy]
 Code
        418 205
        Open for 59:12

 [ Send the link and the code ]      (a phone: the system's share sheet)
 [ Copy the link and the code ]

 Nobody has opened it yet.

 [ Stop sharing ]   [ Hide ]
```

- **The code is new for every link** (**owner**: "1 time code") and is
  always there. It works until the link closes, also a second time:
  people open a link first in the messenger's own little browser, where
  a download may not work, and then again in their real one.
- The line under the buttons says how it stands: nobody yet, opened,
  downloading with a percentage, downloaded, and wrong codes.
- **Hide** and the way back leave it open. Home then has a panel for it.
- **Stop sharing** closes it at once, also in the middle of a download.
- **It closes by itself** after one hour (**owner**), at the fifth wrong
  code (**owner**), and when the app is quit. What is being downloaded
  when the hour ends may finish. The page then says why it closed and
  offers **New link** for the same files.
- One link is open at a time. A second one asks whether to close the
  first.

**The other person** opens the link and gets a page in their browser's
language (English, Russian, Serbian; English for all others):

```
 File Syncer
 Someone shares a file with you
 Code  [ 418 205 ]
 [ Open ]
```

then

```
 From MacBook Pro
 photo.jpg · 4.2 MB
 (the picture itself)
 [ Download ]
```

- A wrong code says how many tries are left.
- A picture a browser can show is shown at once, up to 25 MB.
- For a kind of file that Chrome asks about, a line says to press
  **Keep**.
- A break of the Wi-Fi is bridged: the download goes on where it was.

## How it works

- **A server of its own** for as long as a link is open: plain HTTP on
  port 8766 (any free one when that is taken), in an isolate of its own,
  so that a download does not make the app stutter. Port 8765, the
  circle's certificate and everything between one's own devices are not
  touched.
- **The key of the link**: 32 bytes, after the `#`, written
  without `-` and `_` (drawn again until that is so), which a messenger
  might take for the end of a link or for markup. (Corrected after the
  review of 2026-12-19: it is the public half of an X25519 pair made for
  the link. Each visit makes a half of its own and sends it along, and
  the two give the key that seals its questions and answers. As first
  built, the 32 bytes were that key themselves, and whoever had the link
  and listened read the code as it was typed.)
- **Everything but the page itself is sealed** with XChaCha20-Poly1305:
  `POST /open` with the code, `POST /file` with the number of the file
  and the piece to begin at. A request whose seal does not open is not
  counted as a try: a stranger without the link cannot use up the five.
  The same request twice is refused, so a recorded one is worth nothing.
- **The right code** is answered with the names, the sizes and a pass, a
  second random key. Only a request with a pass gets a file, sealed with
  that pass in pieces of 256 KB.
- The page is one document with everything in it. It loads nothing from
  anywhere else, and a strict content policy forbids it to.
- In the browser the sealing is `@noble/ciphers` and `@noble/curves`
  (MIT, audited), kept in the repository as one small file. In the app it is written in Dart and
  checked against the published test vectors and against `pointycastle`:
  the packages at hand seal 13 to 24 MB a second on the Mac, our own 187.

## What it protects, and what not

- **Protected:** whoever listens on the Wi-Fi gets nothing readable but
  the page and the sizes; whoever finds the port without the link gets
  the page and nothing else; whoever has the link alone, listening or
  not, has five tries in a million; the user's own devices, whose key
  takes no part.
- **Not protected:** against somebody who changes what travels on the
  Wi-Fi, not only listens: they could hand out another page, which takes
  the link and the code. They would get that one file. Against whoever reads the
  messenger where both the link and the code were sent. Against somebody
  who fills the server's places so that nobody gets through.

## Left to the builder

The words in three languages; the look of both pages, made of what the
app already has; what is written down in Activity and in the log.

## Not known

- A real iPhone or iPad: the simulator's Safari worked, and slowly (3.6
  MB a second, which says nothing about a real one).
- How big a file a phone's browser holds. 400 MB went well on one phone.
- The built-in browsers of the messengers.
