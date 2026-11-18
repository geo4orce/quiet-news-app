plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val uploadKeystore = providers.environmentVariable("QUIET_NEWS_UPLOAD_KEYSTORE").orNull
val uploadStorePassword = providers.environmentVariable("QUIET_NEWS_UPLOAD_STORE_PASSWORD").orNull
val uploadKeyAlias = providers.environmentVariable("QUIET_NEWS_UPLOAD_KEY_ALIAS").orNull
val uploadKeyPassword = providers.environmentVariable("QUIET_NEWS_UPLOAD_KEY_PASSWORD").orNull
val hasUploadSigning = listOf(
    uploadKeystore, uploadStorePassword, uploadKeyAlias, uploadKeyPassword,
).all { !it.isNullOrBlank() }

require(hasUploadSigning || listOf(
    uploadKeystore, uploadStorePassword, uploadKeyAlias, uploadKeyPassword,
).all { it == null }) {
    "Set all four QUIET_NEWS_UPLOAD_* signing variables, or unset all four for an unsigned local build."
}

android {
    namespace = "ai.quietnews.reader"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "ai.quietnews.reader"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    if (hasUploadSigning) {
        signingConfigs {
            create("upload") {
                storeFile = file(requireNotNull(uploadKeystore))
                storePassword = uploadStorePassword
                keyAlias = uploadKeyAlias
                keyPassword = uploadKeyPassword
            }
        }

        buildTypes {
            release {
                signingConfig = signingConfigs.getByName("upload")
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
