import 'password_recovery_intent_stub.dart'
    if (dart.library.html) 'password_recovery_intent_web.dart' as platform;

/// Returns true once when the browser was opened from a Supabase recovery link.
bool takePasswordRecoveryIntent() => platform.takePasswordRecoveryIntent();
