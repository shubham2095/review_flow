import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:review_flow/models/account_models.dart';
import 'package:review_flow/screens/billing_screen.dart';

import 'test_helpers.dart';

/// The shape of one entry in GET /billing/invoices (web repo, BillingController
/// ::invoiceArray): the plan, months bought and the dates are inside `meta`.
Map<String, dynamic> _invoice({
  Map<String, dynamic>? meta,
  String number = 'INV-2026-000123',
  String total = '₹5,310.00',
}) => {
  'id': 'i1',
  'number': number,
  'status': 'paid',
  'total': total,
  'issued_at': '2026-12-12T10:00:00+05:30',
  'paid_at': '2026-12-12T10:00:00+05:30',
  'meta': meta,
};

void main() {
  group('durationLabelForMonths (the server\'s wording)', () {
    test('months, then years when whole', () {
      expect(durationLabelForMonths(1), '1 month');
      expect(durationLabelForMonths(3), '3 months');
      expect(durationLabelForMonths(6), '6 months');
      expect(durationLabelForMonths(12), '1 year');
      expect(durationLabelForMonths(18), '18 months');
      expect(durationLabelForMonths(24), '2 years');
    });

    test('nothing for zero or less', () {
      expect(durationLabelForMonths(0), '');
      expect(durationLabelForMonths(-3), '');
    });
  });

  group('invoiceDuration', () {
    test('the months bought win', () {
      expect(invoiceDuration(months: 6), '6 months');
      expect(
        invoiceDuration(
          months: 6,
          start: DateTime(2026, 12, 12),
          end: DateTime(2027, 12, 12),
          label: 'monthly',
        ),
        '6 months',
      );
    });

    test('without months, the span between the dates', () {
      expect(
        invoiceDuration(
          start: DateTime(2026, 12, 12),
          end: DateTime(2027, 6, 12),
        ),
        '6 months',
      );
      expect(
        invoiceDuration(
          start: DateTime(2026, 12, 12),
          end: DateTime(2027, 12, 12),
        ),
        '1 year',
      );
      expect(
        invoiceDuration(
          start: DateTime(2026, 1, 31),
          end: DateTime(2026, 2, 28),
        ),
        '1 month',
      );
    });

    test(
      'an old receipt that only says "monthly" or "yearly" says nothing',
      () {
        expect(invoiceDuration(label: 'monthly'), '');
        expect(invoiceDuration(label: 'yearly'), '');
        expect(invoiceDuration(), '');
      },
    );

    test('a receipt that already says it in words is kept', () {
      expect(invoiceDuration(label: '6 months'), '6 months');
      expect(invoiceDuration(label: '1 year'), '1 year');
      expect(invoiceDuration(label: '2 Years'), '2 Years');
    });

    test('dates in the wrong order or equal give nothing', () {
      expect(
        invoiceDuration(start: DateTime(2027, 1, 1), end: DateTime(2026, 1, 1)),
        '',
      );
      expect(
        invoiceDuration(
          start: DateTime(2026, 1, 1),
          end: DateTime(2026, 1, 20),
        ),
        '',
      );
    });
  });

  group('BillingInvoice', () {
    test('a receipt for 6 months of a monthly-priced plan reads 6 months', () {
      final inv = BillingInvoice.fromJson(
        _invoice(
          meta: {
            'plan_name': 'Growth',
            'billing_period': '6 months',
            'billing_months': 6,
            'period_start': '2026-12-12',
            'period_end': '2027-06-12',
          },
        ),
      );
      expect(inv.planName, 'Growth');
      expect(inv.duration, '6 months');
      expect(inv.planLine, 'Growth plan, 6 months');
      expect(inv.periodStart, DateTime(2026, 12, 12));
      expect(inv.periodEnd, DateTime(2027, 6, 12));
    });

    test('billing_months sent as a string is read', () {
      final inv = BillingInvoice.fromJson(
        _invoice(meta: {'billing_months': '12', 'plan_name': 'Pro'}),
      );
      expect(inv.duration, '1 year');
    });

    test('an older receipt: dates only, with the wrong word "monthly"', () {
      final inv = BillingInvoice.fromJson(
        _invoice(
          meta: {
            'plan_name': 'Starter',
            'billing_period': 'monthly',
            'period_start': '2026-01-10',
            'period_end': '2026-07-10',
          },
        ),
      );
      expect(inv.duration, '6 months');
    });

    test('a receipt with nothing known shows only what it has', () {
      final bare = BillingInvoice.fromJson(_invoice(meta: null));
      expect(bare.planLine, '');
      expect(bare.duration, '');
      expect(bare.periodStart, isNull);

      final planOnly = BillingInvoice.fromJson(
        _invoice(meta: {'plan_name': 'Growth'}),
      );
      expect(planOnly.planLine, 'Growth plan');
    });

    test('the rest of the receipt is read as before', () {
      final inv = BillingInvoice.fromJson(_invoice(meta: const {}));
      expect(inv.number, 'INV-2026-000123');
      expect(inv.status, 'paid');
      expect(inv.total, '₹5,310.00');
      expect(inv.issuedAt, isNotNull);
    });
  });

  group('BillingInvoiceRow', () {
    Future<void> pump(
      WidgetTester tester,
      BillingInvoice invoice, {
      double textScale = 1,
      Size size = const Size(420, 800),
    }) async {
      ignoreFontErrors();
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(16),
              child: BillingInvoiceRow(invoice: invoice),
            ),
          ),
        ),
      );
    }

    testWidgets('shows the plan, the real duration and the dates', (
      tester,
    ) async {
      await pump(
        tester,
        BillingInvoice.fromJson(
          _invoice(
            meta: {
              'plan_name': 'Growth',
              'billing_months': 6,
              'period_start': '2026-12-12',
              'period_end': '2027-06-12',
            },
          ),
        ),
      );
      expect(find.text('INV-2026-000123'), findsOneWidget);
      expect(find.text('Growth plan, 6 months'), findsOneWidget);
      expect(find.text('12 Dec 2026 to 12 Jun 2027'), findsOneWidget);
      expect(find.text('₹5,310.00'), findsOneWidget);
      expect(find.textContaining('monthly'), findsNothing);
    });

    testWidgets('an old receipt with no details looks as it did', (
      tester,
    ) async {
      await pump(tester, BillingInvoice.fromJson(_invoice(meta: null)));
      expect(find.text('INV-2026-000123'), findsOneWidget);
      expect(find.textContaining('plan'), findsNothing);
      expect(find.textContaining(' to '), findsNothing);
    });

    testWidgets('fits a small phone at 1.5x text', (tester) async {
      await pump(
        tester,
        BillingInvoice.fromJson(
          _invoice(
            meta: {
              'plan_name': 'Growth Plus Business Premium',
              'billing_months': 18,
              'period_start': '2026-12-12',
              'period_end': '2028-06-12',
            },
          ),
        ),
        textScale: 1.5,
        size: const Size(360, 640),
      );
      expectNoRealErrors(tester);
    });
  });
}
