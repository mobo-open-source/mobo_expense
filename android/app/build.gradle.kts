import java.util.Properties
import java.io.FileInputStream

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}
val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))

    // A key.properties that is incomplete, or still holds the FILL_IN_ values,
    // must stop the build: carrying on would sign the release with the wrong
    // key, or none, and the failure would only surface in Play Console.
    val required = listOf("storePassword", "keyPassword", "keyAlias", "storeFile")
    val unset = required.filter {
        val value = keystoreProperties.getProperty(it)?.trim()
        value.isNullOrEmpty() || value.startsWith("FILL_IN")
    }
    if (unset.isNotEmpty()) {
        throw GradleException(
            "android/key.properties is missing a value for: " +
                unset.joinToString(", ") +
                ". Fill it in, or delete the file to build with the debug key."
        )
    }
    val keystoreFile = rootProject.file(keystoreProperties.getProperty("storeFile"))
    if (!keystoreFile.exists()) {
        throw GradleException(
            "The keystore named in android/key.properties does not exist: $keystoreFile"
        )
    }
}

android {

    namespace = "com.cybrosys.mobo_expenses"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_11
        targetCompatibility = JavaVersion.VERSION_11
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_11.toString()
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.cybrosys.mobo_expenses"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        // Only defined when android/key.properties exists; without it the
        // release config would have no storeFile and packaging fails.
        if (keystorePropertiesFile.exists()) {
            create("release") {
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
                storeFile = keystoreProperties.getProperty("storeFile")?.let { project.file(it) }
                storePassword = keystoreProperties.getProperty("storePassword")
            }
        }
    }

    buildTypes {
        release {
            // Signed with the upload key from android/key.properties when that
            // file exists; otherwise with the debug key, so a local
            // `flutter build apk` still produces an installable APK. A debug-
            // signed APK cannot be published to the Play Store.
            signingConfig = if (keystorePropertiesFile.exists()) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
        }
    }
}

flutter {
    source = "../.."
}
