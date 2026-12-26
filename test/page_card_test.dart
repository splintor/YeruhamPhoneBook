import 'package:flutter/material.dart';
import 'package:flutter_contacts/flutter_contacts.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yeruhamphonebook/main.dart' as app;

app.Page page(String html, {List<String>? tags}) =>
    app.Page.fromMap(<String, dynamic>{
      '_id': '1',
      'title': 'ישראל ישראלי',
      'html': html,
      'tags': tags,
    });

String lineText(List<app.TextPart> line) =>
    line.map((app.TextPart part) => part.text).join();

Map<String, String?> links(String html) => <String, String?>{
      for (final List<app.TextPart> line in app.PageSummary(page(html)).details)
        for (final app.TextPart part in line)
          if (part.link != null) part.text: part.link
    };

Future<void> pumpCard(WidgetTester tester, app.Page page) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  final SharedPreferences prefs = await SharedPreferences.getInstance();
  tester.view.physicalSize = const Size(320, 640);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    theme: app.buildTheme(),
    locale: app.hebrewLocale,
    supportedLocales: const <Locale>[app.hebrewLocale],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    home: Scaffold(body: app.PageItem(page: page, prefs: prefs)),
  ));
}

void main() {
  tearDown(() => app.contactPhones = null);

  test('summary separates phones, emails and other details', () {
    final app.PageSummary summary = app.PageSummary(page(
        '<div>כתובת: רחוב הדוגמה 1</div><div>נייד: <a href="tel:0500000000">050-0000000</a></div>'
        '<div>טלפון: 08-6500000 שלוחה 3</div><div>פקס: 08-6500001</div>'
        '<div>a@example.com</div><div>מילות חיפוש: דוגמה</div>'));
    expect(summary.phones.map((app.PagePhone p) => p.number),
        <String>['050-0000000', '08-6500000']);
    expect(summary.phones.first.label, 'נייד');
    expect(summary.emails, <String>['a@example.com']);
    expect(summary.details.map(lineText), <String>[
      'כתובת: רחוב הדוגמה 1',
      'טלפון: 08-6500000 שלוחה 3',
      'פקס: 08-6500001',
      'a@example.com',
    ]);
  });

  test('the same number is counted once', () {
    expect(
        app.PageSummary(
                page('<div>נייד: 050-0000000</div><div>0500000000</div>'))
            .phones,
        hasLength(1));
  });

  test('add contact link uses the page name for a general label', () {
    final app.Page p = page('');
    expect(
        Uri.decodeQueryComponent(app.addContactUrl(p,
            app.PagePhone('050-0000000', 'נייד'), <String>['a@example.com'])),
        'addUser?givenName=ישראל&familyName=ישראלי&phones=050-0000000&emails=a@example.com');
    expect(
        Uri.decodeQueryComponent(app
            .addContactUrl(p, app.PagePhone('050-0000000', 'שרה'), <String>[])),
        'addUser?givenName=שרה&familyName=ישראלי&phones=050-0000000');
  });

  testWidgets('one mobile number has all buttons', (WidgetTester tester) async {
    await pumpCard(
        tester, page('<div>נייד: 050-0000000</div>', tags: <String>['ציבורי']));
    expect(find.byTooltip('חיוג'), findsOneWidget);
    expect(find.byTooltip('ווטסאפ'), findsOneWidget);
    expect(find.byTooltip('הוספה לאנשי הקשר'), findsOneWidget);
    expect(find.text('050-0000000'), findsOneWidget);
    expect(find.text('ציבורי'), findsOneWidget);
  });

  testWidgets('a saved landline has only the call button',
      (WidgetTester tester) async {
    app.contactPhones = app.contactPhones ?? <String, Contact>{};
    app.contactPhones!['086500000'] = Contact();
    await pumpCard(tester, page('<div>טלפון: 08-6500000</div>'));
    expect(find.byType(IconButton), findsOneWidget);
    expect(find.byTooltip('חיוג'), findsOneWidget);
  });

  testWidgets('each of several numbers has its own label and buttons',
      (WidgetTester tester) async {
    await pumpCard(
        tester,
        page('<div>אבא: 050-0000000</div><div>אמא: 050-0000001</div>'
            '<div>בית: 08-6500000</div>'));
    for (final String text in <String>[
      'אבא',
      '050-0000000',
      'אמא',
      '050-0000001',
      'בית',
      '08-6500000'
    ]) {
      expect(find.text(text), findsOneWidget);
    }
    expect(find.byTooltip('ווטסאפ'), findsNWidgets(2));
    expect(find.byTooltip('חיוג'), findsNWidgets(3));
  });

  testWidgets('a page with many numbers shows the first ones',
      (WidgetTester tester) async {
    await pumpCard(
        tester,
        page(<String>[for (int i = 0; i < 6; i++) '<div>050-000000$i</div>']
            .join()));
    expect(find.byTooltip('חיוג'), findsNWidgets(app.previewMaxPhones));
    expect(find.text('ועוד 2 בדף המלא'), findsOneWidget);
  });

  test('emails, web addresses and page links are links', () {
    expect(
        links(
            '<div>דוא"ל: a@example.com, אתר: https://example.com/a?b=1 בעברית</div>'
            '<div>בהנהלת <a class="x" href="/ישראל_ישראלי"><b>ישראל</b> ישראלי</a></div>'
            "<div><a href='mailto:b@example.com'>כתבו לנו</a></div>"
            '<div><a href="https://facebook.com/x"><img src="f.png"></a></div>'
            '<div>פקס: 08-6500001</div>'),
        <String, String>{
          'a@example.com': 'mailto:a@example.com',
          'https://example.com/a?b=1': 'https://example.com/a?b=1',
          'ישראל ישראלי': '${app.siteUrl}/ישראל_ישראלי',
          'כתבו לנו': 'mailto:b@example.com',
        });
  });

  testWidgets('tapping a link opens it and not the page of the card',
      (WidgetTester tester) async {
    final List<String> opened = <String>[];
    bool cardTapped = false;
    await tester.pumpWidget(MaterialApp(
        home: Material(
            child: InkWell(
                onTap: () => cardTapped = true,
                child: Align(
                    alignment: Alignment.topLeft,
                    child: app.LinkedText(
                        app.PageSummary(page('<div>a@example.com</div>'))
                            .details,
                        style: const TextStyle(fontSize: 16),
                        onOpenLink: opened.add))))));
    await tester.tap(find.byType(app.LinkedText));
    expect(opened, <String>['mailto:a@example.com']);
    expect(cardTapped, isFalse);
  });
}
