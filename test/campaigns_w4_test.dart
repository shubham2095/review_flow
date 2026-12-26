import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:review_flow/models/whatsapp_models.dart';
import 'package:review_flow/screens/whatsapp_bulk_create_screen.dart';
import 'package:review_flow/screens/whatsapp_bulk_detail_screen.dart';
import 'package:review_flow/screens/whatsapp_campaign_create_screen.dart';
import 'package:review_flow/screens/whatsapp_campaign_detail_screen.dart';
import 'package:review_flow/screens/whatsapp_campaigns_screen.dart';
import 'package:review_flow/services/bulk_numbers_import.dart';
import 'package:review_flow/services/campaign_reports.dart';
import 'package:review_flow/services/csv_file.dart';
import 'package:review_flow/widgets/campaign_tag_picker.dart';

import 'test_helpers.dart';

WaCampaign _campaign({
  String id = 'c1',
  String name = 'Diwali offer',
  String status = 'completed',
  String template = 'diwali_sale',
  int total = 200,
  int sent = 190,
  int delivered = 150,
  int read = 90,
  int failed = 10,
  int replied = 12,
}) => WaCampaign(
  id: id,
  name: name,
  status: status,
  templateName: template,
  numberLabel: '+91 98765 43210',
  total: total,
  sent: sent,
  delivered: delivered,
  read: read,
  failed: failed,
  replied: replied,
  createdAt: DateTime(2026, 12, 20, 9, 5),
);

const _template = WaTemplate(
  id: 't1',
  name: 'diwali_sale',
  language: 'en',
  category: 'MARKETING',
  status: 'APPROVED',
  body: 'Happy Diwali! 20% off today.',
  needsInput: false,
);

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
  home: child,
);

/// A share stand-in that remembers what it was asked to share.
class _Shared {
  String? fileName;
  String? content;
  String? subject;
  int calls = 0;

  Future<void> call({
    required String fileName,
    required String content,
    String mimeType = 'text/csv',
    String? subject,
    Rect? origin,
  }) async {
    calls++;
    this.fileName = fileName;
    this.content = content;
    this.subject = subject;
  }
}

void main() {
  group('reports', () {
    test('delivery percent is two decimals, zero when nothing was sent', () {
      expect(deliveryPercent(200, 150), '75.00%');
      expect(deliveryPercent(3, 1), '33.33%');
      expect(deliveryPercent(0, 0), '0.00%');
    });

    test('one campaign: the web columns, one line of figures', () {
      final lines = campaignReportCsv(_campaign()).split('\n');
      expect(
        lines.first,
        'Campaign,Status,Total Numbers,Sent,Delivered,Read,Failed,Replied,'
        'Delivery %,Created',
      );
      expect(
        lines[1],
        'Diwali offer,completed,200,190,150,90,10,12,75.00%,2026-12-20 09:05',
      );
      expect(lines, hasLength(2));
    });

    test('a campaign name cannot plant a spreadsheet formula', () {
      final csv = campaignReportCsv(_campaign(name: '=HYPERLINK("x")'));
      expect(csv.split('\n')[1], startsWith('"\'=HYPERLINK'));
    });

    test('the file names are safe to save', () {
      expect(
        campaignReportFileName(_campaign(name: 'Diwali offer!')),
        'campaign_Diwali_offer.csv',
      );
      expect(
        campaignReportFileName(_campaign(name: '???')),
        'campaign_campaign.csv',
      );
      expect(
        campaignReportFileName(_campaign(name: 'x' * 100)).length,
        lessThan(60),
      );
      expect(
        allCampaignsFileName(DateTime(2026, 12, 4)),
        'campaigns_report_2026-12-04.csv',
      );
    });

    test('all campaigns are numbered and carry the template', () {
      final csv = allCampaignsCsv([
        _campaign(),
        _campaign(name: 'Sale, big', template: 'sale', total: 0, delivered: 0),
      ]);
      final lines = csv.split('\n');
      expect(lines.first, startsWith('#,Campaign,Template,Status,'));
      expect(lines[1], startsWith('1,Diwali offer,diwali_sale,completed,200,'));
      expect(lines[2], startsWith('2,"Sale, big",sale,completed,0,'));
      expect(lines[2], contains('0.00%'));
    });

    test('no campaigns is just the header', () {
      expect(allCampaignsCsv([]).split('\n'), hasLength(1));
    });

    test('a bulk send lists each number with its result and reason', () {
      final b = WaBulkSend(
        id: 'b1',
        template: 'diwali sale',
        language: 'en',
        status: 'completed',
        total: 2,
        sent: 1,
        failed: 1,
        delivered: 0,
        createdAt: DateTime(2026, 12, 21),
        recipients: const [
          WaBulkRecipient(phone: '919876543210', status: 'sent', error: ''),
          WaBulkRecipient(
            phone: '919812345678',
            status: 'failed',
            error: 'Not on WhatsApp, or blocked',
          ),
        ],
      );
      final lines = bulkReportCsv(b).split('\n');
      expect(lines.first, 'Phone,Status,Error');
      expect(lines[1], '+919876543210,sent,');
      expect(lines[2], '+919812345678,failed,"Not on WhatsApp, or blocked"');
      expect(bulkReportFileName(b), 'bulk_send_diwali_sale_2026-12-21.csv');
    });
  });

  group('numbers from a file', () {
    test('numbers are found in any column, headers are skipped', () {
      final found = numbersFromFileText(
        'name,phone,city\n'
        'Rahul,919876543210,Delhi\n'
        'Priya,+91 98123-45678,Pune\n'
        'Amit,(022) 2345 6789,Mumbai\n',
      );
      expect(found, ['919876543210', '919812345678', '02223456789']);
    });

    test('numbers on separate lines are not run together', () {
      expect(numbersFromFileText('919876543210\n919812345678\n'), [
        '919876543210',
        '919812345678',
      ]);
    });

    test('repeats and numbers of the wrong length are left out', () {
      final found = numbersFromFileText(
        '919876543210\n+919876543210\n12345\n1234567890123456789\n',
      );
      expect(found, ['919876543210']);
    });

    test('a tab is a cell edge: 9876543210 then 25 is not one number', () {
      expect(numbersFromFileText('9876543210\t25'), ['9876543210']);
    });

    test('two numbers in tab separated cells are both found', () {
      expect(numbersFromFileText('9876543210\t9812345678'), [
        '9876543210',
        '9812345678',
      ]);
    });

    test('a date or time in the next cell adds nothing', () {
      expect(numbersFromFileText('919876543210,2026-12-24 14:05'), [
        '919876543210',
      ]);
      expect(numbersFromFileText('919876543210,2026-12-24'), ['919876543210']);
    });

    test('an order id in the cell before adds nothing', () {
      expect(numbersFromFileText('ORD-202612240001,919876543210'), [
        '919876543210',
      ]);
    });

    test('a phone column named in the header is the only one read', () {
      final found = numbersFromFileText(
        'order no,mobile,paid on\n'
        '202612240001,919876543210,20261224140512\n'
        '202612240002,"919812345678",20261224140599\n',
      );
      expect(found, ['919876543210', '919812345678']);
    });

    test('a number saved by a spreadsheet as 9876543210.0 is read', () {
      expect(numbersFromFileText('phone\n9876543210.0\n'), ['9876543210']);
    });

    test('semicolons, tabs and Windows line ends all separate cells', () {
      expect(numbersFromFileText('919876543210;25\r\n919812345678\t7\r\n'), [
        '919876543210',
        '919812345678',
      ]);
    });

    test('a text with no numbers gives nothing', () {
      expect(numbersFromFileText('name,city\nRahul,Delhi'), isEmpty);
      expect(numbersFromFileText(''), isEmpty);
    });

    test('merging keeps what was typed and adds only new numbers', () {
      final r = mergeNumbers('919876543210, 919812345678', [
        '919876543210',
        '919911223344',
      ]);
      expect(r.added, 1);
      expect(r.text.split('\n'), [
        '919876543210',
        '919812345678',
        '919911223344',
      ]);
    });

    test('a typed number written with spaces still counts as present', () {
      final r = mergeNumbers('+91 98765 43210', ['919876543210']);
      expect(r.added, 0);
    });
  });

  group('the bulk send numbers box', () {
    Future<void> open(
      WidgetTester tester, {
      PickedCsv? file,
      Object? throws,
      double scale = 1,
      Size size = const Size(420, 1400),
    }) async {
      await _view(tester, size: size);
      await tester.pumpWidget(
        _scaled(
          WhatsAppBulkCreateScreen(
            pickNumbersFile: () async {
              if (throws != null) throw throws;
              return file;
            },
          ),
          scale,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }

    Future<void> importFile(WidgetTester tester) async {
      await tester.tap(find.text('Import from a file'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
    }

    testWidgets('numbers from the file go into the box', (tester) async {
      await open(
        tester,
        file: const PickedCsv(
          'people.csv',
          'name,phone\nRahul,919876543210\nPriya,919812345678\n',
        ),
      );
      await importFile(tester);
      expect(find.text('Added 2 new numbers from people.csv.'), findsOneWidget);
      expect(find.text('2 valid numbers'), findsOneWidget);
    });

    testWidgets('a file with no numbers says so', (tester) async {
      await open(tester, file: const PickedCsv('x.csv', 'name\nRahul\n'));
      await importFile(tester);
      expect(
        find.textContaining('No phone numbers found in "x.csv"'),
        findsOneWidget,
      );
    });

    testWidgets('choosing nothing changes nothing', (tester) async {
      await open(tester);
      await importFile(tester);
      expect(find.textContaining('Added'), findsNothing);
      expect(find.text('0 valid numbers'), findsOneWidget);
    });

    testWidgets('a file that is too big is explained', (tester) async {
      await open(tester, throws: const CsvTooBig());
      await importFile(tester);
      expect(find.textContaining('over 5 MB'), findsOneWidget);
    });

    testWidgets('a file that cannot be opened is explained', (tester) async {
      await open(tester, throws: StateError('denied'));
      await importFile(tester);
      expect(find.textContaining('Could not open that file'), findsOneWidget);
    });

    testWidgets('the same numbers twice are not added twice', (tester) async {
      await open(
        tester,
        file: const PickedCsv('a.csv', '919876543210\n919812345678\n'),
      );
      await importFile(tester);
      await importFile(tester);
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('2 valid numbers'), findsOneWidget);
      expect(
        find.text('Those numbers were already in the list.'),
        findsOneWidget,
      );
    });

    testWidgets('fits a small phone at 1.5x text', (tester) async {
      await open(
        tester,
        file: const PickedCsv('a.csv', '919876543210\n9876543210\n'),
        scale: 1.5,
        size: const Size(320, 1400),
      );
      await importFile(tester);
      expectNoRealErrors(tester);
    });
  });

  group('the tag picker', () {
    Future<List<String>?> open(
      WidgetTester tester, {
      List<String> selected = const [],
      Future<List<WaTag>> Function()? load,
      Future<void> Function(WidgetTester)? act,
    }) async {
      await _view(tester);
      List<String>? result;
      var closed = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () async {
                    result = await pickCampaignTags(
                      context,
                      selected: selected,
                      loadTags:
                          load ??
                          () async => const [
                            WaTag(id: '1', name: 'vip'),
                            WaTag(id: '2', name: 'lead'),
                          ],
                    );
                    closed = true;
                  },
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      if (act != null) await act(tester);
      await tester.pump(const Duration(milliseconds: 500));
      return closed ? result : null;
    }

    testWidgets('lists the account tags with the chosen ones ticked', (
      tester,
    ) async {
      await open(tester, selected: ['vip']);
      expect(find.widgetWithText(FilterChip, 'vip'), findsOneWidget);
      expect(
        tester
            .widget<FilterChip>(find.widgetWithText(FilterChip, 'vip'))
            .selected,
        isTrue,
      );
      expect(
        tester
            .widget<FilterChip>(find.widgetWithText(FilterChip, 'lead'))
            .selected,
        isFalse,
      );
    });

    testWidgets('tapping tags and Done returns them', (tester) async {
      final r = await open(
        tester,
        act: (t) async {
          await t.tap(find.widgetWithText(FilterChip, 'lead'));
          await t.pump();
          await t.tap(find.text('Done (1)'));
          await t.pump();
        },
      );
      expect(r, ['lead']);
    });

    testWidgets('a typed tag is added, even without pressing the plus', (
      tester,
    ) async {
      final r = await open(
        tester,
        selected: ['vip'],
        act: (t) async {
          await t.enterText(find.byType(TextField), 'New Lead');
          await t.tap(find.textContaining('Done'));
          await t.pump();
        },
      );
      expect(r, ['vip', 'New Lead']);
    });

    testWidgets('a tag that is already chosen is not added twice', (
      tester,
    ) async {
      final r = await open(
        tester,
        selected: ['vip'],
        act: (t) async {
          await t.enterText(find.byType(TextField), 'VIP');
          await t.tap(find.byTooltip('Add tag'));
          await t.pump();
          await t.tap(find.textContaining('Done'));
          await t.pump();
        },
      );
      expect(r, ['vip']);
    });

    testWidgets('no tags chosen reads as everyone', (tester) async {
      await open(tester);
      expect(find.text('Done (everyone)'), findsOneWidget);
    });

    testWidgets('if the tag list cannot load, typing still works', (
      tester,
    ) async {
      final r = await open(
        tester,
        load: () async => throw StateError('offline'),
        act: (t) async {
          expect(find.textContaining('No saved tags yet'), findsOneWidget);
          await t.enterText(find.byType(TextField), 'vip');
          await t.tap(find.textContaining('Done'));
          await t.pump();
        },
      );
      expect(r, ['vip']);
    });
  });

  group('the new campaign screen: tags', () {
    Future<ValueNotifier<WaCampaign?>> open(
      WidgetTester tester, {
      required Future<WaCampaign> Function({
        required String name,
        required String templateId,
        required String source,
        required List<String> tags,
        DateTime? scheduledAt,
      })
      create,
      Future<void> Function(WaCampaign)? discard,
      double scale = 1,
      Size size = const Size(420, 1600),
    }) async {
      await _view(tester, size: size);
      final popped = ValueNotifier<WaCampaign?>(null);
      await tester.pumpWidget(
        _scaled(
          Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () async {
                    popped.value = await Navigator.of(context).push<WaCampaign>(
                      MaterialPageRoute(
                        builder: (_) => WhatsAppCampaignCreateScreen(
                          loadTags: () async => const [
                            WaTag(id: '1', name: 'vip'),
                            WaTag(id: '2', name: 'lead'),
                          ],
                          pickTemplate: () async => _template,
                          createCampaign: create,
                          discardCampaign: discard,
                        ),
                      ),
                    );
                  },
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
          scale,
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      return popped;
    }

    Future<void> fill(WidgetTester tester) async {
      await tester.enterText(find.byType(TextField).first, 'Diwali offer');
      await tester.tap(find.text('Choose an approved template'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
    }

    Future<void> chooseTags(WidgetTester tester, List<String> names) async {
      await tester.ensureVisible(find.text('Choose tags'));
      await tester.tap(find.text('Choose tags'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      for (final n in names) {
        await tester.tap(find.widgetWithText(FilterChip, n));
        await tester.pump();
      }
      await tester.tap(find.textContaining('Done'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
    }

    Future<void> createDraft(WidgetTester tester) async {
      await tester.ensureVisible(find.text('Review'));
      await tester.tap(find.text('Review'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(find.text('Create draft'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
    }

    testWidgets('chosen tags show as chips and on the review page', (
      tester,
    ) async {
      await open(
        tester,
        create:
            ({
              required name,
              required templateId,
              required source,
              required tags,
              scheduledAt,
            }) async => _campaign(),
      );
      await fill(tester);
      await chooseTags(tester, ['vip', 'lead']);
      expect(find.widgetWithText(InputChip, 'vip'), findsOneWidget);
      expect(find.widgetWithText(InputChip, 'lead'), findsOneWidget);
      expect(find.text('Change tags'), findsOneWidget);

      await tester.ensureVisible(find.text('Review'));
      await tester.tap(find.text('Review'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('vip, lead'), findsOneWidget);
    });

    testWidgets('the tags are sent with the campaign', (tester) async {
      List<String>? sentTags;
      String? sentSource;
      final popped = await open(
        tester,
        create:
            ({
              required name,
              required templateId,
              required source,
              required tags,
              scheduledAt,
            }) async {
              sentTags = tags;
              sentSource = source;
              return _campaign(id: 'new1');
            },
      );
      await fill(tester);
      await chooseTags(tester, ['vip']);
      await createDraft(tester);
      expect(sentTags, ['vip']);
      expect(sentSource, '');
      // The screen closed with the campaign.
      expect(popped.value?.id, 'new1');
    });

    testWidgets(
      'a tag nobody has: the empty campaign is removed and explained',
      (tester) async {
        WaCampaign? discarded;
        await open(
          tester,
          create:
              ({
                required name,
                required templateId,
                required source,
                required tags,
                scheduledAt,
              }) async => _campaign(id: 'empty', status: 'draft', total: 0),
          discard: (c) async => discarded = c,
        );
        await fill(tester);
        await chooseTags(tester, ['vip']);
        await createDraft(tester);
        expect(discarded?.id, 'empty');
        expect(
          find.textContaining('Nobody matched the tag "vip"'),
          findsOneWidget,
        );
        // Still on the form so the person can fix the tag.
        expect(find.text('Review'), findsOneWidget);
      },
    );

    testWidgets('no tags and no one to send to is left alone', (tester) async {
      var discarded = 0;
      final popped = await open(
        tester,
        create:
            ({
              required name,
              required templateId,
              required source,
              required tags,
              scheduledAt,
            }) async => _campaign(id: 'e', status: 'draft', total: 0),
        discard: (c) async => discarded++,
      );
      await fill(tester);
      await createDraft(tester);
      expect(discarded, 0);
      expect(popped.value?.id, 'e');
    });

    testWidgets('fits a small phone at 1.5x text', (tester) async {
      await open(
        tester,
        create:
            ({
              required name,
              required templateId,
              required source,
              required tags,
              scheduledAt,
            }) async => _campaign(),
        scale: 1.5,
        size: const Size(320, 1800),
      );
      await fill(tester);
      await chooseTags(tester, ['vip', 'lead']);
      expectNoRealErrors(tester);
    });
  });

  group('downloading reports', () {
    testWidgets('the campaigns list shares every page in one file', (
      tester,
    ) async {
      await _view(tester);
      final shared = _Shared();
      final pages = <int>[];
      await tester.pumpWidget(
        MaterialApp(
          home: WhatsAppCampaignsScreen(
            embedded: true,
            share: shared.call,
            fetchCampaigns: ({int page = 1}) async {
              pages.add(page);
              return WaCampaignPage(
                items: [_campaign(id: 'c$page', name: 'Campaign $page')],
                page: page,
                lastPage: 2,
              );
            },
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));
      expect(find.text('Download report'), findsOneWidget);
      await tester.tap(find.text('Download report'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(shared.calls, 1);
      expect(shared.fileName, startsWith('campaigns_report_'));
      expect(shared.content, contains('Campaign 1'));
      expect(shared.content, contains('Campaign 2'));
      expect(pages, containsAll([1, 2]));
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('a campaign page has a Download report button', (tester) async {
      await _view(tester, size: const Size(900, 1000));
      final shared = _Shared();
      await tester.pumpWidget(
        MaterialApp(
          home: WhatsAppCampaignDetailScreen(
            campaignId: 'c1',
            share: shared.call,
            load: (id) async => WaCampaignDetail(
              campaign: _campaign(),
              recipients: const [],
              totalRecipients: 0,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.tap(find.byTooltip('Download report'));
      await tester.pump();
      expect(shared.fileName, 'campaign_Diwali_offer.csv');
      expect(shared.content, contains('75.00%'));
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('a bulk send page has a Download report button', (
      tester,
    ) async {
      await _view(tester);
      final shared = _Shared();
      await tester.pumpWidget(
        MaterialApp(
          home: WhatsAppBulkDetailScreen(
            bulkId: 'b1',
            share: shared.call,
            load: (id) async => const WaBulkSend(
              id: 'b1',
              template: 'diwali_sale',
              language: 'en',
              status: 'completed',
              total: 1,
              sent: 1,
              failed: 0,
              delivered: 1,
              recipients: [
                WaBulkRecipient(
                  phone: '919876543210',
                  status: 'sent',
                  error: '',
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.tap(find.byTooltip('Download report'));
      await tester.pump();
      expect(shared.fileName, startsWith('bulk_send_diwali_sale'));
      expect(shared.content, contains('+919876543210,sent,'));
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('a failed share shows a message, not a crash', (tester) async {
      await _view(tester, size: const Size(900, 1000));
      await tester.pumpWidget(
        MaterialApp(
          home: WhatsAppCampaignDetailScreen(
            campaignId: 'c1',
            share:
                ({
                  required fileName,
                  required content,
                  mimeType = 'text/csv',
                  subject,
                  origin,
                }) async => throw StateError('no share'),
            load: (id) async => WaCampaignDetail(
              campaign: _campaign(),
              recipients: const [],
              totalRecipients: 0,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.tap(find.byTooltip('Download report'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(SnackBar), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
    });
  });
}
