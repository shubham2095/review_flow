import 'package:http/http.dart' as http;

/// A place found in what someone pasted: a Google Maps link or "lat, lng".
class MapPoint {
  const MapPoint(this.latitude, this.longitude, {this.name = ''});

  final double latitude;
  final double longitude;

  /// The place name when the link carried one ("/place/Sharma+Sweets/").
  final String name;
}

final _plainPair = RegExp(
  r'^\s*\(?\s*(-?\d{1,2}(?:\.\d+)?)\s*°?\s*[,;\s]\s*(-?\d{1,3}(?:\.\d+)?)\s*°?\s*\)?\s*$',
);
final _pin = RegExp(r'!3d(-?\d+(?:\.\d+)?)!4d(-?\d+(?:\.\d+)?)');
final _view = RegExp(r'@(-?\d+(?:\.\d+)?),(-?\d+(?:\.\d+)?)');
final _queryPair = RegExp(r'^\s*(-?\d+(?:\.\d+)?)\s*,\s*(-?\d+(?:\.\d+)?)\s*$');
final _url = RegExp(r'https?://\S+', caseSensitive: false);

/// Query parameters Google Maps links keep the point in.
const _pointKeys = ['q', 'query', 'll', 'destination', 'daddr', 'center'];

MapPoint? _make(String lat, String lng, {String name = ''}) {
  final a = double.tryParse(lat);
  final b = double.tryParse(lng);
  if (a == null || b == null) return null;
  if (a < -90 || a > 90 || b < -180 || b > 180) return null;
  return MapPoint(a, b, name: name);
}

String _decoded(String s) {
  try {
    return Uri.decodeFull(s);
  } catch (_) {
    return s;
  }
}

/// The place in a full Google Maps link, if it carries one: the pin
/// (`!3d..!4d..`) first, then a point in the address (`?q=lat,lng`), then the
/// map's centre (`@lat,lng`).
MapPoint? _fromLink(String link) {
  final text = _decoded(link);
  final uri = Uri.tryParse(link);

  var name = '';
  if (uri != null) {
    final segments = uri.pathSegments;
    final i = segments.indexOf('place');
    if (i >= 0 && i + 1 < segments.length) {
      final raw = segments[i + 1].replaceAll('+', ' ').trim();
      if (raw.isNotEmpty && !_queryPair.hasMatch(raw)) name = raw;
    }
  }

  final pin = _pin.firstMatch(text);
  if (pin != null) return _make(pin[1]!, pin[2]!, name: name);

  if (uri != null) {
    for (final key in _pointKeys) {
      final value = uri.queryParameters[key];
      if (value == null) continue;
      final m = _queryPair.firstMatch(value);
      if (m != null) return _make(m[1]!, m[2]!, name: name);
    }
  }

  final view = _view.firstMatch(text);
  if (view != null) return _make(view[1]!, view[2]!, name: name);
  return null;
}

/// The place in [input]: "19.0760, 72.8777", or a Google Maps link that has
/// the point in it. Null when there is none (for example a short link, see
/// [mapPointFromInput]).
MapPoint? parseMapPoint(String input) {
  final text = input.trim();
  if (text.isEmpty) return null;

  final plain = _plainPair.firstMatch(text);
  if (plain != null) return _make(plain[1]!, plain[2]!);

  final link = _url.firstMatch(text)?.group(0);
  return link == null ? null : _fromLink(link);
}

/// A share link that only becomes a full address after redirects
/// (maps.app.goo.gl/..., goo.gl/maps/...).
bool isShortMapsLink(String input) {
  final link = _url.firstMatch(input.trim())?.group(0);
  final host = link == null ? null : Uri.tryParse(link)?.host.toLowerCase();
  return host != null && (host == 'goo.gl' || host.endsWith('.goo.gl'));
}

/// Follows a short link and returns the full address it leads to, or null
/// when it cannot be reached.
Future<String?> resolveMapsLink(String url, {http.Client? client}) async {
  final c = client ?? http.Client();
  try {
    final request = http.Request('GET', Uri.parse(url))
      ..followRedirects = true
      ..maxRedirects = 6;
    final response = await c.send(request).timeout(const Duration(seconds: 10));
    await response.stream.drain<void>();
    if (response is http.BaseResponseWithUrl) {
      return (response as http.BaseResponseWithUrl).url.toString();
    }
    return response.request?.url.toString();
  } catch (_) {
    return null;
  } finally {
    if (client == null) c.close();
  }
}

/// Like [parseMapPoint], and follows a short link when that is what was
/// pasted. [resolve] is replaceable in tests.
Future<MapPoint?> mapPointFromInput(
  String input, {
  Future<String?> Function(String url)? resolve,
}) async {
  final direct = parseMapPoint(input);
  if (direct != null) return direct;
  if (!isShortMapsLink(input)) return null;
  final link = _url.firstMatch(input.trim())!.group(0)!;
  final full = await (resolve ?? resolveMapsLink)(link);
  return full == null ? null : parseMapPoint(full);
}
