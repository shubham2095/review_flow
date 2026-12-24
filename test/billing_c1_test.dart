import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:review_flow/models/account_models.dart';
import 'package:review_flow/models/receipt_models.dart';
import 'package:review_flow/screens/billing_screen.dart';
import 'package:review_flow/services/receipt_pdf.dart';
import 'package:review_flow/widgets/receipt_view.dart';

import 'test_helpers.dart';

Map<String, dynamic> _invoiceJson({
  String number = 'INV-2026-000123',
  Map<String, dynamic>? meta,
  List<Map<String, dynamic>>? lines,
  bool withText = true,
}) => {
  'id': 'i1',
  'number': number,
  'status': 'paid',
  if (withText) 'subtotal': '₹4,500.00',
  if (withText) 'tax': '₹810.00',
  if (withText) 'total': '₹5,310.00',
  'subtotal_minor': 450000,
  'tax_minor': 81000,
  'total_minor': 531000,
  'currency': 'INR',
  'line_items':
      lines ??
      [
        {'description': 'Growth plan (1 month)', 'amount_minor': 450000},
      ],
  'meta':
      meta ??
      {
        'plan_name': 'Growth',
        'billing_months': 6,
        'period_start': '2026-12-01T00:00:00+05:30',
        'period_end': '2027-06-01T00:00:00+05:30',
        'gst_rate': 18,
        'seller': {
          'company_name': 'Eydia.ai',
          'address': 'Nehru Place, New Delhi',
          'gstin': '07ABCDE1234F1Z5',
          'email': 'billing@eydia.in',
          'phone': '+91 93119 15615',
        },
        'customer': {
          'name': 'Shine Salon',
          'address': 'Noida',
          'gstin': '09AAAAA0000A1Z5',
          'email': 'asha@example.com',
        },
      },
  'issued_at': '2026-12-12T10:00:00+05:30',
};

Map<String, dynamic> _creditsJson({int ledgerCount = 8}) => {
  'balance': 80,
  'allowance': 100,
  'reset_at': '2027-01-01T00:00:00Z',
  'costs': {'ai_chat': 1, 'ai_media_generate': 5, 'something_new': 2},
  'ledger': [
    for (var i = 0; i < ledgerCount; i++)
      {
        'id': 'l$i',
        'delta': i == 0 ? 100 : -1,
        'balance_after': 100 - i,
        'action': i == 0 ? 'monthly_reset' : 'ai_review_reply',
        'description': i == 0 ? '' : 'Reply to Asha',
        'at': '2026-12-0${(i % 9) + 1}T10:00:00Z',
      },
  ],
};

BillingActions _actions({
  List<Map<String, dynamic>>? invoices,
  Map<String, dynamic>? credits,
}) => BillingActions(
  subscription: () async => null,
  credits: () async => CreditsInfo.fromJson(credits ?? _creditsJson()),
  invoices: () async =>
      (invoices ?? [_invoiceJson()]).map(BillingInvoice.fromJson).toList(),
);

Future<void> _open(
  WidgetTester tester,
  BillingActions actions, {
  Future<void> Function(Uint8List, String)? onShare,
}) async {
  ignoreFontErrors();
  tester.view.physicalSize = const Size(700, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      home: BillingScreen(actions: actions, onShareReceipt: onShare),
    ),
  );
  await tester.pump(const Duration(milliseconds: 600));
  await tester.pump(const Duration(milliseconds: 600));
}

// A real 1x1 PNG.
final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
);

void main() {
  group('money', () {
    test('rupees with Indian grouping', () {
      expect(formatMoney(100), '₹1.00');
      expect(formatMoney(99950), '₹999.50');
      expect(formatMoney(531000), '₹5,310.00');
      expect(formatMoney(12345600), '₹1,23,456.00');
      expect(formatMoney(1234567800), '₹1,23,45,678.00');
      expect(formatMoney(0), '₹0.00');
    });

    test('other currencies group in threes', () {
      expect(formatMoney(123456, 'USD'), r'$1,234.56');
      expect(formatMoney(5, 'EUR'), 'EUR 0.05');
    });

    test('a refund is negative', () {
      expect(formatMoney(-531000), '-₹5,310.00');
    });
  });

  group('receipt data', () {
    test('line text takes the real duration', () {
      expect(
        fixLineDescription('Growth plan (1 month)', '6 months'),
        'Growth plan (6 months)',
      );
      expect(
        fixLineDescription('Growth plan (monthly)', '1 year'),
        'Growth plan (1 year)',
      );
      expect(
        fixLineDescription('Growth plan', '3 months'),
        'Growth plan (3 months)',
      );
      expect(fixLineDescription('Growth plan', ''), 'Growth plan');
    });

    test('reads seller, customer, lines and totals', () {
      final inv = BillingInvoice.fromJson(_invoiceJson());
      final r = inv.receipt!;
      expect(r.seller.name, 'Eydia.ai');
      expect(r.seller.gstin, '07ABCDE1234F1Z5');
      expect(r.customer.name, 'Shine Salon');
      expect(r.duration, '6 months');
      expect(r.lines.single.description, 'Growth plan (6 months)');
      expect(r.subtotal, '₹4,500.00');
      expect(r.tax, '₹810.00');
      expect(r.total, '₹5,310.00');
      expect(r.gstRate, '18');
      expect(r.paid, isTrue);
    });

    test('amounts are worked out from paise when the text is missing', () {
      final r = BillingInvoice.fromJson(_invoiceJson(withText: false)).receipt!;
      expect(r.subtotal, '₹4,500.00');
      expect(r.tax, '₹810.00');
      expect(r.total, '₹5,310.00');
    });

    test('an old receipt with no details still reads', () {
      final r = BillingInvoice.fromJson({
        'number': 'INV-1',
        'status': 'paid',
        'total': '₹100.00',
        'meta': null,
      }).receipt!;
      expect(r.seller.name, '');
      expect(r.lines, isEmpty);
      expect(r.gstRate, '');
    });
  });

  group('credits data', () {
    test('action names become words', () {
      expect(creditActionLabel('ai_review_reply'), 'AI review reply');
      expect(creditActionLabel('ai_media_generate'), 'AI image');
      expect(creditActionLabel('monthly_reset'), 'Plan credits');
      expect(creditActionLabel('something_new'), 'Something new');
      expect(creditActionLabel(''), '');
    });

    test('a ledger line says what happened', () {
      CreditEntry e(String action, String desc) => CreditEntry.fromJson({
        'delta': -1,
        'balance_after': 9,
        'action': action,
        'description': desc,
      });
      expect(
        e('ai_review_reply', 'Reply to Asha').title,
        'AI review reply · Reply to Asha',
      );
      expect(e('ai_chat', '').title, 'AI assistant reply');
      expect(e('ai_chat', 'ai_chat').title, 'AI assistant reply');
      expect(e('', 'Old line').title, 'Old line');
    });

    test('costs are read', () {
      final c = CreditsInfo.fromJson(_creditsJson());
      expect(c.costs['ai_media_generate'], 5);
      expect(c.costs.length, 3);
      expect(
        CreditsInfo.fromJson({'balance': 1, 'allowance': 2}).costs,
        isEmpty,
      );
    });
  });

  group('PDF', () {
    test('makes a PDF from a picture', () async {
      final pdf = await receiptPdfFromPng(Uint8List.fromList(_png));
      expect(String.fromCharCodes(pdf.take(5)), '%PDF-');
      expect(pdf.length, greaterThan(500));
    });

    test('file names are safe', () {
      expect(receiptFileName('INV-2026-000123'), 'Receipt_INV-2026-000123.pdf');
      expect(receiptFileName('A/B C:1'), 'Receipt_A_B_C_1.pdf');
      expect(receiptFileName(''), 'Receipt_eydia.pdf');
    });
  });

  group('receipt view', () {
    testWidgets('shows everything on the receipt', (tester) async {
      ignoreFontErrors();
      tester.view.physicalSize = const Size(700, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final r = BillingInvoice.fromJson(_invoiceJson()).receipt!;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(child: ReceiptView(receipt: r)),
          ),
        ),
      );
      expect(find.text('BILLING RECEIPT'), findsOneWidget);
      expect(find.text('# INV-2026-000123'), findsOneWidget);
      expect(find.text('Eydia.ai'), findsOneWidget);
      expect(find.text('Shine Salon'), findsOneWidget);
      expect(find.text('Growth (6 months)'), findsOneWidget);
      expect(find.text('Growth plan (6 months)'), findsOneWidget);
      expect(find.text('GST (18%)'), findsOneWidget);
      expect(find.text('₹5,310.00'), findsOneWidget);
      expect(find.text('PAID'), findsOneWidget);
      expect(find.textContaining('GSTIN: 07ABCDE1234F1Z5'), findsOneWidget);
      expectNoRealErrors(tester);
    });
  });

  group('billing screen', () {
    testWidgets('a receipt opens from the payment list', (tester) async {
      await _open(tester, _actions());
      await tester.scrollUntilVisible(
        find.text('INV-2026-000123'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('INV-2026-000123'));
      await tester.pumpAndSettle();
      expect(find.text('Billing receipt'), findsOneWidget);
      expect(find.text('BILLING RECEIPT'), findsOneWidget);
      expect(find.text('Share as PDF'), findsOneWidget);
      expectNoRealErrors(tester);
    });

    testWidgets('Share as PDF draws the receipt and hands it over', (
      tester,
    ) async {
      Uint8List? got;
      String? gotNumber;
      await _open(
        tester,
        _actions(),
        onShare: (png, number) async {
          got = png;
          gotNumber = number;
        },
      );
      await tester.scrollUntilVisible(
        find.text('INV-2026-000123'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('INV-2026-000123'));
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        await tester.tap(find.text('Share as PDF'));
        await Future<void>.delayed(const Duration(milliseconds: 800));
      });
      await tester.pump(const Duration(milliseconds: 300));
      expect(gotNumber, 'INV-2026-000123');
      expect(got, isNotNull);
      // A PNG starts with these four bytes.
      expect(got!.take(4).toList(), [0x89, 0x50, 0x4E, 0x47]);
    });

    testWidgets('the cost of each AI action can be opened', (tester) async {
      await _open(tester, _actions());
      await tester.scrollUntilVisible(
        find.text('Credits each AI action costs'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('AI image'), findsNothing);
      await tester.tap(find.text('Credits each AI action costs'));
      await tester.pump();
      expect(find.text('AI assistant reply'), findsOneWidget);
      expect(find.text('1 credit'), findsOneWidget);
      expect(find.text('AI image'), findsOneWidget);
      expect(find.text('5 credits'), findsOneWidget);
      expect(find.text('Something new'), findsOneWidget);
    });

    testWidgets('recent activity says what each credit was for', (
      tester,
    ) async {
      await _open(tester, _actions());
      expect(find.text('AI review reply · Reply to Asha'), findsWidgets);
    });

    testWidgets('all credit activity opens when there is more', (tester) async {
      await _open(tester, _actions());
      await tester.scrollUntilVisible(
        find.text('See all 8 activities'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('See all 8 activities'));
      await tester.pumpAndSettle();
      expect(find.text('Credit activity'), findsOneWidget);
      expect(find.textContaining('Balance 93'), findsOneWidget);
    });

    testWidgets('no see-all link when everything is already shown', (
      tester,
    ) async {
      await _open(tester, _actions(credits: _creditsJson(ledgerCount: 3)));
      expect(find.textContaining('See all'), findsNothing);
    });

    testWidgets('a small phone with big text does not overflow', (
      tester,
    ) async {
      ignoreFontErrors();
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(320, 640),
              textScaler: TextScaler.linear(1.5),
            ),
            child: BillingScreen(actions: _actions()),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump(const Duration(milliseconds: 600));
      await tester.scrollUntilVisible(
        find.text('INV-2026-000123'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expectNoRealErrors(tester); // the screen itself
      await tester.tap(find.text('INV-2026-000123'));
      await tester.pumpAndSettle();
      expectNoRealErrors(tester);
    });
  });
}
