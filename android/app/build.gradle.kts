// Imported by name: inside a Gradle script the word `java` can mean
// Gradle's own "java" extension instead of the Java packages.
import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Secrets stay out of Git: android/local.properties is git-ignored.
// Add a line  MAPS_API_KEY=your-key  there to switch on Google Maps.
val localProperties = Properties()
val localPropertiesFile = rootProject.file("local.properties")
if (localPropertiesFile.exists()) {
    val stream = FileInputStream(localPropertiesFile)
    try {
        localProperties.load(stream)
    } finally {
        stream.close()
    }
}

android {
    namespace = "com.suwasghale.voiceledger"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // Unique app ID on the device and on Google Play.
        applicationId = "com.suwasghale.voiceledger"
        // Android 8.0 (API 26) is the oldest version we support. It matches the
        // test phone (Galaxy A5 2017) and gives us adaptive icons and
        // notification channels without compatibility code.
        // See: https://flutter.dev/to/review-gradle-config
        minSdk = 26
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        // Fills ${MAPS_API_KEY} in AndroidManifest.xml (empty = no Google map).
        manifestPlaceholders["MAPS_API_KEY"] = localProperties.getProperty("MAPS_API_KEY", "")
    }

    buildTypes {
        release {
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
            signingConfig = signingConfigs.getByName("debug")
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
