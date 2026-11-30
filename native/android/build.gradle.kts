// Top-level build file.
//
// AGP 9 has built-in Kotlin support, so the `org.jetbrains.kotlin.android`
// plugin is NOT applied anywhere. AGP bundles KGP 2.2.10; putting a newer KGP on
// the buildscript classpath upgrades the Kotlin compiler used by built-in Kotlin
// (https://developer.android.com/build/releases/agp-9-0-0-release-notes#runtime-dependency-on-kotlin-gradle-plugin).
buildscript {
    dependencies {
        classpath(libs.kotlin.gradle.plugin)
    }
}

plugins {
    alias(libs.plugins.android.application) apply false
    alias(libs.plugins.kotlin.serialization) apply false
}
