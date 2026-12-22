# Copies of other people's packages

## bonsoir_android

The Android part of [Bonsoir](https://github.com/Skyost/Bonsoir), version
7.1.4, under its MIT license (`bonsoir_android/LICENSE`), used through
`dependency_overrides` in `app/pubspec.yaml`.

One change, in `android/src/main/kotlin/fr/skyost/bonsoir/MethodCallHandler.kt`
(marked "File Syncer"): announcing a service (`broadcast.start`) no longer
takes the Wi-Fi multicast lock, and its end no longer gives it back.
Discovery still takes it while it runs.

Why: a phone that receives in the background announces itself all the
time, so the lock was held all the time, and HONOR's system manager
called File Syncer "power-intensive" (2026-12-22). Android answers for an
announced service by itself, and the computers also ask every address
directly. `docs/decisions.md`, "Nothing searches in the background".

The pubspec's `resolution: workspace` line was taken out: here it is not
part of Bonsoir's workspace.

When Bonsoir is updated, copy the new `bonsoir_android` here and make the
same change again, or drop the copy if Bonsoir lets announcing go without
the lock.
