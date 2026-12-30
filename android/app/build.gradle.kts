import java.util.Properties

plugins {
    id("com.android.application")
    // START: FlutterFire Configuration
    id("com.google.gms.google-services")
    // END: FlutterFire Configuration
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Release key, kept outside git. Without it (CI, other clones) the release build
// falls back to the debug key.
val keyProperties = Properties().apply {
    val file = rootProject.file("key.properties")
    if (file.exists()) file.inputStream().use { load(it) }
}

android {
    namespace = "com.gymtracker"
    // 37: required by flutter_local_notifications 23 (and androidx.core 1.19).
    compileSdk = 37
    // Pinned to the NDK installed via Android Studio. Gradle auto-install of
    // Flutter's default NDK fails with the new Android CLI (sdkmanager wrapper).
    ndkVersion = "30.0.16248370"

    compileOptions {
        // Needed by flutter_local_notifications (scheduled rest-timer alerts).
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.gymtracker"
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
        if (!keyProperties.isEmpty) {
            create("release") {
                storeFile = file(keyProperties.getProperty("storeFile"))
                storePassword = keyProperties.getProperty("storePassword")
                keyAlias = keyProperties.getProperty("keyAlias")
                keyPassword = keyProperties.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.findByName("release") ?: signingConfigs.getByName("debug")
        }
    }
}

// The released APK is for 64-bit ARM phones only: the code for emulators and
// old 32-bit phones was two thirds of it. Debug builds keep all of them.
androidComponents {
    onVariants(selector().withBuildType("release")) { variant ->
        variant.packaging.jniLibs.excludes.addAll(
            "lib/x86/**", "lib/x86_64/**", "lib/armeabi-v7a/**",
        )
        // Only descriptions of the Firebase protocol; never read by the app.
        variant.packaging.resources.excludes.add("google/**/*.proto")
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

dependencies {
    // Live Updates for the rest countdown; same version as
    // flutter_local_notifications.
    implementation("androidx.core:core:1.19.0")
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}
