# Publishing in the stores

How File Syncer gets into Google Play and the App Store: what the code
does for it, what the owner does by hand in each store's console, and
the texts to paste there. `docs/releasing.md` is the other half: the
files on the repository's Releases page, which stay as they are.

Nothing is in a store yet. This page was written on 2026-12-28 from the
stores' own pages as they stood that day; the rules change, so read the
linked page again before acting on a line here. Every store rule below
has its source at the end.

## Where it stands (2026-12-28)

| | Google Play | App Store |
|---|---|---|
| Account | The owner has an organization account. | Not yet: the owner enrolls as an individual. |
| The file to upload | `tool/package_play.sh` makes it. Built and checked. | `flutter build ipa` once the account exists. Only an unsigned release build was made. |
| Uploaded | No. | No. |
| Privacy policy | `PRIVACY.md`, shown at `https://aicodestudio.dev/filesyncer/privacy/` (the studio's site, as for the owner's other apps); the app opens that page from **Settings → App**. | The same. |
| Listing texts | Below, in English, Russian and Serbian. | Below, in English and Russian (the App Store has no Serbian). |
| Pictures for the listing | The 19 phone pictures of `designs/screenshots/mobile/` have the right size. A 1024 × 500 banner is not made. | Not painted yet (sizes below). |

## What is different in a store's app

**It does not update itself.** A store brings the newer versions and
forbids an app to install one. The Android app for Google Play is built
with `--dart-define=FS_STORE=true`:

- Dart: `kFromStore` (`app/lib/src/version.dart`) is true, so
  `updatesItself` is false and the phone gets no updater. **Settings →
  App** then shows the version alone, as on an iPhone.
- Android: `app/android/app/build.gradle.kts` reads the same word and
  lays `app/android/app/src/store/AndroidManifest.xml` over the
  manifest. It takes out `REQUEST_INSTALL_PACKAGES`,
  `UPDATE_PACKAGES_WITHOUT_USER_ACTION` and `UpdateReceiver`.

The file on the Releases page is built without the word and updates
itself as before. The iPhone and iPad app never had an updater.

**It has no link to a way of paying.** Both stores refuse an app that
leads to a donation page (below, "A coffee button"). Nothing of the
kind is in the app today.

**The privacy policy is reachable inside it.** Both stores demand it.
**Settings → App → Privacy policy** opens `kPrivacyAddress`
(`app/lib/src/controller.dart`) in the system's browser; this line is
in every build, the downloaded ones too.

## Google Play

### Build

```sh
tool/package_play.sh        # dist/FileSyncer-play.aab
```

The bundle is signed with the same key as the published APK
(`docs/releasing.md`). The script refuses a bundle whose manifest still
names one of the two update permissions. `versionCode` comes from
`app/pubspec.yaml` as always; Google Play takes each number once.

Checked on 2026-12-28: the bundle builds; an APK built the same way has
neither permission and no `UpdateReceiver`, and carries the same
certificate as the published 2.10.0; installed over 2.10.0 on the
Xiaomi it found the other devices and showed the version alone in
Settings. The libraries are aligned for 16 KB pages (`zipalign -c -P 16`
and `llvm-objdump -p` on the published APK). Target SDK is 36, which is
what Google asks of new apps since 2026-08-31.

### The first upload: the key

**Before anything else in the console.** A new app is enrolled in Play
App Signing with a key Google makes. With that key the app from Google
Play and the app from the Releases page could never update each other,
and people who have the app today would have to remove it first.

1. Create the app, accept the Play App Signing terms.
2. At the first release (the internal test track is enough) open **App
   signing**, choose **Change app signing key**, then the option that
   exports and uploads a key from a Java keystore. The console gives a
   tool (PEPK) and the exact command; run it on the keystore that
   `app/android/key.properties` names.
3. Compare the SHA-256 certificate fingerprint the console then shows
   with the published APK's (`apksigner verify --print-certs`). They
   must be the same.

This can be changed only until a release is rolled out to open testing
or production. Google then holds a copy of the key; ours stays valid
for the APK outside the store.

**Not known:** whether Google Play offers its update to an app that was
installed from the Releases page, and the other way round. Try it on
the Xiaomi from the internal test track before telling anybody.

### What the console asks, and the answers

| Asked | Answer |
|---|---|
| Privacy policy | `https://aicodestudio.dev/filesyncer/privacy/` (`kPrivacyAddress`): a plain page that is public, is not a PDF and that only we can change, which is what Google asks. |
| Ads | No. |
| App access | No login. Add for the reviewers: a second device on the same Wi-Fi is needed to see a transfer; **By link** on Home can be tried with any browser on that network. |
| Target audience | 18 and over, or 13 and over. Not children: the Families rules would apply. |
| Content rating | The questionnaire, "no" throughout. |
| Data safety | Does the app collect or share data: **No**. Google's own words: data "sent off device, but that is unreadable by you or anyone other than the sender and recipient" is not collected, and what is only processed on the device need not be disclosed. The key that makes this true is the circle's key, which only the person's devices have. |
| Foreground service (`connectedDevice`) | Use case: continuous data transfer to an external device. Text and film below. |
| Permissions declaration | Must not appear. If the console asks about installing packages, the wrong file was uploaded. |
| Advertising ID, government, finance, health, news | No. |
| Trader status | To be declared by 2027-02-01 for existing accounts. |

**The foreground service, to paste:**

> File Syncer sends files between the user's own devices over the local
> network. To receive a file from another of their devices while the
> app's screen is closed, the phone keeps a service running with a
> permanent notification ("Ready to receive"). The user turns this on
> and off with "Receive when closed" in Settings → Receiving, and can
> stop it at any time. If the system defers or stops the service, a file sent from the
> computer does not arrive until the user opens the app again, and a
> transfer under way is cut off.

The film Google asks for: the phone with its screen closed, a file sent
to it from the computer, the notification, the file in Download/File
Syncer; then **Receive when closed** turned off in Settings. This is the part of the
review most likely to be questioned: Google wants such a service to run
"only for as long as necessary", and ours waits all the time. Nothing
official says yes or no to that.

### The listing

- Icon 512 × 512 PNG; a banner ("feature graphic") 1024 × 500, JPEG or
  PNG without transparency: **not made yet**.
- Phone pictures: 2 to 8, each side 320 to 3840, the long side at most
  2.3 times the short one. The 1080 × 2400 pictures of
  `designs/screenshots/mobile/` fit. Tablet pictures are optional.
- Name 30 characters, short description 80, full description 4000.
- Languages: English (en-US), Russian (ru-RU), Serbian (sr). There is
  one Serbian; our Latin text goes there.

## The App Store

### Before the first build

- **The account.** The owner enrolls as an individual, with their legal
  name as the seller (`docs/decisions.md`). Enrolling, agreements and
  payment are theirs to do.
- **The bundle id** `dev.screensync.ios` was used with the owner's free
  team to put the app on the iPad. An engineer of Apple wrote that such
  an id is free again when the last free profile with it has run out:
  seven days after the last free build. The iPad's build of 2026-12-27
  runs out on 2027-01-03. **Do not build for the iPad with the free
  team again**, or the seven days start anew. If the id is still
  refused after that, Apple's support releases it; a new id is not an
  answer (rule 4 of `AGENTS.md`).
- **Xcode.** Apple takes builds made with Xcode 26 or newer; from April
  2027 with the iOS 27 SDK. The build Mac has Xcode 27.3.

### What is in the code for it

- `app/ios/Runner/PrivacyInfo.xcprivacy`: the app collects nothing and
  follows nobody; the system calls Apple wants a reason for (dates and
  sizes of the app's own files and of picked files, free space, the
  app's own settings) are named with their reasons. The parts built in
  that say it themselves (Flutter and four plugins) have their own.
- `Info.plist` already has what an iPad app must have since the iOS 27
  SDK: a launch screen, the scene life cycle, all four orientations on
  an iPad, and no `UIRequiresFullScreen`.
- The local network question and the Bonjour service are there, with
  the question's text in three languages.
- **Privacy policy** in Settings → App, seen in the simulator to open
  Safari.

- `ITSAppUsesNonExemptEncryption` is `false` in `Info.plist`, which
  holds **only while the app is not offered in France** (next section).

### Encryption: not offered in France

The app encrypts with standard algorithms of its own (Dart's TLS, and
X25519, SPAKE2, HKDF and a cipher from the `cryptography` package), not
with the system's. Apple's page says that for such an app the French
encryption declaration is needed **if the app is offered in France**,
and nothing else.

**Decided by the owner on 2026-12-28: no France**, because the other
way is more work ("no need if it's more complex").

- **By hand in App Store Connect: take France out of the countries**
  the app is offered in, before the first submission. If Apple asks
  about encryption all the same, the true answers are: standard
  algorithms, not Apple's own; not offered in France.
- **Should France be wanted later:** file the declaration with the
  French agency (ANSSI) a month ahead, upload it, set the key to
  `true` and add the code Apple then gives.

### What App Store Connect asks, and the answers

| Asked | Answer |
|---|---|
| Privacy policy URL | `https://aicodestudio.dev/filesyncer/privacy/`. |
| Support URL | `https://aicodestudio.dev/filesyncer/`: the app's page on the studio's site, with the support address. Apple wants "actual contact information" there. |
| App Privacy | "No, we do not collect data from this app." Apple counts only what leaves the device to us or our partners. |
| Age rating | "None" throughout: 4+. The new questions of November 2026 must be answered by 2027-01-12. |
| Content rights | No third-party content. |
| Digital goods questionnaire | No. |
| Trader status (EU) | Must be declared. For a free app with no income "not a trader" is defensible, and nothing is shown. A trader's address, phone and email are shown on the app's page in the EU. A tip sold in the app points towards "trader". The owner's call. |
| Category | Utilities, then Productivity. |
| Export compliance | The section above. |

### The review

Reviewers have one device and no account of ours. Apple's page asks,
for an app that needs other hardware, for a film **taken with a
camera, not a screen recording**, of the app on a real device working
with it.

Notes to paste (4000 bytes at most):

> File Syncer sends files and text between one person's own devices
> over the local Wi-Fi network. There is no account, no server and no
> login. To see a transfer you need a second device with File Syncer on
> the same Wi-Fi: another iPhone or iPad from the App Store, or a Mac
> or Windows PC.
>
> 1. On the first device choose "Set up my first device".
> 2. On it open Settings → Devices → Add another device: six digits
>    appear.
> 3. On the second device choose "Join my devices" and type them.
> 4. On Home tick the other device, choose Files, pick a file, Send.
>    It arrives in the Files app under File Syncer.
>
> With one device only: Home → By link shares a file with any web
> browser on the same Wi-Fi.
>
> The app asks for local network access to find the other devices.
> It collects no data. The attached film shows steps 1 to 4 on an
> iPhone and an iPad.

Watch for:

- **No Android in the pictures or the listing** (guideline 2.3.10: no
  names or pictures of other mobile platforms). Mac and Windows may be
  named. The painter's sample phone is "Pixel 8": paint the App Store
  pictures with an iPhone and an iPad as the other devices.
- **No link to a donation page**, shown or switched off (3.1.1, and
  2.5.19 against hidden features).
- **Not checked:** the app on a network with IPv6 only (2.5.5), and the
  iPad's window at every size it can now be given.

### The listing

- Pictures: at least one set for the iPhone (1320 × 2868 or
  1290 × 2796, and 1206 × 2622 or 1179 × 2556) and one for the 13-inch
  iPad (2064 × 2752 or 2048 × 2732); 1 to 10 each, without
  transparency. The painter makes other sizes with `PHONE=<points wide>x<points high>`
  (`app/test_pictures/stage.dart`). **Not painted yet.**
- Name 30 characters, subtitle 30, keywords 100 bytes (Cyrillic takes
  two a letter), promotional text 170, description 4000.
- Languages: English and Russian. Serbian is not offered; the Serbian
  store shows English.

## The texts

### English

- **Name:** File Syncer
- **Subtitle (App Store):** Files between your devices
- **Short description (Google Play):** Send files, photos and text
  between your own devices over Wi-Fi. No cloud.
- **Keywords (App Store):** file transfer,send files,wifi,local,share,photos,sync,folder,no cloud,offline

> File Syncer sends files, photos, folders and text between your own
> devices over your home network. It needs no internet, no account and
> no cloud: the devices find each other on the same Wi-Fi and talk
> directly.
>
> • Send anything: files, photos and videos, whole folders, a link or a
> note.
> • To one device or to several at once.
> • Only your devices: you connect them once with six digits. What they
> send is encrypted with a key that only they have.
> • Auto-sync folders: choose a folder, and what lands in it goes to
> your other devices by itself. The phone's screenshots are on the
> computer a moment later.
> • Receives with the app closed and the screen off.
> • Share by link with somebody who does not have the app: they open
> the link in a browser on the same Wi-Fi and type a code.
> • Activity: everything sent and received, with search.
> • Light and dark, in English, Russian and Serbian.
>
> Free, with no ads. Nothing is collected: your files never leave your
> network.
>
> File Syncer is also made for Mac and Windows computers.

That is the text for Google Play. For the App Store, where an iPhone or
iPad only receives into such folders and only while the app is open,
the two lines about auto-sync and about receiving with the app closed
become one: "• Auto-sync: what lands in the folders you chose on your
computer arrives on the iPhone or iPad by itself while the app is
open."

### Russian

- **Название:** File Syncer
- **Подзаголовок (App Store):** Файлы между устройствами
- **Краткое описание (Google Play):** Файлы, фото и текст между
  вашими устройствами по Wi-Fi. Без облака.
- **Ключевые слова (App Store):** передача файлов,wifi,фото,папки,синхронизация

> File Syncer передаёт файлы, фото, папки и текст между вашими
> устройствами по домашней сети. Не нужны ни интернет, ни учётная
> запись, ни облако: устройства находят друг друга в одной сети Wi-Fi
> и общаются напрямую.
>
> • Отправляйте что угодно: файлы, фото и видео, целые папки, ссылку
> или заметку.
> • На одно устройство или сразу на несколько.
> • Только ваши устройства: вы соединяете их один раз шестью цифрами.
> Всё, что они передают, зашифровано ключом, который есть только у них.
> • Папки автосинхронизации: выберите папку, и всё, что в неё попадает,
> само уходит на другие ваши устройства. Снимки экрана с телефона через
> мгновение уже на компьютере.
> • Принимает при закрытом приложении и выключенном экране.
> • Поделиться по ссылке с тем, у кого нет приложения: человек
> открывает ссылку в браузере в той же сети Wi-Fi и вводит код.
> • Активность: всё отправленное и полученное, с поиском.
> • Светлый и тёмный вид, на русском, английском и сербском.
>
> Бесплатно и без рекламы. Ничего не собирается: ваши файлы не покидают
> вашу сеть.
>
> File Syncer есть также для компьютеров Mac и Windows.

Это текст для Google Play. Для App Store две строки, про
автосинхронизацию и про приём при закрытом приложении, заменяются
одной: «• Автосинхронизация: всё, что попадает в выбранные на
компьютере папки, само приходит на iPhone или iPad, пока приложение
открыто.»

### Serbian (Google Play only)

- **Naziv:** File Syncer
- **Kratak opis:** Fajlovi, slike i tekst između vaših uređaja preko
  Wi-Fi mreže. Bez oblaka.

> File Syncer šalje fajlove, slike, fascikle i tekst između vaših
> uređaja preko kućne mreže. Nisu potrebni ni internet, ni nalog, ni
> oblak: uređaji se pronalaze na istoj Wi-Fi mreži i komuniciraju
> direktno.
>
> • Pošaljite bilo šta: fajlove, slike i video-snimke, cele fascikle,
> link ili belešku.
> • Na jedan uređaj ili na više njih odjednom.
> • Samo vaši uređaji: povezujete ih jednom, sa šest cifara. Sve što
> šalju šifrovano je ključem koji imaju samo oni.
> • Fascikle za automatsku sinhronizaciju: izaberite fasciklu, i sve
> što u nju stigne samo odlazi na vaše druge uređaje. Snimci ekrana sa
> telefona su na računaru trenutak kasnije.
> • Prima i kada je aplikacija zatvorena i ekran ugašen.
> • Podelite linkom sa nekim ko nema aplikaciju: ta osoba otvara link u
> pregledaču na istoj Wi-Fi mreži i unosi kod.
> • Aktivnost: sve poslato i primljeno, sa pretragom.
> • Svetao i taman izgled, na srpskom, engleskom i ruskom.
>
> Besplatno i bez reklama. Ništa se ne prikuplja: vaši fajlovi ne
> napuštaju vašu mrežu.
>
> File Syncer postoji i za Mac i Windows računare.

## The pages on the studio's site

As for the owner's other apps, the policy people read is a page of the
studio's site, and the studio's support address stands on it:

- `https://aicodestudio.dev/filesyncer/`: what the app is, where to get
  it, the support address. The support URL for the App Store.
- `https://aicodestudio.dev/filesyncer/privacy/`: the text of
  `PRIVACY.md`. **Change both together.**

They are `src/pages/filesyncer/` in the site's own repository (not this
one), published on 2026-12-28 at the owner's word and seen to open that
day; they are not indexed by search engines, like the other apps'
pages. `PRIVACY.md` names AI Code Studio
as the publisher. In the App Store the seller's name will be the
owner's own, because Apple enrolls a sole proprietor as an individual.

## A coffee button

Asked by the owner on 2026-12-28; researched that day, nothing built.

**The stores.** Neither lets its app lead to a donation page.

- Google Play: apps "may not lead users to a payment method other than
  Google Play's billing system", through "buttons, links, messaging" or
  anything else. A tip to the developer is not among the exceptions
  (those are payments between people, and donations to registered
  charities). Apps were taken down for a link to a donation page.
- App Store: outside the United States store, apps "may not include
  buttons, external links, or other calls to action that direct
  customers to purchasing mechanisms other than in-app purchase".
  Reviewers refused "Buy Me a Coffee" and Ko-fi links in 2025 and 2026,
  one of them in an app offered only in the United States.
- What both allow: a tip sold through the store's own in-app purchase
  (Apple says so in as many words), and any link in the app that is
  **not** from the store: the downloads on the Releases page, the
  README, a website.

**Serbia.** No rule was found against receiving voluntary money. What
matters is which service can pay out there, and how the money is
booked.

- Buy Me a Coffee pays out only through Stripe, and Stripe opens no
  accounts in Serbia: **it cannot pay to a Serbian bank account.**
- GitHub Sponsors lists Serbia and pays to a bank account there.
- PayPal works in Serbia (receive, withdraw to a bank account); Ko-fi
  and Liberapay are PayPal there. Fees are several percent.
- For donors in Serbia, an NBS IPS QR code of a dinar account.
- Private or business account: income from the registered activity of a
  sole proprietor is business income and goes through the business
  account. Whether a tip for a free app could instead be a private gift
  is not settled by any official text that was found; a tax adviser
  warns that the Tax Administration may see it as income from the
  activity. So: the business account, after the accountant has said how
  a payout with no invoice is booked.

**Recommended** (the owner asked on 2026-12-28 to "recommend what's
better"); nothing is built until the first step below exists:

1. **GitHub Sponsors, paid to the business account**, once the
   accountant has said how such a payout is booked. It is the one
   service that pays to a Serbian bank by an ordinary transfer and that
   fits a free, open app. Its weakness: the giver needs a GitHub
   account, which most people who use File Syncer do not have, so
   little should be expected from it.
2. **Then a line "Support File Syncer"** in **Settings → App**, in the
   card "File Syncer" under **Privacy policy**, that opens the Sponsors
   page in the browser, only in the apps that do not come from a store
   (Mac, Windows, the Android download), and the same link in the
   README. In a store's app the line is not built in at all
   (`kFromStore`, and never on an iPhone or iPad).
3. **Not PayPal or Ko-fi for now.** They would reach people without a
   GitHub account, but the law's sentence on receiving money through
   such a service names sales, and gifts only for humanitarian
   organizations: the accountant's question first.
4. **Later, if giving should reach the people of the stores: a tip sold
   by the store itself**, after the apps are accepted. That is where
   most people will have the app from, but it costs 15 %, is plainly
   business income, needs Apple's agreement for paid apps with a bank
   account and a tax form, and makes "trader" the likely answer in the
   EU, with an address and a phone number shown on the app's page.

## Later

- **Target SDK 37** (expected to be asked from August 2027): the app
  must then ask for `ACCESS_LOCAL_NETWORK` at run time, with a way on
  when the person says no, and declare it in the console.
- **The Mac App Store** would need the Mac app in a sandbox, which it
  is not. With the paid Apple account the downloaded Mac app can be
  signed and notarised instead, which ends the "cannot be opened"
  question (`docs/releasing.md`).
- **Taking the updater out of the Android download**, when the app is
  in Google Play: the owner's last step, not done.

## Sources (read on 2026-12-28)

Google Play:
[target API level](https://developer.android.com/google/play/requirements/target-sdk),
[16 KB pages](https://developer.android.com/guide/practices/page-sizes),
[app signing](https://support.google.com/googleplay/android-developer/answer/9842756),
[foreground services](https://support.google.com/googleplay/android-developer/answer/13392821),
[installing packages](https://support.google.com/googleplay/android-developer/answer/12085295),
[device and network abuse](https://support.google.com/googleplay/android-developer/answer/9888379),
[Data safety](https://support.google.com/googleplay/android-developer/answer/10787469),
[privacy policy](https://support.google.com/googleplay/android-developer/answer/10144311),
[listing pictures](https://support.google.com/googleplay/android-developer/answer/9866151),
[payments](https://support.google.com/googleplay/android-developer/answer/9858738) and
[its questions](https://support.google.com/googleplay/android-developer/answer/10281818),
[local network permission](https://developer.android.com/privacy-and-security/local-network-permission).

App Store:
[review guidelines](https://developer.apple.com/app-store/review/guidelines/),
[upcoming requirements](https://developer.apple.com/news/upcoming-requirements/),
[required reason API](https://developer.apple.com/documentation/bundleresources/describing-use-of-required-reason-api),
[encryption documents](https://developer.apple.com/help/app-store-connect/reference/app-information/export-compliance-documentation-for-encryption/),
[what the review needs](https://developer.apple.com/help/app-review/before-submitting-for-review/complete-review),
[screenshot sizes](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications),
[privacy details](https://developer.apple.com/app-store/app-privacy-details/),
[trader status](https://developer.apple.com/help/app-store-connect/manage-compliance-information/manage-european-union-digital-services-act-trader-requirements),
[languages](https://developer.apple.com/help/app-store-connect/reference/app-information/app-store-localizations),
[a bundle id of a free team](https://developer.apple.com/forums/thread/855896).

The coffee button:
[Buy Me a Coffee's countries](https://help.buymeacoffee.com/en/articles/6258038-supported-countries-for-payouts-on-buy-me-a-coffee),
[GitHub Sponsors](https://docs.github.com/en/sponsors/getting-started-with-github-sponsors/about-github-sponsors),
[Stripe's countries](https://stripe.com/global),
[a tax adviser on donations over the internet](https://biznis.rs/preduzetnik/kako-se-oporezuju-donacije-na-internetu/),
[the foreign exchange law](https://www.paragraf.rs/propisi/zakon_o_deviznom_poslovanju.html).
