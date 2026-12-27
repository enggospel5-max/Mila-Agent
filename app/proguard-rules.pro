# Keep only metadata required by annotation-based Android/ML libraries.
-keepattributes Signature,*Annotation*,InnerClasses,EnclosingMethod
 
# FlutterActivity discovers this generated class by name at runtime.
# Keep it and its plugin references when R8 shrinks the preview/release APK.
-keep class io.flutter.plugins.GeneratedPluginRegistrant { *; }
-keep class com.tekartik.sqflite.** { *; }
