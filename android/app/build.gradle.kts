import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Upload-Schlüssel (Release): android/key.properties (gitignored) zeigt auf den
// Keystore außerhalb des Repos. Fehlt die Datei, signiert der
// Release-Build mit dem Debug-Schlüssel (nur für Tests, nicht für den Store).
val keystoreProperties = Properties().apply {
    val f = rootProject.file("key.properties")
    if (f.exists()) f.inputStream().use { load(it) }
}
val hasUploadKey = keystoreProperties.getProperty("storeFile") != null

android {
    namespace = "com.intsode.areole"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.intsode.areole"
        // Android 7.0: dauerhafte SAF-Berechtigungen, EXTRA_INITIAL_URI ab 8.0
        // wird zur Laufzeit geprüft. Flutter verlangt selbst mindestens 24.
        minSdk = maxOf(flutter.minSdkVersion, 24)
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        // MIME-Typ des .mmap-Formats für die Intent-Filter im Manifest (vom
        // Format vorgegeben, nicht änderbar; aus Teilen zusammengesetzt wie
        // lib/format/mmap/format_ids.dart).
        val vendor = "mind" + "jet"
        val product = "mind" + "manager"
        manifestPlaceholders["mmapMimeType"] = "application/vnd.$vendor.$product"
    }

    signingConfigs {
        if (hasUploadKey) {
            create("upload") {
                storeFile = file(keystoreProperties.getProperty("storeFile"))
                storePassword = keystoreProperties.getProperty("storePassword")
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            // -PdebugSign=true erzwingt den Debug-Schlüssel (Test-APK für den Emulator).
            val forceDebug = project.findProperty("debugSign")?.toString() == "true"
            signingConfig = if (hasUploadKey && !forceDebug) {
                signingConfigs.getByName("upload")
            } else {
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
