plugins {
    id("com.android.application")
}

android {
    namespace = "org.strativis.app"
    compileSdk = 36

    defaultConfig {
        // Package name registered in Google Play Console (permanent)
        applicationId = "sedimentary.logs"
        minSdk = 24
        targetSdk = 36
        // Raise versionCode by 1 for every upload to Google Play.
        versionCode = 37
        versionName = "1.8.3"
    }

    buildFeatures {
        buildConfig = true
    }

    // play: the Google Play build (zero external payment or donation links).
    // direct: the standalone / F-Droid APK.
    flavorDimensions += "store"
    productFlavors {
        create("play") {
            dimension = "store"
        }
        create("direct") {
            dimension = "store"
            // the APK you share yourself keeps its original package name
            applicationId = "org.strativis.app"
        }
    }

    buildTypes {
        release {
            isMinifyEnabled = false
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
}

// Strip all PayPal / donation translation entries from merged Google Play assets so zero
// external-payment strings ever exist inside the Play Store App Bundle (.aab) or APK.
tasks.matching { it.name.startsWith("mergePlay") && it.name.endsWith("Assets") }.configureEach {
    doLast {
        val dropKeys = listOf(
            "\"♥ Donate with PayPal\"",
            "\"♥ Support Strativis (donate)\"",
            "\"About and donations\"",
            "support its development with a donation."
        )
        fileTree(outputs.files.singleFile) { include("www/lang/*.js") }.forEach { f ->
            val lines = f.readLines(Charsets.UTF_8)
            val kept = lines.filter { line -> dropKeys.none { k -> line.contains(k) } }
            val fixed = kept.mapIndexed { idx, line ->
                // Ensure valid JSON comma before closing brace if the last ui property was removed
                if (idx + 1 < kept.size && kept[idx + 1].trim() == "}," && line.trimEnd().endsWith(",")) {
                    line.trimEnd().removeSuffix(",")
                } else {
                    line
                }
            }
            f.writeText(fixed.joinToString("\n") + "\n", Charsets.UTF_8)
        }
    }
}
