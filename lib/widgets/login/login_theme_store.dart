import 'package:shared_preferences/shared_preferences.dart';

/// Remembers whether the login page was left in dark mode. It is only the
/// look of that page, so a failure to read or write is ignored.
class LoginThemeStore {
  LoginThemeStore._();

  static const key = 'login_dark_mode';

  /// The choice as last read or saved in this run, so a login page opened
  /// again (after signing out) starts in the right look at once.
  static bool? lastKnown;

  /// The saved choice, or null if none was made yet.
  static Future<bool?> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final value = prefs.getBool(key);
      lastKnown = value ?? lastKnown;
      return value;
    } catch (_) {
      return null;
    }
  }

  static Future<void> save(bool dark) async {
    lastKnown = dark;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(key, dark);
    } catch (_) {}
  }
}
