# Encryption between the devices: implementation plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Everything between a person's devices travels encrypted and only their own devices can reach each other, with a device added by six digits that work only while **Add a device** is open.

**Architecture:** One 32-byte key per circle, kept in the settings. Everything else is derived from it with HKDF-SHA256: the announced tag, the bearer, and a P-256 key pair that every device of the circle shares. Each device makes a self-signed certificate from that key pair. The receiver listens with TLS (`HttpServer.bindSecure`); the sender accepts only a certificate that holds the circle's public key. Today's protocol runs unchanged inside. A new device gets the key over a SPAKE2 handshake (RFC 9382) keyed by the six digits.

**Tech Stack:** Dart and Flutter as today; `dart:io` TLS (BoringSSL); `crypto` (already in `protocol`) for HMAC and HKDF; `pointycastle` for P-256, AES-GCM and ASN.1; `basic_utils` for writing the certificate.

**Spec:** `docs/superpowers/specs/2026-12-11-encryption-design.md` (approved by the owner on 2026-12-11). Read it before any task; this plan only adds the decisions the spec leaves to the builder.

## Global Constraints

- Start on a branch `encryption`, from `main`, after 1.6.0 (sending to several devices) is merged and released. Do not push or merge unless the owner asks (rule 11).
- It goes out as **2.0.0**, a hard cut: 2.0 neither finds nor talks to 1.x, except to show a device of one's own with the old version as "update File Syncer there".
- Frozen (rule 4): service type `_screensync._tcp`, port `8765`, package and bundle ids. TLS now speaks on port 8765.
- Announcement TXT: `name` (as today), `v` = `2`, `circle` = the tag, `join` = `1` only while **Add a device** is open. No `code`.
- The key: 32 bytes from `Random.secure()`, stored base64url without padding under `key` in the settings file. It is a secret like the token (rule 1): never printed, logged, committed or put into a test's output. The same goes for the six digits of **Add a device**.
- Derived with HKDF-SHA256 (empty salt) from the key: the tag (info `file syncer tag`, 8 bytes, lowercase hex), the bearer (info `file syncer bearer`, 32 bytes, hex), the certificate scalar (info `file syncer certificate`, 40 bytes, as a big-endian integer `mod (n−1) + 1`, n the P-256 order).
- Adding: the digits work for **5 minutes**. Every handshake that does not end with the key handed over counts, a dropped one too, and the third closes **Add a device**. One handshake runs at a time; a handshake that is not finished within **20 seconds** counts as dropped. The new device proves first. It tries **3** adding devices at most for one typing of the digits.
- SPAKE2 per RFC 9382, the P-256/SHA-256/HKDF/HMAC suite, with the design's names: **A is the adding device, B the new one**, each with its device id (UTF-8) as identity. B's share travels first, in its request; A answers with its share and no proof; B proves first. The password scalar is `w = HKDF-SHA256(ikm: UTF-8 digits, info: "file syncer join password", 40 bytes) mod n`. The key travels sealed with AES-128-GCM under `Ke`, with a random 12-byte nonce and AAD `file syncer key`.
- The six digits are made, read and shown with what the code uses today: `newCode`, `cleanCode`, `spacedCode` in `protocol.dart`.
- TLS: both contexts set `minimumTlsProtocolVersion = TlsProtocolVersion.tls1_2`. BoringSSL then speaks TLS 1.3, or 1.2 with ECDHE, the only key exchange an ECDSA certificate allows, so a recorded connection cannot be read later.
- Builder's calls that differ from the design's text:
  - HKDF and HMAC come from `crypto` (synchronous, already in `protocol`), and AES-GCM from `pointycastle`, not from `cryptography` (asynchronous, only in the app).
  - The first start comes back because there is no key, not by setting `codeChosen` to false. `codeChosen` keeps saying whether the old code was the user's, for the "update File Syncer there" hint.
- Every user text lives in `app/lib/src/l10n.dart` in English, Russian and Serbian (Latin script); Russian and Serbian run up to twice as long (rule 7).
- Test first (rule 9). All three suites pass and all three analyzers are clean at every commit.
- Public repository (rule 2): tests and documents use sample names ("Pixel 8", "MacBook Pro", "iPad") and made-up digits (`418205`), never a real code, key, address or device name.
- Do not touch the owner's devices or settings without their word (rules 3, 6). A change to what travels between devices: tell the owner first, update all devices together (rule 5).
- Commits say what changed for the user, use the noreply address, and end with the co-author line the session gives.

## Review Focus

The cases the spec implies but no task's tests would reach by themselves, most likely first; each has its test in the task named:

1. **The key changes while the other device keeps an idle connection from before** (Start over, or joining). The next send must reconnect and check the new certificate, not reuse the old connection. Tests in Task 6 (a new key, a new connection) and Task 8 (a send after `startOver` on both).
2. **The app is ended by the system while Add a device is open** (Android does this). After a restart nothing is open, and the new device hears "No device is adding right now". Test in Task 8.
3. **Two of one's own devices have Add a device open at once.** The new device joins once and stops; the other host is left as it was. Test in Task 8 (`Joiner`).
4. **A 1.x device still sends plain HTTP to port 8765.** The 2.0 receiver drops it without an error line that quotes the request, and keeps serving TLS. Test in Task 5.
5. **A settings file written by 1.x** (code, `codeChosen`, no key). It brings the first start, keeps the chosen devices and keeps the code for the "update File Syncer there" hint. Test in Task 8.

---

### Task 0: Measure TLS on a real phone (gate)

The spec makes this the first thing: TLS on a phone may be slower than the Wi-Fi. Nothing else is built before the owner has the numbers.

**Files:** none in the repository; nothing here is committed.
- A throwaway Flutter app outside the project (the session's scratch folder), package id `dev.screensync.tlsprobe`, release build, signed with the build Mac's debug key (it is not File Syncer).
- Its certificate is a throwaway P-256 one made once with `openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -nodes -days 2 -subj /CN=probe` and pasted in as text.
- Its clients take any certificate (`badCertificateCallback` true): this measures speed only.
- A small Dart client on the Mac, in the same scratch folder, uploads to the phone.

- [ ] **Step 1: Ask the owner** whether a small measuring app may go on the HONOR for about ten minutes and be removed afterwards. Go on only at a yes. Installing anything on the owner's phone without asking is not allowed.
- [ ] **Step 2: Build and install it.** On start it measures, then shows the results and writes them to the log (`adb logcat`):
  - (a) TLS and plain HTTP within the phone (server and client in the app, 1 GB each, in MB/s);
  - (b) a TLS and a plain server on ports 8790/8791. The Mac's client uploads 1 GB to each over the Wi-Fi: Mac → phone, both ways compared;
  - (c) the phone uploads 1 GB to a TLS and a plain server on the Mac: phone → Mac.
- [ ] **Step 3: Gate.** Go on when TLS is within 10% of plain in (b) and in (c). Otherwise stop, tell the owner the numbers and wait for their word.
- [ ] **Step 4: Remove it** with `adb uninstall dev.screensync.tlsprobe` (this probe only; never File Syncer). Write the numbers into `docs/decisions.md` ("Security", the line "Measured…") and commit:

```bash
git add docs/decisions.md
git commit -m "Documents: how fast encryption is on the HONOR"
```

---

### Task 1: HKDF and the circle key

**Files:**
- Create: `protocol/lib/circle.dart`
- Modify: `protocol/pubspec.yaml` (add `pointycastle: ^3.9.1`, `basic_utils: ^5.7.0`)
- Test: `protocol/test/circle_test.dart`

**Interfaces:**
- Produces:
  - `Uint8List hkdfSha256(List<int> ikm, {List<int> salt = const [], required List<int> info, required int length})` (RFC 5869, synchronous, on `crypto`'s HMAC).
  - `class CircleKey` with:
    - `CircleKey(List<int> bytes)`, which throws `ArgumentError` unless it gets 32 bytes;
    - `factory CircleKey.random([Random? random])`;
    - `static CircleKey? decode(String text)` and `String encode()` (base64url without padding);
    - `final Uint8List bytes`, `String get tag`, `String get bearer`, `BigInt get certificateScalar`;
    - `bool operator ==` / `hashCode` on the bytes.
  - `const kVersionKey = 'v'`, `const kVersion = '2'`, `const kCircleKey = 'circle'`, `const kJoinKey = 'join'`, and `final BigInt p256Order`.

- [ ] **Step 1: Write the failing tests**

```dart
test('HKDF gives RFC 5869 case 1', () {
  expect(hex(hkdfSha256(List.filled(22, 0x0b), salt: List.generate(13, (i) => i),
      info: List.generate(10, (i) => 0xf0 + i), length: 42)),
    '3cb25f25faacd57a90434f64d0362f2a2d2d0a90cf1a5a4c5db02d56ecc4c5bf34007208d5b887185865');
});
test('the tag, the bearer and the certificate scalar of a key', () {
  final key = CircleKey(List.generate(32, (i) => i));
  expect(key.tag, '78302caa03f90279');
  expect(key.bearer, '577accddaec8fe7ad65daf687b06c9f70dad2c75a4270292a9c8857671283dac');
  expect(key.certificateScalar, BigInt.parse('3e243a2b0ab2a37011a0134e81f23f1c338679ea62833cb83c5729ceb15f67df', radix: 16));
});
test('another key, another tag', () {
  expect(CircleKey(List.filled(32, 0xff)).tag, 'e341b17d9ac9b568');
});
test('a key survives encode and decode; anything else decodes to null', () {
  final key = CircleKey.random();
  expect(CircleKey.decode(key.encode()), key);
  expect(CircleKey.decode(''), isNull);
  expect(CircleKey.decode('abc'), isNull);           // not 32 bytes
  expect(key.encode().contains('='), isFalse);
});
test('only 32 bytes make a key', () {
  expect(() => CircleKey(List.filled(31, 1)), throwsArgumentError);
});
```

- [ ] **Step 2: Run them to see them fail**: `cd protocol && dart test test/circle_test.dart`. Expected: they do not compile (no `circle.dart`).
- [ ] **Step 3: Implement** `protocol/lib/circle.dart`, exported from `protocol/lib/protocol.dart`. The derivations are listed under Global Constraints.
- [ ] **Step 4: Run** `cd protocol && dart test && dart analyze`. Expected: all pass, no issues.
- [ ] **Step 5: Commit**

```bash
git add protocol/lib/circle.dart protocol/lib/protocol.dart protocol/pubspec.yaml protocol/pubspec.lock protocol/test/circle_test.dart
git commit -m "The key that a person's devices share, and what is made from it"
```

---

### Task 2: The circle's certificate, and the check that a certificate is the circle's

**Files:**
- Create: `protocol/lib/certificate.dart`
- Test: `protocol/test/certificate_test.dart`

**Interfaces:**
- Consumes: `CircleKey` (Task 1).
- Produces:
  - `class CircleIdentity` with:
    - `static CircleIdentity of(CircleKey key)`;
    - `final Uint8List publicPoint` (65 bytes, uncompressed), `final String certificatePem`, `final String privateKeyPem`;
    - `SecurityContext serverContext()`, built with `withTrustedRoots: false` and the chain and key from the two PEMs.
  - `bool holdsCircleKey(Uint8List certificateDer, CircleIdentity identity)`: `true` only when the certificate's SubjectPublicKeyInfo is id-ecPublicKey on prime256v1 with exactly `identity.publicPoint`. Names, dates and the signer play no part. `false` for anything that does not parse.

- [ ] **Step 1: Write the failing tests**

```dart
final key = CircleKey(List.generate(32, (i) => i));
test('the public key of the test key', () {
  expect(hex(CircleIdentity.of(key).publicPoint),
    '04cdac2c386cef58bb3fd7234a26cab2165e3eaa1749a221cca345137ea5ca89ed35b018deae840c601219032106441992dfb3d3301327319c03dde61fa2e67d01');
});
test("a certificate made from the key holds it; another circle's does not", () {
  final mine = CircleIdentity.of(key);
  final theirs = CircleIdentity.of(CircleKey(List.filled(32, 0xff)));
  expect(holdsCircleKey(derOf(mine.certificatePem), mine), isTrue);
  expect(holdsCircleKey(derOf(theirs.certificatePem), mine), isFalse);
});
test('the key counts, not the names or the dates', () {
  // A certificate for the same key pair with CN "Somebody" and one day of validity.
  expect(holdsCircleKey(otherNamesSameKey(key), CircleIdentity.of(key)), isTrue);
});
test('garbage is not a certificate', () {
  expect(holdsCircleKey(Uint8List.fromList(List.generate(300, (i) => i)), CircleIdentity.of(key)), isFalse);
});
test('TLS: a client that checks with holdsCircleKey reaches its circle and refuses another', () async {
  // HttpServer.bindSecure(loopback, 0, mine.serverContext()) answering "ok";
  // HttpClient(context: SecurityContext(withTrustedRoots: false))
  //   ..badCertificateCallback = (c, h, p) => holdsCircleKey(c.der, identity)
  // with identity = mine: the body is "ok"; with theirs: throws HandshakeException.
});
```

- [ ] **Step 2: Run** `cd protocol && dart test test/certificate_test.dart`. Expected: does not compile.
- [ ] **Step 3: Implement** `protocol/lib/certificate.dart`. The key pair comes from `key.certificateScalar` with pointycastle. Write the certificate with `basic_utils` (`X509Utils.generateEccCsrPem`, then `generateSelfSignedCertificate`, CN `File Syncer`, 36500 days), as the 2026-12-10 experiment did. Parse with pointycastle's `ASN1Parser`: Certificate → tbsCertificate → its SubjectPublicKeyInfo, at index 6 with the `[0]` version, else 5. Then compare the algorithm OIDs (1.2.840.10045.2.1, 1.2.840.10045.3.1.7) and the BIT STRING after its unused-bits byte. Do not search the bytes, as the experiment did.
- [ ] **Step 4: Run** `cd protocol && dart test && dart analyze`. Expected: all pass, no issues.
- [ ] **Step 5: Commit**: `git commit -m "A certificate that every device of a circle makes from its key, and the check for it"` (with the files above).

---

### Task 3: SPAKE2

**Files:**
- Create: `protocol/lib/spake2.dart`
- Test: `protocol/test/spake2_test.dart`

**Interfaces:**
- Consumes: `hkdfSha256`, `p256Order` (Task 1).
- Produces:
  - `BigInt joinPassword(String digits)` (Global Constraints).
  - `class Spake2`:
    - `Spake2.a({required BigInt w, required List<int> idA, required List<int> idB, Random? random, @visibleForTesting BigInt? secret})` and the same for `Spake2.b`;
    - `Uint8List get share` (uncompressed point);
    - `Spake2Keys finish(Uint8List peerShare)`, which throws `FormatException` for a point not on the curve or the point at infinity.
  - `class Spake2Keys { final Uint8List ke, ka, kcA, kcB, macA, macB; }`.

- [ ] **Step 1: Write the failing tests.** Copy every P-256 vector of RFC 9382, Appendix B, verbatim into the test. For each, assert:
  - `Spake2.a(w, idA, idB, secret: x).share == pA` and `Spake2.b(…, secret: y).share == pB`;
  - `a.finish(pB)` and `b.finish(pA)` both give the RFC's `Ke`, `Ka`, `KcA`, `KcB`, `MAC_A` and `MAC_B`.

  Then:

```dart
test('the password of the digits', () {
  expect(joinPassword('418205'),
    BigInt.parse('8e6c721d0e115aff267aeb83a157fc539b801b63b4448e84539e296f45690107', radix: 16));
});
test('other digits, other proofs', () {
  final a = Spake2.a(w: joinPassword('418205'), idA: utf8.encode('a1'), idB: utf8.encode('b2'));
  final b = Spake2.b(w: joinPassword('418206'), idA: utf8.encode('a1'), idB: utf8.encode('b2'));
  expect(a.finish(b.share).macA, isNot(b.finish(a.share).macA));
});
test('a point not on the curve and the point at infinity are refused', () {
  // 65 bytes 0x04 + 64 zero bytes; and a single 0x00 byte.
});
```

- [ ] **Step 2: Run** `cd protocol && dart test test/spake2_test.dart`. Expected: does not compile.
- [ ] **Step 3: Implement** per RFC 9382, section 4 (the transcript TT, `Hash(TT) = Ke ‖ Ka`, the confirmation keys from HKDF with info `ConfirmationKeys` and an empty AAD, MACs over TT). Take M and N for P-256 from section 6 and check them against the RFC's text. Cofactor 1. Use pointycastle's `ECDomainParameters('prime256v1')` for the point arithmetic.
- [ ] **Step 4: Run** `cd protocol && dart test && dart analyze`. Expected: all pass, no issues.
- [ ] **Step 5: Commit**: `git commit -m "The password handshake that adds a device: SPAKE2, checked against its RFC"`.

---

### Task 4: Adding a device, without the network

**Files:**
- Create: `protocol/lib/join.dart`
- Test: `protocol/test/join_test.dart`

**Interfaces:**
- Consumes: `CircleKey` (Task 1), `Spake2`, `joinPassword` (Task 3), `Peer` and `newCode` (existing).
- Produces:
  - Constants: `kJoinOpenFor = Duration(minutes: 5)`, `kJoinTries = 3`, `kJoinStepTimeout = Duration(seconds: 20)`, `kJoinHostsToTry = 3`, and the segments `kJoinSegment = 'join'`, `kJoinStartSegment = 'start'`, `kJoinFinishSegment = 'finish'`.
  - JSON keys: `share`, `session`, `confirm`, `nonce`, `sealed`, plus the existing `kFromKey` and `kWhoKey`.
  - Errors: `class JoinClosed`, `class JoinBusy`, `class JoinNoMatch` (all `implements Exception`).
  - `enum JoinHostState { open, added, tooManyTries, expired, cancelled }`.
  - `class JoinHost`:
    - `JoinHost({required String digits, required Peer me, required CircleKey key, DateTime Function() now = DateTime.now, Random? random})`;
    - `JoinHostState get state`, `Peer? get added`, `int get failures`, `DateTime get closesAt`;
    - `JoinStart start(Peer from, Uint8List share)` and `JoinFinish finish(String session, Uint8List confirm)`;
    - `void tick()` (settles timeouts and expiry), `void cancel()`.
  - `class JoinStart { final String session; final Uint8List share; Map<String, Object> toJson(); static JoinStart? fromJson(Object? json); }`, with no proof in it.
  - `class JoinFinish { final Uint8List confirm, nonce, sealed; toJson(); fromJson(); }`.
  - `class JoinGuest`:
    - `JoinGuest({required String digits, required Peer me, required Peer host, Random? random})`;
    - `Uint8List get share` and `Uint8List confirmFor(JoinStart reply)`;
    - `CircleKey open(JoinFinish reply)`, which throws `JoinNoMatch` when the host's proof or the seal is wrong.

- [ ] **Step 1: Write the failing tests**, with `Peer(id: 'a1b2c3d4e5f60011', name: 'Pixel 8')` as the guest and `Peer(id: 'c0ffee0000000001', name: 'MacBook Pro')` as the host, and a clock the test moves:
  - `right digits hand the key over`: `guest.open(host.finish(s.session, guest.confirmFor(s)))` equals the host's key; `host.state == JoinHostState.added`; `host.added!.name == 'Pixel 8'`.
  - `the start reply carries no proof of the host`: `JoinStart.toJson()` has no `confirm` key.
  - `wrong digits are refused and counted`: the guest has `'418206'`, `finish` throws `JoinNoMatch`, `failures == 1`, `state == open`.
  - `the third failure closes it`: three times wrong; `state == tooManyTries`; a fourth `start` throws `JoinClosed`.
  - `a handshake dropped halfway counts`: `start`, then the clock +21 s and `tick()`; `failures == 1`; a new `start` is accepted.
  - `one handshake at a time`: a second `start` within 20 s throws `JoinBusy`.
  - `it closes after five minutes`: the clock +5 min and `tick()`; `state == expired`; `start` throws `JoinClosed`.
  - `cancel closes it`.
  - `a host that proves wrong is refused`: flip a bit of `confirm`; `open` throws `JoinNoMatch`.
  - `a changed seal is refused`: flip a bit of `sealed`; `open` throws `JoinNoMatch`.
  - `the host makes new digits each time`: two hosts made with `JoinHost.open(...)` (below) with a seeded `Random` each give the digits that `newCode` gives with that seed.
- [ ] **Step 2: Run** `cd protocol && dart test test/join_test.dart`. Expected: does not compile.
- [ ] **Step 3: Implement.**
  - Besides the constructor, the host has `static JoinHost open({required Peer me, required CircleKey key, DateTime Function() now, Random? random})`, which makes its digits with `newCode(random)` and exposes them as `String get digits`.
  - The host is SPAKE2 party A, the guest party B (Global Constraints).
  - AES-128-GCM uses pointycastle's `GCMBlockCipher(AESEngine())`.
  - A finish whose session is not the running one throws `JoinNoMatch` and counts.
- [ ] **Step 4: Run** `cd protocol && dart test && dart analyze`. Expected: all pass, no issues.
- [ ] **Step 5: Commit**: `git commit -m "Adding a device: the handshake's rules, counted and timed, without the network"`.

---

### Task 5: The receiver over TLS, and its part in adding

**Files:**
- Modify: `receiver/lib/src/receiver.dart` (`Receiver.start`, `_handle`, the `/who` answer)
- Modify: `receiver/test/helpers.dart`:
  - `final testIdentity = CircleIdentity.of(CircleKey(List.generate(32, (i) => i)))`;
  - `Wire` speaks HTTPS and accepts only `testIdentity`, unless `acceptAny: true` (for the join routes) or another `identity` is given.
- Modify: every test in `receiver/test/` that starts a receiver (6 calls) passes `testIdentity.serverContext()`. The raw-socket tests (in `helpers.dart`, `receiver_test.dart`, `receiver_timeouts_test.dart`, `receiver_files_test.dart`, `receiver_progress_test.dart`) use `SecureSocket.connect(…, onBadCertificate: (_) => true)`. The whole suite then runs over TLS, its time limits and progress included.
- Test: `receiver/test/receiver_tls_test.dart`, `receiver/test/receiver_who_test.dart`

**Interfaces:**
- Consumes: `CircleIdentity`, `holdsCircleKey` (Task 2); `JoinHost`, `JoinStart`, `JoinFinish`, the errors and segments (Task 4).
- Produces: `Receiver.start(...)` gains:
  - `required SecurityContext security`: it always listens with TLS; there is no plain mode.
  - `bool Function()? joining`.
  - `JoinHost? Function()? join`.

  `/who` answers `{v: "2", circle: tag(), who: …}`, with `join: true` while `joining()` is true. `POST /join/start` and `POST /join/finish` are answered without the bearer:
  - `404` when `join` is null or gives null;
  - `410 closed` for `JoinClosed`, `409 busy` for `JoinBusy`, `403 no match` for `JoinNoMatch`;
  - `400` for a malformed body (at most 4 KB).

- [ ] **Step 1: Write the failing tests** in `receiver_tls_test.dart`:
  - `a device of the circle sends a file over TLS` (offer, upload, done, with the bearer).
  - `without the bearer it is 401 over TLS too`.
  - `a client of another circle refuses the certificate` (it throws `HandshakeException`; the receiver logged nothing for it).
  - `plain HTTP to the TLS port gets no answer, and TLS still works afterwards` (Review Focus 4: no log line holds the request's path or headers).
  - `who over TLS says v 2, the circle, and join while adding`.
  - `adding over TLS hands the key to a guest with the right digits` (`acceptAny`, start, finish, `guest.open`).
  - `the join routes answer 404 when nothing is being added; 410 after it closed; 403 for wrong digits; 409 while a handshake runs`.
- [ ] **Step 2: Run** `cd receiver && dart test test/receiver_tls_test.dart`. Expected: does not compile.
- [ ] **Step 3: Implement.** Listen with `HttpServer.bindSecure(address ?? InternetAddress.anyIPv6, port, security)`. The join routes are checked before the bearer, like `/who`.
- [ ] **Step 4: Run** `cd receiver && dart test && dart analyze`. Expected: all pass (the 129 from before, now over TLS, and the new ones), no issues.
- [ ] **Step 5: Commit**: `git commit -m "The receiver speaks TLS with its circle's certificate, and answers a device being added"`.

---

### Task 6: The client over TLS, and its calls for adding

**Files:**
- Modify: `app/lib/src/peer_client.dart`
- Test: `app/test/peer_client_test.dart` (its receivers move to TLS with a test identity), `app/test/end_to_end_test.dart` (same)

**Interfaces:**
- Consumes: Tasks 2, 4 and 5.
- Produces:
  - `PeerClient({required String Function() token, required CircleIdentity? Function() identity, …})`. Every request goes to `https` whatever scheme the saved address has. The certificate is accepted only when `identity()` is not null and `holdsCircleKey(cert.der, identity()!)`.
  - The client keeps one `HttpClient` per identity. When `identity()` gives another object than at the last request, it closes the old `HttpClient` (`force: true`) and makes a new one. A connection from before a key change is never reused, and nobody has to tell the client. The controller keeps one `CircleIdentity` object per key (Task 8).
  - `Future<JoinStart> joinStart(Uri base, Peer from, Uint8List share)` and `Future<JoinFinish> joinFinish(Uri base, String session, Uint8List confirm)`, on a separate client that takes any certificate. They throw `JoinClosed` (404/410), `JoinBusy` (409), `JoinNoMatch` (403), and `SocketException`/`TimeoutException` as they come.
- [ ] **Step 1: Write the failing tests**:
  - `a send goes over TLS to a receiver of the same circle`.
  - `a receiver of another circle is not reached: the offer answers null`.
  - `an http address from the settings is reached over https`.
  - `a new key, a new connection` (Review Focus 1). Send once. Then the receiver restarts on the same port with another key, and the client's `identity()` gives that key's identity; the next offer is answered. Then `identity()` gives the old identity again; the next offer is not answered.
  - `joinStart and joinFinish reach the host without a key, and map 403/404/409/410`.
- [ ] **Step 2: Run** `cd app && flutter test test/peer_client_test.dart`. Expected: compile errors or failures for the new behaviour.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run** `cd app && flutter test && flutter analyze`. Expected: all pass, no issues.
- [ ] **Step 5: Commit**: `git commit -m "Sending goes over TLS, only to a device that holds the circle's key"`.

---

### Task 7: Announcing and finding

**Files:**
- Modify: `app/lib/src/announcer.dart`:
  - `Announcer.start` gains `required bool joining`;
  - both announcers write TXT `{name, v: 2, circle: tag}`, plus `join: 1` while joining.
- Modify: `app/lib/src/finder.dart`:
  - `FoundDevice` gains `final bool outdated` (default false);
  - `foundFrom(…, String? tag, String? oldTag)`;
  - `browse({required String tag, String? oldTag})`;
  - new: `FoundDevice? joiningFrom({required String name, required Map<String, String> attributes, required List<String> hostAddresses, required int port})` and `Stream<FoundDevice> browseJoining()`;
  - `macUri` gives `https`.
- Modify: `app/lib/src/direct_search.dart`:
  - `askWho(client, base, {required String tag})` wants `v: "2"` and `circle == tag`;
  - new: `askJoining(client, base)`, which wants `join: true`;
  - `DirectSearch` gains `required CircleIdentity? Function() identity` (its HTTPS client checks with `holdsCircleKey`) and `Stream<FoundDevice> joining()` (asking with a client that takes any certificate);
  - `Search`:
    - `tag` becomes `String? Function()`; while it gives null (no key), `all()` ends at once and `find` gives null;
    - it gains `required String? Function() oldTag`, `required CircleIdentity? Function() identity` and `Stream<FoundDevice> joining()`;
    - its `announced` becomes `Stream<FoundDevice> Function({required String tag, String? oldTag})`.
- Test: `app/test/announcer_test.dart`, `app/test/finder_test.dart`, `app/test/direct_search_test.dart`

**Interfaces:**
- Consumes: Tasks 1, 2 and 5.
- Produces what Task 8 wires:
  - `Search(tag:, oldTag:, identity:)` with `all()`, `find(id)` and `joining()`;
  - `Announcer.start(me:, tag:, joining:, port:, onState:)`;
  - `FoundDevice.outdated`.
- [ ] **Step 1: Write the failing tests**:
  - announcer: `both announcers announce v 2 and the circle, no code`; `join 1 only while joining`.
  - finder:
    - `a v 2 device of this circle is found, over https`;
    - `another circle is not`;
    - `a 1.x device with the old code's tag is found as outdated`;
    - `a 1.x device with another code is not`;
    - `a device without the old tag rule (oldTag null) never shows as outdated`;
    - `joiningFrom takes any circle with join 1, and nothing without it`.
  - direct search (with real TLS receivers from Task 5):
    - `asking finds a device of this circle`;
    - `it does not find another circle, nor a plain HTTP listener`;
    - `askJoining finds a device that is adding, whatever its circle`.
- [ ] **Step 2: Run** `cd app && flutter test test/announcer_test.dart test/finder_test.dart test/direct_search_test.dart`. Expected: failures.
- [ ] **Step 3: Implement.** An outdated device is never sent to: `find(id)` ignores outdated entries.
- [ ] **Step 4: Run** `cd app && flutter test && flutter analyze`. Expected: all pass, no issues.
- [ ] **Step 5: Commit**: `git commit -m "Devices announce their circle, find only their own, and see who is being added"`.

---

### Task 8: The key in the settings, and the controller

**Files:**
- Modify: `app/lib/src/settings.dart`:
  - `Settings` gains `final String? key` (serialized as `key`) and `bool get hasKey`;
  - `load` no longer makes a code, and `code` stays as saved;
  - `SettingsStore` loses `oldCode`;
  - the file is made `0600` after every save on macOS and Linux (`chmod`; Windows keeps its per-user folder).
- Modify: `app/lib/src/controller.dart`:
  - `CircleKey? get circle`, `CircleIdentity? get identity` (one object per key, made anew only when the key changes), `bool get hasKey`;
  - `token` is the circle's bearer, or `''` without a key; `tag` is `String?`;
  - `String? get oldTag` (`codeTag(secret, code)` when `codeChosen` and a code is saved);
  - `Future<void> startFirstDevice()`, `Future<void> startOver()`, `Future<void> takeKey(CircleKey key)`;
  - `Adding? get adding`, `Future<void> openAdding()`, `void closeAdding()`;
  - `_listen` does nothing without a key and passes `security`, `joining` and `join` to the receiver;
  - a private `_relisten()` restarts the receiver and the announcement on a key change.
- Create: `app/lib/src/joiner.dart`:
  - `enum JoinResult { added, noMatch, nobodyAdding, failed }`;
  - `class Joiner { Joiner({required AppController app, required Search search, required PeerClient client}); Future<JoinResult> join(String digits); }`;
  - a host that answers `JoinBusy` is asked again every second for up to `kJoinStepTimeout`, and that does not count as one of the three devices.
- Modify: `app/lib/src/desktop_main.dart`, `app/lib/src/phone_main.dart`: build `PeerClient(identity: …)`, `Search(oldTag:, identity:)` and `Joiner`; drop `oldCode: firstCode(kToken)`.
- Modify: `app/lib/src/send_controller.dart` (`cameToFront`: `hasKey` in place of `codeChosen`).
- Modify: `protocol/lib/protocol.dart`: remove `firstCode` and `codeToken`, now unused. `codeTag` stays for `oldTag`; `newCode`, `cleanCode` and `spacedCode` stay for the six digits.
- Test: `app/test/settings_test.dart`, `app/test/controller_test.dart`, `app/test/joiner_test.dart`, `app/test/fakes.dart` (`FakeApp` gains the key and the adding).

**Interfaces:**
- Consumes: Tasks 1 to 7.
- Produces for Task 9:
  - `class Adding extends ChangeNotifier { String digits; Duration left; JoinHostState state; String? addedName; }`;
  - `AppController.hasKey`, `startFirstDevice()`, `startOver()`, `openAdding()`, `closeAdding()`, `adding`;
  - `Joiner.join(digits)`.
- [ ] **Step 1: Write the failing tests**:
  - settings:
    - `the key is saved and read back`;
    - `a 1.x file (code, codeChosen, targets, no key) reads as no key, keeps the code and the targets` (Review Focus 5);
    - `a new file has no code`;
    - `the file is readable by the user only` (`FileStat.statSync(path).mode & 0x1ff == 0x180`, on POSIX).
  - controller:
    - `without a key nothing listens or announces`;
    - `This is my first device makes a key and listens over TLS` (a client with the new key's identity is answered; a plain request is not);
    - `Start over makes a new key: a request with the old bearer gets 401, and a send after both have the new key goes through` (Review Focus 1);
    - `Add a device announces join, answers who with join, and closes when a device was added, after three failures, after five minutes, and with closeAdding; then it announces without join`;
    - `a controller started anew has nothing open` (Review Focus 2);
    - `oldTag is the old code's tag only when the code was chosen`.
  - joiner (two controllers with TLS receivers on loopback ports):
    - `joins through the one device that is adding, and both then share the key`;
    - `wrong digits: noMatch, and the host counted one`;
    - `nobody adding: nobodyAdding after the search`;
    - `it tries three adding devices at most`;
    - `two devices of the same circle both adding: it joins once` (Review Focus 3);
    - `two new devices at once: the first is added; the second waits while the first's handshake runs, then hears nobodyAdding`;
    - `it finds the adding device by asking alone, when nothing is announced` (`announced` gives an empty stream).
- [ ] **Step 2: Run** `cd app && flutter test test/settings_test.dart test/controller_test.dart test/joiner_test.dart`. Expected: failures.
- [ ] **Step 3: Implement.** The adding timer ticks every second (for `left`) and calls `JoinHost.tick()`. On success the host shows `addedName`. The guest calls `takeKey`, then starts a search.
- [ ] **Step 4: Run** all three suites and analyzers. Expected: all pass, no issues.
- [ ] **Step 5: Commit**: `git commit -m "A device keeps its circle's key, makes one, gives it to a new device, or starts over"`.

---

### Task 9: The screens and their words

**Files:**
- Modify: `app/lib/src/widgets.dart`:
  - `CodeSetup` becomes `CircleSetup(app:, joiner:, onDone:)`, with two buttons: **This is my first device** and **Add to my devices**;
  - `showJoinBox(context, app, joiner)`: the six-digit field of `_CodeBox`, then "Looking for your other device…", then the result;
  - `showAddingBox(context, app)`: the digits in `CodeTicket`, "Open for 4:52", the state, and **Cancel**/**Done**;
  - the warning before joining from a device that has a key, when the last search found N > 0 of its devices: "This device will leave its N devices and join the new ones." with **Continue** and **Cancel**.
- Modify: `app/lib/src/phone_settings.dart`: the **Device code** row gives way to three rows in "This phone": **Add a device**, **Join other devices**, **Start over with a new key** (the last asks first: "Every other device will have to be added again."). The note under them is new.
- Modify: `app/lib/src/window.dart`: `_Code` gives way to rows in "THIS MAC" (and "THIS PC"):
  - "Your devices" with the link **Add a device**;
  - "Other devices" with **Join**;
  - "Key" with **Start over**.
- Modify: `app/lib/src/home_screen.dart`, `app/lib/src/window.dart`: show the first start while `!app.hasKey`.
- Modify: `app/lib/src/widgets.dart` (`DeviceList`, the phone's list) and `app/lib/src/popups.dart` (`DeviceRow`, the computer's): an outdated device's row says "update File Syncer there" in place of its state, and its tick cannot be set. One that is ticked from before can be unticked.
- Modify: `app/lib/src/l10n.dart`: the new texts in three languages, and the code's texts that nothing uses any more taken out (with their entries in `l10n_test`'s `phrases`).
- Modify: `app/test/fakes.dart`: `FakeJoiner implements Joiner`, which answers a `JoinResult` the test sets.
- Test: `app/test/widgets_test.dart`, `app/test/phone_settings_test.dart`, `app/test/window_test.dart`, `app/test/l10n_test.dart`, `app/test/home_screen_test.dart`, `app/test/popups_test.dart`

**English copy** (Russian and Serbian written to match; the owner reads the English):

| Key | English |
|---|---|
| `codeSetupTitle` (kept) | Connect your devices |
| `firstDevice` | This is my first device |
| `addToMine` | Add to my devices |
| `circleSetupText` | Your devices share a key that only they know. Start on your first device, then add the others from it. |
| `addDevice` | Add a device |
| `addingText` | On the new device, choose "Add to my devices" and type: |
| `addingOpenFor(left)` | Open for 4:52 |
| `addingWaiting` | Waiting for the new device… |
| `addedName(name)` | Added: Pixel 8 (on both devices, with the new device's name, as the design shows) |
| `addingTooMany` | Three wrong tries. Open "Add a device" again for new digits. |
| `addingExpired` | Closed after five minutes. Open "Add a device" again for new digits. |
| `joinText` | Type the six digits that "Add a device" shows on one of your devices. |
| `joinLooking` | Looking for your other device… |
| `joinNoMatch` | The code didn't match. Check the six digits on your other device. |
| `joinNobody` | No device is adding right now. Open "Add a device" on one of your devices. |
| `joinFailed` | Couldn't add this device. Try again. |
| `leaveWarning(count)` | This device will leave its 2 devices and join the new ones. |
| `joinOther` | Join other devices |
| `startOver` | Start over with a new key |
| `startOverWarning` | Every other device will have to be added again. |
| `outdatedHint` | update File Syncer there |
| `yourDevices` / `otherDevices` / `keyLabel` | Your devices / Other devices / Key |

- [ ] **Step 1: Write the failing tests**:
  - `the first start has the two ways and nothing else`.
  - `This is my first device makes a key and shows the main screen`.
  - `Add to my devices: wrong digits say so; right ones lead to the main screen` (a `FakeJoiner`).
  - `the adding box shows the digits, counts down, and says Added: Pixel 8`.
  - `three wrong tries and five minutes each say so`.
  - `Cancel closes adding`.
  - `the phone's settings have the three rows; Start over asks first`.
  - `the window has the three rows, in Russian at 460 px without overflow`.
  - `the warning names the number of devices and Cancel leaves the key as it was`.
  - `an outdated device's row cannot be ticked`.
  - l10n:
    - every new phrase translated;
    - `leaveWarning` in Russian for 1, 2, 5 and 21 devices and in Serbian for 1, 2, 5 and 21, with their plural forms;
    - at 2× text on 320×640 each box shows its texts whole (as `popups_test` checks).
- [ ] **Step 2: Run** the named test files. Expected: failures.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run** all three suites and analyzers. Expected: all pass, no issues.
- [ ] **Step 5: Commit**: `git commit -m "Adding a device with six digits, joining, and starting over, on the phone and the computer"`.

---

### Task 10: Documents

**Files:**
- Modify:
  - `README.md` (how to connect devices now; what is encrypted and what is not, in the spec's words);
  - `docs/how-it-works.md` ("Who may talk to whom": the key; "Finding each other": TXT, `/who`; "A send, on the wire": HTTPS; a new section "Adding a device": the two routes and the counting);
  - `docs/decisions.md` ("Security" rewritten from "plain HTTP" to what 2.0 protects; "Separate people on one Wi-Fi": circles in place of codes);
  - `docs/open-items.md` (a new section for 2.0: what was seen where, what not);
  - `AGENTS.md` (rule 1 names the key and the six digits; the test counts; the five traps if one changed);
  - `designs/README.md` (the first start and the settings changed);
  - `designs/screenshots/` (`mobile/` and `desktop/`): new pictures of the first start, **Add a device**, joining and the changed settings, taken as that folder's page says, with sample names and made-up digits.

- [ ] **Step 1:** Write them from what was built. Name every builder's call that differs from the spec.
- [ ] **Step 2:** `git grep -n -i "six-digit code\|codeTag\|Create a new code"` finds only history and the old-version hint.
- [ ] **Step 3: Commit**: `git commit -m "Documents: encryption between the devices"`.

---

### Task 11: On the owner's devices, a second reader, and the release

- [ ] **Step 1: A second reader** for the join and the TLS check. Give a fresh reviewer (subagent) `protocol/lib/spake2.dart`, `protocol/lib/join.dart`, `protocol/lib/certificate.dart` and the receiver's join routes, without your conclusions. Fix what is real, test first.
- [ ] **Step 2: Tell the owner** (rule 5) that every device must get the test version in one sitting, and that each is added again by hand once. Then, at their word only, install a test version numbered below 2.0.0 (for example 1.9.9 with a build number above the last release; `docs/releasing.md`, "A test version") on the HONOR, the Xiaomi, the Mac, the laptop and, if they ask, the iPad. Use `adb install -r` and the usual install paths, never an uninstall.
- [ ] **Step 3: With the owner**, check:
  - the first start on each device;
  - adding each one: right digits, a wrong try;
  - a send of a large file both ways, its speed against 1.6.0;
  - a text;
  - **Start over** on one device and adding again;
  - on Android, an iPhone or iPad and Windows (its sockets run over
    IOCP), over Wi-Fi from another computer: a few thousand connections
    that ask "who is there?" again and again and never read, closed by
    the device at their deadline. Its memory (Android: `dumpsys meminfo`,
    Windows: the private bytes, iPad: Xcode's memory gauge) stays flat,
    and its connections and sockets come back down. Seen so far only on
    the Mac (`docs/open-items.md`, "Connections over TLS").
  - the same strangers keeping every end open: the device resets each
    connection it ends at the end of the 5 s, and each handshake it gives
    up at its deadline, so that its closed sockets do not pile up in the
    system with their unsent answers. The stranger's
    next read fails with a reset; where the device lets one look
    (Android: `ss -tan` over `adb shell`, Windows: `netstat -an -p tcp`),
    no socket of its port waits in FIN_WAIT_1. Above all on Windows, whose
    `SO_LINGER` values (`docs/lessons.md`) are seen working nowhere yet.

  Write what was seen, and what was not, into `docs/open-items.md`.
- [ ] **Step 4:** Draft the lines of what is new for 2.0.0 in `tool/whats_new.json` (three languages). They must say that every device needs 2.0.0 and is added again once. Show them to the owner before anything is published.
- [ ] **Step 5:** Publish 2.0.0 only at the owner's word, by `docs/releasing.md`.
