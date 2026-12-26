import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const navy = Color(0xFF142B49);
const primaryBlue = Color(0xFF2563EB);
const brandTeal = Color(0xFF0D9488);
const brightTeal = Color(0xFF2DD4BF);
const waveBlue = Color(0xFF12529B);
const splashDepth = Color(0xFF071D38);
const slate = Color(0xFF64748B);
// A darker teal for text and controls on light surfaces.
const accentTeal = Color(0xFF087B73);
const cyanAccent = brightTeal;
// Retain the camera stage's original recording contrast.
const cameraStageNavy = Color(0xFF101F36);
const cameraStageCyan = Color(0xFF43D7E8);
const pageBackground = Color(0xFFF8FAFC);
const surface = Color(0xFFFFFFFF);
const mutedText = Color(0xFF526378);
const surfaceBorder = Color(0xFFDCE5EE);
const onNavySecondary = Color(0xFFD3DFEB);

// Stable data encodings: never derive these from the current brand palette.
abstract final class MetricInk {
  static const overall = Color(0xFF101F36);
  static const pace = Color(0xFF1762D4);
  static const filler = Color(0xFF9A4D00);
  static const posture = Color(0xFF087B73);
  static const camera = Color(0xFF7840A3);
}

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
    onSurface: navy,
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
        .apply(bodyColor: navy, displayColor: navy)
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
            color: navy,
          ),
          bodySmall: UiStyle.caption,
          bodyMedium: const TextStyle(fontSize: 14, height: 1.4, color: navy),
        )
        .apply(fontFamily: 'Roboto'),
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
        side: const BorderSide(color: slate),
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
      enabledBorder: inputBorder(slate),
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
      backgroundColor: surface,
      indicatorColor: const Color(0xFFDCE8FF),
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          color: states.contains(WidgetState.selected)
              ? primaryBlue
              : mutedText,
        ),
      ),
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

// DialogRoute has its own transition, independent of the page theme.
AnimationStyle? dialogMotion(BuildContext context) =>
    MediaQuery.disableAnimationsOf(context) ? AnimationStyle.noAnimation : null;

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
