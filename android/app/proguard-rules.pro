# FR-G14 (R8 in release builds).

# lpa_jni.c calls these Kotlin methods by name (GetMethodID): connect,
# transmit, logicalChannelOpen, ... R8 must not rename or remove them.
-keep class co.triptel.app.lpa.** { *; }
-keep class co.triptel.app.ccid.** { *; }

# Credential Manager (google_sign_in 7 on Android): the Play Services
# provider is loaded reflectively; without this Google Sign-In fails only in
# release builds. Rule from developer.android.com/identity/sign-in/credential-manager.
-if class androidx.credentials.CredentialManager
-keep class androidx.credentials.playservices.** {
  *;
}
