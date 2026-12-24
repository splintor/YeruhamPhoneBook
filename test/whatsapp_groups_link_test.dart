import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yeruhamphonebook/main.dart';

void main() {
  testWidgets('WhatsApp groups link shows on home and hides while searching',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'validationNumber': '0500000000',
      'patchLevel': patchLevel,
      'data': jsonEncode(<String, dynamic>{
        'pages': <Map<String, dynamic>>[
          <String, dynamic>{
            '_id': '1',
            'title': 'קבוצות וואטסאפ ירוחמיות',
            'html': 'test',
          },
        ],
      }),
    });

    await tester.pumpWidget(const YeruhamPhonebookApp());
    await tester.pump();
    await tester.pump();

    final Finder link = find.text('קבוצות ווטסאפ ירוחמיות');
    expect(link, findsOneWidget);
    expect(pages.single.url, whatsAppGroupsUrl);

    await tester.enterText(find.byType(TextField), 'test');
    await tester.pump(const Duration(seconds: 1));
    expect(link, findsNothing);
  });
}
