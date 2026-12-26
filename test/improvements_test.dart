import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yeruhamphonebook/main.dart' hide Page;
import 'package:yeruhamphonebook/main.dart' as app show Page;

Map<String, dynamic> page(String id, String title, String html,
        {bool isDeleted = false}) =>
    <String, dynamic>{
      '_id': id,
      'title': title,
      'html': html,
      'isDeleted': isDeleted,
    };

http.Response pagesResponse(List<Map<String, dynamic>> pages) =>
    http.Response.bytes(
        utf8.encode(jsonEncode(
            <String, dynamic>{'pages': pages, 'maxDate': 1000})),
        200,
        headers: <String, String>{'content-type': 'application/json; charset=utf-8'});

void setSavedData(List<Map<String, dynamic>> pages,
        {int savedPatchLevel = patchLevel}) =>
    SharedPreferences.setMockInitialValues(<String, Object>{
      'validationNumber': '0500000000',
      'patchLevel': savedPatchLevel,
      'data': jsonEncode(<String, dynamic>{'pages': pages}),
    });

Future<List<String>> savedTitles() async {
  final SharedPreferences prefs = await SharedPreferences.getInstance();
  return (jsonDecode(prefs.getString('data')!)['pages'] as List<dynamic>)
      .map((dynamic p) => p['title'] as String)
      .toList();
}

/// Runs the app with a server that answers a data request by [getPages]
Future<void> runApp(WidgetTester tester, http.Response Function() getPages,
        Future<void> Function() body) =>
    http.runWithClient(() async {
      await tester.pumpWidget(const YeruhamPhonebookApp());
      for (int i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await body();
      await tester.pump(const Duration(seconds: 5));
    },
        () => MockClient((http.Request request) async =>
            request.url.path == '/api/allPages'
                ? getPages()
                : http.Response('', 200)));

void main() {
  setUp(() => pages.clear());

  testWidgets('saves an update that has only deleted pages',
      (WidgetTester tester) async {
    setSavedData(<Map<String, dynamic>>[
      page('1', 'נשאר', 'א'),
      page('2', 'נמחק', 'ב'),
    ]);
    await runApp(
        tester,
        () => pagesResponse(
            <Map<String, dynamic>>[page('2', 'נמחק', 'ב', isDeleted: true)]),
        () async => expect(await savedTitles(), <String>['נשאר']));
  });

  testWidgets('a new patch level replaces and saves all the data',
      (WidgetTester tester) async {
    setSavedData(<Map<String, dynamic>>[page('2', 'ישן', 'ב')],
        savedPatchLevel: patchLevel - 1);
    await runApp(tester,
        () => pagesResponse(<Map<String, dynamic>>[page('1', 'חדש', 'א')]),
        () async {
      expect(await savedTitles(), <String>['חדש']);
      expect((await SharedPreferences.getInstance()).getInt('patchLevel'),
          patchLevel);
    });
  });

  testWidgets('a failed reload is tried again on the next run',
      (WidgetTester tester) async {
    setSavedData(<Map<String, dynamic>>[page('2', 'ישן', 'ב')],
        savedPatchLevel: patchLevel - 1);
    await runApp(tester, () => http.Response('error', 500), () async {
      expect(await savedTitles(), <String>['ישן']);
      expect((await SharedPreferences.getInstance()).getInt('patchLevel'),
          patchLevel - 1);
    });
  });

  testWidgets('shows the first results when there are too many',
      (WidgetTester tester) async {
    setSavedData(<Map<String, dynamic>>[
      for (int i = 0; i < 50; i++) page('$i', 'דף $i', 'תוכן'),
    ]);
    await runApp(tester, () => pagesResponse(<Map<String, dynamic>>[]),
        () async {
      await tester.enterText(find.byType(TextField), 'תוכן');
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('מוצגות 40 מתוך 50 תוצאות'), findsOneWidget);
      expect(find.byType(PageItem), findsWidgets);

      await tester.enterText(find.byType(TextField), 'דף 49');
      await tester.pump(const Duration(seconds: 1));
      expect(find.textContaining('מוצגות'), findsNothing);
      expect(find.byType(PageItem), findsOneWidget);
    });
  });

  testWidgets('can retry a failed download, and login explains a bad number',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    bool isFailing = true;
    await runApp(
        tester,
        () => isFailing
            ? throw Exception('no network')
            : pagesResponse(
                <Map<String, dynamic>>[page('1', 'ישראל', '050-1234567')]),
        () async {
      expect(find.text('נסה שוב'), findsOneWidget);

      isFailing = false;
      await tester.tap(find.text('נסה שוב'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('נסה שוב'), findsNothing);
      expect(find.text('כניסה'), findsOneWidget);

      final Finder unknown = find.text('מספר לא מוכר');
      await tester.enterText(find.byType(TextField), '050-765432');
      await tester.pump();
      expect(unknown, findsNothing);
      await tester.enterText(find.byType(TextField), '050-7654321');
      await tester.pump();
      expect(unknown, findsOneWidget);
      await tester.enterText(find.byType(TextField), '050-1234567');
      await tester.pump();
      expect(unknown, findsNothing);
      await tester.tap(find.text('כניסה'));
      await tester.pump();
      expect(find.text('חיפוש שם, עסק או טלפון'), findsOneWidget);
    });
  });

  testWidgets('tells when WhatsApp cannot be opened',
      (WidgetTester tester) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/url_launcher'),
        (MethodCall call) async => false);
    setSavedData(<Map<String, dynamic>>[page('1', 'ישראל', '050-1234567')]);
    await runApp(tester, () => pagesResponse(<Map<String, dynamic>>[]),
        () async {
      await tester.enterText(find.byType(TextField), 'ישראל');
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.byTooltip('ווטסאפ'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.textContaining('לא ניתן לפתוח את ווטסאפ'), findsOneWidget);
    });
  });

  testWidgets('adding a contact keeps special characters in names',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final app.Page company = app.Page.fromMap(page('1', 'כהן & בניו בע"מ',
        '<div>טלפון: 050-1234567</div><div>כתובת: רחוב <b>הגפן</b> 5</div><div>מייל: a@b.com</div>'));

    final String html = PageHTMLProcessor(company, prefs).html;
    final String url =
        RegExp('<a href="(action:addUser[^"]*)" style').firstMatch(html)![1]!;
    final Map<String, String> values = parseContactUrl(url);
    expect('${values['givenName']} ${values['familyName']}'.trim(),
        allOf(contains('&'), contains('בע"מ')));
    expect(values['phones'], '0501234567');
    expect(values['address'], 'רחוב הגפן 5');
    expect(values['emails'], 'a@b.com');
  });
}
