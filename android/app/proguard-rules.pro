# ==============================================================================
# ProGuard / R8 Rules — VELORA SMA Negeri 2 Tondano (Android Release APK)
# Melindungi Flutter, Firebase, Geolocator, Camera/CameraX, Sqflite,
# Device Info Plus, Shared Preferences, File Picker, Share Plus & Notifications.
# ==============================================================================

-keepattributes *Annotation*, Signature, InnerClasses, EnclosingMethod, Exceptions

# --- Flutter Engine & Embedding ---
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }
-dontwarn io.flutter.embedding.**

# --- Firebase Core, Auth, Firestore & Google Play Services ---
-keep class com.google.firebase.** { *; }
-keep class com.google.firestore.** { *; }
-keep class com.google.android.gms.** { *; }
-keep class com.google.protobuf.** { *; }
-keep class io.grpc.** { *; }
-keep class io.flutter.plugins.firebase.** { *; }

-keepclassmembers class * extends com.google.protobuf.GeneratedMessageLite {
    <fields>;
    <methods>;
}

# --- Gson & flutter_local_notifications ---
-keep class com.google.gson.** { *; }
-keep class com.dexterous.flutterlocalnotifications.** { *; }
-keep class * extends com.google.gson.reflect.TypeToken
-keepclassmembers class * {
    @com.google.gson.annotations.SerializedName <fields>;
}

# --- Geolocator (GPS & Lokasi) ---
-keep class com.baseflow.geolocator.** { *; }
-keep class com.google.android.gms.location.** { *; }

# --- Camera & AndroidX CameraX ---
-keep class io.flutter.plugins.camera.** { *; }
-keep class io.flutter.plugins.camerax.** { *; }
-keep class androidx.camera.** { *; }
-keep interface androidx.camera.** { *; }

# --- Sqflite (Penyimpanan Lokal Offline) ---
-keep class com.tekartik.sqflite.** { *; }

# --- Device Info Plus & Shared Preferences (termasuk AndroidX DataStore) ---
-keep class dev.fluttercommunity.plus.device_info.** { *; }
-keep class io.flutter.plugins.sharedpreferences.** { *; }
-keep class androidx.datastore.** { *; }

# --- File Picker, Path Provider & Share Plus ---
-keep class com.mr.flutter.plugin.filepicker.** { *; }
-keep class dev.fluttercommunity.plus.share.** { *; }
-keep class io.flutter.plugins.pathprovider.** { *; }

# --- AndroidX MultiDex ---
-keep class androidx.multidex.** { *; }

# --- Abaikan peringatan anotasi/kelas opsional JVM pada gRPC/OkHttp/Firebase ---
-dontwarn javax.annotation.**
-dontwarn javax.naming.**
-dontwarn org.codehaus.mojo.animal_sniffer.**
-dontwarn com.google.errorprone.annotations.**
-dontwarn com.google.j2objc.annotations.**
-dontwarn org.conscrypt.**
-dontwarn org.bouncycastle.**
-dontwarn org.openjsse.**
-dontwarn io.perfmark.**
-dontwarn com.squareup.okhttp.**
-dontwarn okhttp3.**
-dontwarn okio.**
