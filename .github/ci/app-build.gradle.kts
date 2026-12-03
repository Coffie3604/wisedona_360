import java.util.Properties
import java.io.FileInputStream

plugins {
    id("com.android.application")
    id("com.google.gms.google-services")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Release signing is driven by android/key.properties, which is gitignored.
// Create it with: storeFile, storePassword, keyAlias, keyPassword.
// Without it, release builds fall back to debug keys so local builds still work.
val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
val hasReleaseKeystore = keystorePropertiesFile.exists()
if (hasReleaseKeystore) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

// CI has no key.properties, so sign with a generated debug keystore. AGP's
// implicit "debug" signing config depends on ~/.android/debug.keystore being
// discovered, which is unreliable under `flutter build`; point at the file
// explicitly instead. Overridable via -PdebugKeystore=/path/to/keystore.
// `flutter build apk` does not forward -P flags to Gradle, so resolve the
// keystore from the environment instead of a project property.
val debugKeystoreFile = file(
    (project.findProperty("debugKeystore") as String?)
        ?: System.getenv("DEBUG_KEYSTORE")
        ?: "${System.getenv("HOME") ?: System.getProperty("user.home")}/.android/debug.keystore",
)
val hasDebugKeystore = debugKeystoreFile.exists()
logger.lifecycle(
    "CI signing: releaseKeystore=$hasReleaseKeystore debugKeystore=$hasDebugKeystore " +
        "path=${debugKeystoreFile.absolutePath}",
)

android {
    namespace = "com.wisedona.wisedona_360"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.wisedona.wisedona_360"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        // Ship arm64-v8a only, matching the local Termux build.
        ndk {
            abiFilters += listOf("arm64-v8a")
        }
    }

    lint {
        // Plugin lint (e.g. :firebase_core:lintVitalAnalyzeRelease) can crash
        // inside its own KDoc/FIR parser and fail the release build. Lint is
        // not a release gate here; `flutter analyze` runs separately.
        checkReleaseBuilds = false
        abortOnError = false
    }

    signingConfigs {
        if (hasReleaseKeystore) {
            create("release") {
                keyAlias = keystoreProperties["keyAlias"] as String
                keyPassword = keystoreProperties["keyPassword"] as String
                storeFile = file(keystoreProperties["storeFile"] as String)
                storePassword = keystoreProperties["storePassword"] as String
            }
        }
        if (hasDebugKeystore) {
            create("ciDebug") {
                keyAlias = "androiddebugkey"
                keyPassword = "android"
                storeFile = debugKeystoreFile
                storePassword = "android"
            }
        }
    }

    buildTypes {
        release {
            // R8 code shrinking + obfuscation. Required to stay under the
            // Feb 2027 Play code-size and memory thresholds.
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
            signingConfig = when {
                hasReleaseKeystore -> signingConfigs.getByName("release")
                // No keystore yet: debug keys keep local release builds working.
                // Play Store will reject these, so this must be fixed before publishing.
                hasDebugKeystore -> signingConfigs.getByName("ciDebug")
                else -> null
            }
            logger.lifecycle(
                "CI signing: release buildType signingConfig=" +
                    (signingConfig?.name ?: "NONE"),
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
