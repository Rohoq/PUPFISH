import 'package:flutter/material.dart';
import 'screens/login_screen.dart';
import 'theme/app_theme.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Pupfish',
    debugShowCheckedModeBanner: false,
    theme: AppTheme.dark,
    home: const LoginScreen(),
  );
}
