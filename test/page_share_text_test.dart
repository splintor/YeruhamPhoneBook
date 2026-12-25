import 'package:flutter_test/flutter_test.dart';
import 'package:yeruhamphonebook/main.dart';

String shareText(String html) =>
    getPageShareText(Page.fromMap(<String, dynamic>{
      '_id': '1',
      'title': 'מאפייה',
      'html': html,
    }));

void main() {
  test('leaves out a search words line and keeps the lines around it', () {
    expect(
        shareText('<p>שורה 1</p>\n<p>\n  <span style="color: gray">מילות חיפוש: מאפה, לחם\n  </span></p><p>שורה 2</p>'),
        matches(RegExp(r'^מאפייה\n *שורה 1\s*\n *שורה 2$')));
  });

  test('keeps the text before search words in the same line', () {
    expect(shareText('<p>פתוח גם בלילה. מילות חיפוש: מוניות</p>'),
        'מאפייה\nפתוח גם בלילה.');
  });

  test('shares only the title when there are only search words', () {
    expect(shareText('<p>מילות חיפוש: לחם</p>'), 'מאפייה');
  });

  test('keeps other text about searching', () {
    expect(shareText('<p>חיפוש עבודה</p>'), 'מאפייה\nחיפוש עבודה');
  });
}
