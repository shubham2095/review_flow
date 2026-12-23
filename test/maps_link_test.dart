import 'package:flutter_test/flutter_test.dart';
import 'package:review_flow/services/maps_link.dart';

void main() {
  group('parseMapPoint: coordinates', () {
    test('plain pairs', () {
      final p = parseMapPoint('19.0760, 72.8777')!;
      expect(p.latitude, 19.076);
      expect(p.longitude, 72.8777);
      expect(p.name, '');
      expect(parseMapPoint('19.0760 72.8777'), isNotNull);
      expect(parseMapPoint('19.0760;72.8777'), isNotNull);
      expect(parseMapPoint('(19.076, 72.8777)'), isNotNull);
      expect(parseMapPoint('19.076° , 72.8777°'), isNotNull);
    });

    test('south and west are negative', () {
      final p = parseMapPoint('-33.8688, 151.2093')!;
      expect(p.latitude, -33.8688);
      final w = parseMapPoint('40.7128, -74.0060')!;
      expect(w.longitude, -74.006);
    });

    test('out of range or not a point', () {
      expect(parseMapPoint('95.0, 72.0'), isNull);
      expect(parseMapPoint('19.0, 190.0'), isNull);
      expect(parseMapPoint('hello'), isNull);
      expect(parseMapPoint(''), isNull);
      expect(parseMapPoint('   '), isNull);
      expect(parseMapPoint('12345'), isNull);
    });
  });

  group('parseMapPoint: Google Maps links', () {
    test('a place link: the pin wins over the map centre', () {
      const link =
          'https://www.google.com/maps/place/Sharma+Sweets/@19.0800,72.8800,17z/'
          'data=!3m1!4b1!4m6!3m5!1s0x0:0x0!8m2!3d19.0760!4d72.8777';
      final p = parseMapPoint(link)!;
      expect(p.latitude, 19.076);
      expect(p.longitude, 72.8777);
      expect(p.name, 'Sharma Sweets');
    });

    test('a link with only the map centre', () {
      final p = parseMapPoint(
        'https://www.google.com/maps/@19.0760,72.8777,15z',
      )!;
      expect(p.latitude, 19.076);
      expect(p.longitude, 72.8777);
    });

    test('query styles', () {
      for (final link in [
        'https://maps.google.com/?q=19.0760,72.8777',
        'https://www.google.com/maps?q=19.0760%2C72.8777',
        'https://www.google.com/maps/search/?api=1&query=19.0760,72.8777',
        'https://maps.google.com/maps?ll=19.0760,72.8777&z=14',
        'https://www.google.com/maps/dir/?api=1&destination=19.0760,72.8777',
      ]) {
        final p = parseMapPoint(link);
        expect(p, isNotNull, reason: link);
        expect(p!.latitude, 19.076, reason: link);
        expect(p.longitude, 72.8777, reason: link);
      }
    });

    test('a link inside a longer message', () {
      final p = parseMapPoint(
        'Our shop is here https://maps.google.com/?q=19.0760,72.8777 see you!',
      );
      expect(p, isNotNull);
      expect(p!.latitude, 19.076);
    });

    test('a link with no point in it', () {
      expect(
        parseMapPoint('https://www.google.com/maps/place/Sharma+Sweets'),
        isNull,
      );
      expect(parseMapPoint('https://example.com/page'), isNull);
    });

    test('a place name that is itself coordinates is not used as a name', () {
      final p = parseMapPoint(
        'https://www.google.com/maps/place/19.0760,72.8777/@19.076,72.8777,17z',
      )!;
      expect(p.name, '');
    });
  });

  group('short links', () {
    test('which links are short', () {
      expect(isShortMapsLink('https://maps.app.goo.gl/AbC123'), isTrue);
      expect(isShortMapsLink('https://goo.gl/maps/AbC123'), isTrue);
      expect(isShortMapsLink('look: https://maps.app.goo.gl/x'), isTrue);
      expect(isShortMapsLink('https://www.google.com/maps/@1,2,3z'), isFalse);
      expect(isShortMapsLink('19.07, 72.87'), isFalse);
      expect(isShortMapsLink(''), isFalse);
    });

    test('a short link is followed to the full address', () async {
      String? asked;
      final p = await mapPointFromInput(
        'https://maps.app.goo.gl/AbC123',
        resolve: (url) async {
          asked = url;
          return 'https://www.google.com/maps/place/Our+Shop/@19.07,72.87,17z/'
              'data=!3d19.0760!4d72.8777';
        },
      );
      expect(asked, 'https://maps.app.goo.gl/AbC123');
      expect(p!.latitude, 19.076);
      expect(p.name, 'Our Shop');
    });

    test('a short link that cannot be opened is null', () async {
      final p = await mapPointFromInput(
        'https://maps.app.goo.gl/AbC123',
        resolve: (url) async => null,
      );
      expect(p, isNull);
    });

    test('a link that already has the point is not followed', () async {
      var called = false;
      final p = await mapPointFromInput(
        '19.0760, 72.8777',
        resolve: (url) async {
          called = true;
          return null;
        },
      );
      expect(p, isNotNull);
      expect(called, isFalse);
    });

    test('text that is not a link is never followed', () async {
      var called = false;
      final p = await mapPointFromInput(
        'somewhere in Mumbai',
        resolve: (url) async {
          called = true;
          return null;
        },
      );
      expect(p, isNull);
      expect(called, isFalse);
    });
  });
}
