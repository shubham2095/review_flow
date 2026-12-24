import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

/// Shares [url] as a print-ready QR picture: black code on white with a quiet
/// margin, big enough for a counter card. Used by the review QR cards.
Future<void> shareQrImage(
  String url, {
  String text = 'Scan to leave us a Google review',
}) async {
  const size = 1024.0;
  const margin = 96.0;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawRect(
    const Rect.fromLTWH(0, 0, size, size),
    Paint()..color = Colors.white,
  );
  canvas.translate(margin, margin);
  QrPainter(
    data: url,
    version: QrVersions.auto,
    gapless: true,
    eyeStyle: const QrEyeStyle(
      eyeShape: QrEyeShape.square,
      color: Colors.black,
    ),
    dataModuleStyle: const QrDataModuleStyle(
      dataModuleShape: QrDataModuleShape.square,
      color: Colors.black,
    ),
  ).paint(canvas, const Size(size - 2 * margin, size - 2 * margin));
  final image = await recorder.endRecording().toImage(
    size.toInt(),
    size.toInt(),
  );
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  if (bytes == null) throw Exception('no image');
  final dir = await getTemporaryDirectory();
  final file = File('${dir.path}/eydia_review_qr.png');
  await file.writeAsBytes(bytes.buffer.asUint8List());
  await SharePlus.instance.share(
    ShareParams(
      files: [XFile(file.path, mimeType: 'image/png')],
      text: text,
    ),
  );
}

/// The three ready-made share links for a review request (same wording as the
/// web): WhatsApp, email and Facebook.
({Uri whatsapp, Uri email, Uri facebook}) reviewShareLinks(
  String reviewUrl,
  String businessName,
) {
  final name = businessName.trim().isEmpty ? 'us' : businessName.trim();
  final msg =
      "We'd love your feedback! Please leave $name a quick Google review: $reviewUrl";
  return (
    whatsapp: Uri.parse('https://wa.me/?text=${Uri.encodeComponent(msg)}'),
    email: Uri.parse(
      'mailto:?subject=${Uri.encodeComponent('Review $name on Google')}&body=${Uri.encodeComponent(msg)}',
    ),
    facebook: Uri.parse(
      'https://www.facebook.com/sharer/sharer.php?u=${Uri.encodeComponent(reviewUrl)}',
    ),
  );
}
