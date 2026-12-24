import 'package:flutter/material.dart';

const uiBorder = Color(0xFFDCE2E9);
const uiCanvas = Color(0xFFF3F5F8);
const uiInk = Color(0xFF202A38);
const uiMuted = Color(0xFF506174);
const uiControlRadius = 10.0;
const uiPanelRadius = 16.0;
const uiCellRadius = 5.0;
const uiPagePadding = 24.0;

ThemeData citasTheme() {
  const brand = Color(0xFFB6262D);
  final scheme = ColorScheme.fromSeed(seedColor: brand).copyWith(
    primary: brand,
    onPrimary: Colors.white,
    secondary: const Color(0xFF405B78),
    onSurface: uiInk,
    onSurfaceVariant: uiMuted,
    outline: const Color(0xFF8492A2),
    outlineVariant: uiBorder,
    surface: Colors.white,
    surfaceContainerLow: const Color(0xFFF8FAFC),
    surfaceContainer: const Color(0xFFF0F3F7),
    surfaceContainerHigh: const Color(0xFFE9EEF4),
    surfaceTint: Colors.transparent,
    error: const Color(0xFFB4232D),
  );
  final base = ThemeData(useMaterial3: true, colorScheme: scheme);
  final control = RoundedRectangleBorder(borderRadius: BorderRadius.circular(uiControlRadius));
  final panel = RoundedRectangleBorder(borderRadius: BorderRadius.circular(uiPanelRadius), side: const BorderSide(color: uiBorder));
  OutlineInputBorder input(Color color, [double width = 1]) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(uiControlRadius),
    borderSide: BorderSide(color: color, width: width),
  );
  return base.copyWith(
    scaffoldBackgroundColor: uiCanvas,
    dividerColor: uiBorder,
    textTheme: base.textTheme.copyWith(
      headlineMedium: const TextStyle(fontSize: 27, fontWeight: FontWeight.w700, height: 1.2),
      headlineSmall: const TextStyle(fontSize: 23, fontWeight: FontWeight.w700, height: 1.25),
      titleLarge: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
      titleMedium: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      bodySmall: const TextStyle(fontSize: 12, height: 1.4, color: uiMuted),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.white, foregroundColor: uiInk,
      surfaceTintColor: Colors.transparent, scrolledUnderElevation: 0,
      shape: Border(bottom: BorderSide(color: uiBorder)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true, fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      border: input(uiBorder), enabledBorder: input(uiBorder),
      disabledBorder: input(uiBorder), focusedBorder: input(brand, 2),
      errorBorder: input(scheme.error), focusedErrorBorder: input(scheme.error, 2),
    ),
    filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(
      shape: control, minimumSize: const Size(0, 40),
    )),
    outlinedButtonTheme: OutlinedButtonThemeData(style: OutlinedButton.styleFrom(
      shape: control, minimumSize: const Size(0, 40),
      foregroundColor: uiInk,
    ).copyWith(side: WidgetStateProperty.resolveWith((states) =>
      BorderSide(color: states.contains(WidgetState.focused) ? brand : uiBorder,
        width: states.contains(WidgetState.focused) ? 2 : 1)))),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(shape: control)),
    iconButtonTheme: IconButtonThemeData(style: IconButton.styleFrom(shape: control, iconSize: 20)),
    cardTheme: CardThemeData(color: Colors.white, surfaceTintColor: Colors.transparent, elevation: 0, shape: panel),
    dialogTheme: DialogThemeData(backgroundColor: Colors.white, surfaceTintColor: Colors.transparent, shape: panel),
    chipTheme: base.chipTheme.copyWith(shape: control, side: const BorderSide(color: uiBorder)),
    dataTableTheme: const DataTableThemeData(headingRowColor: WidgetStatePropertyAll(Color(0xFFF0F3F7))),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(color: uiInk, borderRadius: BorderRadius.circular(8)),
      textStyle: const TextStyle(color: Colors.white, fontSize: 12),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
    ),
    snackBarTheme: SnackBarThemeData(behavior: SnackBarBehavior.floating, backgroundColor: uiInk, shape: control),
  );
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.style});
  final String text;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final title = Semantics(header: true, child: Text(text, style: style, maxLines: 1, overflow: TextOverflow.ellipsis));
    if (MediaQuery.disableAnimationsOf(context)) return title;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOut,
      child: title,
      builder: (context, value, child) => Opacity(
        opacity: value,
        child: Transform.scale(scale: .98 + .02 * value, alignment: Alignment.centerLeft, child: child),
      ),
    );
  }
}
