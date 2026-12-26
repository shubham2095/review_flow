import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// Where a share button sits on screen. An iPad needs this to place the share
/// sheet; phones ignore it. Call it with the button's own context.
Rect? shareOriginOf(BuildContext buttonContext) {
  final box = buttonContext.findRenderObject();
  if (box is! RenderBox || !box.hasSize) return null;
  return box.localToGlobal(Offset.zero) & box.size;
}

/// The shape of [shareTextFile], so a screen can take a stand-in in tests.
typedef ShareTextFile =
    Future<void> Function({
      required String fileName,
      required String content,
      String mimeType,
      String? subject,
      Rect? origin,
    });

/// A CSV with a byte order mark in front, so Excel opens it as UTF-8 (without
/// it Hindi and other non-English names turn into question marks).
String withCsvBom(String content) =>
    content.startsWith('\uFEFF') ? content : '\uFEFF$content';

/// Writes [content] to a file in the phone's temporary folder and opens the
/// share sheet with it (Drive, WhatsApp, e-mail, Save to Files).
Future<void> shareTextFile({
  required String fileName,
  required String content,
  String mimeType = 'text/csv',
  String? subject,
  Rect? origin,
}) async {
  final dir = await getTemporaryDirectory();
  final file = File('${dir.path}/$fileName');
  await file.writeAsString(
    mimeType == 'text/csv' ? withCsvBom(content) : content,
  );
  await SharePlus.instance.share(
    ShareParams(
      files: [XFile(file.path, mimeType: mimeType)],
      subject: subject,
      sharePositionOrigin: origin,
    ),
  );
}
