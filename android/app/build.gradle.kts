import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    FileInputStream(keystorePropertiesFile).use { keystoreProperties.load(it) }
}

fun signingProp(propKey: String, envKey: String): String? {
    val fromEnv = System.getenv(envKey)?.trim()
    if (!fromEnv.isNullOrEmpty()) return fromEnv
    val fromFile = keystoreProperties.getProperty(propKey)?.trim()
    return if (!fromFile.isNullOrEmpty()) fromFile else null
}

val releaseStoreFilePath = signingProp("storeFile", "VALENCE_ANDROID_KEYSTORE_FILE")
val releaseStorePassword = signingProp("storePassword", "VALENCE_ANDROID_KEYSTORE_PASSWORD")
val releaseKeyAlias = signingProp("keyAlias", "VALENCE_ANDROID_KEY_ALIAS")
val releaseKeyPassword = signingProp("keyPassword", "VALENCE_ANDROID_KEY_PASSWORD")
val releaseKeystoreFile = releaseStoreFilePath?.let { path ->
    val direct = file(path)
    if (direct.exists()) direct else rootProject.file(path)
}
val hasReleaseSigning =
    releaseKeystoreFile != null &&
        releaseKeystoreFile.exists() &&
        releaseStorePassword != null &&
        releaseKeyAlias != null &&
        releaseKeyPassword != null

android {
    namespace = "app.valence.mizauka"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "app.valence.mizauka"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (hasReleaseSigning) {
            create("release") {
                storeFile = releaseKeystoreFile
                storePassword = releaseStorePassword
                keyAlias = releaseKeyAlias
                keyPassword = releaseKeyPassword
            }
        }
    }

    buildTypes {
        release {
            // Uses persistent release keystore when configured via android/key.properties
            // or VALENCE_ANDROID_KEYSTORE_* env vars; falls back to debug key for local/PR builds.
            signingConfig = if (hasReleaseSigning) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
        }
    }

    lint {
        // file_selector_android currently crashes Android lint's release
        // analysis on CI. Release builds do not need lint to produce the APK.
        checkReleaseBuilds = false
        abortOnError = false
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
