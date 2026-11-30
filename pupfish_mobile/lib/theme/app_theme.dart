import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

@immutable
class AppPalette extends ThemeExtension<AppPalette> {
  const AppPalette({
    required this.background,
    required this.navigation,
    required this.surface,
    required this.input,
    required this.border,
    required this.text,
    required this.muted,
    required this.primary,
    required this.accent,
    required this.primarySoft,
    required this.green,
    required this.blue,
    required this.amber,
    required this.rose,
  });

  final Color background, navigation, surface, input, border, text, muted;
  final Color primary, accent, primarySoft, green, blue, amber, rose;

  static const light = AppPalette(
    background: Color(0xFFEFFAFF),
    navigation: Colors.white,
    surface: Colors.white,
    input: Colors.white,
    border: Color(0xFFD6EBF2),
    text: Color(0xFF073B50),
    muted: Color(0xFF456B7B),
    primary: Color(0xFF087E98),
    accent: Color(0xFF087E98),
    primarySoft: Color(0xFFE5F5FA),
    green: Color(0xFF2C6750),
    blue: Color(0xFF256D98),
    amber: Color(0xFF956C14),
    rose: Color(0xFFA23F3F),
  );

  static const dark = AppPalette(
    background: Color(0xFF0C1B23),
    navigation: Color(0xFF10232D),
    surface: Color(0xFF142B35),
    input: Color(0xFF10252F),
    border: Color(0xFF2B4855),
    text: Color(0xFFEAF6FB),
    muted: Color(0xFFA4BFCC),
    primary: Color(0xFF087E98),
    accent: Color(0xFF70D2E5),
    primarySoft: Color(0xFF1C3C47),
    green: Color(0xFF8BD3AE),
    blue: Color(0xFF94CFF2),
    amber: Color(0xFFF0CE7C),
    rose: Color(0xFFF1A5A5),
  );

  @override
  AppPalette copyWith({
    Color? background,
    Color? navigation,
    Color? surface,
    Color? input,
    Color? border,
    Color? text,
    Color? muted,
    Color? primary,
    Color? accent,
    Color? primarySoft,
    Color? green,
    Color? blue,
    Color? amber,
    Color? rose,
  }) => AppPalette(
    background: background ?? this.background,
    navigation: navigation ?? this.navigation,
    surface: surface ?? this.surface,
    input: input ?? this.input,
    border: border ?? this.border,
    text: text ?? this.text,
    muted: muted ?? this.muted,
    primary: primary ?? this.primary,
    accent: accent ?? this.accent,
    primarySoft: primarySoft ?? this.primarySoft,
    green: green ?? this.green,
    blue: blue ?? this.blue,
    amber: amber ?? this.amber,
    rose: rose ?? this.rose,
  );

  @override
  AppPalette lerp(covariant AppPalette? other, double t) {
    if (other == null) return this;
    return AppPalette(
      background: Color.lerp(background, other.background, t)!,
      navigation: Color.lerp(navigation, other.navigation, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      input: Color.lerp(input, other.input, t)!,
      border: Color.lerp(border, other.border, t)!,
      text: Color.lerp(text, other.text, t)!,
      muted: Color.lerp(muted, other.muted, t)!,
      primary: Color.lerp(primary, other.primary, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      primarySoft: Color.lerp(primarySoft, other.primarySoft, t)!,
      green: Color.lerp(green, other.green, t)!,
      blue: Color.lerp(blue, other.blue, t)!,
      amber: Color.lerp(amber, other.amber, t)!,
      rose: Color.lerp(rose, other.rose, t)!,
    );
  }
}

extension AppPaletteContext on BuildContext {
  AppPalette get colors =>
      Theme.of(this).extension<AppPalette>() ??
      (Theme.of(this).brightness == Brightness.dark
          ? AppPalette.dark
          : AppPalette.light);
}

abstract final class AppTheme {
  static ThemeData get light => _build(Brightness.light, AppPalette.light);
  static ThemeData get dark => _build(Brightness.dark, AppPalette.dark);

  static ThemeData _build(Brightness brightness, AppPalette colors) {
    final scheme =
        ColorScheme.fromSeed(
          seedColor: colors.primary,
          brightness: brightness,
        ).copyWith(
          primary: colors.primary,
          onPrimary: Colors.white,
          secondary: colors.accent,
          surface: colors.surface,
          onSurface: colors.text,
          onSurfaceVariant: colors.muted,
          outline: colors.border,
          error: colors.rose,
        );
    final base = ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: colors.background,
      extensions: [colors],
    );
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
    );
    final button = FilledButton.styleFrom(
      minimumSize: const Size(48, 48),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      shape: shape,
      textStyle: const TextStyle(
        fontFamily: 'Roboto',
        fontSize: 14,
        fontWeight: FontWeight.w600,
      ),
    );
    return base.copyWith(
      textTheme: base.textTheme.apply(
        bodyColor: colors.text,
        displayColor: colors.text,
      ),
      dividerColor: colors.border,
      dividerTheme: DividerThemeData(color: colors.border, thickness: 1),
      appBarTheme: AppBarTheme(
        backgroundColor: colors.background,
        foregroundColor: colors.text,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        systemOverlayStyle: brightness == Brightness.dark
            ? SystemUiOverlayStyle.light
            : SystemUiOverlayStyle.dark,
        titleTextStyle: TextStyle(
          fontFamily: 'Roboto',
          color: colors.text,
          fontSize: 18,
          fontWeight: FontWeight.w700,
        ),
      ),
      cardTheme: CardThemeData(
        color: colors.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: colors.border),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: colors.input,
        hintStyle: TextStyle(color: colors.muted, fontSize: 14),
        labelStyle: TextStyle(color: colors.muted, fontSize: 14),
        prefixIconColor: colors.muted,
        suffixIconColor: colors.muted,
        contentPadding: const EdgeInsets.all(16),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: colors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: colors.border),
        ),
        disabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: colors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: colors.accent, width: 1.5),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(style: button),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: colors.primary,
          foregroundColor: Colors.white,
          minimumSize: const Size(48, 48),
          elevation: 0,
          shape: shape,
          textStyle: const TextStyle(
            fontFamily: 'Roboto',
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 48),
          foregroundColor: colors.accent,
          backgroundColor: colors.surface,
          side: BorderSide(color: colors.border),
          shape: shape,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: colors.accent,
          minimumSize: const Size(48, 48),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 76,
        backgroundColor: colors.navigation,
        surfaceTintColor: Colors.transparent,
        indicatorColor: colors.primarySoft,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => TextStyle(
            fontSize: 11,
            fontWeight: states.contains(WidgetState.selected)
                ? FontWeight.w600
                : FontWeight.w400,
            color: states.contains(WidgetState.selected)
                ? colors.accent
                : colors.muted,
          ),
        ),
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            size: 22,
            color: states.contains(WidgetState.selected)
                ? colors.accent
                : colors.muted,
          ),
        ),
      ),
      chipTheme: base.chipTheme.copyWith(
        backgroundColor: colors.surface,
        selectedColor: colors.primarySoft,
        side: BorderSide(color: colors.border),
        labelStyle: TextStyle(
          fontFamily: 'Roboto',
          color: colors.muted,
          fontSize: 12,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: colors.surface,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: colors.surface,
        surfaceTintColor: Colors.transparent,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: brightness == Brightness.light
            ? const Color(0xFF073B50)
            : colors.primarySoft,
        contentTextStyle: const TextStyle(color: Colors.white),
        behavior: SnackBarBehavior.floating,
        shape: shape,
      ),
    );
  }
}
