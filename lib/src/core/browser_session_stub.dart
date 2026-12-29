class BrowserSession {
  static void bind(Future<bool> Function() verify, {required bool fresh}) {}
  static String? get generation => null;
  static bool stillCurrent(String? generation) => true;
  static void detach() {}
  static void clear() {}
  static Future<bool> allowWrite() async => true;
}
