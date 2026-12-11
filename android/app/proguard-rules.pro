# GenQR Pro — R8 rules for the release build.
# The Flutter Gradle plugin already adds the engine's keep rules.

# Flutter's deferred-components support references Play Core classes that
# this app does not ship; silence the missing-class errors R8 raises for them.
-dontwarn com.google.android.play.core.**

# share_plus / image_picker use AndroidX FileProvider declared in their manifests.
-keep class androidx.core.content.FileProvider { *; }
