import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:google_fonts/google_fonts.dart';

import '../models/account_models.dart';
import '../models/receipt_models.dart';
import '../services/api_service.dart';
import '../services/receipt_pdf.dart';
import '../theme/brand.dart';
import 'receipt_view.dart';
import 'wa_ui.dart';

/// Turns the drawn receipt into a PDF and opens the share sheet. Tests give
/// their own.
Future<void> shareReceiptPicture(Uint8List png, String number) async =>
    shareReceiptPdf(await receiptPdfFromPng(png), number);

/// A billing receipt on screen, with a button that shares it as a PDF.
class ReceiptSheet extends StatefulWidget {
  const ReceiptSheet({
    super.key,
    required this.receipt,
    this.onShare = shareReceiptPicture,
  });

  final Receipt receipt;
  final Future<void> Function(Uint8List png, String number) onShare;

  @override
  State<ReceiptSheet> createState() => _ReceiptSheetState();
}

class _ReceiptSheetState extends State<ReceiptSheet> {
  final _boundary = GlobalKey();
  bool _busy = false;

  Future<void> _share() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final box =
          _boundary.currentContext?.findRenderObject()
              as RenderRepaintBoundary?;
      if (box == null) throw Exception('The receipt is not ready yet.');
      final png = await captureBoundaryPng(box);
      await widget.onShare(png, widget.receipt.number);
    } catch (e) {
      if (mounted) {
        showToast(
          context,
          'Could not make the PDF. ${friendlyException(e).message}',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.receipt;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Billing receipt',
              style: GoogleFonts.plusJakartaSans(
                fontWeight: FontWeight.w800,
                fontSize: 17,
                color: ink,
              ),
            ),
            const SizedBox(height: 10),
            Flexible(
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: track),
                ),
                clipBehavior: Clip.antiAlias,
                child: SingleChildScrollView(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.topCenter,
                    child: RepaintBoundary(
                      key: _boundary,
                      child: ReceiptView(receipt: r),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _busy ? null : _share,
              icon: _busy
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.picture_as_pdf_rounded, size: 18),
              label: Text(_busy ? 'Making the PDF...' : 'Share as PDF'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Opens the receipt of [invoice] in a sheet.
Future<void> showReceipt(
  BuildContext context,
  BillingInvoice invoice, {
  Future<void> Function(Uint8List png, String number)? onShare,
}) {
  final r = invoice.receipt;
  if (r == null) return Future.value();
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: surface,
    builder: (_) =>
        ReceiptSheet(receipt: r, onShare: onShare ?? shareReceiptPicture),
  );
}
