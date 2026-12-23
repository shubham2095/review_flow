import 'package:flutter_test/flutter_test.dart';
import 'package:review_flow/models/gbp_models.dart';
import 'package:review_flow/services/location_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The shape of GET /gbp/overview since the plan location slots (web repo,
/// GbpController::overview). A connected location is visible; one that holds
/// no slot is hidden, or visible but `locked`.
Map<String, dynamic> _overview({
  int? max = 2,
  List<Map<String, dynamic>>? locations,
  List<Map<String, dynamic>>? hidden,
}) => {
  'max_locations': max,
  'location_limit': max,
  'slots_used': 1,
  'slots_connected': 1,
  'slots_available': max == null ? null : max - 1,
  'locations':
      locations ??
      [
        {
          'id': 'l1',
          'name': 'Main branch',
          'total_reviews': 12,
          'avg_rating': 4.5,
          'connected': true,
          'reserved': false,
          'slot_no': 1,
          'can_connect': true,
          'locked': false,
        },
      ],
  'hidden_locations':
      hidden ??
      [
        {
          'id': 'l2',
          'name': 'Second branch',
          'review_count': 3,
          'connected': false,
          'reserved': false,
          'slot_no': null,
          'can_connect': true,
          'locked': true,
        },
      ],
  'stats': {'total_reviews': 12, 'average_rating': 4.5},
  'summary': {'posts': 2, 'photos': 1},
};

void main() {
  group('GbpLocation slot fields', () {
    test('a connected location is usable and carries its slot', () {
      final l = GbpLocation.fromJson({
        'id': 'l1',
        'name': 'Main',
        'connected': true,
        'slot_no': 1,
        'can_connect': true,
        'locked': false,
      });
      expect(l.connected, isTrue);
      expect(l.slotNo, 1);
      expect(l.canConnect, isTrue);
      expect(l.usable, isTrue);
    });

    test('a locked location is not usable', () {
      final l = GbpLocation.fromJson({
        'id': 'l2',
        'name': 'Second',
        'connected': false,
        'locked': true,
        'can_connect': false,
      });
      expect(l.connected, isFalse);
      expect(l.locked, isTrue);
      expect(l.usable, isFalse);
      expect(l.slotNo, isNull);
    });

    test('a reserved slot is read, and still does not make it usable', () {
      final l = GbpLocation.fromJson({
        'id': 'l3',
        'name': 'Third',
        'connected': false,
        'reserved': true,
        'slot_no': 2,
        'can_connect': true,
        'locked': true,
      });
      expect(l.reserved, isTrue);
      expect(l.slotNo, 2);
      expect(l.canConnect, isTrue);
      expect(l.usable, isFalse);
    });

    test(
      'a list without slot fields (GET /gbp/locations) is read as connected',
      () {
        final l = GbpLocation.fromJson({
          'id': 'l4',
          'name': 'Fourth',
          'is_hidden': false,
        });
        expect(l.connected, isTrue);
        expect(l.locked, isFalse);
        expect(l.usable, isTrue);
      },
    );

    test('slot numbers sent as strings are read', () {
      final l = GbpLocation.fromJson({'id': 'l5', 'name': 'x', 'slot_no': '3'});
      expect(l.slotNo, 3);
    });
  });

  group('GbpOverview slots', () {
    test('limit, used and free slots are read', () {
      final o = GbpOverview.fromJson(_overview());
      expect(o.maxLocations, 2);
      expect(o.slotsUsed, 1);
      expect(o.slotsConnected, 1);
      expect(o.slotsAvailable, 1);
      expect(o.locations.single.usable, isTrue);
      final hidden = o.hiddenLocations.single;
      expect(hidden.isHidden, isTrue);
      expect(hidden.usable, isFalse);
      expect(hidden.canConnect, isTrue);
    });

    test('no limit on the plan is null, not zero', () {
      final o = GbpOverview.fromJson(_overview(max: null));
      expect(o.maxLocations, isNull);
      expect(o.slotsAvailable, isNull);
    });

    test('an older response without slot fields still reads', () {
      final o = GbpOverview.fromJson({
        'locations': [
          {'id': 'a', 'name': 'A'},
        ],
        'stats': <String, dynamic>{},
        'summary': <String, dynamic>{},
      });
      expect(o.maxLocations, isNull);
      expect(o.slotsUsed, 0);
      expect(o.locations.single.usable, isTrue);
    });
  });

  group('LocationStore only offers usable locations', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });
    tearDown(LocationStore.clear);

    test('a locked location is left out of the switcher list', () async {
      final o = GbpOverview.fromJson(
        _overview(
          locations: [
            {'id': 'l1', 'name': 'Main', 'connected': true, 'locked': false},
            {'id': 'l2', 'name': 'Other', 'connected': false, 'locked': true},
          ],
        ),
      );
      await LocationStore.setLocations(o.locations);
      expect(LocationStore.locations.value.map((l) => l.id), ['l1']);
    });

    test('a chosen location that became locked falls back to all', () async {
      await LocationStore.setLocations([
        GbpLocation(id: 'l1', name: 'Main'),
        GbpLocation(id: 'l2', name: 'Other'),
      ]);
      await LocationStore.select('l2');
      expect(LocationStore.selectedId.value, 'l2');

      await LocationStore.setLocations([
        GbpLocation(id: 'l1', name: 'Main'),
        GbpLocation(id: 'l2', name: 'Other', connected: false, locked: true),
      ]);
      expect(LocationStore.selectedId.value, isNull);
      expect(LocationStore.locations.value.map((l) => l.id), ['l1']);
    });

    test('ordinary locations are all kept', () async {
      await LocationStore.setLocations([
        GbpLocation(id: 'a', name: 'A'),
        GbpLocation(id: 'b', name: 'B'),
      ]);
      expect(LocationStore.locations.value, hasLength(2));
    });
  });
}
