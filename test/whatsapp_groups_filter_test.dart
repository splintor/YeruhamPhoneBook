import 'package:flutter_test/flutter_test.dart';
import 'package:yeruhamphonebook/main.dart';

String group(String name) =>
    '<p>\n<a href="https://chat.whatsapp.com/x">\n<img src="whatsapp.svg">$name\n</a>\n</p>';

void main() {
  final String html = '<h2>טיולים\n</h2>${group('מטיילים בשבת')}'
      '${group('רכבי שטח')}<p><br></p>'
      '<h2>אוכל</h2><h2></h2>${group('מאפים בע"מ')}${group('Pizza')}'
      '<p><span>מילות חיפוש: ווטסאפ</span></p>';

  test('an empty filter keeps the page as is', () {
    expect(filterGroupsHtml(html, '  '), html);
    expect(filterGroupsHtml(html, '"'), html);
  });

  test('keeps matching groups with their section title', () {
    expect(filterGroupsHtml(html, 'שטח'),
        '<h2>טיולים\n</h2>${group('רכבי שטח')}');
  });

  test('a section title matches all of its groups', () {
    expect(filterGroupsHtml(html, 'אוכל'),
        '<h2>אוכל</h2>${group('מאפים בע"מ')}${group('Pizza')}');
    expect(filterGroupsHtml(html, 'אוכל pizza'),
        '<h2>אוכל</h2>${group('Pizza')}');
  });

  test('ignores case, quotes and final letters', () {
    expect(filterGroupsHtml(html, 'PIZZA'), contains('Pizza'));
    expect(filterGroupsHtml(html, 'בעמ'), contains('מאפים'));
    expect(filterGroupsHtml(html, 'מאפימ'), contains('מאפים'));
  });

  test('shows a message when nothing matches, ignoring non-group text', () {
    expect(filterGroupsHtml(html, 'ווטסאפ'),
        '<p>לא נמצאו קבוצות מתאימות</p>');
  });
}
