# Flutter / Firebase keep rules for R8.
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }
-keep class com.google.firebase.** { *; }
-keep class com.google.android.gms.** { *; }
-keep class com.dexterous.** { *; }
-dontwarn com.google.android.play.core.**
-dontwarn io.flutter.embedding.**
-keepattributes *Annotation*, Signature, InnerClasses, EnclosingMethod, SourceFile, LineNumberTable
