import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

/// 固定的发布签名（android/key.properties + android/app/work_photos.jks）。
///
/// 为什么要显式配置：默认 release 走 `signingConfigs.getByName("debug")`，
/// 也就是用**本机** `~/.android/debug.keystore` 签——换一台电脑重新构建，
/// 签名证书就变了，Android 会以 INSTALL_FAILED_UPDATE_INCOMPATIBLE 拒绝
/// 覆盖安装，只能卸载重装（丢应用内数据）。固定 keystore 后，任何机器
/// 打出来的包都能原地升级。
val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

android {
    namespace = "com.example.work_photos"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.example.work_photos"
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
        create("release") {
            if (keystorePropertiesFile.exists()) {
                keyAlias = keystoreProperties["keyAlias"] as String
                keyPassword = keystoreProperties["keyPassword"] as String
                storeFile = file(keystoreProperties["storeFile"] as String)
                storePassword = keystoreProperties["storePassword"] as String
            }
        }
    }

    buildTypes {
        release {
            signingConfig = if (keystorePropertiesFile.exists()) {
                signingConfigs.getByName("release")
            } else {
                // 没有 key.properties 时退回 debug 签名，保证小规模开发仍可打包。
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

dependencies {
    // 相机快捷入口用 androidx.core 的 FileProvider，将输出文件映射为带临时授权的
    // content:// Uri 交给系统相机写入（Android 7+ 禁止 file:// 跨应用传递）。
    // 该库本已随 Flutter 生态传递存在于依赖图中，此处显式声明仅为确保 :app
    // 模块在编译期可见；版本按「就高」由 Gradle 与传递依赖去重，不新增运行时代价。
    implementation("androidx.core:core:1.13.1")
}
