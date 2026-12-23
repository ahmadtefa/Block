// ============================================================
// theme.dart — ألوان التطبيق (فاتح وغامق)
// ------------------------------------------------------------
// الشكل الأساسي غامق وهادي: خلفية كحلي غامق جدًا، وكروت أفتح منها
// سنة، عشان الأرقام تبان من غير ما تعمل إجهاد للعين في الورشة.
// كل حساس له لون ثابت واحد بيتكرر في الكارت وفي الرسم — تعرف القراية
// من لونها من غير ما تقرا الاسم.
// ============================================================

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

const Color kSeed = Color(0xFF2F6FE4);

/// الخط العربي المضمّن — مستخدم في الثيم وفي رسم الشارت
const String kArabicFont = 'NotoNaskhArabic';

/// خط احتياطي لعلامات مش موجودة في خط العربي (زي ° والأقواس)
const List<String> kFontFallback = ['Roboto'];

// ألوان الحساسات الثابتة — نفسها في الكروت والرسم والثيمين
const Color kFoamColor = Color(0xFF22B8B0); // أخضر مزرق — غرفة الفوم
const Color kNormalColor = Color(0xFFE8871E); // برتقالي — غرفة الطوب العادي
const Color kAmbientColor = Color(0xFF6E8CA8); // أزرق باهت — الهوا بره

const Color kGoodColor = Color(0xFF3FA96B);
const Color kWarnColor = Color(0xFFD99422);
const Color kBadColor = Color(0xFFD9534F);

// الخلفية والكروت
const Color kDarkBg = Color(0xFF0F1418);
const Color kDarkCard = Color(0xFF171F26);
const Color kDarkLine = Color(0xFF26323B);
const Color kLightBg = Color(0xFFF3F5F7);
const Color kLightCard = Color(0xFFFFFFFF);
const Color kLightLine = Color(0xFFE1E7EC);

bool isDark(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark;

/// لون الكارت حسب الثيم
Color cardColor(BuildContext context) => isDark(context) ? kDarkCard : kLightCard;

/// لون الخلفية حسب الثيم
Color bgColor(BuildContext context) => isDark(context) ? kDarkBg : kLightBg;

/// لون الحدود الرفيعة
Color lineColor(BuildContext context) => isDark(context) ? kDarkLine : kLightLine;

/// لون النص الثانوي
Color mutedColor(BuildContext context) => isDark(context)
    ? const Color(0xFF93A6B4)
    : const Color(0xFF64757F);

ThemeData darkTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: kSeed,
    brightness: Brightness.dark,
  ).copyWith(
    primary: const Color(0xFF6FA8FF),
    surface: kDarkBg,
  );
  return ThemeData(
    useMaterial3: true,
    fontFamily: kArabicFont,
    fontFamilyFallback: kFontFallback,
    colorScheme: scheme,
    scaffoldBackgroundColor: kDarkBg,
    cardTheme: CardThemeData(
      color: kDarkCard,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    ),
    appBarTheme: const AppBarTheme(
      centerTitle: false,
      backgroundColor: kDarkBg,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: kDarkCard,
      indicatorColor: scheme.primary.withValues(alpha: 0.20),
      labelTextStyle: const WidgetStatePropertyAll(
        TextStyle(fontSize: 12, fontFamily: kArabicFont),
      ),
    ),
  );
}

ThemeData lightTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: kSeed,
    brightness: Brightness.light,
  );
  return ThemeData(
    useMaterial3: true,
    fontFamily: kArabicFont,
    fontFamilyFallback: kFontFallback,
    colorScheme: scheme,
    scaffoldBackgroundColor: kLightBg,
    cardTheme: CardThemeData(
      color: kLightCard,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    ),
    appBarTheme: const AppBarTheme(
      centerTitle: false,
      backgroundColor: kLightBg,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: kLightCard,
      indicatorColor: scheme.primary.withValues(alpha: 0.14),
      labelTextStyle: const WidgetStatePropertyAll(
        TextStyle(fontSize: 12, fontFamily: kArabicFont),
      ),
    ),
  );
}
