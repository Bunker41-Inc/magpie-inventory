plugins {
    alias(libs.plugins.android.application)
    alias(libs.plugins.kotlin.serialization)
}

// ---------------------------------------------------------------------------
// Build-time configuration (no secrets are committed).
//
//   magpie.debugBaseUrl     default http://10.0.2.2:3000  (Android emulator -> host's localhost)
//   magpie.releaseBaseUrl   default https://magpieinventory.com
//   magpie.appLinkHost      default magpieinventory.com (must match the assetlinks.json host)
//
// Release signing (optional; release is left unsigned when absent). Each value is read
// from a Gradle property first, then from an environment variable:
//   magpie.signing.storeFile      / MAGPIE_SIGNING_STORE_FILE
//   magpie.signing.storePassword  / MAGPIE_SIGNING_STORE_PASSWORD
//   magpie.signing.keyAlias       / MAGPIE_SIGNING_KEY_ALIAS
//   magpie.signing.keyPassword    / MAGPIE_SIGNING_KEY_PASSWORD
// ---------------------------------------------------------------------------
fun setting(property: String, env: String? = null): String? =
    providers.gradleProperty(property).orNull?.takeIf { it.isNotBlank() }
        ?: env?.let { providers.environmentVariable(it).orNull?.takeIf { v -> v.isNotBlank() } }

val debugBaseUrl = setting("magpie.debugBaseUrl", "MAGPIE_DEBUG_BASE_URL") ?: "http://10.0.2.2:3000"
val releaseBaseUrl = setting("magpie.releaseBaseUrl", "MAGPIE_RELEASE_BASE_URL") ?: "https://magpieinventory.com"
val appLinkHost = setting("magpie.appLinkHost", "MAGPIE_APP_LINK_HOST") ?: "magpieinventory.com"

val signingStoreFile = setting("magpie.signing.storeFile", "MAGPIE_SIGNING_STORE_FILE")
val signingStorePassword = setting("magpie.signing.storePassword", "MAGPIE_SIGNING_STORE_PASSWORD")
val signingKeyAlias = setting("magpie.signing.keyAlias", "MAGPIE_SIGNING_KEY_ALIAS")
val signingKeyPassword = setting("magpie.signing.keyPassword", "MAGPIE_SIGNING_KEY_PASSWORD")
val hasReleaseSigning = listOf(signingStoreFile, signingStorePassword, signingKeyAlias, signingKeyPassword).all { it != null }

fun String.asBuildConfigString() = "\"" + replace("\\", "\\\\").replace("\"", "\\\"") + "\""

android {
    namespace = "com.example.magpie"
    compileSdk = 36

    defaultConfig {
        // Placeholder application id; change before publishing (see README "Release checklist").
        applicationId = "ca.bunker41.magpieinventory"
        minSdk = 28
        targetSdk = 36
        versionCode = 1
        versionName = "0.1.0"

        buildConfigField("String", "APP_LINK_HOST", appLinkHost.asBuildConfigString())
        manifestPlaceholders["appLinkHost"] = appLinkHost
    }

    signingConfigs {
        if (hasReleaseSigning) {
            create("release") {
                storeFile = file(signingStoreFile!!)
                storePassword = signingStorePassword
                keyAlias = signingKeyAlias
                keyPassword = signingKeyPassword
            }
        }
    }

    buildTypes {
        debug {
            buildConfigField("String", "BASE_URL", debugBaseUrl.asBuildConfigString())
        }
        release {
            buildConfigField("String", "BASE_URL", releaseBaseUrl.asBuildConfigString())
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
            if (hasReleaseSigning) signingConfig = signingConfigs.getByName("release")
        }
    }

    buildFeatures {
        buildConfig = true
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    testOptions {
        unitTests.all { it.useJUnit() }
    }

    packaging {
        resources.excludes += setOf("META-INF/{AL2.0,LGPL2.1}", "META-INF/versions/9/OSGI-INF/MANIFEST.MF")
    }
}

dependencies {
    implementation(libs.hotwire.core)
    implementation(libs.hotwire.navigation.fragments)

    implementation(libs.androidx.core.ktx)
    implementation(libs.androidx.appcompat)
    implementation(libs.androidx.activity.ktx)
    implementation(libs.androidx.constraintlayout)
    implementation(libs.androidx.lifecycle.process)
    implementation(libs.androidx.lifecycle.runtime.ktx)
    implementation(libs.androidx.work.runtime.ktx)
    implementation(libs.material)

    implementation(libs.camera.camera2)
    implementation(libs.camera.lifecycle)
    implementation(libs.camera.view)
    implementation(libs.camera.mlkit.vision)
    implementation(libs.mlkit.barcode.scanning) // bundled model: works offline, no Play Services download

    implementation(libs.okhttp)
    implementation(libs.kotlinx.serialization.json)
    implementation(libs.kotlinx.coroutines.android)

    testImplementation(libs.junit)
    testImplementation(libs.okhttp.mockwebserver)
    testImplementation(libs.kotlinx.coroutines.test)
}
