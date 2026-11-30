import 'package:flutter/material.dart';
import 'screens/login_screen.dart';
import 'theme/app_theme.dart';
import 'theme/theme_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final controller = ThemeController();
  await controller.restore();
  runApp(MyApp(themeController: controller));
}

class MyApp extends StatefulWidget {
  const MyApp({super.key, this.themeController, this.home});
  final ThemeController? themeController;
  final Widget? home;

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  late final ThemeController _controller;

  @override
  void initState() {
    super.initState();
    _controller = widget.themeController ?? ThemeController();
    if (widget.themeController == null) _controller.restore();
  }

  @override
  void dispose() {
    if (widget.themeController == null) _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ThemeScope(
    controller: _controller,
    child: ListenableBuilder(
      listenable: _controller,
      builder: (context, _) => MaterialApp(
        title: 'PUPFISH',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        themeMode: _controller.mode,
        home: widget.home ?? const LoginScreen(),
      ),
    ),
  );
}
