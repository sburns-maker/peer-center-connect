# Keep Flutter & JNI Baresip entrypoints intact under R8 minification
-keep class com.peercenter.connect.BaresipEngine { *; }
-keep class com.peercenter.connect.MainActivity { *; }
-keep class com.peercenter.connect.PeerCenterConnectionService { *; }
-keep class com.peercenter.connect.PeerCenterFirebaseService { *; }
-keep class com.peercenter.connect.FcmTokenManager { *; }
-keep class com.peercenter.connect.IncomingCallActionReceiver { *; }
-keepclassmembers class com.peercenter.connect.** {
    native <methods>;
    public static void onNativeEvent(...);
}
-dontwarn com.google.errorprone.annotations.**
-dontwarn javax.annotation.**
