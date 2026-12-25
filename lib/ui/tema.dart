import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

const amarelo = Color(0xFFFFC52E);
const tinta = Color(0xFF1C2126);
const azulRota = Color(0xFF1769E0);
const verde = Color(0xFF1E8E5A);
const vermelho = Color(0xFFD0453A);

ThemeData tema(Brightness b) {
  final claro = b == Brightness.light;
  final cores = ColorScheme(
    brightness: b,
    primary: amarelo,
    onPrimary: tinta,
    secondary: claro ? tinta : amarelo,
    onSecondary: claro ? Colors.white : tinta,
    error: claro ? vermelho : const Color(0xFFFF8A7E),
    onError: claro ? Colors.white : tinta,
    surface: claro ? Colors.white : tinta,
    onSurface: claro ? tinta : const Color(0xFFF1F3F5),
    onSurfaceVariant: claro ? const Color(0xFF5B656F) : const Color(0xFFAAB4BE),
    surfaceContainerHighest:
        claro ? const Color(0xFFF0F2F4) : const Color(0xFF2B3138),
    surfaceContainerLow: claro ? Colors.white : const Color(0xFF22282E),
    outlineVariant: claro ? const Color(0xFFDFE3E7) : const Color(0xFF39414A),
  );
  final base = ThemeData(
    colorScheme: cores,
    fontFamily: 'Barlow',
    splashFactory: InkSparkle.splashFactory,
  );
  final forma = RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));
  const rotulo =
      TextStyle(fontFamily: 'Barlow', fontSize: 17, fontWeight: FontWeight.w700);
  return base.copyWith(
    textTheme: base.textTheme.apply(
        fontFamily: 'Barlow',
        bodyColor: cores.onSurface,
        displayColor: cores.onSurface),
    appBarTheme: AppBarTheme(
      backgroundColor: cores.surface,
      systemOverlayStyle: (claro
              ? SystemUiOverlayStyle.dark
              : SystemUiOverlayStyle.light)
          .copyWith(statusBarColor: Colors.transparent),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
          minimumSize: const Size(64, 54), shape: forma, textStyle: rotulo),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, 54),
        shape: forma,
        foregroundColor: cores.onSurface,
        side: BorderSide(color: cores.outlineVariant, width: 1.5),
        textStyle: rotulo,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: cores.onSurface,
        minimumSize: const Size(48, 48),
        textStyle: rotulo.copyWith(fontSize: 15, fontWeight: FontWeight.w600),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: cores.surfaceContainerHighest,
      hintStyle: TextStyle(
          color: cores.onSurfaceVariant, fontWeight: FontWeight.w500),
      border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: cores.surface,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: forma,
      contentTextStyle: rotulo.copyWith(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          color: claro ? Colors.white : tinta),
    ),
  );
}
