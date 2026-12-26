import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const navy = Color(0xFF101F36);
const primaryBlue = Color(0xFF1762D4);
const brandTeal = Color(0xFF08998F);
// A darker teal for text and controls on light surfaces.
const accentTeal = Color(0xFF087B73);
const cyanAccent = Color(0xFF43D7E8);
const pageBackground = Color(0xFFF3F7FA);
const surface = Color(0xFFFFFFFF);
const mutedText = Color(0xFF526378);
const surfaceBorder = Color(0xFFDCE5EE);
const successGreen = Color(0xFF16865C);
const warningOrange = Color(0xFFDC6803);
const errorRed = Color(0xFFD92D20);
// Preserve the accent palette for icons, fills and dark camera overlays.
// Small status text on light/tinted surfaces needs stronger contrast.
Color statusTextColor(Color color) => switch (color) {
  warningOrange => const Color(0xFF9A4D00),
  successGreen => const Color(0xFF086B46),
  errorRed => const Color(0xFFB42318),
  _ => color,
};
const lightSystemBars = SystemUiOverlayStyle(
  statusBarColor: Colors.transparent,
  statusBarIconBrightness: Brightness.dark,
  statusBarBrightness: Brightness.light,
  systemNavigationBarColor: pageBackground,
  systemNavigationBarIconBrightness: Brightness.dark,
);
const darkSystemBars = SystemUiOverlayStyle(
  statusBarColor: Colors.transparent,
  statusBarIconBrightness: Brightness.light,
  statusBarBrightness: Brightness.dark,
  systemNavigationBarColor: navy,
  systemNavigationBarIconBrightness: Brightness.light,
);

/// Shared light-surface styles. The splash and camera stage own their
/// high-contrast local treatments independently of the device brightness.
abstract final class UiStyle {
  static const cardPadding = EdgeInsets.all(16);
  static const sectionGap = SizedBox(height: 24);
  static const headingGap = SizedBox(height: 12);
  static const sectionHeading = TextStyle(
    color: navy,
    fontSize: 20,
    height: 1.25,
    fontWeight: FontWeight.w800,
  );
  static const caption = TextStyle(color: mutedText, fontSize: 12, height: 1.4);
  static const chartLabel = TextStyle(
    color: mutedText,
    fontSize: 12,
    height: 1.2,
    fontWeight: FontWeight.w500,
    fontFeatures: [FontFeature.tabularFigures()],
  );
  static const measurement = TextStyle(
    color: navy,
    fontSize: 14,
    fontWeight: FontWeight.w800,
    fontFeatures: [FontFeature.tabularFigures()],
  );
}

ThemeData buildAppTheme() {
  final colorScheme = ColorScheme.fromSeed(
    seedColor: primaryBlue,
    brightness: Brightness.light,
    primary: navy,
    secondary: primaryBlue,
    tertiary: accentTeal,
    surface: surface,
    onSurface: Colors.black,
    onSurfaceVariant: mutedText,
    error: errorRed,
  );

  final base = ThemeData(
    useMaterial3: true,
    colorScheme: colorScheme,
    scaffoldBackgroundColor: pageBackground,
    fontFamily: 'Roboto',
    visualDensity: VisualDensity.standard,
  );
  OutlineInputBorder inputBorder(Color color, {double width = 1}) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: color, width: width),
      );
  final buttonShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(14),
  );
  const buttonText = TextStyle(fontSize: 15, fontWeight: FontWeight.w700);
  return base.copyWith(
    pageTransitionsTheme: const _AccessiblePageTransitionsTheme(),
    // All light-surface typography has an explicit foreground. Dark surfaces
    // retain their local white/cyan styles and button contrast colors.
    textTheme: base.textTheme
        .apply(bodyColor: Colors.black, displayColor: Colors.black)
        .copyWith(
          headlineMedium: const TextStyle(
            fontSize: 28,
            height: 1.2,
            fontWeight: FontWeight.w800,
            color: navy,
          ),
          headlineSmall: const TextStyle(
            fontSize: 24,
            height: 1.25,
            fontWeight: FontWeight.w800,
            color: navy,
          ),
          titleLarge: UiStyle.sectionHeading,
          titleMedium: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: Colors.black,
          ),
          bodySmall: UiStyle.caption,
          bodyMedium: const TextStyle(
            fontSize: 14,
            height: 1.4,
            color: Colors.black,
          ),
        ),
    appBarTheme: const AppBarTheme(
      backgroundColor: pageBackground,
      foregroundColor: navy,
      elevation: 0,
      centerTitle: false,
      surfaceTintColor: Colors.transparent,
      systemOverlayStyle: lightSystemBars,
    ),
    cardTheme: CardThemeData(
      color: surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: surfaceBorder),
      ),
      margin: EdgeInsets.zero,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 52),
        shape: buttonShape,
        textStyle: buttonText,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(48, 52),
        shape: buttonShape,
        textStyle: buttonText,
        side: const BorderSide(color: surfaceBorder),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        minimumSize: const Size(48, 52),
        shape: buttonShape,
        textStyle: buttonText,
        elevation: 0,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: const Size(48, 48),
        foregroundColor: primaryBlue,
        textStyle: buttonText,
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(minimumSize: const Size(48, 48)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: surface,
      border: inputBorder(surfaceBorder),
      enabledBorder: inputBorder(const Color(0xFFB9C7D6)),
      focusedBorder: inputBorder(primaryBlue, width: 2),
      errorBorder: inputBorder(errorRed),
      focusedErrorBorder: inputBorder(errorRed, width: 2),
      prefixIconColor: mutedText,
      suffixIconColor: mutedText,
      labelStyle: const TextStyle(color: mutedText),
      errorMaxLines: 3,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: surface,
      surfaceTintColor: Colors.transparent,
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: navy,
      contentTextStyle: const TextStyle(color: surface),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: primaryBlue,
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: 72,
      backgroundColor: Colors.white,
      indicatorColor: const Color(0xFFDCE8FF),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => TextStyle(
          fontSize: 12,
          fontWeight: states.contains(WidgetState.selected)
              ? FontWeight.w700
              : FontWeight.w500,
          color: navy,
        ),
      ),
    ),
  );
}

/// Preserve Flutter's platform-specific and predictive-back transitions when
/// motion is allowed; omit both incoming and delegated outgoing motion when
/// the platform accessibility setting requests reduced motion.
class _AccessiblePageTransitionsTheme extends PageTransitionsTheme {
  const _AccessiblePageTransitionsTheme();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => MediaQuery.disableAnimationsOf(context)
      ? child
      : super.buildTransitions(
          route,
          context,
          animation,
          secondaryAnimation,
          child,
        );

  @override
  DelegatedTransitionBuilder? delegatedTransition(TargetPlatform platform) {
    final transition = super.delegatedTransition(platform);
    if (transition == null) return null;
    return (context, animation, secondaryAnimation, allowSnapshotting, child) =>
        MediaQuery.disableAnimationsOf(context)
        ? child
        : transition(
            context,
            animation,
            secondaryAnimation,
            allowSnapshotting,
            child,
          );
  }
}
