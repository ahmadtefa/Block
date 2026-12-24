// رد /api/history: أخطاء بتقول الحقيقة، وتحليل متسامح بيرسم اللي وصل
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insulation_rig/api.dart';
import 'package:insulation_rig/main.dart';

import 'fixtures.dart';

/// رد الفيرموير بالحرف: /api/history?limit=288 على بورد شغال
String firmwareHistory({String t = '2026-12-19 05:13:00'}) => '''
{"ok":true,"fw":"1.1","interval_s":300,"clock":"NTP","count":3,"samples":[
 {"t":"$t","b":3,"f":23.3,"n":20.9,"a":18.0,"x":"OK"},
 {"t":"2026-12-19 05:18:00","b":3,"f":23.2,"n":20.8,"a":18.0,"x":"OK"},
 {"t":"2026-12-19 05:23:00","b":3,"f":null,"n":20.8,"a":18.0,"x":"MISS:foam"}
]}''';

class _FailingClient implements RigClient {
  final ApiException error;
  _FailingClient(this.error);

  @override
  String get baseUrl => 'http://192.168.4.1';

  @override
  Future<Reading> latest() async => throw error;

  @override
  Future<Reading> live() async => throw error;

  @override
  Future<History> history({int limit = 288}) async => throw error;
}

void main() {
  group('تحليل رد السجل', () {
    test('رد الفيرموير العادي بيتقرا كله', () {
      final h = parseHistoryBody(firmwareHistory());
      expect(h.samples.length, 3);
      expect(h.skipped, 0);
      expect(h.reportedCount, 3);
      expect(h.intervalSeconds, 300);
      expect(h.clock, 'NTP');
      expect(h.samples.first.foam, 23.3);
      expect(h.samples.first.time, DateTime(2026, 12, 19, 5, 13));
      expect(h.samples.last.foam, isNull); // قراية ناقصة بتفضل سطر
    });

    test('وقت «UP+…» بيتحول لثواني تشغيل', () {
      final h = parseHistoryBody(firmwareHistory(t: 'UP+0d12:43:00'));
      expect(h.samples.first.upSeconds, 12 * 3600 + 43 * 60);
      expect(h.samples.first.time, isNull);
    });

    test('وقت جاي رقم (ثواني تشغيل) بيتقبل', () {
      final h = parseHistoryBody(
          '{"samples":[{"t":3600,"b":1,"f":20,"n":21,"a":22,"x":"OK"}]}');
      expect(h.samples.single.rawTime, 'UP+0d01:00:00');
      expect(h.samples.single.upSeconds, 3600);
    });

    test('سطر تالف بيتخطى والباقي بيرجع', () {
      final h = parseHistoryBody('{"samples":['
          '{"t":"2026-12-19 05:13:00","b":3,"f":23.3,"n":20.9,"a":18.0},'
          '"سطر مش object",'
          '{"t":"2026-12-19 05:18:00","b":3,"f":23.2,"n":20.8,"a":18.0}]}');
      expect(h.samples.length, 2);
      expect(h.skipped, 1);
    });

    test('قيم نصية بدل أرقام بتتقبل', () {
      final h = parseHistoryBody(
          '{"samples":[{"t":"2026-12-19 05:13:00","b":"3","f":"23.3","n":"20.9","a":"18"}]}');
      expect(h.samples.single.foam, 23.3);
      expect(h.samples.single.boot, 3);
    });

    test('رد مش JSON بيقول كده بصراحة', () {
      expect(
        () => parseHistoryBody('<html>busy</html>'),
        throwsA(isA<ApiException>()
            .having((e) => e.kind, 'kind', ApiErrorKind.badJson)),
      );
    });

    test('رد من غير samples مبيرميش — بيرجع فاضي', () {
      final h = parseHistoryBody('{"ok":true,"count":0}');
      expect(h.samples, isEmpty);
      expect(h.skipped, 0);
    });
  });


/// رد البورد الحقيقي (من متصفح أحمد): b كنص، وقت UP+، أعلام MISS بمسافات
const boardJson = '{"ok":true,"fw":"1.1","interval_s":300,"clock":"UP",'
    '"count":4,"samples":['
    '{"t":"UP+0d00:00:06","b":"1","f":null,"n":null,"a":null,'
    '"x":"MISS: foam MISS: normal MISS: ambient"},'
    '{"t":"UP+0d00:10:06","b":"1","f":31.06,"n":25.50,"a":26.19,"x":"OK"},'
    '{"t":"UP+0d04:05:08","b":"6","f":19.88,"n":19.81,"a":19.56,"x":"OK"},'
    '{"t":"UP+0d04:10:08","b":"6","f":20.00,"n":19.81,"a":19.62,"x":"OK"}]}';

  group('رد البورد الحقيقي', () {
    test('b كنص ووقت UP+ وMISS بمسافات — كله بيتقرا', () {
      final h = parseHistoryBody(boardJson);
      expect(h.samples.length, 4);
      expect(h.skipped, 0);
      expect(h.clock, 'UP');
      expect(h.samples.first.boot, 1);
      expect(h.samples.first.upSeconds, 6);
      expect(h.samples.first.foam, isNull); // قراية ناقصة مش سطر تالف
      expect(h.samples[1].foam, 31.06);
      expect(h.samples.last.boot, 6);
    });

    test('رد اتقطع في النص بيترمّم والقرايات اللي وصلت بتتحفظ', () {
      final cut = boardJson.substring(0, boardJson.length - 60);
      final h = parseHistoryBody(cut);
      expect(h.samples.length, greaterThanOrEqualTo(2));
      expect(h.samples.first.boot, 1);
    });
  });

  group('كرت خطأ السجل', () {
    testWidgets('بيقول السبب الحقيقي وبيسيب القرايات القديمة مرسومة',
        (tester) async {
      tester.view.physicalSize = const Size(1170, 2532);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);

      // عميل بيرد بكود 500 على السجل — نفس اللي أحمد شافه
      await tester.pumpWidget(InsulationRigApp(
        client: _FailingClient(ApiException(
          'الجهاز رد على طلب السجل بكود 500',
          kind: ApiErrorKind.status,
          statusCode: 500,
        )),
        autoPoll: false,
        initialTab: 1,
        initialReading: dummyReading(),
        initialHistory: dummyHistory(),
      ));
      await tester.pumpAndSettle();
      // قبل التحديث: مفيش خطأ والأرقام محسوبة من القرايات
      expect(find.text('جرّب تاني'), findsNothing);
      expect(find.text('45.9'), findsOneWidget);

      await tester.tap(find.byTooltip('تحديث'));
      await tester.pumpAndSettle();

      expect(find.text('مش قادر أسحب القرايات المحفوظة من البورد'), findsOneWidget);
      expect(find.textContaining('بكود 500'), findsOneWidget);
      expect(find.text('جرّب تاني'), findsOneWidget);
      // الأرقام اللي كانت محسوبة من القرايات القديمة لسه معروضة
      expect(find.text('45.9'), findsOneWidget);
    });
  });
}
