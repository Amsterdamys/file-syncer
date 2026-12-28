import java.util.Base64
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// The key that signs the app. Android updates an installed app only with a
// file signed by the same key, so the published downloads must always be
// signed with one and the same key. `android/key.properties` (not in git)
// says where that key is; `docs/releasing.md` says how it is set up.
// Without the file the build signs with this computer's own debug key,
// which is enough for a phone you install yourself.
val signingFile = rootProject.file("key.properties")
val signing = Properties().apply {
    if (signingFile.exists()) signingFile.inputStream().use { load(it) }
}

// Whether this is the app for a store (Google Play), which must not
// update itself: `flutter build … --dart-define=FS_STORE=true`. Flutter
// hands what was defined to Gradle as `dart-defines`, each one in
// base64. The same word decides in Dart (`kFromStore` in
// `lib/src/version.dart`).
val forStore = ((project.findProperty("dart-defines") as String?) ?: "")
    .split(",")
    .filter { it.isNotEmpty() }
    .map { String(Base64.getDecoder().decode(it)) }
    .contains("FS_STORE=true")

android {
    namespace = "dev.screensync.screensync"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "dev.screensync.screensync"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (signingFile.exists()) {
            create("release") {
                storeFile = file(signing.getProperty("storeFile"))
                storePassword = signing.getProperty("storePassword")
                keyAlias = signing.getProperty("keyAlias")
                keyPassword = signing.getProperty("keyPassword")
            }
        }
    }

    // The store's app: `src/store/AndroidManifest.xml` takes the app's
    // own updating out of the manifest.
    if (forStore) {
        sourceSets.getByName("release").manifest.srcFile(
            "src/store/AndroidManifest.xml",
        )
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName(
                if (signingFile.exists()) "release" else "debug",
            )
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}
