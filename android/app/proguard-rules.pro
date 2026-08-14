# Web2Dock R8 / ProGuard Rules
# Scoped strictly to reflection-invoked JNI / WebView bridge classes.

-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.embedding.** { *; }
-keep class io.flutter.plugins.** { *; }

# Flutter embedding references optional Play Store deferred components APIs not bundled in GPL builds.
-dontwarn com.google.android.play.core.splitcompat.**
-dontwarn com.google.android.play.core.splitinstall.**
-dontwarn com.google.android.play.core.tasks.**

# Keep JS interface methods exposed by Web2Dock's blob download helper
-keepclassmembers class io.github.jinsu2005.web2dock.engine.Web2DockEngineView$BlobDownloadBridge {
    @android.webkit.JavascriptInterface <methods>;
}
