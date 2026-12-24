// ============================================================
// main.dart — نقطة بداية التطبيق
// ------------------------------------------------------------
// تطبيق عربي RTL، شكله غامق هادي (وفيه ثيم فاتح لو الموبايل عليه)، بيتكلم مع جهاز
// القياس على شبكته الخاصة.
// ============================================================

// ignore: deprecated_member_use
import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'api.dart';
import 'app_shell.dart';
import 'theme.dart';

void main() => runApp(const InsulationRigApp());

class InsulationRigApp extends StatelessWidget {
  /// للاختبارات: جهاز وهمي وبيانات جاهزة
  final RigClient? client;
  final bool autoPoll;
  final ThemeMode themeMode;
  final Reading? initialReading;
  final History? initialHistory;
  final int initialTab;
  final Directory? dataDir;

  const InsulationRigApp({
    super.key,
    this.client,
    this.autoPoll = true,
    this.themeMode = ThemeMode.dark,
    this.initialReading,
    this.initialHistory,
    this.initialTab = 0,
    this.dataDir,
  });

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'قياس عزل الطوب',
      debugShowCheckedModeBanner: false,
      // عربي من الأول — الاتجاه RTL والتواريخ العربية
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: const [
        // ignore: deprecated_member_use
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        // ignore: deprecated_member_use
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: lightTheme(),
      darkTheme: darkTheme(),
      themeMode: themeMode,
      home: AppShell(
        client: client,
        autoPoll: autoPoll,
        initialReading: initialReading,
        initialHistory: initialHistory,
        initialTab: initialTab,
        dataDir: dataDir,
      ),
    );
  }
}
