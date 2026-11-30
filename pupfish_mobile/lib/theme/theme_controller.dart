import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ThemeController extends ChangeNotifier {
  static const preferenceKey = 'appearance.theme';
  ThemeMode _mode = ThemeMode.light;
  int _revision = 0;
  bool _disposed = false;
  Future<void> _pendingWrite = Future.value();

  ThemeMode get mode => _mode;

  Future<void> restore() async {
    final revision = _revision;
    final prefs = await SharedPreferences.getInstance();
    if (_disposed || revision != _revision) return;
    _mode = prefs.getString(preferenceKey) == 'dark'
        ? ThemeMode.dark
        : ThemeMode.light;
    notifyListeners();
  }

  Future<void> setMode(ThemeMode mode) {
    if (_disposed || _mode == mode || mode == ThemeMode.system) {
      return Future.value();
    }
    _revision++;
    _mode = mode;
    notifyListeners();
    _pendingWrite = _pendingWrite.then((_) async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        preferenceKey,
        mode == ThemeMode.dark ? 'dark' : 'light',
      );
    });
    return _pendingWrite;
  }

  Future<void> toggle() =>
      setMode(_mode == ThemeMode.light ? ThemeMode.dark : ThemeMode.light);

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

class ThemeScope extends InheritedNotifier<ThemeController> {
  const ThemeScope({
    super.key,
    required ThemeController controller,
    required super.child,
  }) : super(notifier: controller);

  static ThemeController? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ThemeScope>()?.notifier;
}
