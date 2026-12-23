// ============================================================
// theme.dart — الثيم الفاتح والغامق (Material 3)
// ------------------------------------------------------------
// التطبيق بيتبع إعداد الموبايل (فاتح/غامق) — نفس الألوان الثابتة
// للحساسات في الحالتين عشان القراية تفضل مفهومة.
// ============================================================

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

const Color kSeed = Color(0xFF1565C0);

/// الخط العربي المضمّن — مستخدم في الثيم وفي رسم الشارت
const String kArabicFont = 'NotoNaskhArabic';

// ألوان ثابتة لكل حساس — مش بتتغير بين الثيمين
const Color kFoamColor = Color(0xFF1565C0); // أزرق — غرفة الفوم
const Color kNormalColor = Color(0xFFE65100); // برتقالي — غرفة الطوب العادي
const Color kAmbientColor = Color(0xFF546E7A); // رمادي — الهوا بره

const Color kGoodColor = Color(0xFF2E7D32);
const Color kWarnColor = Color(0xFFB26A00);
const Color kBadColor = Color(0xFFC62828);

ThemeData lightTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: kSeed,
    brightness: Brightness.light,
  );
  return ThemeData(
    useMaterial3: true,
    fontFamily: kArabicFont,
    colorScheme: scheme,
    scaffoldBackgroundColor: const Color(0xFFF2F4F7),
    cardTheme: CardThemeData(
      color: Colors.white,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    appBarTheme: const AppBarTheme(centerTitle: false),
  );
}

ThemeData darkTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: kSeed,
    brightness: Brightness.dark,
  );
  return ThemeData(
    useMaterial3: true,
    fontFamily: kArabicFont,
    colorScheme: scheme,
    scaffoldBackgroundColor: const Color(0xFF12161A),
    cardTheme: CardThemeData(
      color: const Color(0xFF1B2228),
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    appBarTheme: const AppBarTheme(centerTitle: false),
  );
}
