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

android {
    namespace = "com.wisedona.wisedona_360"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.wisedona.wisedona_360"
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
        // Ship arm64-v8a only. This host is ARM64 and the debug Flutter engines
        // for the other ABIs add ~320 MB to the APK for no benefit here.
        ndk {
            abiFilters += listOf("arm64-v8a")
        }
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
    }

    // Declaring our own CMake path stops Flutter's Gradle plugin from installing
    // its synthetic CMakeLists.txt (which only exists to trigger an NDK download
    // and cannot be configured here: the SDK's CMake is x86-64 on an ARM64 host).
    // The referenced project builds no native code.
    externalNativeBuild {
        cmake {
            path = file("src/main/cpp/CMakeLists.txt")
            // The SDK's bundled CMake/Ninja are x86-64 binaries and cannot execute
            // on this ARM64 host. Use Termux's native ARM64 toolchain instead.
            version = "4.5.0"
        }
    }

    defaultConfig {
        externalNativeBuild {
            cmake {
                // The NDK on this machine is a stub (no toolchain file). The stub
                // CMakeLists.txt above declares LANGUAGES NONE, so no compiler is
                // needed; point CMake at a no-op shim instead of the missing NDK one.
                arguments += listOf(
                    "-DCMAKE_TOOLCHAIN_FILE=${file("src/main/cpp/toolchain-shim.cmake").absolutePath}",
                )
            }
        }
    }

    // The NDK on this machine is a stub. Its llvm-strip path has been populated
    // with a symlink to Termux's native ARM64 llvm-strip, so AGP's
    // stripDebugSymbols task works and the Flutter engine ships stripped
    // (~11 MB per ABI instead of ~162 MB).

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
            signingConfig = if (hasReleaseKeystore) {
                signingConfigs.getByName("release")
            } else {
                // No keystore yet: debug keys keep local release builds working.
                // Play Store will reject these, so this must be fixed before publishing.
                signingConfigs.getByName("debug")
            }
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
