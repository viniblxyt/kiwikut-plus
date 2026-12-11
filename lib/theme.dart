import 'package:material_ui/material_ui.dart';

/// Cores do KiwiKut: superfícies brancas, amarelo kiwi e tinta escura.
class Kc {
  static const white = Color(0xFFFFFFFF);
  static const ink = Color(0xFF101514);
  static const muted = Color(0xFF70767D);
  static const line = Color(0xFFECEEEF);
  static const page = Color(0xFFF4F5F6);
  static const accent = Color(0xFFFFDC00);
  static const accentDeep = Color(0xFFFFBA00);
  static const accentInk = Color(0xFF7A6200);
  static const danger = Color(0xFFB42318);
  static const green = Color(0xFF2F9E44);

  static const darkPage = Color(0xFF0E1110);
  static const darkSurface = Color(0xFF1A1E1D);
  static const darkLine = Color(0xFF2A2F2E);

  static const gradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFFFE600), Color(0xFFFFBA00)],
  );
}

const kRadius = 28.0;
const kControlRadius = 16.0;

/// Peso da fonte variável Nunito.
List<FontVariation> wght(double w) => [FontVariation('wght', w)];

TextTheme _textTheme(Color ink, Color muted) {
  TextStyle s(double size, double w, [Color? c]) => TextStyle(
        fontFamily: 'Nunito',
        fontSize: size,
        fontWeight: FontWeight.values[((w / 100).round() - 1).clamp(0, 8)],
        fontVariations: wght(w),
        color: c ?? ink,
        letterSpacing: 0,
      );
  return TextTheme(
    displayLarge: s(40, 900),
    displayMedium: s(34, 900),
    displaySmall: s(28, 900),
    headlineLarge: s(26, 900),
    headlineMedium: s(23, 800),
    headlineSmall: s(20, 800),
    titleLarge: s(19, 800),
    titleMedium: s(16, 800),
    titleSmall: s(14, 800),
    bodyLarge: s(16, 700),
    bodyMedium: s(14, 700),
    bodySmall: s(12, 700, muted),
    labelLarge: s(14, 800),
    labelMedium: s(12, 800),
    labelSmall: s(11, 800, muted),
  );
}

ThemeData buildTheme(Brightness b) {
  final dark = b == Brightness.dark;
  final ink = dark ? Kc.white : Kc.ink;
  final surface = dark ? Kc.darkSurface : Kc.white;
  final page = dark ? Kc.darkPage : Kc.page;
  final line = dark ? Kc.darkLine : Kc.line;
  final scheme = ColorScheme(
    brightness: b,
    primary: Kc.accent,
    onPrimary: Kc.ink,
    secondary: Kc.ink,
    onSecondary: Kc.white,
    error: Kc.danger,
    onError: Kc.white,
    surface: surface,
    onSurface: ink,
    surfaceContainerLowest: page,
    surfaceContainerLow: page,
    surfaceContainer: surface,
    surfaceContainerHigh: dark ? const Color(0xFF232827) : const Color(0xFFF7F8F8),
    surfaceContainerHighest: dark ? const Color(0xFF2B3130) : Kc.line,
    outline: line,
    outlineVariant: line,
  );
  final tt = _textTheme(ink, Kc.muted);
  return ThemeData(
    useMaterial3: true,
    brightness: b,
    colorScheme: scheme,
    scaffoldBackgroundColor: page,
    fontFamily: 'Nunito',
    textTheme: tt,
    splashFactory: InkSparkle.splashFactory,
    appBarTheme: AppBarTheme(
      backgroundColor: page,
      foregroundColor: ink,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: tt.titleLarge,
    ),
    cardTheme: CardThemeData(
      color: surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(kRadius)),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: surface,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      dragHandleColor: line,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(kRadius))),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(kRadius)),
      titleTextStyle: tt.titleLarge,
      contentTextStyle: tt.bodyMedium,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: Kc.accent,
        foregroundColor: Kc.ink,
        minimumSize: const Size(48, 52),
        padding: const EdgeInsets.symmetric(horizontal: 22),
        textStyle: tt.titleSmall,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(kControlRadius + 4)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: ink,
        minimumSize: const Size(48, 52),
        side: BorderSide(color: line, width: 1.5),
        textStyle: tt.titleSmall,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(kControlRadius + 4)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: ink, textStyle: tt.titleSmall),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: dark ? const Color(0xFF232827) : Kc.page,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(kControlRadius),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(kControlRadius),
        borderSide: const BorderSide(color: Kc.accent, width: 2),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
    ),
    sliderTheme: SliderThemeData(
      activeTrackColor: Kc.accent,
      inactiveTrackColor: line,
      thumbColor: dark ? Kc.white : Kc.ink,
      overlayColor: Kc.accent.withValues(alpha: 0.2),
      trackHeight: 6,
      valueIndicatorColor: Kc.ink,
      valueIndicatorTextStyle: tt.labelMedium?.copyWith(color: Kc.white),
      showValueIndicator: ShowValueIndicator.onDrag,
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? Kc.ink : Kc.white),
      trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? Kc.accent : line),
      trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: Kc.ink,
      contentTextStyle: tt.bodyMedium?.copyWith(color: Kc.white),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(kControlRadius)),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      textStyle: tt.bodyMedium,
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(color: Kc.accent),
    dividerTheme: DividerThemeData(color: line, thickness: 1, space: 1),
  );
}

/// Fontes disponíveis para textos e legendas.
const overlayFonts = <String>[
  'Nunito',
  'Anton',
  'Bangers',
  'BebasNeue',
  'Caveat',
  'Lobster',
  'Oswald',
  'Pacifico',
  'PermanentMarker',
  'PlayfairDisplay',
];

const fontLabels = <String, String>{
  'Nunito': 'Nunito',
  'Anton': 'Anton',
  'Bangers': 'Bangers',
  'BebasNeue': 'Bebas Neue',
  'Caveat': 'Caveat',
  'Lobster': 'Lobster',
  'Oswald': 'Oswald',
  'Pacifico': 'Pacifico',
  'PermanentMarker': 'Permanent Marker',
  'PlayfairDisplay': 'Playfair',
};

/// Fontes variáveis precisam do eixo de peso para ficarem em negrito.
List<FontVariation>? fontVariationFor(String font) {
  switch (font) {
    case 'Nunito':
      return wght(900);
    case 'Caveat':
    case 'Oswald':
      return wght(700);
    case 'PlayfairDisplay':
      return wght(800);
    default:
      return null;
  }
}

const swatches = <int>[
  0xFFFFFFFF,
  0xFF101514,
  0xFFFFDC00,
  0xFFFF8A00,
  0xFFFF3B30,
  0xFFFF2D87,
  0xFFAF52DE,
  0xFF3A7BFF,
  0xFF00C2D1,
  0xFF2F9E44,
  0xFF8BC34A,
  0xFF8D6E63,
  0xFF9E9E9E,
];
