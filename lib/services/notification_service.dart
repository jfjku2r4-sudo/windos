/// نسخة الويندوز: بدون إشعارات (كل الدوال فارغة للحفاظ على نفس واجهة الاستخدام)
class NotificationService {
  static const String kMessages = 'notif_messages';
  static const String kStudy = 'notif_study';
  static const String kFocus = 'notif_focus';

  static Future<void> init() async {}
  static Future<void> requestPermission() async {}
  static Future<bool> isEnabled(String key) async => false;
  static Future<void> setEnabled(String key, bool v) async {}
  static Future<void> showTest() async {}
  static Future<void> showMessage({required String title, required String body, required int id}) async {}
  static Future<void> schedulePomodoro(Duration after, {required bool finishedWork}) async {}
  static Future<void> cancelPomodoro() async {}
  static Future<void> rescheduleStudyReminders() async {}
}
