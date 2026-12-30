# Keep only metadata required by annotation-based Android/ML libraries.
-keepattributes Signature,*Annotation*,InnerClasses,EnclosingMethod
 
# FlutterActivity discovers this generated class by name at runtime.
# Keep it and its plugin references when R8 shrinks the preview/release APK.
-keep class io.flutter.plugins.GeneratedPluginRegistrant { *; }
-keep class com.tekartik.sqflite.** { *; }

# ML Kit's Flutter bridge references optional script recognizers. Mila currently
# ships Latin OCR only, so keep the optional language packs out of every APK.
-dontwarn com.google.mlkit.vision.text.chinese.**
-dontwarn com.google.mlkit.vision.text.devanagari.**
-dontwarn com.google.mlkit.vision.text.japanese.**
-dontwarn com.google.mlkit.vision.text.korean.**

# The Flutter bridge locates the one enabled AccessibilityService instance reflectively.
-keepclassmembers class slayer.accessibility.service.flutter_accessibility_service.AccessibilityListener {
    private static slayer.accessibility.service.flutter_accessibility_service.AccessibilityListener instance;
}
