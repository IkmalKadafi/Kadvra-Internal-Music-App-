# Keep ML Kit on-device language ID & translation classes
-keep class com.google.mlkit.** { *; }
-dontwarn com.google.mlkit.**

# Keep audio_service / media playback classes
-keep class com.ryanheise.** { *; }
-dontwarn com.ryanheise.**
