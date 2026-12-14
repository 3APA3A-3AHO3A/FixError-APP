plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "app.fixerror.client"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "app.fixerror.client"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = 24
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    // Ядро лежит в APK как libprizrak.so и запускается отдельным процессом из
    // nativeLibraryDir: с Android 10 исполнять файлы можно только оттуда (W^X).
    // Поэтому библиотеки распаковываются при установке, а не читаются из APK.
    packaging {
        jniLibs {
            useLegacyPackaging = true
        }
    }

    externalNativeBuild {
        cmake {
            path = file("src/main/cpp/CMakeLists.txt")
        }
    }

    // Постоянный тестовый ключ приходит из CI (секреты репозитория), чтобы новые
    // сборки ставились поверх старых. Без него — отладочный ключ.
    val fxKeystore = System.getenv("FX_KEYSTORE_FILE")?.takeIf { file(it).exists() }
    signingConfigs {
        if (fxKeystore != null) {
            create("fixerror") {
                storeFile = file(fxKeystore)
                storePassword = System.getenv("FX_KEYSTORE_PASSWORD")
                keyAlias = System.getenv("FX_KEY_ALIAS")
                keyPassword = System.getenv("FX_KEY_PASSWORD")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName(if (fxKeystore != null) "fixerror" else "debug")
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
