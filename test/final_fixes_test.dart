import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:review_flow/models/account_models.dart';
import 'package:review_flow/screens/automation_screen.dart';
import 'package:review_flow/services/bulk_numbers_import.dart';
import 'package:review_flow/services/contact_import.dart';
import 'package:review_flow/services/location_store.dart';
import 'package:review_flow/services/push_service.dart';
import 'package:review_flow/widgets/brand_kit_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'test_helpers.dart';

AutomationData _auto({
  String tagline = '',
  String phone = '',
  String logo = '',
}) => AutomationData.fromJson({
  'automation': {
    'auto_review_replies': false,
    'auto_posts': false,
    'auto_photos': false,
    'qr_review_assist': false,
    'reply_tone': 'Friendly',
    'post_frequency_days': 3,
    'post_queue_target': 4,
    'posts_per_week': 2,
    'last_run_at': null,
  },
  'business': 'Shop',
  'has_location': true,
  'brand': {'tagline': tagline, 'phone': phone, 'logo_url': logo},
  'review_url': 'https://g.page/r/abc',
  'assist_url': null,
  'assist_url_preview': 'https://eydia.in/review/shop',
});

void _view(WidgetTester tester) {
  ignoreFontErrors();
  tester.view.physicalSize = const Size(420, 2600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Brand Kit follows the location', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      LocationStore.selectedId.value = null;
    });
    tearDown(() => LocationStore.selectedId.value = null);

    Future<List<(Map<String, dynamic>, String?)>> open(
      WidgetTester tester, {
      Future<AutomationData> Function(Map<String, dynamic>, String?)? save,
    }) async {
      _view(tester);
      final saves = <(Map<String, dynamic>, String?)>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AutomationScreen(
              // B answers a moment later, as the server does: the screen is
              // drawn in between.
              load: (loc) => loc == 'loc-b'
                  ? Future.delayed(
                      const Duration(milliseconds: 200),
                      () =>
                          _auto(tagline: 'B tagline', phone: '+91 22222 22222'),
                    )
                  : Future.value(
                      _auto(tagline: 'A tagline', phone: '+91 11111 11111'),
                    ),
              save: (body, loc) async {
                saves.add((body, loc));
                return save != null
                    ? save(body, loc)
                    : _auto(tagline: 'A saved');
              },
              pickLogo: () async =>
                  PickedLogo(Uint8List.fromList([1]), 'l.png'),
              uploadLogo: (l) async => (url: 'https://x/new.png', path: 'p'),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      return saves;
    }

    testWidgets('after a switch the form shows the new location, and Save '
        'writes it there', (tester) async {
      final saves = await open(tester);
      expect(find.widgetWithText(TextField, 'A tagline'), findsOneWidget);
      // Something typed for A must not follow the person to B.
      await tester.enterText(
        find.widgetWithText(TextField, 'A tagline'),
        'typed for A',
      );

      LocationStore.selectedId.value = 'loc-b';
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      // The other location is not on screen while B loads.
      expect(find.widgetWithText(TextField, 'typed for A'), findsNothing);
      await tester.pump(const Duration(milliseconds: 800));
      expect(find.widgetWithText(TextField, 'B tagline'), findsOneWidget);
      expect(find.widgetWithText(TextField, '+91 22222 22222'), findsOneWidget);
      expect(find.text('A tagline'), findsNothing);

      await tester.ensureVisible(find.text('Save brand kit'));
      await tester.tap(find.text('Save brand kit'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(saves, hasLength(1));
      expect(saves.single.$2, 'loc-b');
      final brand = saves.single.$1['brand'] as Map;
      expect(brand['tagline'], 'B tagline');
      expect(brand['phone'], '+91 22222 22222');
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('a save for A that answers after the switch is not applied', (
      tester,
    ) async {
      final late = Completer<AutomationData>();
      await open(
        tester,
        save: (body, loc) => loc == null ? late.future : Future.value(_auto()),
      );
      await tester.ensureVisible(find.text('Save brand kit'));
      await tester.tap(find.text('Save brand kit'));
      await tester.pump();

      LocationStore.selectedId.value = 'loc-b';
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.widgetWithText(TextField, 'B tagline'), findsOneWidget);

      late.complete(_auto(tagline: 'A answer', phone: '+91 99999 99999'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.widgetWithText(TextField, 'B tagline'), findsOneWidget);
      expect(find.text('A answer'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('a new logo still does not wipe what is being typed', (
      tester,
    ) async {
      await open(
        tester,
        save: (body, loc) async =>
            _auto(tagline: 'A tagline', logo: 'https://x/new.png'),
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'A tagline'),
        'Half typed offer',
      );
      await tester.ensureVisible(find.text('Upload logo'));
      await tester.tap(find.text('Upload logo'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(
        find.widgetWithText(TextField, 'Half typed offer'),
        findsOneWidget,
      );
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
    });
  });

  group('bulk import reads quoted cells and finds the phone column', () {
    test('a quoted name with a comma does not drop the row', () {
      expect(
        numbersFromFileText('name,phone\n"Sharma, Rahul",919876543210\n'),
        ['919876543210'],
      );
    });

    test('the same with semicolons and with tabs', () {
      expect(
        numbersFromFileText('name;phone\n"Sharma; Rahul";919876543210\n'),
        ['919876543210'],
      );
      expect(
        numbersFromFileText('name\tphone\n"Sharma\tRahul"\t919876543210\n'),
        ['919876543210'],
      );
    });

    test('a column like "WhatsApp opt-in" before Phone is not the only one '
        'read', () {
      expect(
        numbersFromFileText(
          'Name,WhatsApp opt-in,Phone\n'
          'Rahul,yes,919876543210\n'
          'Priya,no,919812345678\n',
        ),
        ['919876543210', '919812345678'],
      );
    });

    test('a phone column that has numbers is still the only one read', () {
      expect(numbersFromFileText('phone,order\n919876543210,9988776655\n'), [
        '919876543210',
      ]);
    });

    test('the splitter is the one the contacts import uses', () {
      expect(splitCsvLine('"a, b",c'), ['a, b', 'c']);
    });
  });

  group('a push token that could not be deleted is deleted later', () {
    final realServer = PushService.serverDelete;
    final realDevice = PushService.deviceTokenDelete;
    late int deviceCalls;
    late bool offline;

    setUp(() {
      deviceCalls = 0;
      offline = true;
      PushService.serverDelete = (t) async {};
      PushService.deviceTokenDelete = () async {
        deviceCalls++;
        if (offline) throw const SocketException('offline');
      };
      SharedPreferences.setMockInitialValues({'push_token': 'tok'});
    });
    tearDown(() {
      PushService.serverDelete = realServer;
      PushService.deviceTokenDelete = realDevice;
    });

    test('a failed delete sets the flag', () async {
      expect(await PushService.deletePending(), isFalse);
      await PushService.unregister();
      expect(deviceCalls, 1);
      expect(await PushService.deletePending(), isTrue);
    });

    test('a timeout counts as a failure too', () async {
      PushService.deviceTokenDelete = () async => throw TimeoutException('x');
      await PushService.forgetDevice();
      expect(await PushService.deletePending(), isTrue);
    });

    test('the next start retries it, and success clears the flag', () async {
      await PushService.unregister();
      expect(await PushService.deletePending(), isTrue);

      // Still offline: tried again, flag stays.
      await PushService.retryPendingDelete();
      expect(deviceCalls, 2);
      expect(await PushService.deletePending(), isTrue);

      offline = false;
      await PushService.retryPendingDelete();
      expect(deviceCalls, 3);
      expect(await PushService.deletePending(), isFalse);

      // Nothing waiting: nothing is called.
      await PushService.retryPendingDelete();
      expect(deviceCalls, 3);
    });

    test('a delete that works never sets the flag', () async {
      offline = false;
      await PushService.unregister();
      expect(await PushService.deletePending(), isFalse);
    });
  });
}
