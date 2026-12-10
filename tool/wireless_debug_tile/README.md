# Wireless debugging tile

A very small Android app that puts a **Wireless debugging** tile into the
quick settings panel, beside Wi-Fi and mobile data. One tap turns
Android's wireless debugging on or off, so that a computer can install a
build on the phone over Wi-Fi without a trip through Settings → Developer
options each time.

It is not part of File Syncer and knows nothing about it: any app can be
tried on a phone this way. It was made on 2026-12-08 for the owner's
HONOR and kept here so that it can be built again.

- Package: `local.tools.wirelessdebugtile`. The tile:
  `local.tools.wirelessdebugtile/.WirelessDebugTileService`.
- It switches the system setting `adb_wifi_enabled`. That needs the
  permission `WRITE_SECURE_SETTINGS`, which only a computer with `adb`
  can give, once per phone. Without it the tile is grey and says "Needs
  permission".
- Opened from the list of apps it shows whether it has the permission
  and whether wireless debugging is on.
- **Wireless debugging lets a computer that was paired with the phone
  install apps and read the phone's data** while it is on. Leave it off
  when nothing is being installed: the tile makes that one tap.

## Build

```sh
export JAVA_HOME=…      # a JDK 17 or newer (on the build Mac: Homebrew's openjdk@21)
export ANDROID_HOME=…   # the Android SDK (on a Mac: ~/Library/Android/sdk)
cd tool/wireless_debug_tile
./gradlew :app:assembleDebug
# the app: app/build/outputs/apk/debug/app-debug.apk
```

It is signed with the debug key of the computer that builds it. A phone
that has it from another computer must uninstall it before the new file
goes on (it keeps nothing worth keeping).

## Put it on a phone (once)

1. On the phone: Developer options on, then **Wireless debugging**
   (Russian: «Для разработчиков» → «Беспроводная отладка»), on the same
   Wi-Fi as the computer. The first time, pair: **Pair device with
   pairing code** («Подключение устройства с помощью кода
   подключения») shows six digits and an address; on the computer
   `adb pair <address>:<port> <the six digits>`. A paired phone is found
   by `adb devices` by itself afterwards. A cable works too.
2. `adb install app/build/outputs/apk/debug/app-debug.apk`
3. `adb shell pm grant local.tools.wirelessdebugtile android.permission.WRITE_SECURE_SETTINGS`
4. `adb shell cmd statusbar add-tile local.tools.wirelessdebugtile/.WirelessDebugTileService`
   puts the tile into the panel. Where that does not work, add it by
   hand in the panel's edit mode (the pencil).

With several phones attached, give each command `-s <the phone>` (from
`adb devices`).

## What was seen

- **HONOR, Android 17 (2026-12-08):** installed, granted and added as
  above; the first install waited for a tap on a Play Protect question on
  the phone. Off and on again from the tile, the phone came back to the
  paired Mac by itself in about 8 seconds, without pairing again. The
  firmware has no developer tiles of its own, and the app's own request
  to add its tile (the button in the app) answered 101 and added
  nothing; `cmd statusbar add-tile` added it. After a firmware update
  the phone no longer knew the Mac: `adb pair` again.
