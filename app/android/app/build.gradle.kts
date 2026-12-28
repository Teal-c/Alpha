import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// The key every version is signed with: cles/, out of git, made by
// scripts/creer-cles.sh. Android refuses an update signed with another one.
// Without it, the package is only good for a trial.
val keyFile = rootProject.file("../../cles/android.properties")

// The player comes for every processor: only those being built for are kept.
val wanted = (findProperty("target-platform") as String? ?: "").split(",")
val unwanted = mapOf(
    "android-arm" to "armeabi-v7a",
    "android-arm64" to "arm64-v8a",
    "android-x64" to "x86_64",
    "android-x86" to "x86",
).filterKeys { it !in wanted }.values

android {
    namespace = "local.alpha.tv"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "local.alpha.tv"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        // The virtual television plays the part of a phone, for a trial.
        buildConfigField("boolean", "AS_PHONE", "${System.getenv("ALPHA_TELEPHONE") == "1"}")
    }

    buildFeatures {
        buildConfig = true
    }

    packaging {
        jniLibs.excludes += unwanted.map { "lib/$it/**" }
    }

    signingConfigs {
        create("alpha") {
            if (keyFile.exists()) {
                val values = Properties().apply { keyFile.inputStream().use { load(it) } }
                storeFile = keyFile.resolveSibling("android.jks")
                storePassword = values.getProperty("password")
                keyAlias = "alpha"
                keyPassword = values.getProperty("password")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName(if (keyFile.exists()) "alpha" else "debug")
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
