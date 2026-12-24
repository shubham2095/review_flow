import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../models/receipt_models.dart';
import '../theme/brand.dart';
import 'date_format.dart';

/// The width a receipt is laid out at (about an A4 page). Smaller screens show
/// it scaled down; the PDF is drawn at this width.
const double kReceiptWidth = 595;

/// A billing receipt: seller, who it is billed to, the plan, the lines and
/// the GST. White on white, so it prints well.
class ReceiptView extends StatelessWidget {
  const ReceiptView({super.key, required this.receipt});

  final Receipt receipt;

  TextStyle _t(double size, {FontWeight? w, Color? color}) =>
      GoogleFonts.plusJakartaSans(
        fontSize: size,
        fontWeight: w,
        color: color ?? ink,
        height: 1.35,
      );

  Widget _partyLines(ReceiptParty p, {bool right = false}) {
    final align = right ? CrossAxisAlignment.end : CrossAxisAlignment.start;
    final ta = right ? TextAlign.right : TextAlign.left;
    final lines = <String>[
      if (p.address.isNotEmpty) p.address,
      if (p.gstin.isNotEmpty || p.taxDetails.isNotEmpty)
        [
          if (p.gstin.isNotEmpty) 'GSTIN: ${p.gstin}',
          if (p.taxDetails.isNotEmpty) p.taxDetails,
        ].join(' · '),
      [p.email, p.phone].where((e) => e.isNotEmpty).join(' · '),
    ].where((e) => e.isNotEmpty).toList();
    return Column(
      crossAxisAlignment: align,
      children: [
        for (final l in lines)
          Text(
            l,
            textAlign: ta,
            style: _t(11.5, color: muted),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final r = receipt;
    final sub = [
      if (r.planName.isNotEmpty) r.planName,
      if (r.duration.isNotEmpty) '(${r.duration})',
    ].join(' ');
    return Container(
      width: kReceiptWidth,
      color: Colors.white,
      padding: const EdgeInsets.all(28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      r.seller.name.isEmpty ? 'Eydia.ai' : r.seller.name,
                      style: _t(18, w: FontWeight.w800, color: brand),
                    ),
                    _partyLines(r.seller),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    'BILLING RECEIPT',
                    style: _t(20, w: FontWeight.w800, color: brand),
                  ),
                  Text('# ${r.number}', style: _t(11.5, color: muted)),
                  Text(
                    'Date: ${r.issuedAt == null ? '-' : fmtDate(r.issuedAt!)}',
                    style: _t(11.5, color: muted),
                  ),
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: (r.paid ? good : bad).withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Text(
                      r.status.toUpperCase(),
                      style: _t(
                        10.5,
                        w: FontWeight.w800,
                        color: r.paid ? good : bad,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const Divider(color: brand, thickness: 2, height: 28),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('BILLED TO', style: _t(10.5, color: muted)),
                    const SizedBox(height: 4),
                    Text(r.customer.name, style: _t(13, w: FontWeight.w700)),
                    _partyLines(r.customer),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text('SUBSCRIPTION', style: _t(10.5, color: muted)),
                    const SizedBox(height: 4),
                    if (sub.isNotEmpty)
                      Text(
                        sub,
                        textAlign: TextAlign.right,
                        style: _t(13, w: FontWeight.w700),
                      ),
                    if (r.periodStart != null && r.periodEnd != null)
                      Text(
                        '${fmtDate(r.periodStart!)} to ${fmtDate(r.periodEnd!)}',
                        style: _t(11.5, color: muted),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Container(
            color: const Color(0xFFF4F6FB),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'DESCRIPTION',
                    style: _t(10.5, w: FontWeight.w700, color: muted),
                  ),
                ),
                Text(
                  'AMOUNT',
                  style: _t(10.5, w: FontWeight.w700, color: muted),
                ),
              ],
            ),
          ),
          for (final l in r.lines)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
              decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: Color(0xFFEEEEEE))),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: Text(l.description, style: _t(12.5))),
                  const SizedBox(width: 12),
                  Text(formatMoney(l.amountMinor, r.currency), style: _t(12.5)),
                ],
              ),
            ),
          const SizedBox(height: 10),
          _totalRow('Subtotal', r.subtotal),
          _totalRow(r.gstRate.isEmpty ? 'GST' : 'GST (${r.gstRate}%)', r.tax),
          Container(
            margin: const EdgeInsets.only(top: 4),
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
            decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: brand, width: 2)),
            ),
            child: Row(
              children: [
                const Spacer(),
                Text('Total', style: _t(15, w: FontWeight.w800)),
                const SizedBox(width: 24),
                SizedBox(
                  width: 120,
                  child: Text(
                    r.total,
                    textAlign: TextAlign.right,
                    style: _t(15, w: FontWeight.w800),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          Text(
            'Thank you for your business. This is a computer-generated billing receipt.',
            textAlign: TextAlign.center,
            style: _t(10.5, color: muted),
          ),
        ],
      ),
    );
  }

  Widget _totalRow(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    child: Row(
      children: [
        const Spacer(),
        Text(label, style: _t(12.5)),
        const SizedBox(width: 24),
        SizedBox(
          width: 120,
          child: Text(
            value.isEmpty ? '-' : value,
            textAlign: TextAlign.right,
            style: _t(12.5),
          ),
        ),
      ],
    ),
  );
}
