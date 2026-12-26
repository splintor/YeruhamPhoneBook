import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yeruhamphonebook/main.dart' as main;

Widget tagsList(
  List<String>? tags,
  main.Page? sourcePage,
  SharedPreferences prefs, {
  required bool filled,
  void Function(String tag, main.Page? sourcePage, SharedPreferences prefs,
          BuildContext context)?
      openTag,
  required BuildContext context,
}) {
  return Wrap(
    spacing: 6,
    runSpacing: 6,
    children: (tags ?? <String>[])
        .map((String tag) => tagChip(tag,
            filled: filled,
            onTap: openTag == null
                ? null
                : () => openTag(tag, sourcePage, prefs, context)))
        .toList(),
  );
}

Widget tagChip(
  String text, {
  GestureTapCallback? onTap,
  bool filled = false,
}) {
  final bool isPublic = text == 'ציבורי';
  final Color tagColor = isPublic ? main.publicColor : main.primaryColor;
  final Color softColor =
      isPublic ? main.softPublicColor : main.softPrimaryColor;
  return Material(
    color: filled ? tagColor : softColor,
    borderRadius: BorderRadius.circular(100),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: filled
            ? const EdgeInsets.symmetric(horizontal: 14, vertical: 8)
            : const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        child: Text(
          text,
          style: TextStyle(
            color: filled ? Colors.white : tagColor,
            fontSize: filled ? 16 : 13,
          ),
        ),
      ),
    ),
  );
}
