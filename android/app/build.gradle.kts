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

// Release signing key (docs/RELEASE.md). android/key.properties and the
// .jks keystore are git-ignored: the key and its passwords never reach Git.
val keyProperties = Properties()
val keyPropertiesFile = rootProject.file("key.properties")
val hasReleaseKey = keyPropertiesFile.exists()
if (hasReleaseKey) {
    val stream = FileInputStream(keyPropertiesFile)
    try {
        keyProperties.load(stream)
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

    signingConfigs {
        if (hasReleaseKey) {
            create("release") {
                keyAlias = keyProperties.getProperty("keyAlias")
                keyPassword = keyProperties.getProperty("keyPassword")
                storeFile = file(keyProperties.getProperty("storeFile"))
                storePassword = keyProperties.getProperty("storePassword")
            }
        }
    }

    buildTypes {
        release {
            // With android/key.properties: signed with the real upload key
            // (needed for Google Play). Without it (CI, another laptop):
            // the debug key, so `flutter build apk --release` still works –
            // but such an APK must not be published.
            signingConfig = if (hasReleaseKey) {
                signingConfigs.getByName("release")
            } else {
                logger.warn("android/key.properties not found: release build signed with the DEBUG key")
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
