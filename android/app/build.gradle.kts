plugins {
    id("com.android.application")
    // Firebase (google-services.json in this folder) and Crashlytics.
    id("com.google.gms.google-services")
    id("com.google.firebase.crashlytics")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.akarapps.hub"
    // 37: flutter_local_notifications (prayer reminders) and androidx.core
    // 1.19 need it. Only the SDK we compile against; targetSdk is unchanged.
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    compileOptions {
        // Needed by flutter_local_notifications (scheduled reminders).
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.akarapps.hub"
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

    // Release signing key. GitHub Actions writes the key file from the
    // ANDROID_KEYSTORE_B64 secret and sets these environment variables.
    // Without them (e.g. a local build) release falls back to debug signing.
    val keystorePath = System.getenv("ANDROID_KEYSTORE_PATH")
    val keystorePassword = System.getenv("ANDROID_KEYSTORE_PASSWORD")
    val hasReleaseKey = !keystorePath.isNullOrEmpty() && !keystorePassword.isNullOrEmpty()

    signingConfigs {
        create("release") {
            if (hasReleaseKey) {
                storeFile = file(keystorePath!!)
                storePassword = keystorePassword
                keyAlias = "akarapps"
                keyPassword = keystorePassword
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName(if (hasReleaseKey) "release" else "debug")
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
            // Crashlytics NDK: native (C/C++) crashes. Symbol files turn the
            // addresses in a native crash into function names. The engine
            // ships libflutter.so stripped, so CI downloads the matching
            // unstripped copy into build/native-symbols (see build-apk.yml)
            // and runs uploadCrashlyticsSymbolFileRelease.
            (this as org.gradle.api.plugins.ExtensionAware).extensions.configure(
                com.google.firebase.crashlytics.buildtools.gradle.CrashlyticsExtension::class.java,
            ) {
                nativeSymbolUploadEnabled = true
                val symbols = rootProject.file("../build/native-symbols")
                if (symbols.exists()) unstrippedNativeLibsDir = symbols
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

dependencies {
    // Crashlytics for native crashes (the Flutter plugin covers Dart and
    // Java/Kotlin only). Same Firebase BoM as the firebase_core plugin.
    implementation(platform("com.google.firebase:firebase-bom:35.2.0"))
    implementation("com.google.firebase:firebase-crashlytics-ndk")
    // Needed by flutter_local_notifications (scheduled reminders).
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}
