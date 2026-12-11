# Encryption between the devices: design

Written on 2026-12-11 from the conversations with the owner on
2026-12-06 and 2026-12-10, and from an experiment on the build Mac on
2026-12-10. Read by an independent builder the same day ("What a
reviewer asked", at the end). **Approved by the owner on 2026-12-11
("approved"); nothing is built yet.** Building starts after 1.6.0.
What the owner said or chose is marked **owner**; everything else is the
builder's call and can be changed.

## Why

**Owner** (2026-12-06): "I would like my app to have security focus",
and "Encryption is a good idea."

Today (`docs/decisions.md`, "Security"):

- Everything travels as plain HTTP. Someone on the same Wi-Fi who
  records the traffic can read the files and texts, and can reuse a
  recorded request's bearer to send to the device.
- The six-digit code is not a secret. Anyone with the published app can
  work it out from the tag a device announces, or try all million
  codes, and then send to the device.
- The token built into the app protects nothing among the users of the
  published app: anyone can take it out of the app file.

## What it protects, and what not

**Goals**

- Nobody on the network can read what is sent: the files, the text, the
  names of the files.
- Nobody without the key of a person's devices can send to one of them,
  pose as one of them, or join them. Listening to the network gives no
  way to work out the key or the six digits.
- Big files keep their speed, progress, **Cancel** and everything a send
  does today.
- Adding a device stays as easy as typing today's code: six digits,
  once.

**Not goals**

- Sending to somebody else's devices (**owner**: "No, I don't want to
  send to friends").
- A device in two circles at once. Only the door is left open: what a
  device announces names its circle (below).
- Removing one device from the circle while the others keep the key.
  A lost device means a new key (below).
- Protecting files once they are saved, or the key on a device that is
  stolen and unlocked.
- Hiding from the network that a device runs File Syncer, its name, or
  which devices belong together (they announce the same tag, as today).
- Hiding how much is sent and when. Each file travels on a connection
  of its own, so the amount of traffic tells a file's size, and a
  text's length, roughly. Padding would slow every send.
- Telling one's own devices apart by their keys: all of them hold the
  same key, so one of them could pose as another. They are all the
  person's own.

**Anti-goals: what would make it a failure even if it works**

- A weaker way in for convenience: a permanent code, or carrying today's
  code over to the new version (**owner** chose against it, below).
- Old and new versions talking in a weakened mode.
- An account, a server, or the internet for any of it.
- Files arriving slower than the Wi-Fi carries them.

## What the user sees

### Words

- **Your devices**: the circle. One per person; a device is in exactly
  one (**owner**).
- **The key**: never shown. The six digits are only for adding a device
  and open nothing afterwards.

The words in the app (English, Russian, Serbian) are the builder's to
write, in the style of the ones there are; the sketches below say what
each screen does.

### The first start

As today, nothing else shows until it is answered:

```
Connect your devices
Your devices share a key that only they know.
[ This is my first device ]
[ Add to my devices       ]
```

- **This is my first device** makes a new key at once. Nothing to show
  or remember.
- **Add to my devices** asks for the six digits that a device which is
  already in shows under **Add a device** (below), and joins.

### Adding a device

**Owner:** a new device is added from a device that is already in.

On a device that is in (in the settings on a phone, in the window on a
computer, where the code is today):

```
Add a device
On the new device, choose "Add to my devices" and type:
        418 205
Open for 4:52
[ Cancel ]
```

- The digits are new each time and work only while this is open
  (**owner**, from their retelling: "the six digits work only while
  **Add a device** is open"). It closes after five minutes, after a
  device was added, after three wrong tries, or with **Cancel**.
- On the new device: **Add to my devices**, the six digits, done. Both
  then say "Added: Pixel 8" (the new device's name), and the new device
  sees all the others at once.
- **Wrong digits:** "The code didn't match. Check the six digits on your
  other device." After three wrong tries the open device closes **Add a
  device** and says so; it is opened again for new digits.
- **A device that already has others** asks first: "This device will
  leave its 2 devices and join the new ones." (the trap the owner was
  told of: adding the wrong way round).

### Sending and receiving

Nothing changes on the screen. Every send is encrypted; there is no
switch and no sign for it. **Ask me first**, the folder, the popups and
the waiting stay as they are.

### A lost device

**Owner** was told: a lost device means a new key, and joining the
others again. In the settings: **Start over with a new key** (the words
are the builder's): "Every other device will have to be added again." It makes a
new key; then each device that is still there is added with **Add a
device**. The lost one keeps the old key, which nobody uses any more.

### The day the encrypted version arrives

- **It is 2.0.0, and it does not talk to the versions before it**
  (told to the owner). Every device has to be updated. Before then, the
  owner is told, as rule 5 of `AGENTS.md` asks.
- **Every device is added again by hand, once** (**owner**: chosen over
  carrying today's code over by itself, which would let someone on the
  same network slip in during the first days). After the update each
  device shows the first start again.
- **A device of one's own that still has the old version** is listed as
  "Pixel 8: update File Syncer there" and cannot be chosen. The new
  version keeps today's code for this alone: it recognises the old
  announcements by their tag, and never sends to them. (Builder's
  call, so that a person who updated one device first is told why the
  others are gone.) A device that never had a code, or whose code
  changed, is simply not found.
- **The lines of what is new** for 2.0.0 say both: update every device,
  and add each one again once. The owner sees them before publishing.

## Approaches

The ways it could be built, as talked through with the owner on
2026-12-10.

1. **One shared key for all of a person's devices, and TLS between
   them** (chosen). Each device makes, from the key, the same
   certificate; a device accepts a connection only from that
   certificate, and a request only with a bearer made from the key.
   One key to carry, adding once through any device. The **owner**
   chose the shared key and circles; TLS is the builder's call,
   settled by the experiment.
2. **A key pair per device**, trusted pair by pair, or with a circle
   built on top. Would allow sending to somebody else's device without
   letting it into one's own devices. More to build, more to add by
   hand. Not taken: the owner does not want to send to friends.
3. **Our own encryption of each piece over today's HTTP.** No
   certificates, but our own code in the most delicate place, and too
   slow: the app's encryption package sealed 13 to 24 MB a second on the
   build Mac, below the owner's Wi-Fi (42 MB a second), and a phone is
   slower. Not taken.

For adding a device, two ways were put to the owner: the digits valid
only while **Add a device** is open on a device already in, with a
password handshake (taken), or a permanent code as today, which gives a
stranger on the network guesses to try.

## How

### The key

- 32 random bytes from the system's secure random source, made by
  **This is my first device** and **Start over with a new key**,
  received by **Add to my devices**.
- Kept in the app's settings file, as the code is today, with the file
  readable by the user only (on a phone the app's own storage).
  Builder's call: the system's key stores (Keychain, Android Keystore,
  Windows' protected storage) were weighed and left out for now. A Mac
  build that is signed anew at each update would make the Keychain ask
  the user at every update, and on a computer anything the user runs
  can read either.
- Everything else is made from the key with HKDF-SHA256 and a label of
  its own, so that one value tells nothing about another:
  - **the tag** that is announced (16 hex characters), by which a device
    lists only its own devices, as with the code today;
  - **the bearer** that every request carries inside the encrypted
    connection, as today's bearer;
  - **the certificate's key pair** (P-256 in the experiment), the same
    on every device of the circle, and from it a self-signed
    certificate.

### Finding each other

- The service type `_screensync._tcp` and the port 8765 stay (rule 4).
  On the port now speaks TLS.
- The announcement holds `name` as today, `v=2`, `circle` (the tag), and
  `join=1` while **Add a device** is open. It no longer holds `code`.
  Nothing made from the six digits is ever announced or sent as it is: six
  digits can be tried in a moment against anything made from them.
- **Asking** (`GET /who`) stays, inside TLS, and answers with the tag in
  place of the code's tag, and `join` while **Add a device** is open. A
  device with a key keeps only the answers from a certificate of its
  circle. A device that is being added takes any certificate for this
  question, so that adding works also on a network that does not carry
  announcements (which is why asking exists).
- A version from before (no `v=2`, a `code` tag) is shown only as "update
  File Syncer there" when its tag is that of the old code this device
  had; otherwise it is ignored.

### Every connection

- **The receiver** listens with TLS (`HttpServer.bindSecure`) and the
  circle's certificate. **The sender** accepts the connection only when
  the certificate's public key is the circle's: the certificate is read
  properly (its SubjectPublicKeyInfo compared), not searched for the
  bytes as the experiment did. Names, dates and the system's trusted
  roots play no part.
- **Inside**, today's protocol unchanged: offer, checking, uploads,
  done, stopping, `atOnce`, the time limits, the progress. The bearer is
  the one made from the key.
- **The circle is named in what is announced**, the tag beside the
  port, and not in the requests: a certificate is shown before the first
  header arrives, and Dart's TLS server cannot choose one by what the
  other side names in its greeting. A later version that puts a device
  in two circles would listen on a port of its own for the second
  circle, with that circle's certificate, and announce it with its tag.
  Nothing that travels today stands in the way.
- TLS 1.3, or 1.2 with ephemeral key exchange where 1.3 is missing, so
  that a recorded connection cannot be read later even with the key.
- **Big files** go as today, in TLS's own records; nothing is held in
  memory beyond what is today. The experiment moved 145 MB a second
  with both ends on the build Mac (plain HTTP 2510 MB a second).

### Adding a device

The open device (A) and the new one (B), both on the same network:

1. A makes six random digits, shows them, announces `join=1`, and says
   `join` when asked (`/who`).
2. B, with the digits typed, finds the devices that say `join`, by their
   announcement or by asking, and connects to them over TLS without
   checking the certificate (it does not have the key yet). With each it runs a
   password handshake: SPAKE2 (RFC 9382) on P-256, with the digits as
   the password and both devices' ids in it. **B tries three devices at
   most for one typing of the digits;** usually there is one.
3. **B proves first** that it has the handshake's result. A checks that
   proof before it shows any of its own; only then does A prove its
   side and send the key (and nothing else of the circle), sealed with
   the handshake's result. B checks A's proof, keeps the key, throws away
   the one it had, if any, and announces the new tag.
4. **A counts every handshake that does not end with the key handed
   over,** also one that was dropped halfway. At the third,
   **Add a device** closes. One handshake runs at a time.

What a stranger gets: a listener, nothing from which the digits could
be tried offline. Who poses as a new device, one guess per handshake
with A, three before **Add a device** closes. Who poses as an open
device (announcing `join` itself), one guess per handshake that B makes
with it, three at most. Each guess is one in a million. A right guess
for the fake open device would give it the digits to use on the real
one; the two limits keep that at six in a million for one opening of
**Add a device**.

### The update to 2.0.0

- The settings lose the code's job: `codeChosen` false brings the first
  start back; the code is kept only to recognise devices with the old
  version (above).
- The update itself does not change: the version file and its
  signature, the download over HTTPS.
- All three published apps, and the iPhone and iPad app on the owner's
  iPad, get 2.0.0 the same day.

### What is built on

- `cryptography` (in the app already): random bytes, HKDF, HMAC, the
  sealing of the key at adding.
- `pointycastle`: the P-256 arithmetic of the certificate's key and of
  SPAKE2.
- The certificate: `basic_utils`, as in the experiment, or a few lines
  that write it; the builder's choice.
- No native code: Dart's TLS (BoringSSL inside Dart) on every system.

### Tests

Test first, as always (rule 9). Among them:

- what is made from the key, against values written down once;
- SPAKE2 against the test values of RFC 9382;
- a receiver and a sender in `protocol`/`receiver` tests over TLS: a
  device of the circle gets through, one of another circle and one with
  no key do not, a version-1 request gets nothing;
- adding: right digits, wrong digits, the third wrong try, a handshake
  dropped halfway (it counts), the five minutes, two new devices at
  once, adding the wrong way round, a fake open device (B stops after
  three), finding the open device by asking alone;
- the screens in three languages, as every screen.

**On real devices, before the rest is built:** the speed of TLS on the
HONOR with a release build, against the 42 MB a second of the owner's
Wi-Fi. If it is far below, the owner hears it before anything else is
built.

## Not done, on purpose

- Sending to other people's devices, a device in two circles, removing
  one device without a new key (above).
- The system's key stores (above).
- A sign on the screen that a send is encrypted: every send is.
- Hiding the device's name from the network.

## Risks

- **TLS on a phone may be slower than the Wi-Fi.** Not measured yet; the
  first thing to measure.
- **SPAKE2 is written by us**, on a known package's arithmetic, in the
  one place where a mistake lets a stranger in. The RFC's test values,
  the three-try limit and the five minutes keep it small; a review by
  somebody else before it is published.
- **Everyone has to update at once.** Somebody who updates one device
  and not the others sees them as "update File Syncer there"; somebody
  who updates nothing keeps working with the old version among their own
  devices.

## What a reviewer asked

An independent builder read this design on 2026-12-11 and had no
question for the owner. They found four places where the text promised
more than the design did; each was settled as the builder's call:

- **The guesses at adding** were more than three: a stranger could
  announce several fake open devices and get a guess from each, and a
  new device could drop a handshake after the open device's proof
  without it being counted. Now B tries three devices at most, proves
  first, and A counts every handshake that does not end with the key
  handed over ("Adding a device").
- **Adding needed the announcements,** which some networks do not
  carry. Now `/who` says `join` too ("Finding each other").
- **A header cannot name the circle** in time to choose the
  certificate. Now the announcement names it, and a second circle would
  get a port of its own ("Every connection").
- **The sizes of the files cannot be hidden** by TLS alone; the goal
  now says names and contents ("Not goals").

## What it goes out as

Version 2.0.0, after 1.6.0 (sending to several devices). As always: a
test version on the owner's devices first, numbered below the release;
published only at the owner's word, with the lines of what is new shown
to them before.
