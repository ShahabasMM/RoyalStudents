import 'package:web/web.dart' as web;

const _recoveryIntentKey = 'royal_students_password_recovery_pending';

bool takePasswordRecoveryIntent() {
  try {
    final storage = web.window.sessionStorage;
    final pending = storage.getItem(_recoveryIntentKey) == 'true';
    storage.removeItem(_recoveryIntentKey);
    return pending;
  } catch (_) {
    return false;
  }
}
