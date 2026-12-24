import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:review_flow/models/admin_site_models.dart';
import 'package:review_flow/screens/admin_clients_screen.dart';
import 'package:review_flow/screens/admin_work_screen.dart';
import 'package:review_flow/services/api_service.dart';
import 'package:review_flow/widgets/brand_kit_card.dart' show PickedLogo;

import 'test_helpers.dart';

Map<String, dynamic> _client({
  String id = 'c1',
  String name = 'Acme Dental',
  String? logo,
  bool active = true,
}) => {
  'id': id,
  'name': name,
  'logo_url': logo,
  'website': 'https://acme.example',
  'sort_order': 2,
  'is_active': active,
};

Map<String, dynamic> _work({
  String id = 'w1',
  String title = 'Realty site',
  String category = 'Websites',
  bool active = true,
}) => {
  'id': id,
  'title': title,
  'category': category,
  'image_url': null,
  'link': null,
  'description': 'Built it',
  'sort_order': 0,
  'is_active': active,
};

class _ClientCalls {
  List<Map<String, dynamic>> rows = [_client()];
  final saves = <(String?, Map<String, dynamic>)>[];
  final deletes = <String>[];
  Object? failWith;
  PickedLogo? picked;
  final uploads = <String>[];
  Object? uploadFail;

  ClientActions get actions => ClientActions(
    load: () async => rows.map(SiteClient.fromJson).toList(),
    save: (id, body) async {
      if (failWith != null) throw failWith!;
      saves.add((id, body));
      return SiteClient.fromJson(_client());
    },
    delete: (id) async => deletes.add(id),
    pick: () async => picked,
    upload: (bytes, name) async {
      if (uploadFail != null) throw uploadFail!;
      uploads.add(name);
      return 'https://eydia.in/media/clients/new.png';
    },
  );
}

class _WorkCalls {
  List<Map<String, dynamic>> rows = [
    _work(),
    _work(id: 'w2', title: 'Ad campaign', category: 'Meta Ads'),
    _work(id: 'w3', title: 'Odd one', category: 'Custom Stuff'),
  ];
  final saves = <(String?, Map<String, dynamic>)>[];
  final deletes = <String>[];

  WorkActions get actions => WorkActions(
    load: () async => SiteWorkData(
      items: rows.map(SiteWork.fromJson).toList(),
      categories: const ['Websites', 'Meta Ads', 'SEO'],
    ),
    save: (id, body) async {
      saves.add((id, body));
      return SiteWork.fromJson(_work());
    },
    delete: (id) async => deletes.add(id),
  );
}

Future<void> _openClients(WidgetTester tester, _ClientCalls c) async {
  ignoreFontErrors();
  tester.view.physicalSize = const Size(900, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(home: AdminClientsScreen(actions: c.actions)),
  );
  await tester.pump(const Duration(milliseconds: 600));
  await tester.pump(const Duration(milliseconds: 600));
}

Future<void> _openWork(WidgetTester tester, _WorkCalls c) async {
  ignoreFontErrors();
  tester.view.physicalSize = const Size(900, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(home: AdminWorkScreen(actions: c.actions)),
  );
  await tester.pump(const Duration(milliseconds: 600));
  await tester.pump(const Duration(milliseconds: 600));
}

Future<void> _menu(WidgetTester tester, String tooltip, String item) async {
  await tester.tap(find.byTooltip(tooltip));
  await tester.pumpAndSettle();
  await tester.tap(find.text(item));
  await tester.pumpAndSettle();
}

void main() {
  group('data', () {
    test('link check', () {
      expect(siteLinkProblem(''), isNull);
      expect(siteLinkProblem('  '), isNull);
      expect(siteLinkProblem('https://a.com/x.png'), isNull);
      expect(siteLinkProblem('http://a.com'), isNull);
      expect(siteLinkProblem('a.com'), isNotNull);
      expect(siteLinkProblem('ftp://a.com'), isNotNull);
      expect(siteLinkProblem('https://a b.com'), isNotNull);
    });

    test('hiding sends the whole record, blanks as null', () {
      final c = SiteClient.fromJson(_client());
      final body = c.toBody(isActive: false);
      expect(body['name'], 'Acme Dental');
      expect(body['is_active'], isFalse);
      expect(body['logo_url'], isNull);
      expect(body['website'], 'https://acme.example');
      expect(body['sort_order'], 2);
    });

    test('work groups follow the suggested order, extras last', () {
      final items = [
        SiteWork.fromJson(_work(id: 'a', category: 'Custom Stuff')),
        SiteWork.fromJson(_work(id: 'b', category: 'Meta Ads')),
        SiteWork.fromJson(_work(id: 'c', category: 'Websites')),
      ];
      final g = groupWork(items, const ['Websites', 'Meta Ads', 'SEO']);
      expect(g.map((e) => e.$1), ['Websites', 'Meta Ads', 'Custom Stuff']);
    });

    test('inactive flag defaults to on when the server omits it', () {
      expect(
        SiteWork.fromJson({'id': 'x', 'title': 't', 'category': 'c'}).isActive,
        isTrue,
      );
    });
  });

  group('clients', () {
    testWidgets('lists clients, hidden ones are marked', (tester) async {
      final c = _ClientCalls()
        ..rows = [
          _client(),
          _client(id: 'c2', name: 'Hidden Co', active: false),
        ];
      await _openClients(tester, c);
      expect(find.text('Acme Dental'), findsOneWidget);
      expect(find.text('HIDDEN'), findsOneWidget);
      expect(find.text('2 clients on the website'), findsOneWidget);
      expectNoRealErrors(tester);
    });

    testWidgets('empty list says so', (tester) async {
      final c = _ClientCalls()..rows = [];
      await _openClients(tester, c);
      expect(find.text('No clients yet'), findsOneWidget);
    });

    testWidgets('add needs a name and a good link', (tester) async {
      final c = _ClientCalls();
      await _openClients(tester, c);
      await tester.tap(find.text('Add client'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Add client'));
      await tester.pump();
      expect(find.text('Enter the client name.'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextField, 'Client or brand name'),
        'New Brand',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Website (optional)'),
        'newbrand.com',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Add client'));
      await tester.pump();
      expect(find.text('Start with http:// or https://'), findsOneWidget);
      expect(c.saves, isEmpty);
    });

    testWidgets('adds a client', (tester) async {
      final c = _ClientCalls();
      await _openClients(tester, c);
      await tester.tap(find.text('Add client'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Client or brand name'),
        '  New Brand ',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Add client'));
      await tester.pumpAndSettle();
      expect(c.saves, hasLength(1));
      expect(c.saves.single.$1, isNull);
      expect(c.saves.single.$2['name'], 'New Brand');
      expect(c.saves.single.$2['logo_url'], isNull);
      expect(c.saves.single.$2['is_active'], isTrue);
      expect(find.text('Client added'), findsOneWidget);
    });

    testWidgets('edit keeps its id and old values', (tester) async {
      final c = _ClientCalls();
      await _openClients(tester, c);
      await _menu(tester, 'More for Acme Dental', 'Edit');
      expect(
        tester
            .widget<TextField>(
              find.widgetWithText(TextField, 'Client or brand name'),
            )
            .controller!
            .text,
        'Acme Dental',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Save changes'));
      await tester.pumpAndSettle();
      expect(c.saves.single.$1, 'c1');
      expect(c.saves.single.$2['website'], 'https://acme.example');
      expect(c.saves.single.$2['sort_order'], 2);
    });

    testWidgets('hide sends the name too', (tester) async {
      final c = _ClientCalls();
      await _openClients(tester, c);
      await _menu(tester, 'More for Acme Dental', 'Hide from website');
      expect(c.saves.single.$1, 'c1');
      expect(c.saves.single.$2['name'], 'Acme Dental');
      expect(c.saves.single.$2['is_active'], isFalse);
      expect(find.text('Hidden from the website'), findsOneWidget);
    });

    testWidgets('remove asks first', (tester) async {
      final c = _ClientCalls();
      await _openClients(tester, c);
      await _menu(tester, 'More for Acme Dental', 'Remove');
      expect(find.text('Remove Acme Dental?'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(c.deletes, isEmpty);
      await _menu(tester, 'More for Acme Dental', 'Remove');
      await tester.tap(find.widgetWithText(FilledButton, 'Remove'));
      await tester.pumpAndSettle();
      expect(c.deletes, ['c1']);
    });

    testWidgets('upload fills the logo address', (tester) async {
      final c = _ClientCalls()
        ..picked = PickedLogo(Uint8List.fromList([1, 2, 3]), 'picture.png');
      await _openClients(tester, c);
      await tester.tap(find.text('Add client'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Upload logo'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(c.uploads, ['picture.png']);
      expect(
        tester
            .widget<TextField>(find.widgetWithText(TextField, 'Logo address'))
            .controller!
            .text,
        'https://eydia.in/media/clients/new.png',
      );
    });

    testWidgets('a picture over 4 MB is refused before uploading', (
      tester,
    ) async {
      final c = _ClientCalls()
        ..picked = PickedLogo(Uint8List(4 * 1024 * 1024 + 1), 'big.png');
      await _openClients(tester, c);
      await tester.tap(find.text('Add client'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Upload logo'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('That picture is bigger than 4 MB.'), findsOneWidget);
      expect(c.uploads, isEmpty);
    });

    testWidgets('a failed upload says why and nothing is filled', (
      tester,
    ) async {
      final c = _ClientCalls()
        ..picked = PickedLogo(Uint8List.fromList([1]), 'a.png')
        ..uploadFail = ApiException('The file must be an image.');
      await _openClients(tester, c);
      await tester.tap(find.text('Add client'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Upload logo'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('The file must be an image.'), findsOneWidget);
    });

    testWidgets('backing out of the picker does nothing', (tester) async {
      final c = _ClientCalls();
      await _openClients(tester, c);
      await tester.tap(find.text('Add client'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Upload logo'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(c.uploads, isEmpty);
    });

    testWidgets('a server problem stays in the form', (tester) async {
      final c = _ClientCalls()..failWith = ApiException('Name is taken.');
      await _openClients(tester, c);
      await tester.tap(find.text('Add client'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Client or brand name'),
        'X',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Add client'));
      await tester.pumpAndSettle();
      expect(find.text('Name is taken.'), findsOneWidget);
      expect(find.text('Add a client'), findsOneWidget);
    });

    testWidgets('a logo that cannot load shows the first letter', (
      tester,
    ) async {
      final c = _ClientCalls()
        ..rows = [_client(logo: 'https://invalid.example/none.png')];
      await _openClients(tester, c);
      expect(find.text('A'), findsOneWidget);
    });
  });

  group('work', () {
    testWidgets('groups by category with counts', (tester) async {
      final c = _WorkCalls();
      await _openWork(tester, c);
      expect(find.text('Websites (1)'), findsOneWidget);
      expect(find.text('Meta Ads (1)'), findsOneWidget);
      expect(find.text('Custom Stuff (1)'), findsOneWidget);
      expect(find.text('SEO (0)'), findsNothing);
      expectNoRealErrors(tester);
    });

    testWidgets('add needs a title, a category and good links', (tester) async {
      final c = _WorkCalls();
      await _openWork(tester, c);
      await tester.tap(find.text('Add work').first);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Add work'));
      await tester.pump();
      expect(find.text('Enter a title.'), findsOneWidget);
      await tester.enterText(find.widgetWithText(TextField, 'Title'), 'Proj');
      await tester.enterText(
        find.widgetWithText(
          TextField,
          'Link (live site or case study, optional)',
        ),
        'client.com',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Add work'));
      await tester.pump();
      expect(find.text('Start with http:// or https://'), findsOneWidget);
      expect(c.saves, isEmpty);
    });

    testWidgets('the first suggested category is chosen, chips change it', (
      tester,
    ) async {
      final c = _WorkCalls();
      await _openWork(tester, c);
      await tester.tap(find.text('Add work').first);
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextField>(find.widgetWithText(TextField, 'Category'))
            .controller!
            .text,
        'Websites',
      );
      await tester.tap(find.widgetWithText(ChoiceChip, 'SEO'));
      await tester.pump();
      await tester.enterText(find.widgetWithText(TextField, 'Title'), 'Ranked');
      await tester.tap(find.widgetWithText(FilledButton, 'Add work'));
      await tester.pumpAndSettle();
      expect(c.saves.single.$2['category'], 'SEO');
      expect(c.saves.single.$2['title'], 'Ranked');
      expect(c.saves.single.$2['link'], isNull);
      expect(find.text('Work added'), findsOneWidget);
    });

    testWidgets('a typed category is kept', (tester) async {
      final c = _WorkCalls();
      await _openWork(tester, c);
      await tester.tap(find.text('Add work').first);
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Title'), 'T');
      await tester.enterText(
        find.widgetWithText(TextField, 'Category'),
        'Podcasts',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Add work'));
      await tester.pumpAndSettle();
      expect(c.saves.single.$2['category'], 'Podcasts');
    });

    testWidgets('edit keeps its id', (tester) async {
      final c = _WorkCalls();
      await _openWork(tester, c);
      await _menu(tester, 'More for Realty site', 'Edit');
      await tester.enterText(
        find.widgetWithText(TextField, 'Title'),
        'Realty site v2',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Save changes'));
      await tester.pumpAndSettle();
      expect(c.saves.single.$1, 'w1');
      expect(c.saves.single.$2['title'], 'Realty site v2');
      expect(c.saves.single.$2['description'], 'Built it');
    });

    testWidgets('hide and remove', (tester) async {
      final c = _WorkCalls();
      await _openWork(tester, c);
      await _menu(tester, 'More for Ad campaign', 'Hide from website');
      expect(c.saves.single.$1, 'w2');
      expect(c.saves.single.$2['is_active'], isFalse);
      expect(c.saves.single.$2['title'], 'Ad campaign');
      await _menu(tester, 'More for Ad campaign', 'Remove');
      await tester.tap(find.widgetWithText(FilledButton, 'Remove'));
      await tester.pumpAndSettle();
      expect(c.deletes, ['w2']);
    });

    testWidgets('empty list says so', (tester) async {
      final c = _WorkCalls()..rows = [];
      await _openWork(tester, c);
      expect(find.text('No work yet'), findsOneWidget);
    });

    testWidgets('forms fit a small phone with big text', (tester) async {
      ignoreFontErrors();
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final c = _WorkCalls();
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(320, 640),
              textScaler: TextScaler.linear(1.5),
            ),
            child: AdminWorkScreen(actions: c.actions),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump(const Duration(milliseconds: 600));
      await tester.tap(find.text('Add work').first);
      await tester.pumpAndSettle();
      expectNoRealErrors(tester);
    });
  });
}
