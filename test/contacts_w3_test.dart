import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:review_flow/models/whatsapp_models.dart';
import 'package:review_flow/screens/whatsapp_contact_import_screen.dart';
import 'package:review_flow/screens/whatsapp_contact_sheet.dart';
import 'package:review_flow/screens/whatsapp_contacts_screen.dart';
import 'package:review_flow/screens/whatsapp_tags_screen.dart';
import 'package:review_flow/services/contact_import.dart';
import 'package:review_flow/services/csv_file.dart';
import 'package:review_flow/services/session.dart';

import 'test_helpers.dart';

AppUser _user({List<String>? permissions}) => AppUser(
  id: '1',
  name: 'Asha',
  email: 'asha@example.com',
  permissions: permissions,
);

WaContactRecord _person(
  String id,
  String name, {
  String phone = '919876543210',
  String tags = '',
  String email = '',
}) => WaContactRecord.fromJson({
  'id': id,
  'name': name,
  'phone': phone,
  'wa_id': phone.replaceAll(RegExp(r'\D'), ''),
  'email': email,
  'tag_list': tags,
});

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

void main() {
  group('reading a CSV line', () {
    test('quotes protect the separator, a doubled quote is a quote', () {
      expect(splitCsvLine('a,"b,c",d'), ['a', 'b,c', 'd']);
      expect(splitCsvLine('"say ""hi""",x'), ['say "hi"', 'x']);
      expect(splitCsvLine('a,,c'), ['a', '', 'c']);
    });

    test('the separator is found from the first line', () {
      expect(detectDelimiter('phone,name,tags'), ',');
      expect(detectDelimiter('phone;name;tags'), ';');
      expect(detectDelimiter('phone\tname\ttags'), '\t');
      expect(detectDelimiter('phone'), ',');
      expect(detectDelimiter('"a;b;c",x'), ',');
    });

    test('tags are tidied: any separator, no repeats, no blanks', () {
      expect(cleanTags('vip | delhi;lead, VIP,, '), 'vip, delhi, lead');
      expect(cleanTags(''), '');
      expect(cleanTags('x' * 600).length, lessThanOrEqualTo(500));
    });
  });

  group('parseContactsCsv', () {
    test('a header in any order is understood', () {
      final p = parseContactsCsv(
        'Name,Email,Mobile,Tags\n'
        'Rahul,rahul@example.com,919876543210,vip\n',
      );
      expect(p.hadHeader, isTrue);
      expect(p.rows, hasLength(1));
      final r = p.rows.single;
      expect(r.phone, '919876543210');
      expect(r.name, 'Rahul');
      expect(r.email, 'rahul@example.com');
      expect(r.tags, 'vip');
    });

    test('without a header the order is phone, name, email, company, tags', () {
      final p = parseContactsCsv('919876543210,Rahul,r@x.com,Acme,vip|lead');
      expect(p.hadHeader, isFalse);
      final r = p.rows.single;
      expect(r.company, 'Acme');
      expect(r.tags, 'vip, lead');
    });

    test(
      'a number saved by a spreadsheet as 919876543210.0 is not 13 digits',
      () {
        final p = parseContactsCsv(
          'phone,name\n919876543210.0,Rahul\n9876543210.00,Priya\n',
        );
        expect(p.skippedInvalid, 0);
        expect(p.rows.map((r) => r.phone), ['919876543210', '9876543210']);
      },
    );

    test(
      'a leading 0 is dropped, so 09876543210 asks for the country code',
      () {
        final p = parseContactsCsv('phone\n09876543210\n+0919876543210\n');
        expect(p.rows.first.phone, '9876543210');
        expect(p.withoutCountryCode, 1);
        expect(withCountryCode(p.rows, '91').first.phone, '+919876543210');
      },
    );

    test('00 in front of a full number is dropped too', () {
      final p = parseContactsCsv('phone\n00919876543210\n');
      expect(p.rows.single.phone, '919876543210');
      expect(p.skippedInvalid, 0);
    });

    test('a file saved by Excel (BOM, semicolons, blank lines) reads fine', () {
      final p = parseContactsCsv(
        '\uFEFFphone;name\r\n\r\n919876543210;Rahul\r\n919812345678;Priya\r\n',
      );
      expect(p.rows.map((r) => r.name), ['Rahul', 'Priya']);
    });

    test('numbers that cannot work are counted, not sent', () {
      final p = parseContactsCsv(
        'phone,name\n'
        '12345,Short\n'
        '1234567890123456,TooLong\n'
        'abc,Letters\n'
        '919876543210,Good\n',
      );
      expect(p.rows, hasLength(1));
      expect(p.skippedInvalid, 3);
    });

    test('a number that appears twice is counted once', () {
      final p = parseContactsCsv(
        'phone,name\n919876543210,A\n+91 98765 43210,B\n',
      );
      expect(p.rows, hasLength(1));
      expect(p.duplicates, 1);
      expect(p.rows.single.name, 'A');
    });

    test('a bad email is left out, the person stays', () {
      final p = parseContactsCsv(
        'phone,email\n919876543210,not-an-email\n919812345678,ok@example.com\n',
      );
      expect(p.rows, hasLength(2));
      expect(p.emailsDropped, 1);
      expect(p.rows.first.email, '');
      expect(p.rows.last.email, 'ok@example.com');
    });

    test('a plus in front of a number is kept, other marks are removed', () {
      final p = parseContactsCsv('phone\n+91 (98765) 43210\n98765-43211\n');
      expect(p.rows.map((r) => r.phone), ['+919876543210', '9876543211']);
    });

    test('a header with no phone column cannot be imported', () {
      final p = parseContactsCsv('name,email\nRahul,r@x.com\n');
      expect(p.rows, isEmpty);
      expect(p.hadHeader, isTrue);
      expect(p.skippedInvalid, 1);
    });

    test('an empty file gives nothing', () {
      expect(parseContactsCsv('').rows, isEmpty);
      expect(parseContactsCsv('\n\n').rows, isEmpty);
    });

    test('long names are cut to what the server keeps', () {
      final p = parseContactsCsv('phone,name\n919876543210,${'n' * 400}\n');
      expect(p.rows.single.name.length, 255);
    });

    test('the sample file has five people and nothing is skipped', () {
      final p = parseContactsCsv(sampleContactsCsv);
      expect(p.rows, hasLength(5));
      expect(p.skippedInvalid + p.duplicates + p.emailsDropped, 0);
      expect(p.rows.first.tags, 'vip');
    });

    test('what is sent leaves out empty fields', () {
      final r = parseContactsCsv(
        'phone,name\n919876543210,Rahul\n',
      ).rows.single;
      expect(r.toJson(), {'phone': '919876543210', 'name': 'Rahul'});
    });
  });

  group('country code and batches', () {
    final rows = parseContactsCsv(
      'phone\n9876543210\n+919812345678\n919911223344\n',
    ).rows;

    test('10-digit numbers are counted', () {
      expect(
        parseContactsCsv(
          'phone\n9876543210\n919911223344\n',
        ).withoutCountryCode,
        1,
      );
    });

    test('the code goes in front of 10-digit numbers only', () {
      final out = withCountryCode(rows, '91');
      expect(out.map((r) => r.phone), [
        '+919876543210',
        '+919812345678',
        '919911223344',
      ]);
    });

    test(
      'a plus or spaces in the code do not matter, junk changes nothing',
      () {
        expect(withCountryCode(rows, '+91').first.phone, '+919876543210');
        expect(withCountryCode(rows, '').first.phone, '9876543210');
        expect(withCountryCode(rows, 'abc').first.phone, '9876543210');
        expect(withCountryCode(rows, '12345').first.phone, '9876543210');
      },
    );

    test('rows are cut into batches', () {
      final many = [
        for (var i = 0; i < 1203; i++)
          ContactImportRow(phone: '9198765${i + 10000}'),
      ];
      final b = chunkRows(many, 500);
      expect(b.map((x) => x.length), [500, 500, 203]);
      expect(chunkRows([], 500), isEmpty);
    });

    test('server answers add up', () {
      const a = ContactImportTotals(created: 2, updated: 1);
      const b = ContactImportTotals(created: 3, skipped: 4);
      final t = a + b;
      expect([t.created, t.updated, t.skipped], [5, 1, 4]);
    });

    test('tags are matched exactly, ignoring capitals', () {
      expect(hasTag(['VIP', 'Delhi'], 'vip'), isTrue);
      expect(hasTag(['vip-gold'], 'vip'), isFalse);
      expect(hasTag([], 'vip'), isFalse);
    });
  });

  group('the import screen', () {
    setUp(() => Session.user.value = _user());
    tearDown(Session.clear);

    Future<void> open(
      WidgetTester tester, {
      PickedCsv? file,
      Future<ContactImportTotals> Function(List<ContactImportRow>)? send,
      Future<void> Function(BuildContext)? share,
      double scale = 1,
      Size size = const Size(420, 1000),
    }) async {
      await _view(tester, size: size);
      await tester.pumpWidget(
        _scaled(
          WhatsAppContactImportScreen(
            pickFile: () async => file,
            importBatch: send,
            shareSample: share,
          ),
          scale,
        ),
      );
    }

    Future<void> choose(WidgetTester tester) async {
      await tester.tap(find.text('Choose a CSV file'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
    }

    testWidgets('explains the file and offers a sample', (tester) async {
      var shared = 0;
      await open(tester, share: (_) async => shared++);
      expect(find.text('Import contacts from a CSV file'), findsOneWidget);
      await tester.tap(find.text('Get a sample file'));
      await tester.pump();
      expect(shared, 1);
    });

    testWidgets('a file with no usable number says so and stays here', (
      tester,
    ) async {
      await open(tester, file: const PickedCsv('x.csv', 'phone\n123\n'));
      await choose(tester);
      expect(
        find.textContaining('No phone numbers were found'),
        findsOneWidget,
      );
      expect(find.text('Choose a CSV file'), findsOneWidget);
    });

    testWidgets('choosing nothing changes nothing', (tester) async {
      await open(tester);
      await choose(tester);
      expect(find.text('Choose a CSV file'), findsOneWidget);
    });

    testWidgets('the preview counts people and what will be skipped', (
      tester,
    ) async {
      await open(
        tester,
        file: const PickedCsv(
          'people.csv',
          'phone,name,email\n'
              '919876543210,Rahul,bad-email\n'
              '919812345678,Priya,p@example.com\n'
              '919812345678,Again,\n'
              '12,Short,\n',
        ),
      );
      await choose(tester);
      expect(find.text('people.csv'), findsOneWidget);
      expect(find.text('2 people ready to import'), findsOneWidget);
      expect(
        find.textContaining('1 line has no usable number'),
        findsOneWidget,
      );
      expect(
        find.textContaining('1 repeated number is counted once'),
        findsOneWidget,
      );
      expect(
        find.textContaining('1 email does not look right'),
        findsOneWidget,
      );
      expect(find.text('Import 2 contacts'), findsOneWidget);
      expect(find.text('Country code'), findsNothing);
    });

    testWidgets('10-digit numbers get a country code when one is typed', (
      tester,
    ) async {
      List<ContactImportRow>? sent;
      await open(
        tester,
        file: const PickedCsv('a.csv', 'phone,name\n9876543210,Rahul\n'),
        send: (rows) async {
          sent = rows;
          return const ContactImportTotals(created: 1);
        },
      );
      await choose(tester);
      expect(find.textContaining('only 10 digits'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '91');
      await tester.pump();
      await tester.tap(find.text('Import 1 contact'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(sent!.single.phone, '+919876543210');
      expect(find.text('Import finished'), findsOneWidget);
      expect(find.text('1 added'), findsOneWidget);
    });

    testWidgets('a big file goes in batches and the totals are added', (
      tester,
    ) async {
      final lines = StringBuffer('phone,name\n');
      for (var i = 0; i < 1100; i++) {
        lines.writeln('9198${(10000000 + i).toString()},P$i');
      }
      final sizes = <int>[];
      await open(
        tester,
        file: PickedCsv('big.csv', lines.toString()),
        send: (rows) async {
          sizes.add(rows.length);
          return ContactImportTotals(created: rows.length - 1, updated: 1);
        },
      );
      await choose(tester);
      await tester.tap(find.text('Import 1100 contacts'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(sizes, [500, 500, 100]);
      expect(find.text('1097 added, 3 updated'), findsOneWidget);
    });

    testWidgets('if a batch fails, Try again carries on from it', (
      tester,
    ) async {
      final lines = StringBuffer('phone\n');
      for (var i = 0; i < 700; i++) {
        lines.writeln('9198${(20000000 + i).toString()}');
      }
      var calls = 0;
      var failOnce = true;
      final sizes = <int>[];
      await open(
        tester,
        file: PickedCsv('b.csv', lines.toString()),
        send: (rows) async {
          calls++;
          if (calls == 2 && failOnce) {
            failOnce = false;
            throw StateError('network');
          }
          sizes.add(rows.length);
          return ContactImportTotals(created: rows.length);
        },
      );
      await choose(tester);
      await tester.tap(find.text('Import 700 contacts'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('The import stopped'), findsOneWidget);
      expect(find.text('500 of 700 done'), findsOneWidget);

      await tester.tap(find.text('Try again'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(sizes, [500, 200]);
      expect(find.text('Import finished'), findsOneWidget);
      expect(find.text('700 added'), findsOneWidget);
    });

    testWidgets('Choose another file goes back', (tester) async {
      await open(
        tester,
        file: const PickedCsv('a.csv', 'phone\n919876543210\n'),
      );
      await choose(tester);
      await tester.tap(find.text('Choose another file'));
      await tester.pump();
      expect(find.text('Choose a CSV file'), findsOneWidget);
    });

    testWidgets('the preview fits a small phone at 1.5x text', (tester) async {
      await open(
        tester,
        file: const PickedCsv(
          'a-very-long-file-name-for-the-people-we-met.csv',
          'phone,name,tags\n9876543210,A Very Long Name Indeed Here,vip|delhi|lead|gold\n'
              '919812345678,Priya,vip\n',
        ),
        scale: 1.5,
        size: const Size(320, 1400),
      );
      await choose(tester);
      expectNoRealErrors(tester);
    });
  });

  group('the Tags screen', () {
    setUp(() => Session.user.value = _user());
    tearDown(Session.clear);

    List<WaTag> start() => const [
      WaTag(id: 't1', name: 'vip', color: '#ff0000'),
      WaTag(id: 't2', name: 'lead', color: 'junk'),
    ];

    Future<void> open(
      WidgetTester tester, {
      Future<List<WaTag>> Function()? load,
      Future<WaTag> Function(String)? create,
      Future<void> Function(String)? delete,
    }) async {
      await _view(tester);
      await tester.pumpWidget(
        MaterialApp(
          home: WhatsAppTagsScreen(
            loadTags: load ?? () async => start(),
            createTag: create,
            deleteTag: delete,
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }

    testWidgets('lists the tags', (tester) async {
      await open(tester);
      expect(find.text('vip'), findsOneWidget);
      expect(find.text('lead'), findsOneWidget);
    });

    testWidgets('an empty list explains how tags appear', (tester) async {
      await open(tester, load: () async => []);
      expect(find.text('No tags yet'), findsOneWidget);
    });

    testWidgets('a failed load can be tried again', (tester) async {
      var n = 0;
      await open(
        tester,
        load: () async {
          if (n++ == 0) throw StateError('x');
          return start();
        },
      );
      expect(find.text('Could not load tags'), findsOneWidget);
      await tester.tap(find.text('Try again'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('vip'), findsOneWidget);
    });

    testWidgets('a new tag is added in order', (tester) async {
      String? made;
      await open(
        tester,
        create: (name) async {
          made = name;
          return WaTag(id: 't3', name: name);
        },
      );
      await tester.enterText(find.byType(TextField), 'delhi');
      await tester.tap(find.byTooltip('Add tag'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(made, 'delhi');
      expect(find.text('delhi'), findsOneWidget);
      expect(find.text('Tag added.'), findsOneWidget);
    });

    testWidgets('the same tag twice, or with a comma, is refused here', (
      tester,
    ) async {
      var calls = 0;
      await open(
        tester,
        create: (name) async {
          calls++;
          return WaTag(id: 'x', name: name);
        },
      );
      await tester.enterText(find.byType(TextField), 'VIP');
      await tester.tap(find.byTooltip('Add tag'));
      await tester.pump();
      expect(
        find.textContaining('already have a tag called VIP'),
        findsOneWidget,
      );
      await tester.enterText(find.byType(TextField), 'a, b');
      await tester.tap(find.byTooltip('Add tag'));
      await tester.pump();
      expect(find.textContaining('one tag at a time'), findsOneWidget);
      expect(calls, 0);
    });

    testWidgets('removing asks first, then takes it off the list', (
      tester,
    ) async {
      String? gone;
      await open(tester, delete: (id) async => gone = id);
      await tester.tap(find.byTooltip('Remove tag vip'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(
        find.textContaining('Contacts that already have it'),
        findsOneWidget,
      );
      await tester.tap(find.text('Remove tag'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(gone, 't1');
      expect(find.text('vip'), findsNothing);
      expect(find.text('Tag removed.'), findsOneWidget);
    });

    testWidgets('cancelling the removal keeps the tag', (tester) async {
      var calls = 0;
      await open(tester, delete: (id) async => calls++);
      await tester.tap(find.byTooltip('Remove tag vip'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Cancel'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(calls, 0);
      expect(find.text('vip'), findsOneWidget);
    });

    testWidgets('someone who may only view gets no add or remove', (
      tester,
    ) async {
      Session.user.value = _user(permissions: ['contacts.view']);
      await open(tester);
      expect(find.byType(TextField), findsNothing);
      expect(find.byTooltip('Remove tag vip'), findsNothing);
      expect(find.text('vip'), findsOneWidget);
    });
  });

  group('the Contacts list', () {
    setUp(() => Session.user.value = _user());
    tearDown(Session.clear);

    final people = [
      _person('1', 'Rahul', tags: 'vip, delhi'),
      _person('2', 'Priya', phone: '919812345678', tags: 'vip-gold'),
      _person('3', 'Amit', phone: '918800112233', tags: 'Lead'),
    ];

    Future<List<String>> open(
      WidgetTester tester, {
      double scale = 1,
      Size size = const Size(420, 1000),
    }) async {
      await _view(tester, size: size);
      final searches = <String>[];
      await tester.pumpWidget(
        _scaled(
          WhatsAppContactsScreen(
            embedded: true,
            fetchPage:
                ({
                  String search = '',
                  bool hot = false,
                  bool blocked = false,
                  bool optedOut = false,
                  int page = 1,
                }) async {
                  searches.add(search);
                  return WaContactPage(
                    items: people,
                    page: 1,
                    lastPage: 1,
                    total: people.length,
                  );
                },
            loadTags: () async => const [
              WaTag(id: 't1', name: 'vip'),
              WaTag(id: 't2', name: 'Lead'),
            ],
          ),
          scale,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));
      return searches;
    }

    Future<void> leave(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
      expectNoRealErrors(tester);
    }

    testWidgets('has a tag filter button and the More menu', (tester) async {
      await open(tester);
      expect(find.byTooltip('Filter by tag'), findsOneWidget);
      expect(find.byTooltip('More'), findsOneWidget);
      expect(find.text('Rahul'), findsOneWidget);
      await leave(tester);
    });

    testWidgets('the menu has Import, Tags and Blocked numbers', (
      tester,
    ) async {
      await open(tester);
      await tester.tap(find.byTooltip('More'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Import contacts'), findsOneWidget);
      expect(find.text('Tags'), findsOneWidget);
      expect(find.text('Blocked numbers'), findsOneWidget);
      await tester.tapAt(const Offset(5, 5));
      await tester.pump(const Duration(milliseconds: 400));
      await leave(tester);
    });

    testWidgets('someone who may not import does not see Import', (
      tester,
    ) async {
      Session.user.value = _user(permissions: ['contacts.view']);
      await open(tester);
      await tester.tap(find.byTooltip('More'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Import contacts'), findsNothing);
      expect(find.text('Tags'), findsOneWidget);
      await tester.tapAt(const Offset(5, 5));
      await tester.pump(const Duration(milliseconds: 400));
      await leave(tester);
    });

    testWidgets('choosing a tag searches for it and keeps exact matches', (
      tester,
    ) async {
      final searches = await open(tester);
      await tester.tap(find.byTooltip('Filter by tag'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Show contacts with the tag'), findsOneWidget);
      await tester.tap(find.text('vip').last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));

      expect(searches.last, 'vip');
      expect(find.text('Tag: vip'), findsOneWidget);
      // "vip-gold" is not the tag "vip"; "Amit" has no vip at all.
      expect(find.text('Rahul'), findsOneWidget);
      expect(find.text('Priya'), findsNothing);
      expect(find.text('Amit'), findsNothing);
      await leave(tester);
    });

    testWidgets('a tag nobody has says so and All tags clears it', (
      tester,
    ) async {
      await open(tester);
      await tester.tap(find.byTooltip('Filter by tag'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('Lead').last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));
      // Amit is tagged "Lead": matched whatever the capitals.
      expect(find.text('Amit'), findsOneWidget);
      expect(find.text('Rahul'), findsNothing);

      await tester.tap(find.byTooltip('Remove tag filter'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));
      expect(find.text('Rahul'), findsOneWidget);
      expect(find.text('Tag: Lead'), findsNothing);
      await leave(tester);
    });

    testWidgets('fits a small phone at 1.5x text', (tester) async {
      await open(tester, scale: 1.5, size: const Size(320, 640));
      expectNoRealErrors(tester);
      await leave(tester);
    });
  });

  group('the contact sheet', () {
    Future<void> open(
      WidgetTester tester,
      WaContactRecord? contact, {
      Future<List<WaTag>> Function()? tags,
      Size size = const Size(420, 1400),
    }) async {
      await _view(tester, size: size);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: WhatsAppContactSheet(
                contact: contact,
                loadTags:
                    tags ??
                    () async => const [
                      WaTag(id: 't1', name: 'vip'),
                      WaTag(id: 't2', name: 'lead'),
                      WaTag(id: 't3', name: 'delhi'),
                    ],
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }

    testWidgets('the details show the WhatsApp ID and last active', (
      tester,
    ) async {
      final c = WaContactRecord.fromJson({
        'id': 'c1',
        'name': 'Rahul',
        'phone': '+91 98765 43210',
        'wa_id': '919876543210',
        'last_interaction_at': '2026-12-20T10:00:00+00:00',
      });
      await open(tester, c);
      expect(find.text('WhatsApp ID'), findsOneWidget);
      expect(find.text('919876543210'), findsOneWidget);
      expect(find.text('Last active'), findsOneWidget);
    });

    testWidgets('your tags are offered and tapping one adds it', (
      tester,
    ) async {
      await open(tester, null);
      expect(find.text('Your tags'), findsOneWidget);
      await tester.tap(find.widgetWithText(ActionChip, 'lead'));
      await tester.pump();
      // Now on the contact (a chip with a delete button), gone from the picks.
      expect(find.widgetWithText(ActionChip, 'lead'), findsNothing);
      expect(find.widgetWithText(InputChip, 'lead'), findsOneWidget);
      expect(find.widgetWithText(ActionChip, 'vip'), findsOneWidget);
    });

    testWidgets('tags the contact already has are not offered again', (
      tester,
    ) async {
      final c = _person('1', 'Rahul', tags: 'VIP');
      await open(tester, c);
      await tester.tap(find.text('Edit contact'));
      await tester.pump();
      expect(find.widgetWithText(ActionChip, 'vip'), findsNothing);
      expect(find.widgetWithText(ActionChip, 'lead'), findsOneWidget);
    });

    testWidgets('no tag list from the server: the form still works', (
      tester,
    ) async {
      await open(tester, null, tags: () async => throw StateError('offline'));
      expect(find.text('Your tags'), findsNothing);
      expect(find.text('Add contact'), findsWidgets);
    });
  });
}
