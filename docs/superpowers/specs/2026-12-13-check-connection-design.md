# Check connection: why two devices do not see each other

Asked by the owner on 2026-12-13, who gets complaints that devices do
not see each other. Approved in conversation the same day, step by step;
it goes out in 2.1.0 together with the tutorial.

## Why

"Not found" has a handful of causes (a VPN, two different networks, a
router that keeps devices apart, a firewall, a device that was never
added), and today the user cannot tell which. The page finds the cause
with the user, on both devices, and lets them send us what it saw.

## The page

**Check connection**, one page on the phone and the computer. Opened
from the settings, and from the "No devices found" card. It runs when
opened and has **Check again**.

1. **VPN, first and blocking** (the owner: "the first step is
   blocking"). When the system says, or seems to say, that a VPN is on:
   a red line, "Turn the VPN off on this device, then check again", and
   the steps below do not run. Where the app only guesses (everything
   but Android), a link "The VPN is off: continue" lets the user go on
   (the builder's call: a wrong guess must not lock anybody out).
2. **This device.** Ticks or crosses, each with one line of advice when
   it fails: it has a local network address (Wi-Fi or cable, not only
   mobile data); it is set up (has a key) and listening; on iPhone and
   Mac, the local network permission as far as the app can tell; on
   Windows, a line about the firewall when nothing at all is heard.
3. **The same network? Three pictures to compare.** The page says: open
   Check connection on the other device too, and compare. The pictures
   are three fruits out of a fixed set, drawn from the *whole* list of
   File Syncer devices this device hears on the network, itself
   included (their ids, sorted, hashed). The owner chose this strict
   form: any difference in who hears whom gives other pictures, so they
   never match wrongly. They may change for a few seconds after opening
   while devices are still being heard; the page says "still listening"
   until the list has stood still for a moment.
   The user answers **They match** or **They differ**.
   - Match: a green tick, "These devices are on the same network and
     hear each other." If one is still missing in the app, the list
     below says why (not added, not set up, version 1).
   - Differ: the probable causes, in order: different Wi-Fi networks
     (also a guest network; two routers can hand out the same
     addresses); the router keeps devices apart ("client isolation",
     "AP isolation"); a firewall on the computer; File Syncer closed or
     asleep on the other device.
4. **What is on this network**, always shown, also after a green tick
   (the owner: "sometimes even then users complain"). Every File Syncer
   heard, by its name, with one of: yours · not added to your devices ·
   not set up yet · version 1, update File Syncer there. For this a
   copy that is not set up announces itself as such (new: today it is
   silent). It still accepts nothing. If cheap, a count of other
   addresses that answer ("and 4 other devices without File Syncer");
   if not cheap, left out and said so.
5. **Copy report.** Copies as text: the results of the steps, the list,
   the app's version and system, and the events of the last hour
   (searches, what was heard and lost, connection errors, the VPN
   state). Never the key, the six digits, file names, or text that was
   sent. It holds device names and local addresses, and the page says so
   before copying. The events are kept in memory only.

## Not in it

- No reading of the Wi-Fi's name or the router's hardware address:
  phones give those only with the Location permission.
- No row of pictures for the key: the list says "not added".
- No typing of numbers between devices.

## Must not happen

- The pictures, the report or an announcement give away the key or
  anything made from it that helps to guess it.
- A device that is not set up accepts files, or is listed as "yours".
- The page changes any setting by itself.

## Rules that bind

Every text in `l10n.dart` in three languages, fruit names included (for
screen readers). Test first. What travels between devices changes by
one thing, the "not set up" announcement: older versions must ignore it
(check, and say in the report). Native reads (VPN on iPhone, Mac,
Windows) are checked by running, and what was not seen goes to
`docs/open-items.md`.
