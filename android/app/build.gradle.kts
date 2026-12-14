plugins {
    id("com.android.application")
    // START: FlutterFire Configuration
    id("com.google.gms.google-services")
    // END: FlutterFire Configuration
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val academySigningFile = providers.environmentVariable("ACADEMY_KEYSTORE_FILE").orNull
val academySigningPassword = providers.environmentVariable("ACADEMY_KEYSTORE_PASSWORD").orNull
val academySigningAlias = providers.environmentVariable("ACADEMY_KEY_ALIAS").orNull
val academySigningKeyPassword = providers.environmentVariable("ACADEMY_KEY_PASSWORD").orNull

android {
    namespace = "com.example.ac_repairing_academy"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.example.ac_repairing_academy"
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

    if (academySigningFile != null && academySigningPassword != null &&
        academySigningAlias != null && academySigningKeyPassword != null
    ) {
        val academyRelease = signingConfigs.create("academyRelease") {
            storeFile = file(academySigningFile)
            storePassword = academySigningPassword
            keyAlias = academySigningAlias
            keyPassword = academySigningKeyPassword
        }
        buildTypes.getByName("release").signingConfig = academyRelease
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
