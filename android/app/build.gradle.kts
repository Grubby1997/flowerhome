import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// 签名配置从 android/key.properties 读取。
// 这个文件和 .jks 都不进版本库，见 .gitignore。
val keystorePropertiesFile = rootProject.file("key.properties")
val keystoreProperties = Properties()
val hasReleaseKey = keystorePropertiesFile.exists()
if (hasReleaseKey) {
    FileInputStream(keystorePropertiesFile).use { keystoreProperties.load(it) }
}

android {
    namespace = "com.chengbiao.flowerhome"
    // permission_handler 14.x 要求 compileSdk 37
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        // flutter_local_notifications 用到 java.time，低版本 Android 需要脱糖
        isCoreLibraryDesugaringEnabled = true
    }

    defaultConfig {
        applicationId = "com.chengbiao.flowerhome"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        // 有 key.properties 才建 release 签名，没有就回退 debug（方便本地调试）
        if (hasReleaseKey) {
            create("release") {
                keyAlias = keystoreProperties["keyAlias"] as String
                keyPassword = keystoreProperties["keyPassword"] as String
                // key.properties 里的 storeFile 是相对 android/ 目录的路径，
                // 必须用 rootProject.file() 解析；用 file() 会相对 app/ 模块目录，
                // 导致 CI 上找不到 android/flowerhome-release.jks。
                storeFile = rootProject.file(keystoreProperties["storeFile"] as String)
                storePassword = keystoreProperties["storePassword"] as String
            }
        }
    }

    // 某些插件（image_picker_android）的 lint 分析会崩：
    // NoSuchMethodError: JavaDocParser.parseDataItem —— 这是 AGP 9.x 的 lint bug，
    // 不是我们的代码问题，所以 release 构建跳过 lint。
    lint {
        checkReleaseBuilds = false
        abortOnError = false
    }

    buildTypes {
        release {
            signingConfig = if (hasReleaseKey) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
            // 代码混淆先关掉：项目用了 sqflite、notifications 等反射较多的库，
            // 没写规则就开混淆容易运行时崩。等有需要再加 proguard 规则。
            isMinifyEnabled = false
            isShrinkResources = false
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
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}
