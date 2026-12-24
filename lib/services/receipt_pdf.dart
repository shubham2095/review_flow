import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

/// Draws what [boundary] shows as a PNG picture.
Future<Uint8List> captureBoundaryPng(
  RenderRepaintBoundary boundary, {
  double pixelRatio = 3,
}) async {
  final image = await boundary.toImage(pixelRatio: pixelRatio);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  if (data == null) throw Exception('The receipt could not be drawn.');
  return data.buffer.asUint8List();
}

/// One A4 page with the receipt picture at the top, as a PDF. The receipt is
/// drawn by the app (so rupee signs and every language show correctly) and
/// the PDF only carries the picture.
Future<Uint8List> receiptPdfFromPng(Uint8List png) async {
  final doc = pw.Document(title: 'Billing receipt', creator: 'Eydia');
  final image = pw.MemoryImage(png);
  doc.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(28),
      build: (_) => pw.Align(
        alignment: pw.Alignment.topCenter,
        child: pw.Image(image, fit: pw.BoxFit.contain),
      ),
    ),
  );
  return doc.save();
}

/// A file name that is safe on every phone: letters, digits, dash, underscore.
String receiptFileName(String number) {
  final safe = number.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
  return 'Receipt_${safe.isEmpty ? 'eydia' : safe}.pdf';
}

/// Opens the phone's share sheet with the receipt PDF, so it can be saved to
/// Files or Drive, printed, or sent.
Future<void> shareReceiptPdf(Uint8List pdf, String number) async {
  final dir = await getTemporaryDirectory();
  final file = File('${dir.path}/${receiptFileName(number)}');
  await file.writeAsBytes(pdf);
  await SharePlus.instance.share(
    ShareParams(
      files: [XFile(file.path, mimeType: 'application/pdf')],
      subject: 'Billing receipt $number',
    ),
  );
}
