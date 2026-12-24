import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:review_flow/models/whatsapp_models.dart';
import 'package:review_flow/screens/whatsapp_analytics_screen.dart';
import 'package:review_flow/screens/whatsapp_screen.dart';
import 'package:review_flow/screens/whatsapp_template_create_screen.dart';
import 'package:review_flow/screens/whatsapp_templates_screen.dart';
import 'package:review_flow/services/template_buttons.dart';
import 'package:review_flow/widgets/wa_account_health_card.dart';

import 'test_helpers.dart';

const _healthJson = {
  'connected': true,
  'health': {
    'waba': {
      'id': '1',
      'name': 'Shop',
      'currency': 'INR',
      'account_review_status': 'APPROVED',
    },
    'phone': {
      'display_phone_number': '+91 98765 43210',
      'verified_name': 'Shop',
      'quality_rating': 'GREEN',
      'messaging_limit_tier': 'TIER_1K',
    },
    'daily_messaging_limit': 1000,
    'daily_messaging_limit_label': '1,000 / day',
    'balance': {'amount': null, 'currency': null},
  },
};

Future<void> _view(
  WidgetTester tester, {
  Size size = const Size(420, 1000),
}) async {
  ignoreFontErrors();
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Widget _scaled(Widget child, double scale) => MaterialApp(
  builder: (context, c) => MediaQuery(
    data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
    child: c!,
  ),
  home: Scaffold(body: SingleChildScrollView(child: child)),
);

WaTemplate _template(String name, {String category = 'MARKETING'}) =>
    WaTemplate(
      id: name,
      name: name,
      language: 'en',
      category: category,
      status: 'APPROVED',
      body: 'Hello',
      needsInput: false,
    );

void main() {
  group('account health data', () {
    test('reads the limit, quality, standing and a post-paid balance', () {
      final h = WaAccountHealth.fromJson(_healthJson);
      expect(h.hasHealth, isTrue);
      expect(h.limitText, '1,000 / day');
      expect(h.quality, 'GREEN');
      expect(waQualityLabel(h.quality), 'High');
      expect(h.statusText, 'Approved');
      expect(h.balanceText, 'Post-paid');
      expect(h.displayNumber, '+91 98765 43210');
      expect(h.billingCurrency, 'INR');
    });

    test('unlimited, and a prepaid balance with its currency', () {
      final h = WaAccountHealth.fromJson({
        'connected': true,
        'health': {
          'waba': {'account_review_status': 'PENDING_REVIEW'},
          'phone': {'quality_rating': 'YELLOW'},
          'daily_messaging_limit': -1,
          'daily_messaging_limit_label': 'Unlimited',
          'balance': {'amount': '120.50', 'currency': 'USD'},
        },
      });
      expect(h.limitText, 'Unlimited');
      expect(h.balanceText, '120.50 USD');
      expect(h.statusText, 'Pending review');
      expect(waQualityLabel(h.quality), 'Medium');
    });

    test('when Meta does not report a tier, it says "As set by Meta"', () {
      final h = WaAccountHealth.fromJson({
        'connected': true,
        'health': {
          'waba': <String, dynamic>{},
          'phone': <String, dynamic>{},
          'daily_messaging_limit': null,
          'daily_messaging_limit_label': '',
        },
      });
      expect(h.limitText, 'As set by Meta');
      expect(h.statusText, '—');
      expect(waQualityLabel(h.quality), '—');
    });

    test('no health at all is not an error', () {
      final h = WaAccountHealth.fromJson({
        'connected': true,
        'health': null,
        'error': 'Could not reach Meta right now.',
      });
      expect(h.hasHealth, isFalse);
      expect(h.error, 'Could not reach Meta right now.');
      final none = WaAccountHealth.fromJson({
        'connected': false,
        'health': null,
      });
      expect(none.connected, isFalse);
    });

    test('quality words', () {
      expect(waQualityLabel('red'), 'Low');
      expect(waQualityLabel('UNKNOWN'), 'Not rated yet');
    });
  });

  group('the account health card', () {
    testWidgets('shows the four figures', (tester) async {
      await _view(tester);
      await tester.pumpWidget(
        _scaled(
          WaAccountHealthCard(
            load: () async => WaAccountHealth.fromJson(_healthJson),
          ),
          1,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('WhatsApp account, live from Meta'), findsOneWidget);
      expect(find.text('1,000 / day'), findsOneWidget);
      expect(find.text('High'), findsOneWidget);
      expect(find.text('Approved'), findsOneWidget);
      expect(find.text('Post-paid'), findsOneWidget);
      expect(find.textContaining('billed in INR'), findsOneWidget);
    });

    testWidgets('Refresh asks again', (tester) async {
      await _view(tester);
      var calls = 0;
      await tester.pumpWidget(
        _scaled(
          WaAccountHealthCard(
            load: () async {
              calls++;
              return WaAccountHealth.fromJson(_healthJson);
            },
          ),
          1,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(calls, 1);
      await tester.tap(find.byTooltip('Refresh account status'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(calls, 2);
    });

    testWidgets('a failed call is explained and can be retried', (
      tester,
    ) async {
      await _view(tester);
      var fail = true;
      await tester.pumpWidget(
        _scaled(
          WaAccountHealthCard(
            load: () async {
              if (fail) throw StateError('offline');
              return WaAccountHealth.fromJson(_healthJson);
            },
          ),
          1,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('High'), findsNothing);
      fail = false;
      await tester.tap(find.byTooltip('Refresh account status'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('High'), findsOneWidget);
    });

    testWidgets('Meta out of reach shows its message instead of figures', (
      tester,
    ) async {
      await _view(tester);
      await tester.pumpWidget(
        _scaled(
          WaAccountHealthCard(
            load: () async => WaAccountHealth.fromJson({
              'connected': true,
              'health': null,
              'error': 'Could not reach Meta right now.',
            }),
          ),
          1,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Could not reach Meta right now.'), findsOneWidget);
      expect(find.text('Quality rating'), findsNothing);
    });

    testWidgets('fits a small phone at 1.5x text', (tester) async {
      await _view(tester, size: const Size(320, 1000));
      await tester.pumpWidget(
        _scaled(
          WaAccountHealthCard(
            load: () async => WaAccountHealth.fromJson(_healthJson),
          ),
          1.5,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expectNoRealErrors(tester);
    });
  });

  group('the WhatsApp home', () {
    WaOverview overview({required bool numbers}) => WaOverview(
      numbers: numbers
          ? [
              WaNumber(
                id: 'n1',
                phoneNumberId: 'p1',
                displayNumber: '+91 98765 43210',
                verifiedName: 'Shop',
                quality: 'GREEN',
                status: 'CONNECTED',
                isDefault: true,
                isRegistered: true,
              ),
            ]
          : [],
      conversations: const WaConversationCounts(total: 3, open: 2, unread: 1),
      inboundToday: 4,
      outboundToday: 5,
    );

    testWidgets('a connected number shows the account card', (tester) async {
      await _view(tester, size: const Size(420, 1800));
      await tester.pumpWidget(
        MaterialApp(
          home: WhatsAppScreen(
            loadOverview: () async => overview(numbers: true),
            loadRecent: () async => [],
            loadHealth: () async => WaAccountHealth.fromJson(_healthJson),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('WhatsApp account, live from Meta'), findsOneWidget);
      expect(find.text('1,000 / day'), findsOneWidget);
    });

    testWidgets('no number yet, no account card', (tester) async {
      await _view(tester, size: const Size(420, 1800));
      var asked = false;
      await tester.pumpWidget(
        MaterialApp(
          home: WhatsAppScreen(
            loadOverview: () async => overview(numbers: false),
            loadRecent: () async => [],
            loadHealth: () async {
              asked = true;
              return WaAccountHealth.fromJson(_healthJson);
            },
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('WhatsApp account, live from Meta'), findsNothing);
      expect(asked, isFalse);
    });
  });

  group('template buttons', () {
    List<WaTemplateButton> many(String type, int n) => [
      for (var i = 0; i < n; i++) WaTemplateButton(type: type, text: 'b$i'),
    ];

    test('a new template can have any kind of button', () {
      expect(buttonTypesAllowed([]), [
        'QUICK_REPLY',
        'URL',
        'PHONE_NUMBER',
        'COPY_CODE',
      ]);
    });

    test('one call button, one copy button, two links at most', () {
      final taken = [
        ...many('URL', 2),
        ...many('PHONE_NUMBER', 1),
        ...many('COPY_CODE', 1),
      ];
      expect(buttonTypesAllowed(taken), ['QUICK_REPLY']);
      expect(buttonTypesAllowed(many('URL', 1)), contains('URL'));
    });

    test('ten buttons is the limit', () {
      expect(buttonTypesAllowed(many('QUICK_REPLY', 9)), [
        'QUICK_REPLY',
        'URL',
        'PHONE_NUMBER',
        'COPY_CODE',
      ]);
      expect(buttonTypesAllowed(many('QUICK_REPLY', 10)), isEmpty);
    });

    test('the server gets each type with its own field', () {
      final json = templateButtonsJson(const [
        WaTemplateButton(type: 'QUICK_REPLY', text: 'Yes'),
        WaTemplateButton(type: 'URL', text: 'Shop', url: 'https://x.in'),
        WaTemplateButton(
          type: 'PHONE_NUMBER',
          text: 'Call',
          phone: '+91 98765 43210',
        ),
        WaTemplateButton(type: 'COPY_CODE', text: 'Copy', example: 'SAVE20'),
      ]);
      expect(json[0], {'type': 'QUICK_REPLY', 'text': 'Yes'});
      expect(json[1], {'type': 'URL', 'text': 'Shop', 'url': 'https://x.in'});
      expect(json[2]['phone_number'], '+91 98765 43210');
      expect(json[3], {
        'type': 'COPY_CODE',
        'text': 'Copy',
        'example': 'SAVE20',
      });
    });

    test('a copy button read back from Meta keeps its code', () {
      final b = WaTemplateButton.fromJson({
        'type': 'copy_code',
        'text': 'Copy',
        'example': ['SAVE20'],
      });
      expect(b.type, 'COPY_CODE');
      expect(b.example, 'SAVE20');
      expect(
        WaTemplateButton.fromJson({'type': 'URL', 'text': 'x'}).example,
        '',
      );
    });

    Future<void> toButtonsStep(WidgetTester tester) async {
      await _view(tester, size: const Size(420, 1400));
      await tester.pumpWidget(
        const MaterialApp(home: WhatsAppTemplateCreateScreen()),
      );
      await tester.enterText(find.byType(TextField).first, 'offer_code');
      await tester.tap(find.text('Next'));
      await tester.pump();
      await tester.enterText(
        find.byType(TextField).at(0),
        'Your offer is here',
      );
      await tester.pump();
      await tester.tap(find.text('Next'));
      await tester.pump();
    }

    Future<void> addCopyButton(WidgetTester tester) async {
      await tester.tap(find.text('Add a button'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Quick reply'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Copy an offer code').last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }

    testWidgets('a copy-code button can be added, with its code', (
      tester,
    ) async {
      await toButtonsStep(tester);
      await addCopyButton(tester);
      final fields = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      );
      await tester.enterText(fields.at(0), 'Copy code');
      // A code is needed.
      await tester.tap(find.text('Add'));
      await tester.pump();
      expect(find.textContaining('sample offer code'), findsOneWidget);
      await tester.enterText(fields.at(1), 'SAVE20');
      await tester.tap(find.text('Add'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Copy code'), findsWidgets);
      expect(find.text('Copy code SAVE20'), findsOneWidget);
    });

    testWidgets('a second copy-code button is not offered', (tester) async {
      await toButtonsStep(tester);
      await addCopyButton(tester);
      final fields = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      );
      await tester.enterText(fields.at(0), 'Copy code');
      await tester.enterText(fields.at(1), 'SAVE20');
      await tester.tap(find.text('Add'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      await tester.tap(find.text('Add a button'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Quick reply'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Copy an offer code'), findsNothing);
      expect(find.text('Open a link'), findsWidgets);
    });
  });

  group('templates by type', () {
    testWidgets('choosing a type asks the server for that type', (
      tester,
    ) async {
      await _view(tester, size: const Size(900, 1000));
      final asked = <String?>[];
      await tester.pumpWidget(
        MaterialApp(
          home: WhatsAppTemplatesScreen(
            fetchTemplates:
                ({required search, status, category, required page}) async {
                  asked.add(category);
                  return WaTemplatePage(
                    items: [_template(category ?? 'any')],
                    page: 1,
                    lastPage: 1,
                  );
                },
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(asked, [null]);
      await tester.tap(find.text('Utility'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(asked.last, 'UTILITY');
      await tester.tap(find.text('Any type'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(asked.last, isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('a type with nothing in it says to try another filter', (
      tester,
    ) async {
      await _view(tester, size: const Size(900, 1000));
      await tester.pumpWidget(
        MaterialApp(
          home: WhatsAppTemplatesScreen(
            fetchTemplates:
                ({required search, status, category, required page}) async =>
                    const WaTemplatePage(items: [], page: 1, lastPage: 1),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.tap(find.text('Authentication'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.textContaining('different search or filter'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
    });
  });

  group('analytics ranges', () {
    WaMessageStats stats(int days) => WaMessageStats.fromJson({
      'totals': {
        'total_sent': 10,
        'total_delivered': 8,
        'total_read': 5,
        'total_failed': 1,
        'total_inbound': 3,
        'delivery_rate': 80,
        'read_rate': 50,
      },
      'daily': <dynamic>[],
    }, days);

    testWidgets('all five ranges the web has are offered', (tester) async {
      await _view(tester, size: const Size(420, 2200));
      final asked = <int>[];
      await tester.pumpWidget(
        MaterialApp(
          home: WhatsAppAnalyticsScreen(
            loadDashboard: () async => const WaDashboard(
              contacts: 1,
              conversations: 1,
              openConversations: 1,
              messagesToday: 1,
              messagesWeek: 1,
              messagesMonth: 1,
              templatesApproved: 1,
              activeCampaigns: 0,
              totalCampaigns: 0,
            ),
            loadStats: (d) async {
              asked.add(d);
              return stats(d);
            },
            loadCampaigns: () async => [],
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      for (final d in analyticsRanges) {
        expect(find.text('$d days'), findsOneWidget);
      }
      expect(analyticsRanges, [7, 14, 30, 60, 90]);
      await tester.tap(find.text('14 days'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      await tester.tap(find.text('60 days'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(asked, [30, 14, 60]);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
    });
  });
}
