# Flutter / Firebase release rules.
# R8 strips classes it cannot see being used reflectively. Firebase and the
# Places API JSON parsing both rely on reflection, so keep them.

# Firebase
-keep class com.google.firebase.** { *; }
-keep class com.google.android.gms.** { *; }
-dontwarn com.google.firebase.**
-dontwarn com.google.android.gms.**

# Flutter embedding
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }
-dontwarn io.flutter.**

# Keep annotations used by Firebase serialization
-keepattributes Signature
-keepattributes *Annotation*
-keepattributes EnclosingMethod
-keepattributes InnerClasses

# Keep model classes that may be deserialized
-keepclassmembers class * {
    @com.google.firebase.firestore.PropertyName <fields>;
}
