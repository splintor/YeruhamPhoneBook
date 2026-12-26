import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:collection/collection.dart';
import 'package:flutter_contacts/flutter_contacts.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:yeruhamphonebook/tags.dart';

import 'httpsCertificates.dart';
import 'icons.dart';
import 'secret.dart';

List<Page> pages = <Page>[];
List<String> tags = <String>[];
final GlobalKey<ScaffoldMessengerState> scaffoldMessengerKey =
    GlobalKey<ScaffoldMessengerState>();
const String siteDomain = 'yeruham-phone-book.vercel.app';
const String siteUrl = 'https://$siteDomain';
const String whatsAppGroupsUrl = '$siteUrl/קבוצות_וואטסאפ_ירוחמיות';
final List<PageViewState> openPageViews = <PageViewState>[];
const int previewMaxLines = 2;
const int previewMaxPhones = 4;
const int patchLevel = 3;
final int startOfTime = DateTime(1900, 12, 1).millisecondsSinceEpoch;

bool contactPermissionWasGranted = false;
Map<String, Contact>? contactPhones;

bool inContacts(String phoneNumber) =>
    contactPhones?.containsKey(phoneNumber) ?? false;

void main() {
  HttpOverrides.global = AcceptAllHttpOverrides();
  runApp(YeruhamPhonebookApp());
}

const String appTitle = 'ספר הטלפונים של ירוחם';
const Locale hebrewLocale = Locale('he', 'IL');
const int searchResultsLimit = 40;
const TextStyle emptyListMessageStyle = TextStyle(fontSize: 20);
const TextStyle tagTitleStyle = TextStyle(fontSize: 22);
const double whatsAppImageSize = 28;
const double whatsAppImageWebSize = 72;

/// The site's WhatsApp icon is tiny next to the large text of the page view, so
/// size it by the text.
const String webImagesStyle =
    '<style>img[src*="whatsapp.svg"] { width: 1.1em !important; '
    'height: 1.1em !important; vertical-align: -0.2em; margin-left: 0.3em; }</style>';
const String newPagesKeyword = '#חדשים';
Timer? _searchDebounce;

// https://stackoverflow.com/a/67241469/46635
String stripHtmlTags(String text) {
  return text.replaceAll(RegExp(r'<[^>]*>|&[^;]+;', multiLine: true), '');
}

class Page {
  Page();

  Page.fromMap(this.page)
      : url = 'https://$siteDomain/${page['title'].replaceAll(' ', '_')}'
            .replaceAll('"', '%22'),
        _id = page['_id'],
        title = page['title'],
        text = stripHtmlTags(page['html']),
        tags = (page['tags'] as List<dynamic>?)
            ?.map((dynamic tag) => tag as String)
            .toList(),
        html = page['html'],
        isDeleted = page['isDeleted'] ?? false,
        dummyPage = page['dummyPage'] ?? false;

  dynamic toJson() => page;

  Map<String, dynamic> page = <String, dynamic>{};
  String? _id;
  String? url;
  String title = '';
  String text = '';
  List<String>? tags;
  String html = '';
  bool isDeleted = false;
  bool dummyPage = false;
}

bool isPageSearchable(Page page) =>
    page.isDeleted != true && page.text.isNotEmpty;

const Color primaryColor = Color(0xFF5F1B68);
const Color backgroundColor = Color(0xFFFAF7FB);
const Color softPrimaryColor = Color(0xFFF3EAF5);
const Color fieldColor = Color(0xFFEFE6F1);
const Color borderColor = Color(0xFFE3D8E6);
const Color textColor = Color(0xFF241A27);
const Color secondaryTextColor = Color(0xFF5C4E60);
const Color publicColor = Color(0xFF14532D);
const Color softPublicColor = Color(0xFFE1F3E6);

ThemeData buildTheme() {
  final OutlineInputBorder fieldBorder = OutlineInputBorder(
      borderSide: BorderSide.none, borderRadius: BorderRadius.circular(32));
  return ThemeData(
    colorScheme: ColorScheme.fromSeed(seedColor: primaryColor).copyWith(
        primary: primaryColor,
        surface: backgroundColor,
        onSurface: textColor,
        onSurfaceVariant: secondaryTextColor),
    scaffoldBackgroundColor: backgroundColor,
    appBarTheme: const AppBarTheme(
      systemOverlayStyle: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
        systemNavigationBarColor: backgroundColor,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      backgroundColor: backgroundColor,
      foregroundColor: primaryColor,
      centerTitle: false,
    ),
    cardTheme: CardTheme(
      color: Colors.white,
      elevation: 0,
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
          side: const BorderSide(color: borderColor),
          borderRadius: BorderRadius.circular(16)),
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: Color(0xFFEBDDEE),
      foregroundColor: primaryColor,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: fieldColor,
      border: fieldBorder,
      enabledBorder: fieldBorder,
      focusedBorder: fieldBorder.copyWith(
          borderSide: const BorderSide(color: primaryColor, width: 1.5)),
    ),
  );
}

class YeruhamPhonebookApp extends StatelessWidget {
  const YeruhamPhonebookApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      scaffoldMessengerKey: scaffoldMessengerKey,
      title: appTitle,
      theme: buildTheme(),
      home: const Main(),
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      supportedLocales: const <Locale>[
        hebrewLocale,
      ],
      locale: hebrewLocale,
    );
  }
}

class Main extends StatefulWidget {
  const Main({super.key, this.openedTag});

  final String? openedTag;

  @override
  _MainState createState() => _MainState(openedTag);
}

void showInSnackBar(BuildContext context, String value,
    {bool isWarning = false,
    String? actionLabel,
    VoidCallback? actionHandler}) {
  final SnackBarAction? action = actionLabel == null
      ? null
      : SnackBarAction(
          label: actionLabel,
          onPressed: actionHandler ?? () {},
          textColor: Colors.blue);
  final Text content =
      Text(value, style: TextStyle(color: isWarning ? Colors.red : null));
  ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(action: action, content: content));
}

/// Decodes each value by itself, as names might contain & or =
Map<String, String> parseContactUrl(String url) => <String, String>{
      for (final String part in url.substring(url.indexOf('?') + 1).split('&'))
        if (part.contains('='))
          part.substring(0, part.indexOf('=')): Uri.decodeQueryComponent(
              part.substring(part.indexOf('=') + 1)),
    };

Future<void> addContact(
    BuildContext context, String url, SharedPreferences prefs) async {
  try {
    final Map<String, String> values = parseContactUrl(url);
    final Contact contact = Contact();
    for (final MapEntry<String, String> entry in values.entries) {
      final String value = entry.value;
      switch (entry.key) {
        case 'givenName':
          contact.name.first = value;
          break;

        case 'familyName':
          contact.name.last = value;
          break;

        case 'address':
          contact.addresses = [Address(value)];
          break;

        case 'phones':
          contact.phones = value.split(',')
              .map((String v) => Phone(v,
                  label: v.startsWith('05') ? PhoneLabel.mobile : PhoneLabel.home))
              .toList(growable: false);
          break;

        case 'emails':
          contact.emails = value
              .split(',')
              .map((String v) => Email(v))
              .toList(growable: false);
          break;
      }
    }

    sendToLog('בוצעה בקשה להוספת איש קשר "$values"', prefs);
    contact.displayName = [contact.name.first, contact.name.last].join(' ').trim();
    await FlutterContacts.openExternalInsert(contact);
    await loadContacts();
  } catch (e) {
    sendToLog('הוספת איש קשר נכשלה "${e.toString()}"', prefs);
    showInSnackBar(context, 'הוספת איש הקשר נכשלה', isWarning: true);
  }
}

String pageLogSuffix(Page? sourcePage) {
  final Page? fromPage = sourcePage ?? openPageViews.lastOrNull?.page;
  if (fromPage != null) {
    if (openPageViews.isEmpty) {
      return ' מתוך תוצאת החיפוש "${fromPage.title}"';
    } else {
      return ' מתוך הדף "${fromPage.title}"';
    }
  } else {
    return '';
  }
}

Future<void> openUrl(
    String url, Page? sourcePage, SharedPreferences prefs) async {
  sendToLog('נפתחה הכתובת "$url"${pageLogSuffix(sourcePage)}', prefs);
  bool isOpened = false;
  try {
    final Uri uri = Uri.parse(url);
    isOpened = await canLaunchUrl(uri) && await launchUrl(uri);
  } catch (e) {
    stderr.writeln('openUrl failed: $e');
  }

  if (!isOpened) {
    sendToLog('פתיחת הכתובת "$url" נכשלה', prefs);
    scaffoldMessengerKey.currentState?.showSnackBar(SnackBar(
        content: Text(url.startsWith('whatsapp:')
            ? 'לא ניתן לפתוח את ווטסאפ. האם הוא מותקן במכשיר?'
            : 'לא ניתן לפתוח את הקישור')));
  }
}

Future<void> openUrlOrPage(String url, Page? sourcePage,
    SharedPreferences prefs, BuildContext context) async {
  String urlToUse = url.contains('%') ? Uri.decodeFull(url) : url;
  urlToUse = urlToUse
      .replaceAll(' ', '_')
      .replaceAll('"', '%22')
      .replaceAll(RegExp(r'^/'), '$siteUrl/');
  final Page? page = pages.firstWhereOrNull((Page p) => p.url == urlToUse);
  if (page == null) {
    openUrl(url, sourcePage, prefs);
  } else {
    openPage(page, sourcePage, prefs, context);
  }
}

String normalizedNumber(String number) {
  return number.replaceAll(RegExp(r'\D'), '');
}

/// Whether [number] is a complete number, and not one that is still being typed
bool isCompleteNumber(String number) {
  number = normalizedNumber(number);
  return number.length >=
      (number.startsWith('05') || number.startsWith('07') ? 10 : 9);
}

Page? getNumberPage(String number) {
  if (number.isEmpty || pages.isEmpty) {
    return null;
  }

  if (!isCompleteNumber(number)) {
    return null;
  }

  number = normalizedNumber(number);

  return pages.firstWhereOrNull((Page page) =>
          !(page.tags?.contains('ציבורי') ?? false) &&
          page.isDeleted != true &&
          page.text.replaceAll(RegExp(r'[-.]'), '').contains(number)) ??
      pages.firstWhereOrNull((Page page) =>
          page.isDeleted != true &&
          page.text.replaceAll(RegExp(r'[-.]'), '').contains(number));
}

String? getPhoneNumber(SharedPreferences prefs) {
  return prefs.getString('validationNumber');
}

Future<http.Response> sendToLog(String text, SharedPreferences? prefs) {
  const Map<String, String> headers = <String, String>{
    'cookie': DataAuthCookie,
    'content-type': 'application/json',
  };

  final Uri url = Uri.https(siteDomain, '/api/writeToLog');
  final String phoneNumber = prefs == null ? '' : getPhoneNumber(prefs) ?? 'No validation number found';
  final String? username = getNumberPage(phoneNumber)?.title;
  final String logSuffix = prefs == null ? '' : ' ע"י $username ($phoneNumber)';
  stderr.writeln('sendToLog: $text');

  return http.post(url,
      headers: headers,
      body: json.encode(<String, String>{'text': 'A: $text$logSuffix'}));
}

void openPage(Page page, Page? sourcePage, SharedPreferences prefs,
    BuildContext context) {
  sendToLog('נפתח הדף "${page.title}"${pageLogSuffix(sourcePage)}', prefs);
  Navigator.push(
    context,
    MaterialPageRoute<void>(
        builder: (BuildContext context) => PageView(page, prefs)),
  );
}

void openTag(String tag, Page? sourcePage, SharedPreferences prefs,
    BuildContext context) {
  sendToLog('נפתחה הקטגוריה "$tag"${pageLogSuffix(sourcePage)}', prefs);
  Navigator.push(
    context,
    MaterialPageRoute<void>(
        builder: (BuildContext context) => Main(openedTag: tag)),
  );
}

String formatNumberWithCommas(int number) =>
    NumberFormat.decimalPattern().format(number);

String replaceEmail(String s) =>
    s.replaceAll(RegExp(r'email\s*:\s*'), 'דוא"ל: ');

String replacePToDiv(String s) =>
    s.replaceAll('<p>', '<div>').replaceAll('</p>', '</div>');

String whatsappUrl(String phone) =>
    'whatsapp://send?phone=${phone.replaceAll('-', '').replaceFirst('0', '+972')}';

String whatsAppLink(String phone) =>
    '<a href="${whatsappUrl(phone)}"><img width="$whatsAppImageWebSize" alt="WhatsApp" height="$whatsAppImageWebSize" style="top: 18px; position: relative;" src="data:image/png;base64,$whatsappImageData"></a>';

Future<Page> getAboutPage() async {
  final Future<PackageInfo> packageInfoPromise = PackageInfo.fromPlatform();
  int mails = 0;
  int phones = 0;
  for (Page page in pages.where(isPageSearchable)) {
    mails += RegExp(r'\S+@\S+').allMatches(page.text).length;
    phones += RegExp(r'[^>=/\d-][\d-]{8,}').allMatches(page.text).length;
  }

  PackageInfo packageInfo;

  try {
    packageInfo = await packageInfoPromise;
  } catch (e) {
    packageInfo = PackageInfo(
      appName: 'Unknown',
      packageName: 'Unknown',
      version: 'Unknown',
      buildNumber: 'Unknown',
    );
  }

  const String helpUrl = '$siteUrl/help';

  return Page()
    ..title = 'אפליקציית ספר הטלפונים של ירוחם'
    ..dummyPage = true
    ..html = '''<table style="font-size: 3em;"><tbody><tr><td><div dir='rtl'>
        האפליקציה נכתבה ב<a href="https://github.com/splintor/YeruhamPhoneBook">קוד פתוח</a>
         על-ידי שמוליק פלינט
        (<a href="mailto:splintor@gmail.com">splintor@gmail.com</a>&nbsp;${whatsAppLink('0523843115')})
       בעזרת
        <a href="https://flutter.dev/">Flutter</a>.<br><br>
        זוהי גרסה <b>${packageInfo.version}</b><br><br>
        ספר הטלפונים כולל
        <b>${formatNumberWithCommas(pages.length)}</b> דפים, ${formatNumberWithCommas(phones)} מספרי טלפון ו-${formatNumberWithCommas(mails)} כתובות דוא"ל.
        <br><br>
        הנתונים באפליקצית ספר הטלפונים לקוחים מ<a href="$siteUrl">אתר ספר הטלפונים הישובי</a>.
        <br><br>
        האתר פתוח לכלל תושבי ירוחם. התושבים יכולים (ואף מוזמנים!) להכנס לאתר ולתקן נתונים שגויים, או להוסיף פרטים חדשים. הסבר ניתן למצוא <a href="$helpUrl">כאן</a>.
        <br><br>
        <b>קרדיט על צילום הלוגו של האתר והאפליקציה: ליאור אלמגור – <a href="https://www.fromycamera.com">www.fromycamera.com</a></b>
        </div></td></tr></tbody>''';
}

Page getErrorPage(String title, Object error) {
  return Page()
    ..title = title
    ..html = '''
    <table><tbody><tr><td>
      <code style="color: red;">${error.toString()}</code>
    </td></tr></tbody>
    ''';
}

const String urlPattern = 'https?://[^\\s\'">]+';
final RegExp urlPatternRE = RegExp(urlPattern, caseSensitive: false);
const String emailPattern = r'[\w.+-]+@[\w-]+(?:\.[\w-]+)+';
final RegExp emailPatternRE = RegExp(emailPattern, caseSensitive: false);
const String phonePattern = r'([01][\d-]{8,})|(\*\d{3,})|(\d{3,}\*)';
final RegExp phonePatternRE = RegExp(phonePattern, caseSensitive: false);
final RegExp linkRegExp = RegExp(
    '($urlPattern)|($emailPattern)|$phonePattern',
    caseSensitive: false);
final Image whatsAppImage = Image.memory(base64Decode(whatsappImageData),
    height: whatsAppImageSize, width: whatsAppImageSize);
// Scaled up because the image has wide transparent margins
final Widget whatsAppButtonImage = Transform.scale(
    scale: 1.4,
    child: Image.memory(base64Decode(whatsappImageData),
        height: 44, width: 44));

String getPageFamilyName(Page page) => page.title.split(RegExp(r'\s')).last;

String getPageGivenName(Page page) => page.title
    .substring(0, page.title.length - getPageFamilyName(page).length)
    .trim();

class PagePhone {
  PagePhone(this.number, this.label);

  final String number;
  final String label;

  String get digits => number.replaceAll('-', '');
  bool get isMobile => digits.startsWith('05');
}

/// A piece of text in a search result card, which opens [link] if it has one.
class TextPart {
  TextPart(this.text, [this.link]);

  final String text;
  final String? link;
}

// Anchors are kept as marked text while the other tags are removed
final RegExp anchorRE = RegExp(
    '<a\\s[^>]*?href=(["\'])(.*?)\\1[^>]*>(.*?)</a>',
    caseSensitive: false,
    dotAll: true);
final RegExp markedAnchorRE = RegExp('\u0001(.*?)\u0002(.*?)\u0003');

String markAnchor(Match match) {
  final String text = match
      .group(3)!
      .replaceAll(anyTagRE, ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  final String link = match.group(2)!.trim().replaceAll('&amp;', '&');
  return text.isEmpty
      ? ' '
      : '\u0001${link.startsWith('/') ? '$siteUrl$link' : link}\u0002$text\u0003';
}

List<TextPart> parsePlainText(String text) {
  final List<TextPart> parts = <TextPart>[];
  int start = 0;
  for (final RegExpMatch match in linkRegExp.allMatches(text)) {
    final String linkText = match.group(0)!;
    if (match.start > start) {
      parts.add(TextPart(text.substring(start, match.start)));
    }
    parts.add(TextPart(
        linkText,
        linkText.contains(urlPatternRE)
            ? linkText
            : linkText.contains(emailPatternRE)
                ? 'mailto:$linkText'
                : phoneNumberUrl(linkText)));
    start = match.end;
  }
  if (start < text.length) {
    parts.add(TextPart(text.substring(start)));
  }

  return parts;
}

List<TextPart> parseLine(String line) {
  final List<TextPart> parts = <TextPart>[];
  int start = 0;
  for (final RegExpMatch match in markedAnchorRE.allMatches(line)) {
    parts
      ..addAll(parsePlainText(line.substring(start, match.start)))
      ..add(TextPart(match.group(2)!, match.group(1)));
    start = match.end;
  }

  return parts..addAll(parsePlainText(line.substring(start)));
}

/// What a page shows in its search result card.
class PageSummary {
  PageSummary(Page page) {
    final List<String> lines =
        htmlToText(page.html.replaceAllMapped(anchorRE, markAnchor))
            .replaceAll('&nbsp;', ' ')
            .replaceAll(searchWordsRE, '')
            .split('\n');
    for (final String line in lines) {
      List<TextPart> parts = parseLine(line.trim());
      final String text = parts.map((TextPart part) => part.text).join();
      if (text.contains('פקס')) {
        // Fax numbers should not be dialed
        parts = parts
            .map((TextPart part) => part.link?.startsWith('tel:') ?? false
                ? TextPart(part.text)
                : part)
            .toList(growable: false);
      }

      String rest = text;
      bool hasPhone = false;
      for (final TextPart part in parts) {
        final String link = part.link ?? '';
        if (link.startsWith('mailto:')) {
          final String email = link.substring('mailto:'.length).split('?').first;
          if (!emails.contains(email)) {
            emails.add(email);
          }
        } else if (link.startsWith('tel:')) {
          final String? number = phonePatternRE.stringMatch(part.text);
          if (number == null) {
            continue;
          }

          final String label =
              text.contains(':') ? text.split(':').first.trim() : '';
          final PagePhone phone = PagePhone(number, label);
          if (phones.every((PagePhone p) => p.digits != phone.digits)) {
            phones.add(phone);
          }
          hasPhone = true;
          rest = rest.replaceFirst(number, '');
        }
      }

      // The card shows the phones by itself, so skip lines of only a phone
      rest = rest.trim();
      if (rest.isNotEmpty && !(hasPhone && rest.endsWith(':'))) {
        details.add(parts);
      }
    }
  }

  final List<PagePhone> phones = <PagePhone>[];
  final List<String> emails = <String>[];
  final List<List<TextPart>> details = <List<TextPart>>[];
}

class LinkedText extends StatefulWidget {
  const LinkedText(this.lines,
      {super.key, required this.style, required this.onOpenLink});

  final List<List<TextPart>> lines;
  final TextStyle style;
  final void Function(String link) onOpenLink;

  @override
  State<LinkedText> createState() => _LinkedTextState();
}

class _LinkedTextState extends State<LinkedText> {
  final List<TapGestureRecognizer> _recognizers = <TapGestureRecognizer>[];

  void disposeRecognizers() {
    for (final TapGestureRecognizer recognizer in _recognizers) {
      recognizer.dispose();
    }
    _recognizers.clear();
  }

  @override
  void dispose() {
    disposeRecognizers();
    super.dispose();
  }

  TextSpan buildPart(TextPart part) {
    final String? link = part.link;
    if (link == null) {
      return TextSpan(text: part.text);
    }

    final TapGestureRecognizer recognizer = TapGestureRecognizer()
      ..onTap = () => widget.onOpenLink(link);
    _recognizers.add(recognizer);
    return TextSpan(
        text: part.text,
        recognizer: recognizer,
        style: const TextStyle(
            color: primaryColor,
            decoration: TextDecoration.underline,
            decorationColor: primaryColor));
  }

  @override
  Widget build(BuildContext context) {
    disposeRecognizers();
    return Text.rich(
      TextSpan(children: <InlineSpan>[
        for (int i = 0; i < widget.lines.length; i++) ...<InlineSpan>[
          if (i > 0) const TextSpan(text: '\n'),
          ...widget.lines[i].map(buildPart),
        ],
      ]),
      maxLines: previewMaxLines,
      overflow: TextOverflow.ellipsis,
      style: widget.style,
    );
  }
}

String addContactUrl(Page page, PagePhone phone, List<String> emails) {
  final String givenName =
      phone.label.isEmpty || phone.label.contains(phoneTitleRE)
          ? getPageGivenName(page)
          : phone.label;
  String url =
      'addUser?givenName=${Uri.encodeQueryComponent(givenName)}&familyName=${Uri.encodeQueryComponent(getPageFamilyName(page))}&phones=${phone.number}';
  if (emails.isNotEmpty) {
    url += '&emails=${Uri.encodeQueryComponent(emails.join(','))}';
  }

  return url;
}

class PageItem extends StatelessWidget {
  const PageItem({super.key, required this.page, required this.prefs});

  final Page page;
  final SharedPreferences prefs;

  Widget buildButton(String tooltip, Widget icon, VoidCallback onPressed,
          {Color background = softPrimaryColor}) =>
      IconButton(
        tooltip: tooltip,
        icon: icon,
        onPressed: onPressed,
        style: IconButton.styleFrom(
            backgroundColor: background,
            foregroundColor: primaryColor,
            padding: EdgeInsets.zero,
            fixedSize: const Size(44, 44)),
      );

  List<Widget> buildButtons(
          BuildContext context, PagePhone phone, List<String> emails) =>
      <Widget>[
        if (!inContacts(phone.digits))
          buildButton(
              'הוספה לאנשי הקשר',
              const Icon(Icons.person_add_alt),
              () => addContact(
                  context, addContactUrl(page, phone, emails), prefs)),
        if (phone.isMobile)
          // The most common action, so its icon fills the whole button
          buildButton('ווטסאפ', whatsAppButtonImage,
              () => openUrl(whatsappUrl(phone.number), page, prefs),
              background: Colors.transparent),
        buildButton('חיוג', const Icon(Icons.phone),
            () => openUrl(phoneNumberUrl(phone.number), page, prefs)),
      ];

  Widget buildPhoneRow(
          BuildContext context, PagePhone phone, List<String> emails) =>
      Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                if (phone.label.isNotEmpty)
                  Text(phone.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 14, color: secondaryTextColor)),
                Text(phone.number,
                    textDirection: ui.TextDirection.ltr,
                    style: const TextStyle(fontSize: 16)),
              ],
            ),
          ),
          ...buildButtons(context, phone, emails),
        ],
      );

  @override
  Widget build(BuildContext context) {
    final PageSummary summary = PageSummary(page);
    final List<PagePhone> phones = summary.phones;
    const TextStyle detailsStyle =
        TextStyle(fontSize: 16, color: secondaryTextColor);
    // With several phones, we can't tell which phone each email belongs to
    final List<String> contactEmails =
        phones.length == 1 || summary.emails.length == 1
            ? summary.emails
            : <String>[];
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Card(
        child: InkWell(
          onTap: () => openPage(page, null, prefs, context),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            page.title,
                            style: const TextStyle(
                                fontSize: 20, fontWeight: FontWeight.w600),
                          ),
                          if (summary.details.isNotEmpty)
                            LinkedText(
                                summary.details
                                    .take(previewMaxLines)
                                    .toList(growable: false),
                                style: detailsStyle.copyWith(height: 1.6),
                                onOpenLink: (String link) =>
                                    openUrlOrPage(link, page, prefs, context)),
                          if (phones.length == 1)
                            Text(phones.single.number,
                                textDirection: ui.TextDirection.ltr,
                                style: detailsStyle),
                        ],
                      ),
                    ),
                    if (phones.length == 1)
                      ...buildButtons(context, phones.single, contactEmails)
                    else if (phones.isEmpty)
                      const Icon(Icons.chevron_right,
                          color: secondaryTextColor),
                  ],
                ),
                if (phones.length > 1) ...<Widget>[
                  for (final PagePhone phone in phones.take(previewMaxPhones))
                    buildPhoneRow(context, phone, contactEmails),
                  if (phones.length > previewMaxPhones)
                    Text('ועוד ${phones.length - previewMaxPhones} בדף המלא',
                        style: detailsStyle),
                ],
                if (page.tags?.isNotEmpty ?? false)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: tagsList(page.tags, page, prefs,
                        filled: false, openTag: openTag, context: context),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class PageDataValue {
  PageDataValue(RegExpMatch match)
      : label = match.group(1)?.trim() ?? '',
        htmlValue = match.group(2) ?? '',
        innerText = RegExp(r'>([^<]+)<')
                .firstMatch(match.group(2) ?? '')
                ?.group(1)
                ?.trim() ??
            match.group(2)?.trim() ??
            '';

  String label;
  String htmlValue;
  String innerText;

  bool isPhoneValue() => innerText.contains(RegExp(r'^\*?[\d+-]{8,}\*?$'));

  String phoneValue() =>
      isPhoneValue() ? innerText.replaceAll(RegExp(r'[\s-+=]'), '') : '';

  String toUrlPart() => isPhoneValue() ? phoneValue() : innerText;
}

final RegExp newLineTagsRE = RegExp(r'<(div|br|p)(\s+[^>]+)*/?>');
final RegExp bulletsTagsRE = RegExp(r'<li[^>]*>');
final RegExp anyTagRE = RegExp(r'<[^>]*>');
final RegExp multipleNewLinesRE = RegExp(r'(\s*\n)+');

String getPageInnerText(Page page) => htmlToText(page.html);

String htmlToText(String html) => replaceEmail(html
        .replaceAll(RegExp(r'\n\s*'), ' ')
        .replaceAll(newLineTagsRE, '\n')
        .replaceAll(bulletsTagsRE, '\n* ')
        .replaceAll(anyTagRE, ' ')
        .replaceAll(multipleNewLinesRE, '\n')
        .trim());

// The search words might come after other text in the same line
final RegExp searchWordsRE = RegExp(r'\s*מילות +חיפוש.*');

String getPageShareText(Page page) =>
    '${page.title}\n${getPageInnerText(page).replaceAll(searchWordsRE, '')}'
        .trim();

final RegExp styleURLRE = RegExp(r" ?style=';*'");
final RegExp specialCharsRE = RegExp(r'[\u2000-\u2BFF]');
final RegExp spanElementRE = RegExp(r'<span>([^<]*)</span>');
final RegExp facebookAltRE = RegExp(r"alt='https://www.facebook.com[^']*'");
final RegExp phoneNumberRE = RegExp(r'([\d-+]{8,})([^"/\w])');
final RegExp prefixStarPhoneNumberRE = RegExp(r'(\*\d{3,})([^"])');
final RegExp suffixStarPhoneNumberRE = RegExp(r'(\d{3,}\*)([^"])');
final RegExp phoneNumberNonDigitsRE = RegExp(r'[-+]+');
final RegExp divElementRE = RegExp(r'<div[^>]*>([^<:]*):\s*(((?!</div>).)+)');
final RegExp mailTitleRE = RegExp(r'(mail|מייל)');
final RegExp phoneTitleRE = RegExp(r'^(טלפון|נייד|בית)$');
final RegExp mobilePhoneTitleRE = RegExp(r'<a href="tel:05[^>]*>([^<]+)</a>');
final RegExp suffixStar = RegExp(r'(\d*)\*');

String phoneNumberUrl(String phoneNumber) =>
    'tel:${phoneNumber.replaceAll(phoneNumberNonDigitsRE, '').replaceFirstMapped(
        suffixStar, (Match match) => '*${match.group(1) ?? ''}')}';

String phoneNumberMatcher(Match match) =>
    '<a href="${phoneNumberUrl(match.group(1) ?? '')}">${match.group(1)}</a>${match.group(2) ?? ''}';

void updateAllPageViews() {
  for (PageViewState pageView in openPageViews) {
    pageView.checkForHtmlChanges();
  }
}

Future<void> loadContacts() async {
  if (await Permission.contacts.request().isGranted) {
    contactPermissionWasGranted = true;
    await loadPhoneContacts();
  }
}

Future<void> loadPhoneContacts() async {
  try {
    if (!contactPermissionWasGranted) {
      return;
    }

    final Iterable<Contact> contacts =
        await FlutterContacts.getContacts(
            withProperties: true,
            deduplicateProperties: true);

    contactPhones = <String, Contact>{};
    for (Contact contact in contacts) {
      contactPhones!.addEntries((contact.phones)
          .map((Phone phone) =>
              MapEntry<String, Contact>(
                  phone.number
                      .replaceAll(RegExp(r'[- ()]'), '')
                      .replaceAll('+972', '0'),
                  contact)));
    }

    updateAllPageViews();
  } catch (e) {
    sendToLog('create contactPhones failed: "${e.toString()}"', null);
  }
}

class PageHTMLProcessor {
  PageHTMLProcessor(this.page, this.prefs)
      : html = page.dummyPage == true
            ? page.html
            : '<div style="font-size: 3em">${page.html
                    .replaceFirst('<table', '<table width="100%"')
                    .replaceAll('font-size:10pt', '')
                    .replaceAll('background-color:transparent', '')
                    .replaceAll(" href='/", " href='$siteUrl/")
                    .replaceAll(' href="/', ' href="$siteUrl/')
                    .replaceAll(RegExp(r'\s*</a>'), '</a>')
                    .replaceAll(styleURLRE, '')
                    .replaceAll(specialCharsRE, '')
                    .replaceAllMapped(
                        spanElementRE, (Match match) => match.group(1) ?? '')
                    .replaceAll(twitterImgRE, twitterDataImg)
                    .replaceAll(facebookImgRE, facebookDataImg)
                    .replaceAll(instagramImgRE, instagramDataImg)
                    .replaceAll(facebookAltRE, '')
                    .replaceAllMapped(phoneNumberRE, phoneNumberMatcher)
                    .replaceAllMapped(
                        prefixStarPhoneNumberRE, phoneNumberMatcher)
                    .replaceAllMapped(
                        suffixStarPhoneNumberRE, phoneNumberMatcher)}</div>' {
    final String htmlForDataValue = html
        .replaceAll('<br/>', '</div><div>')
        .replaceAll(RegExp(r'<p(\s+[^>]+)*>'), '<div>')
        .replaceAll('</p>', '</div>');
    dataValues = divElementRE
        .allMatches(htmlForDataValue)
        .map((RegExpMatch match) => PageDataValue(match))
        .toList(growable: false);

    phoneValues = dataValues
        .where((PageDataValue v) => v.isPhoneValue())
        .toList(growable: false);
    mailValues = dataValues
        .where((PageDataValue v) => v.label.contains(mailTitleRE))
        .toList(growable: false);

    final PageDataValue? homeValue =
        getValueForLabel('טלפון', mustBePhone: true);
    for (PageDataValue v in phoneValues) {
      if (!inContacts(v.phoneValue())) {
        appendAddContactLink(v,
            givenName: v.label.contains(phoneTitleRE) ? null : v.label,
            homePhone: homeValue);
      }
    }

    html = html.replaceAllMapped(
        mobilePhoneTitleRE,
        (Match match) =>
            '${match.group(0)}&nbsp;${whatsAppLink(match.group(1) ?? '')}');

    html = replaceEmail(html);
    html = replacePToDiv(html);

    final String viewSize =
        html.contains('style="font-size') ? '1.2em' : '1.6em';
    html = '<div style="font-size: $viewSize;" dir="rtl">$html</div>';
  }

  Page page;
  SharedPreferences prefs;
  late String html;
  late List<PageDataValue> dataValues;
  late List<PageDataValue> phoneValues;
  late List<PageDataValue> mailValues;

  bool hasLabel(String label) =>
      dataValues.any((PageDataValue v) => v.label == label);

  PageDataValue? getValueForLabel(String label, {bool mustBePhone = false}) {
    final PageDataValue? dataValue =
        dataValues.firstWhereOrNull((PageDataValue v) => v.label == label);
    if (mustBePhone && dataValue != null && !dataValue.isPhoneValue()) {
      print('Unexpected phone value: ${dataValue.innerText}');
    }

    return dataValue;
  }

  void appendAddContactLink(PageDataValue dataValue,
      {String? givenName, String? familyName, PageDataValue? homePhone}) {
    givenName ??= getPageGivenName(page);
    familyName ??= getPageFamilyName(page);
    String phones = dataValue.toUrlPart();
    if (homePhone != null &&
        homePhone != dataValue &&
        !inContacts(homePhone.phoneValue())) {
      phones += ',${homePhone.toUrlPart()}';
    }

    String url =
        'action:addUser?givenName=${Uri.encodeQueryComponent(givenName)}&familyName=${Uri.encodeQueryComponent(familyName)}&phones=${Uri.encodeQueryComponent(phones)}';
    final List<PageDataValue> addressValues = dataValues
        .where((PageDataValue v) => v.label == 'כתובת')
        .toList(growable: false);
    if (addressValues.isNotEmpty) {
      if (addressValues.length > 1) {
        sendToLog('יותר מכתובת אחת נמצאה בדף ${page.title}', prefs);
        throw 'More than one address in ${page.title}';
      }

      url += '&address=${Uri.encodeQueryComponent(stripHtmlTags(addressValues[0].htmlValue).trim())}';
    }

    if (mailValues.isNotEmpty) {
      String? emails;
      if (mailValues.length == 1 ||
          phoneValues.length == 1 ||
          (phoneValues.length == 2 && homePhone != null)) {
        emails = mailValues.map((PageDataValue v) => v.toUrlPart()).join(',');
      } else {
        final int index = phoneValues.indexOf(dataValue);
        emails =
            index < mailValues.length ? mailValues[index].toUrlPart() : null;
      }

      if (emails != null) {
        url += '&emails=${Uri.encodeQueryComponent(emails)}';
      }
    }

    final String htmlValue =
        dataValue.htmlValue.replaceFirst(RegExp(r'<div>\s*$'), '');

    html = html.replaceFirst(
        htmlValue,
        '''$htmlValue<a href="$url" style="position: relative; top: 9px; right: 7px; text-decoration: none; color: purple;">
                  <svg width="72px" height="72px" viewBox="0 0 24 24" xmlns="http://www.w3.org/2000/svg">
                    <g stroke="none" stroke-width="1" fill="purple">
                      <path d="M17,17 L17,20 L16,20 L16,17 L13,17 L13,16 L16,16 L16,13 L17,13 L17,16 L20,16 L20,17 L17,17 Z M12,20 L7,20 C6.44771525,20 6,19.5522847 6,19 L6,17 C6,14.4353804 7.60905341,12.2465753 9.87270435,11.3880407 C8.74765126,10.68015 8,9.42738667 8,8 C8,5.790861 9.790861,4 12,4 C14.209139,4 16,5.790861 16,8 C16,9.42738667 15.2523487,10.68015 14.1272957,11.3880407 C13.8392195,11.573004 13.4634542,11.7769904 13,12 L13,10.829 C14.165,10.417 15,9.307 15,8 C15,6.343 13.657,5 12,5 C10.343,5 9,6.343 9,8 C9,9.307 9.835,10.417 11,10.829 L11,12.1 C8.718,12.564 7,14.581 7,17 L7,19 L12,19 L12,20 Z"></path>
                    </g>'
                  </svg>
                </a>
                ''');
  }
}

String searchable(String s) {
  return s
      .toLowerCase()
      .replaceAll('-', '')
      .replaceAll('"', '')
      .replaceAll("'", '')
      .replaceAll('ם', 'מ')
      .replaceAll('ן', 'נ')
      .replaceAll('ץ', 'צ')
      .replaceAll('ף', 'פ')
      .replaceAll('ך', 'כ');
}

final RegExp groupsPageBlockRE =
    RegExp(r'<(h2|p)\b[^>]*>.*?</\1>', dotAll: true);
final RegExp groupLinkRE = RegExp(r'<(a|img)\b');

/// Keeps only the groups that match all the words in [filter], either by their
/// own name or by the title of their section, with the titles of their sections.
String filterGroupsHtml(String html, String filter) {
  final List<String> words = filter
      .split(RegExp(r'\s+'))
      .map(searchable)
      .where((String word) => word.isNotEmpty)
      .toList(growable: false);
  if (words.isEmpty) {
    return html;
  }

  final StringBuffer result = StringBuffer();
  String sectionHtml = '';
  String sectionText = '';
  for (final RegExpMatch match in groupsPageBlockRE.allMatches(html)) {
    final String block = match.group(0)!;
    final String text = searchable(stripHtmlTags(block)).trim();
    if (match.group(1) == 'h2') {
      if (text.isNotEmpty) {
        sectionHtml = block;
        sectionText = text;
      }
    } else if (block.contains(groupLinkRE) &&
        words.every((String word) =>
            text.contains(word) || sectionText.contains(word))) {
      result
        ..write(sectionHtml)
        ..write(block);
      sectionHtml = '';
    }
  }

  return result.isEmpty ? '<p>לא נמצאו קבוצות מתאימות</p>' : result.toString();
}

class PageView extends StatefulWidget {
  const PageView(this.page, this.prefs, {super.key});

  final Page page;
  final SharedPreferences prefs;

  @override
  PageViewState createState() => PageViewState(page, prefs);
}

class PageViewState extends State<PageView> {
  PageViewState(this.page, this.prefs)
      : html = PageHTMLProcessor(page, prefs).html {
    openPageViews.add(this);
    _groupsFilterController.addListener(handleGroupsFilterChanged);
  }

  @override
  void dispose() {
    _groupsFilterController.dispose();
    super.dispose();
    openPageViews.remove(this);
  }

  final Page page;
  final SharedPreferences prefs;
  String html;
  final TextEditingController _groupsFilterController = TextEditingController();
  String _groupsFilter = '';

  late WebViewController webViewController;

  bool get isWhatsAppGroupsPage => page.url == whatsAppGroupsUrl;

  @override
  void initState() {
    super.initState();

    webViewController = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      // ..setBackgroundColor(const Color(0x00000000))
      ..setNavigationDelegate(
        NavigationDelegate(
          // onProgress: (int progress) {
          //   // Update loading bar.
          // },
          // onPageStarted: (String url) {},
          // onPageFinished: (String _url) => webViewController.runJavaScript(
          //     'document.body.scrollLeft = document.body.scrollWidth'),
          // onWebResourceError: (WebResourceError error) {},
          onPageFinished: (_) {
            // The filter might have changed while the page was loading
            if (_groupsFilter.isNotEmpty) {
              showFilteredGroups();
            }
          },
          onNavigationRequest: (NavigationRequest request) =>
              onWebViewNavigation(request, context),
        ),
      )
      ..loadHtmlString(processHTML());
  }

  void handleGroupsFilterChanged() {
    final String filter = _groupsFilterController.text.trim();
    if (filter != _groupsFilter) {
      setState(() => _groupsFilter = filter);
      showFilteredGroups();
    }
  }

  String getFilteredGroupsHtml() => PageHTMLProcessor(
          Page.fromMap(<String, dynamic>{
            ...page.page,
            'html': filterGroupsHtml(page.html, _groupsFilter),
          }),
          prefs)
      .html;

  // Replace the content in place, as reloading the page on each key flickers
  void showFilteredGroups() => webViewController.runJavaScript('''
    if (document.body) {
      document.body.innerHTML = ${json.encode(wrapHTML(getFilteredGroupsHtml()))};
      window.scrollTo(window.scrollX, 0);
    }''');

  void checkForHtmlChanges() {
    final String newHtml = PageHTMLProcessor(page, prefs).html;
    if (html != newHtml) {
      html = newHtml;
      webViewController.loadHtmlString(processHTML());
    }
  }

  void onMenuSelected(String itemValue) {
    switch (itemValue) {
      case 'copyPageUrl':
        Clipboard.setData(ClipboardData(text: page.url!));
        return;

      case 'openPageInBrowser':
        openUrl('${page.url}#auth:${getPhoneNumber(prefs)}', page, prefs);
        return;
    }
  }

  String processHTML() => wrapHTML(html);

  String wrapHTML(String content) =>
      '<p style="word-wrap: break-word;">$webImagesStyle$content</p>';

  Future<NavigationDecision> onWebViewNavigation(
      NavigationRequest request, BuildContext context) async {
    final String pageUrlBase =
        RegExp(r'https://[^/]+/').firstMatch(page.url ?? '')?.group(0) ?? '';
    if (request.url.startsWith(pageUrlBase)) {
      openUrlOrPage(request.url, page, prefs, context);
    } else if (request.url.startsWith('action:addUser?')) {
      await addContact(context, request.url, prefs);
    } else {
      openUrl(request.url, page, prefs);
    }

    return NavigationDecision.prevent;
  }

  FloatingActionButton getShareButton() {
    return FloatingActionButton.extended(
      onPressed: () {
        sendToLog('שותף הדף "${page.title}"', prefs);
        Share.share(getPageShareText(page), subject: page.title);
      },
      label: const Text('שתף'),
      icon: const Icon(Icons.share),
    );
  }

  Widget buildGroupsFilterField() => Padding(
        padding: const EdgeInsets.fromLTRB(10, 10, 10, 0),
        child: TextField(
          controller: _groupsFilterController,
          maxLines: 1,
          style: const TextStyle(fontSize: 20),
          decoration: InputDecoration(
            hintText: 'חיפוש קבוצה',
            contentPadding: const EdgeInsets.symmetric(vertical: 12),
            prefixIcon: const Icon(Icons.search),
            suffixIcon: _groupsFilter.isEmpty
                ? null
                : IconButton(
                    icon: const Icon(Icons.clear),
                    onPressed: _groupsFilterController.clear),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: Text(page.title),
          actions: page.url == null
              ? null
              : <Widget>[
                  PopupMenuButton<String>(
                      onSelected: onMenuSelected,
                      itemBuilder: (BuildContext context) =>
                          <PopupMenuItem<String>>[
                            const PopupMenuItem<String>(
                              value: 'about',
                              child: Text('אודות'),
                            ),
                            const PopupMenuItem<String>(
                              value: 'copyPageUrl',
                              child: Text('העתק קישור'),
                            ),
                            const PopupMenuItem<String>(
                              value: 'openPageInBrowser',
                              child: Text('פתח דף בדפדפן'),
                            ),
                          ]),
                ],
        ),
        body: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (isWhatsAppGroupsPage) buildGroupsFilterField(),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: tagsList(page.tags, page, prefs,
                    filled: false, openTag: openTag, context: context),
              ),
              Expanded(
                  child: Padding(
                      padding: const EdgeInsets.symmetric(
                          vertical: 15.0, horizontal: 10.0),
                      child: WebViewWidget(
                          controller: webViewController,
                          layoutDirection: ui.TextDirection.rtl)))
            ]),
        floatingActionButton: getShareButton(),
      );
}

class _MainState extends State<Main> {
  _MainState(this._openedTag) {
    if (_openedTag != null) {
      _searchResults = pages
          .where((Page page) =>
              isPageSearchable(page) &&
              page.tags != null &&
              page.tags!.contains(_openedTag))
          .toList(growable: false);
      _searchResults!.sort((Page a, Page b) => a.title.compareTo(b.title));
    }
  }

  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  late SharedPreferences _prefs;
  List<Page>? _searchResults;
  List<String>? _tagsSearchResults;
  List<Page>? _updatedPages;
  bool _isUserVerified = false;
  final TextEditingController _phoneNumberController = TextEditingController();
  String? _phoneNumber;
  Exception? _fetchError;
  String? _responseError;
  bool _reloadingData = false;
  bool _parsingPages = false;
  final TextEditingController _searchTextController = TextEditingController();
  String _searchString = '';
  String? _openedTag;

  int searchResultsLength() {
    return _searchResults?.length ?? 0;
  }

  Future<void> fetchData() async {
    try {
      setState(() {
        _fetchError = null;
        _responseError = null;
        _reloadingData = true;
      });
      _prefs.remove('data');

      final http.Response response = await getData();
      _parsingPages = true;

      if (response.statusCode == 200) {
        _prefs.setString('data', response.body);
        final dynamic jsonData = json.decode(response.body);
        setState(() {
          pages = parseData(jsonData, growable: true);
          getTagsFromPages();
          setLastUpdateDate(jsonData);
        });
        _prefs.setInt('patchLevel', patchLevel);
      } else {
        _responseError =
            'Server returned an error: ${response.statusCode} ${response.body}';
        showError('הורדת הנתונים נכשלה.', _responseError!);
      }
    } catch (e) {
      sendToLog('טעינת הנתונים נכשלה "${e.toString()}"', _prefs);
      _fetchError = e is Exception ? e : Exception(e);
      showError('טעינת הנתונים נכשלה.', e);
    }

    setState(() {
      _reloadingData = false;
      _parsingPages = false;
    });
  }

  Future<void> loadAllData() => fetchData().then((_) => checkPhoneNumber());

  List<Page> parseData(dynamic jsonData, {required bool growable}) {
    final List<Map<String, dynamic>> dynamicPages =
        jsonData['pages'].cast<Map<String, dynamic>>();
    return dynamicPages
        .map((Map<String, dynamic> page) => Page.fromMap(page))
        .toList(growable: growable);
  }

  void getTagsFromPages() {
    final Set<String> tagsSet = <String>{};
    for (Page p in pages) {
      if (p.tags != null) {
        tagsSet.addAll(p.tags!);
      }
    }
    tags = tagsSet.toList();
  }

  @override
  void initState() {
    super.initState();
    if (_openedTag != null) {
      SharedPreferences.getInstance().then((SharedPreferences prefs) {
        setState(() {
          _prefs = prefs;
          _phoneNumber = getPhoneNumber(_prefs);
          _isUserVerified = _phoneNumber != null;
        });
      });

      return;
    }

    _phoneNumberController.addListener(
        () => setState(() => _phoneNumber = _phoneNumberController.text));

    _searchTextController.addListener(handleSearchChanged);

    loadContacts();

    SharedPreferences.getInstance().then((SharedPreferences prefs) {
      setState(() {
        _prefs = prefs;
        _phoneNumber = getPhoneNumber(_prefs);
        if (_phoneNumber == null) {
          fetchData();
        } else {
          try {
            final String dataString = _prefs.getString('data') ?? '';
            pages = parseData(json.decode(dataString), growable: true);
            getTagsFromPages();
            _isUserVerified = true;
            checkForUpdates(forceUpdate: false);
          } catch (_) {
            loadAllData();
          }
        }
      });
    });

    WidgetsBinding.instance
        .addObserver(LifecycleEventHandler(() => loadPhoneContacts()));
  }

  void checkPhoneNumber() {
    final Page? page = getNumberPage(_phoneNumber ?? '');
    if (page != null) {
      _prefs.setString('validationNumber', normalizedNumber(_phoneNumber ?? ''));

      setState(() {
        _isUserVerified = true;
      });
    }
  }

  List<String> parseToWords(String s) {
    final int pos = s.indexOf('"');
    if (pos == -1 || (pos > 0 && s[pos - 1] != ' ')) {
      return s.split(' ');
    }

    int nextPos = s.indexOf('"', pos + 1);
    if (nextPos == -1) {
      s = '$s"';
      nextPos = s.indexOf('"', pos + 1);
    }

    return parseToWords(s.substring(0, pos))
      ..add(s.substring(pos + 1, nextPos - pos - 1))
      ..addAll(parseToWords(s.substring(nextPos + 1)));
  }

  bool isPageMatchWord(Page page, String word) {
    if (page.dummyPage == true) {
      return false;
    }

    if (word.startsWith('##')) {
      final RegExp re = RegExp(word.substring(2));
      return page.title.contains(re) ||
          page.text.contains(re) ||
          searchable(page.text).contains(re);
    }

    final String searchableWord = searchable(word);

    return searchableWord.isNotEmpty &&
        (searchable(page.title).contains(searchableWord) ||
            searchable(page.text).contains(searchableWord) ||
            (page.tags?.any((String t) => t.contains(word)) ?? false));
  }

  int compareSearchIndexes(String s1, String s2) {
    final int index1 = s1.indexOf(_searchString);
    final int index2 = s2.indexOf(_searchString);

    if (index1 == index2) {
      return 0;
    }

    if (index1 == -1) {
      return 1;
    }

    if (index2 == -1) {
      return -1;
    }

    return index1.compareTo(index2);
  }

  void handleSearchChanged() {
    final String searchString = _searchTextController.text.trim();
    if (searchString == _searchString) {
      return;
    }

    setState(() {
      _searchString = searchString;
      _openedTag = null;
    });
    if (_searchString == '___resetValidationNumber') {
      _prefs.remove('validationNumber');
      _prefs.remove('validationName');
      setState(() {
        _searchTextController.clear();
        _isUserVerified = false;
      });
    }

    if (searchString.isEmpty) {
      setState(() => _searchResults = null);
      return;
    }

    if (searchString == newPagesKeyword) {
      final int newItemsCount = _updatedPages?.length ?? 0;
      if (newItemsCount == 1) {
        sendToLog(
            'בוצע חיפוש של "$searchString" וחזרה תוצאה אחת (${_updatedPages!.first.title})',
            _prefs);
      } else {
        sendToLog('בוצע חיפוש של "$searchString" וחזרו $newItemsCount תוצאות',
            _prefs);
      }
      setState(() => _searchResults = _updatedPages ?? <Page>[]);
      return;
    }

    final List<String> searchWords = parseToWords(_searchString.toLowerCase())
        .map((String s) => s.trim())
        .where((String w) => w.isNotEmpty)
        .toList(growable: false);
    final List<Page> result = pages
        .where((Page page) =>
            isPageSearchable(page) &&
            searchWords.every((String word) => isPageMatchWord(page, word)))
        .toList(growable: false);
    final List<String> tagsResult = tags
        .where((String tag) => searchWords
            .every((String word) => tag.toLowerCase().contains(word)))
        .toList(growable: false);

    result.sort((Page a, Page b) {
      final int titleCompare = compareSearchIndexes(a.title, b.title);
      if (titleCompare != 0) {
        return titleCompare;
      }

      final int textCompare = compareSearchIndexes(a.html, b.html);
      if (textCompare != 0) {
        return textCompare;
      }

      return a.title.compareTo(b.title);
    });

    if (_searchDebounce?.isActive ?? false) {
      _searchDebounce?.cancel();
    }

    _searchDebounce = Timer(const Duration(milliseconds: 500), () {
      if (result.length == 1) {
        sendToLog(
            'בוצע חיפוש של "$searchString" וחזרה תוצאה אחת (${result.first.title}) ',
            _prefs);
      } else {
        sendToLog('בוצע חיפוש של "$searchString" וחזרו ${result.length} תוצאות',
            _prefs);
      }
    });

    setState(() {
      _searchResults = result;
      _tagsSearchResults = tagsResult;
    });
  }

  FloatingActionButton? getFeedbackButton() {
    return _searchString.isEmpty
        ? FloatingActionButton.extended(
            onPressed: () async {
              const String url =
                  'mailto:splintor@gmail.com?subject=ספר הטלפונים של ירוחם';
              await openUrl(url, null, _prefs);
            },
            label: const Text('משוב'),
            icon: const Icon(Icons.send),
          )
        : null;
  }

  int getLastUpdateDate() {
    try {
      return _prefs.getInt('lastUpdateDate') ?? 0;
    } catch (e) {
      return 0;
    }
  }

  Future<http.Response> getData({int lastUpdateDate = 0}) {
    const Map<String, String> headers = <String, String>{
      'cookie': DataAuthCookie,
    };

    final Uri url = Uri.https(siteDomain, '/api/allPages', <String, String>{
      'UpdatedAfter':
          DateTime.fromMillisecondsSinceEpoch(lastUpdateDate, isUtc: true)
              .toIso8601String(),
      'RequestedBy': _phoneNumber ?? 'Unknown user'
    });

    return http.get(url, headers: headers);
  }

  void setLastUpdateDate(dynamic jsonData) =>
      _prefs.setInt('lastUpdateDate', jsonData['maxDate']);

  String getUpdateStatus(int updatedPagesCount) {
    switch (updatedPagesCount) {
      case 0:
        return 'לא נמצאו עדכונים.';
      case 1:
        return 'דף אחד עודכן.';
      default:
        return '$updatedPagesCount דפים עודכנו.';
    }
  }

  Future<void> checkForUpdates({bool forceUpdate = false}) async {
    if (forceUpdate) {
      showInSnackBar(context, 'בודק אם יש עדכונים...');
    }
    try {
      final int currentPatchLevel = _prefs.getInt('patchLevel') ?? 0;
      final bool reloadEntireData = currentPatchLevel < patchLevel;
      final http.Response response = await getData(
          lastUpdateDate: reloadEntireData ? startOfTime : getLastUpdateDate());

      if (response.statusCode == 200) {
        final dynamic jsonData = json.decode(response.body);
        final List<Page> receivedPages = parseData(jsonData, growable: true);
        final List<Page> updatedPages = <Page>[];

        setState(() {
          if (reloadEntireData) {
            pages = receivedPages;
          } else {
            for (Page updatedPage in receivedPages) {
              pages.removeWhere((Page p) => p._id == updatedPage._id);
              if (updatedPage.isDeleted != true) {
                pages.add(updatedPage);
                updatedPages.add(updatedPage);
              }
            }
          }
          getTagsFromPages();
          setLastUpdateDate(jsonData);
          if (forceUpdate || updatedPages.isNotEmpty) {
            showInSnackBar(context, getUpdateStatus(updatedPages.length),
                actionLabel: updatedPages.isEmpty ? null : 'הצג',
                actionHandler: updatedPages.isEmpty
                    ? null
                    : () => setState(() {
                          _searchResults = _updatedPages = updatedPages;
                          _searchTextController.text = newPagesKeyword;
                        }));
          }
        });

        // Deleted pages are not in updatedPages, but should be saved as well
        if (reloadEntireData || receivedPages.isNotEmpty) {
          final Map<String, List<Page>> updatedData = <String, List<Page>>{
            'pages': pages
          };
          _prefs.setString('data', json.encode(updatedData));
          _prefs.setInt('patchLevel', patchLevel);
        }
      } else {
        showError(
            'הורדת העדכון נכשלה.', 'Status Code is ${response.statusCode}');
      }
    } catch (e) {
      sendToLog('טעינת העדכון נכשלה "${e.toString()}"', _prefs);
      showError('טעינת העדכון נכשלה', e);
    }
  }

  TextField buildSearchField() {
    return TextField(
      controller: _searchTextController,
      maxLines: 1,
      autofocus: true,
      style: const TextStyle(
        fontSize: 20,
        fontWeight: FontWeight.bold,
      ),
      decoration: InputDecoration(
        hintText: 'חיפוש שם, עסק או טלפון',
        hintStyle: const TextStyle(
            fontWeight: FontWeight.normal, color: secondaryTextColor),
        contentPadding: const EdgeInsets.symmetric(vertical: 16),
        prefixIcon: const Icon(Icons.search),
        suffixIcon: _searchString.isEmpty
            ? null
            : IconButton(
                icon: const Icon(Icons.clear),
                onPressed: () {
                  _searchTextController.clear();
                }),
      ),
    );
  }

  Row buildTagTitle() {
    return Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          tagsList(<String>[_openedTag ?? ''], null, _prefs,
              filled: true, context: context),
          Text(' (${searchResultsLength()} דפים בקטגוריה)',
              style: const TextStyle(fontSize: 18)),
        ]);
  }

  Future<void> openAboutPage() async =>
      openPage(await getAboutPage(), null, _prefs, context);

  Widget? buildWhatsAppGroupsLink() {
    if (!_isUserVerified ||
        getMainWidgetText() != null ||
        _searchString.isNotEmpty ||
        _openedTag != null) {
      return null;
    }

    return Padding(
      // Keep the link above the on-screen keyboard
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
          child: Card(
            child: ListTile(
              leading: CircleAvatar(
                backgroundColor: softPublicColor,
                child: whatsAppImage,
              ),
              title: const Text('קבוצות ווטסאפ ירוחמיות',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
              subtitle: const Text('חיפוש והצטרפות לקבוצות',
                  style: TextStyle(fontSize: 14, color: secondaryTextColor)),
              trailing: const Icon(Icons.chevron_right),
              onTap: () =>
                  openUrlOrPage(whatsAppGroupsUrl, null, _prefs, context),
            ),
          ),
        ),
      ),
    );
  }

  Widget? buildSearchContent() {
    if (_searchString.isEmpty && _openedTag == null) {
      return Center(
        child: GestureDetector(
          onTap: openAboutPage,
          child: Image.asset('./assets/round_irus.png'),
        ),
      );
    } else if (searchResultsLength() == 0 &&
        (_tagsSearchResults?.isEmpty ?? true)) {
      return Align(
        alignment: Alignment.topRight,
        child: Text.rich(
            TextSpan(style: emptyListMessageStyle, children: <TextSpan>[
          const TextSpan(text: 'לא נמצאו תוצאות מתאימות לחיפוש '),
          TextSpan(
            text: _searchString,
            style: const TextStyle(color: primaryColor),
          ),
        ])),
      );
    } else {
      final bool isLimited = searchResultsLength() > searchResultsLimit &&
          _searchString != newPagesKeyword &&
          _openedTag == null;
      return ListView(
        children: <Widget>[
          if (isLimited)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(
                  'מוצגות $searchResultsLimit מתוך ${formatNumberWithCommas(searchResultsLength())} תוצאות',
                  style: const TextStyle(
                      fontSize: 16, color: secondaryTextColor)),
            ),
          if (_tagsSearchResults?.isNotEmpty ?? false)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: tagsList(_tagsSearchResults, null, _prefs,
                  filled: true, openTag: openTag, context: context),
            ),
          ..._searchResults
                  ?.take(isLimited ? searchResultsLimit : searchResultsLength())
                  .map<PageItem>(
                      (Page page) => PageItem(page: page, prefs: _prefs))
                  .toList(growable: false) ??
              <Widget>[]
        ],
      );
    }
  }

  Widget buildSearchView() {
    return LayoutBuilder(
        builder: (BuildContext context, BoxConstraints viewportConstraints) =>
            SingleChildScrollView(
                child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: viewportConstraints.maxHeight,
                    ),
                    child: IntrinsicHeight(
                        child: Container(
                            padding: const EdgeInsets.symmetric(
                                vertical: 15.0, horizontal: 10.0),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: <Widget>[
                                _openedTag != null
                                    ? buildTagTitle()
                                    : buildSearchField(),
                                const Padding(
                                    padding: EdgeInsets.only(bottom: 10.0)),
                                Expanded(
                                    child: SizedBox(
                                        height: 20.0,
                                        child: buildSearchContent()))
                              ],
                            ))))));
  }

  Widget buildValidationView() {
    final String phoneNumber = _phoneNumber ?? '';
    final bool isKnownNumber = getNumberPage(phoneNumber) != null;
    return Column(
        mainAxisAlignment: MainAxisAlignment.start,
        children: <Widget>[
          const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'האפליקציה מיועדת לתושבי ירוחם.\n\nבכדי לוודא התאמה, יש להכניס את מספר הטלפון שלך:',
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
              )),
          Container(
            padding: const EdgeInsets.symmetric(vertical: 8.0, horizontal: 16),
            child: TextField(
                controller: _phoneNumberController,
                keyboardType: TextInputType.phone,
                onEditingComplete: checkPhoneNumber,
                onSubmitted: (String value) => checkPhoneNumber(),
                decoration: InputDecoration(
                  errorText: !isKnownNumber && isCompleteNumber(phoneNumber)
                      ? 'מספר לא מוכר'
                      : null,
                  errorStyle: const TextStyle(fontSize: 16),
                  prefixIcon: const Icon(Icons.phone),
                  suffixIcon: _phoneNumber == null
                      ? null
                      : IconButton(
                          icon: const Icon(Icons.clear),
                          onPressed: () {
                            _phoneNumberController.clear();
                          }),
                )),
          ),
          Container(
            padding: const EdgeInsets.symmetric(vertical: 8.0, horizontal: 16),
            child: ElevatedButton(
              onPressed: isKnownNumber ? checkPhoneNumber : null,
              style: ElevatedButton.styleFrom(
                  backgroundColor: primaryColor,
                  shape: const RoundedRectangleBorder(
                      borderRadius: BorderRadius.all(Radius.circular(30.0))),
                  padding: const EdgeInsets.all(16)),
              child: const Text('כניסה',
                  style: TextStyle(fontSize: 24.0, color: Colors.white)),
            ),
          ),
        ]);
  }

  String? getMainWidgetText() {
    if (_fetchError != null) {
      return 'אויש, הטעינה נכשלה. :(';
    }

    if (_responseError != null) {
      return 'אויש, ההורדה נכשלה! ${_responseError!}';
    }

    if (pages.isEmpty) {
      if (_reloadingData) {
        return 'טוען דפים מחדש...';
      }

      if (_parsingPages) {
        return 'מכין דפים...';
      }

      return 'טוען דפים...';
    }

    return null;
  }

  Widget buildMainWidget() {
    final String? mainWidgetText = getMainWidgetText();
    return mainWidgetText != null
        ? Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(mainWidgetText, textAlign: TextAlign.center),
                ),
                if (_fetchError != null || _responseError != null)
                  FilledButton.icon(
                    onPressed: loadAllData,
                    icon: const Icon(Icons.refresh),
                    label: const Text('נסה שוב'),
                  ),
              ],
            ),
          )
        : _isUserVerified
            ? buildSearchView()
            : buildValidationView();
  }

  void copyToClipboard(String text) {
    Clipboard.setData(ClipboardData(text: text));
  }

  Future<void> onMenuSelected(String itemValue) async {
    switch (itemValue) {
      case 'about':
        openAboutPage();
        return;

      case 'copyUrl':
        if (_openedTag != null) {
          copyToClipboard('$siteUrl/tag/$_openedTag');
        } else if (_searchString.isNotEmpty) {
          copyToClipboard('$siteUrl/search/$_searchString');
        } else {
          copyToClipboard(siteUrl);
        }

        return;

      case 'openInBrowser':
        final String suffix = '#auth:$_phoneNumber';
        if (_openedTag != null) {
          openUrl('$siteUrl/tag/$_openedTag$suffix', null, _prefs);
        } else if (_searchString.isNotEmpty) {
          openUrl('$siteUrl/search/$_searchString$suffix', null, _prefs);
        } else {
          openUrl('$siteUrl$suffix', null, _prefs);
        }
        return;

      case 'checkForUpdates':
        checkForUpdates(forceUpdate: true);
        return;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: _scaffoldKey,
      appBar: AppBar(
        title: const Text(appTitle),
        actions: <Widget>[
          PopupMenuButton<String>(
              onSelected: onMenuSelected,
              itemBuilder: (BuildContext context) => <PopupMenuItem<String>>[
                    const PopupMenuItem<String>(
                      value: 'about',
                      child: Text('אודות'),
                    ),
                    const PopupMenuItem<String>(
                      value: 'copyUrl',
                      child: Text('העתק קישור'),
                    ),
                    const PopupMenuItem<String>(
                      value: 'openInBrowser',
                      child: Text('פתח בדפדפן'),
                    ),
                    const PopupMenuItem<String>(
                      value: 'checkForUpdates',
                      child: Text('בדוק אם יש עדכונים'),
                    ),
                  ]),
        ],
      ),
      body: buildMainWidget(),
      bottomNavigationBar: buildWhatsAppGroupsLink(),
      floatingActionButton: getFeedbackButton(),
    );
  }

  void showError(String title, Object error) {
    showInSnackBar(context, title,
        isWarning: true,
        actionLabel: 'פרטים',
        actionHandler: () =>
            openPage(getErrorPage(title, error), null, _prefs, context));
  }
}

class LifecycleEventHandler extends WidgetsBindingObserver {
  LifecycleEventHandler(this.resumeCallBack);

  final Function resumeCallBack;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      resumeCallBack();
    }
  }
}
