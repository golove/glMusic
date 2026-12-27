# Preserve line numbers for readable crash stack traces
-keepattributes SourceFile,LineNumberTable
-renamesourcefileattribute SourceFile

# Kotlinx Serialization
-keepattributes *Annotation*, InnerClasses
-dontnote kotlinx.serialization.AnnotationsKt
-keepclassmembers class kotlinx.serialization.json.** {
    *** Companion;
}
-keepclasseswithmembers class kotlinx.serialization.json.** {
    kotlinx.serialization.KSerializer serializer(...);
}
-keep,includedescriptorclasses class com.golove.glmusic.**$$serializer { *; }
-keepclassmembers class com.golove.glmusic.** {
    *** Companion;
}
-keepclasseswithmembers class com.golove.glmusic.** {
    kotlinx.serialization.KSerializer serializer(...);
}

# Glance AppWidget & ActionCallbacks (instantiated reflectively by Glance)
-keep class com.golove.glmusic.widget.** { *; }
-keep class * implements androidx.glance.appwidget.action.ActionCallback {
    public <init>();
}

# Room & Media3 service entry points
-keep class com.golove.glmusic.data.local.** { *; }
-keep class com.golove.glmusic.player.PlaybackService { *; }

# OkHttp optional platform integrations
-dontwarn okhttp3.**
-dontwarn okio.**
-dontwarn org.conscrypt.**
-dontwarn org.bouncycastle.**
-dontwarn org.openjsse.**
-dontwarn org.codehaus.mojo.animal_sniffer.**
