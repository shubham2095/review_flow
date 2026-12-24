import 'package:flutter_web_auth_2/flutter_web_auth_2.dart';

import '../models/gbp_models.dart';
import 'api_service.dart';

enum GbpConnectStatus { success, cancelled, invalidState, tokenFailed }

class ReplyDraft {
  ReplyDraft({
    required this.draft,
    required this.source,
    required this.credits,
  });

  final String draft;
  final String source;
  final int credits;

  bool get isAi => source == 'ai';
}

/// Calls for the Google Business Profile module (/gbp/*).
class GbpService {
  GbpService._();

  static final _api = ApiService.instance;

  static Future<GbpOverview> overview() async =>
      GbpOverview.fromJson(await _api.get('/gbp/overview'));

  /// Opens Google's consent screen in a secure browser tab. The backend sends the
  /// browser back to eydia://gbp-connected?status=..., which returns control here.
  static Future<GbpConnectStatus> connectGoogle() async {
    final res = await _api.get('/gbp/connect?mobile=1');
    final url = asStr(res['url']);
    if (url.isEmpty) {
      throw ApiException('Could not start the Google connection.');
    }

    final String result;
    try {
      result = await FlutterWebAuth2.authenticate(
        url: url,
        callbackUrlScheme: 'eydia',
      );
    } catch (_) {
      // The user closed the browser tab or the OS cancelled the flow.
      return GbpConnectStatus.cancelled;
    }

    switch (Uri.parse(result).queryParameters['status']) {
      case 'success':
        return GbpConnectStatus.success;
      case 'invalid_state':
        return GbpConnectStatus.invalidState;
      case 'token_failed':
        return GbpConnectStatus.tokenFailed;
      default:
        return GbpConnectStatus.cancelled;
    }
  }

  /// Pulls locations and reviews from Google. Can take a while on big accounts.
  static Future<GbpSyncResult> sync() async =>
      GbpSyncResult.fromJson(await _api.post('/gbp/sync', timeout: kAiTimeout));

  /// Lightweight location list (the full overview is much heavier). Hidden
  /// locations are included with isHidden set; callers filter as needed.
  static Future<List<GbpLocation>> locations() async {
    final res = await _api.get('/gbp/locations');
    return asMaps(res['locations']).map(GbpLocation.fromJson).toList();
  }

  static String _line(Map<String, dynamic> res, String fallback) {
    final text = asStr(res['message']);
    return text.isEmpty ? fallback : text;
  }

  /// Puts a location into one of the plan's slots. Free, but the plan's limit
  /// applies: the server answers 422 with code `limit_reached` when no slot is
  /// free or when the slot belongs to another location.
  static Future<String> connectLocation(String id) async => _line(
    await _api.post('/gbp/locations/$id/connect'),
    'Location connected.',
  );

  /// Takes a location out of use. Its slot stays reserved for that same
  /// location; nothing is deleted.
  static Future<String> disconnectLocation(String id) async => _line(
    await _api.post('/gbp/locations/$id/disconnect'),
    'Location disconnected.',
  );

  /// Keeps this location and PERMANENTLY removes every other one with their
  /// reviews, posts and photos (they are not pulled back by a later sync).
  /// Needs an active plan.
  static Future<String> keepOnlyLocation(String id) async => _line(
    await _api.post('/gbp/locations/$id/only'),
    'Only this location is kept.',
  );

  /// PERMANENTLY removes one location with its reviews, posts and photos. A
  /// later sync does not bring it back. Needs an active plan.
  static Future<String> removeLocation(String id) async =>
      _line(await _api.delete('/gbp/locations/$id'), 'Location removed.');

  /// Drops the Google connection AND every location synced from it, with their
  /// reviews, posts and photos. Free.
  static Future<String> disconnectGoogle() async => _line(
    await _api.delete('/gbp/connection'),
    'Google Business Profile disconnected.',
  );

  /// The generated website of a location, or null when none was made yet.
  static Future<BusinessSite?> siteStatus({String? locationId}) async {
    final q = locationId == null ? '' : '?location=$locationId';
    final site = (await _api.get('/gbp/site$q'))['site'];
    return site is Map<String, dynamic> ? BusinessSite.fromJson(site) : null;
  }

  /// Builds (or rebuilds) the website from the location's Business Info.
  /// Needs an active plan that includes Google.
  static Future<BusinessSite> generateSite({String? locationId}) async {
    final q = locationId == null ? '' : '?location=$locationId';
    final res = await _api.post('/gbp/site/generate$q', timeout: kAiTimeout);
    return BusinessSite.fromJson(asMap(res['site']));
  }

  /// Connection status, including the Google account and whether to reconnect.
  static Future<GbpConnection> connection() async =>
      GbpConnection.fromJson(await _api.get('/gbp/connection'));

  static String _pageQuery({
    required int page,
    required int perPage,
    String? locationId,
    Map<String, String> extra = const {},
  }) {
    return Uri(
      queryParameters: {
        'page': '$page',
        'per_page': '$perPage',
        'location': ?locationId,
        ...extra,
      },
    ).query;
  }

  /// One page of reviews, newest first. [rating] and [unreplied] filter on the server.
  static Future<PagedResult<GbpReview>> reviewsPage({
    required int page,
    int perPage = 30,
    String? locationId,
    bool unreplied = false,
    int? rating,
  }) async {
    final query = _pageQuery(
      page: page,
      perPage: perPage,
      locationId: locationId,
      extra: {
        if (unreplied) 'unreplied': '1',
        if (rating != null) 'rating': '$rating',
      },
    );
    final res = await _api.get('/gbp/reviews?$query');
    final items = asMaps(res['reviews']).map(GbpReview.fromJson).toList();
    return PagedResult(
      items,
      PageMeta.fromJson(asMap(res['meta']), fallbackTotal: items.length),
    );
  }

  /// Posts the reply to Google and stores it. Returns the updated review.
  static Future<GbpReview> replyToReview(String id, String reply) async {
    final res = await _api.post(
      '/gbp/reviews/$id/reply',
      body: {'reply': reply},
      timeout: kAiTimeout,
    );
    return GbpReview.fromJson(asMap(res['review']));
  }

  /// AI draft for a review. Costs credits; the server falls back to a template
  /// when AI is unavailable (source == 'fallback', no credits charged).
  static Future<ReplyDraft> suggestReply(String id) async {
    final res = await _api.post(
      '/gbp/reviews/$id/suggest',
      timeout: kAiTimeout,
    );
    return ReplyDraft(
      draft: asStr(res['draft']),
      source: asStr(res['source']),
      credits: asInt(res['credits']),
    );
  }

  // ---- Posts ----

  static String _locationQuery(String? id) => id == null ? '' : '?location=$id';

  static Future<PagedResult<GbpPost>> postsPage({
    required int page,
    int perPage = 20,
    String? locationId,
  }) async {
    final res = await _api.get(
      '/gbp/posts?${_pageQuery(page: page, perPage: perPage, locationId: locationId)}',
    );
    final items = asMaps(res['posts']).map(GbpPost.fromJson).toList();
    return PagedResult(
      items,
      PageMeta.fromJson(asMap(res['meta']), fallbackTotal: items.length),
    );
  }

  static Future<GbpPost> createPost(Map<String, dynamic> body) async {
    final res = await _api.post('/gbp/posts', body: body);
    return GbpPost.fromJson(asMap(res['post']));
  }

  static Future<GbpPost> updatePost(
    String id,
    Map<String, dynamic> body,
  ) async {
    final res = await _api.put('/gbp/posts/$id', body: body);
    return GbpPost.fromJson(asMap(res['post']));
  }

  /// Pushes the post to Google. Throws (502) with Google's reason if it refuses.
  static Future<GbpPost> publishPost(String id) async {
    final res = await _api.post('/gbp/posts/$id/publish', timeout: kAiTimeout);
    return GbpPost.fromJson(asMap(res['post']));
  }

  static Future<void> deletePost(String id) async {
    await _api.delete('/gbp/posts/$id');
  }

  static Future<AiText> generatePostText({
    required String topic,
    required String type,
    String? locationId,
    String? imageUrl,
  }) async {
    final res = await _api.post(
      '/gbp/posts/generate',
      body: {
        'topic': topic,
        'type': type,
        'location': ?locationId,
        if (imageUrl != null && imageUrl.isNotEmpty) 'image_url': imageUrl,
      },
      timeout: kAiTimeout,
    );
    return AiText(
      text: asStr(res['text']),
      source: asStr(res['source']),
      credits: asInt(res['credits']),
    );
  }

  /// AI content plan: creates [count] scheduled posts. Images make it much slower.
  static Future<({int created, String message, int credits})> autoPlan({
    String? locationId,
    required int count,
    required int cadenceDays,
    required bool withImages,
    String? theme,
  }) async {
    final res = await _api.post(
      '/gbp/posts/auto-plan',
      body: {
        'location': ?locationId,
        'count': count,
        'cadence_days': cadenceDays,
        'with_images': withImages,
        if (theme != null && theme.isNotEmpty) 'theme': theme,
      },
      timeout: const Duration(seconds: 240),
    );
    return (
      created: asInt(res['created']),
      message: asStr(res['message']),
      credits: asInt(res['credits']),
    );
  }

  // ---- Insights, audit, optimize, assistant ----

  /// The period of an insights call: a custom range (both days, a single day
  /// is start == end) or the last [days] days.
  static String insightsPeriodQuery({
    required int days,
    DateTime? start,
    DateTime? end,
    String? locationId,
  }) {
    String day(DateTime d) =>
        '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    final period = start != null && end != null
        ? 'start=${day(start)}&end=${day(end)}'
        : 'days=$days';
    return '$period${locationId == null ? '' : '&location=$locationId'}';
  }

  static Future<InsightsData> insights({
    required int days,
    DateTime? start,
    DateTime? end,
    String? locationId,
  }) async {
    final q = insightsPeriodQuery(
      days: days,
      start: start,
      end: end,
      locationId: locationId,
    );
    return InsightsData.fromJson(await _api.get('/gbp/insights?$q'));
  }

  static Future<List<int>> insightsCsv({
    required int days,
    DateTime? start,
    DateTime? end,
    String? locationId,
  }) {
    final q = insightsPeriodQuery(
      days: days,
      start: start,
      end: end,
      locationId: locationId,
    );
    return _api.getBytes('/gbp/insights/export?$q');
  }

  static Future<GbpHealth> health() async =>
      GbpHealth.fromJson(await _api.get('/gbp/health'));

  /// One-click optimization plan. Costs credits when the AI answers.
  static Future<OptimizeResult> optimize() async => OptimizeResult.fromJson(
    await _api.post('/gbp/optimize', timeout: kAiTimeout),
  );

  static Future<AiText> assistantChat(String message) async {
    final res = await _api.post(
      '/assistant/chat',
      body: {'message': message},
      timeout: kAiTimeout,
    );
    return AiText(
      text: asStr(res['answer']),
      source: asStr(res['source']),
      credits: asInt(res['credits']),
    );
  }

  // ---- Business profile ----

  /// The profile plus whether Google is connected and the highlight groups the
  /// server offers on the More tab.
  static Future<
    ({BusinessProfile profile, bool connected, List<String> groups})
  >
  profileFull({String? locationId}) async {
    final res = await _api.get('/gbp/profile${_locationQuery(locationId)}');
    return (
      profile: BusinessProfile.fromJson(asMap(res['profile'])),
      connected: res['connected'] == true,
      groups: [
        for (final g
            in res['attribute_groups'] is List
                ? res['attribute_groups'] as List
                : const [])
          g.toString(),
      ],
    );
  }

  /// AI regenerates description, highlights, keywords and service area. It
  /// REPLACES what was there. [changed] names the parts that were rewritten.
  static Future<
    ({
      BusinessProfile profile,
      List<String> changed,
      bool syncedToGoogle,
      String message,
      int credits,
    })
  >
  autoSetupProfile({String? locationId}) async {
    final res = await _api.post(
      '/gbp/profile/auto-setup${_locationQuery(locationId)}',
      timeout: kAiTimeout,
    );
    return (
      profile: BusinessProfile.fromJson(asMap(res['profile'])),
      changed: [
        for (final c
            in res['changed'] is List ? res['changed'] as List : const [])
          c.toString(),
      ],
      syncedToGoogle: res['synced_to_google'] == true,
      message: asStr(res['message']),
      credits: asInt(res['credits']),
    );
  }

  static Future<BusinessProfile> profile({String? locationId}) async {
    final res = await _api.get('/gbp/profile${_locationQuery(locationId)}');
    return BusinessProfile.fromJson(asMap(res['profile']));
  }

  /// Saves in Eydia and, when Google is connected, pushes name, phone, website,
  /// description and hours to Google. [message] says which of the two happened.
  static Future<
    ({BusinessProfile profile, bool syncedToGoogle, String message})
  >
  updateProfile(String? locationId, Map<String, dynamic> body) async {
    final res = await _api.put(
      '/gbp/profile${_locationQuery(locationId)}',
      body: body,
    );
    return (
      profile: BusinessProfile.fromJson(asMap(res['profile'])),
      syncedToGoogle: res['synced_to_google'] == true,
      message: asStr(res['message']),
    );
  }

  static Future<AiText> aiRewriteDescription({
    String? locationId,
    List<String> keywords = const [],
  }) async {
    final res = await _api.post(
      '/gbp/profile/ai-rewrite',
      body: {
        'location': ?locationId,
        if (keywords.isNotEmpty) 'keywords': keywords,
      },
      timeout: kAiTimeout,
    );
    return AiText(
      text: asStr(res['description']),
      source: asStr(res['source']),
      credits: asInt(res['credits']),
    );
  }

  // ---- Photos ----

  static Future<PagedResult<GbpPhoto>> photosPage({
    required int page,
    int perPage = 20,
    String? locationId,
  }) async {
    final res = await _api.get(
      '/gbp/photos?${_pageQuery(page: page, perPage: perPage, locationId: locationId)}',
    );
    final items = asMaps(res['photos']).map(GbpPhoto.fromJson).toList();
    return PagedResult(
      items,
      PageMeta.fromJson(asMap(res['meta']), fallbackTotal: items.length),
    );
  }

  static Future<GbpPhoto> createPhoto(Map<String, dynamic> body) async {
    final res = await _api.post('/gbp/photos', body: body);
    return GbpPhoto.fromJson(asMap(res['photo']));
  }

  static Future<GbpPhoto> publishPhoto(String id) async {
    final res = await _api.post('/gbp/photos/$id/publish', timeout: kAiTimeout);
    return GbpPhoto.fromJson(asMap(res['photo']));
  }

  static Future<void> deletePhoto(String id) async {
    await _api.delete('/gbp/photos/$id');
  }

  static Future<AiText> photoCaption({
    required String topic,
    String? locationId,
  }) async {
    final res = await _api.post(
      '/gbp/photos/caption',
      body: {'topic': topic, 'location': ?locationId},
      timeout: kAiTimeout,
    );
    return AiText(
      text: asStr(res['text']),
      source: asStr(res['source']),
      credits: asInt(res['credits']),
    );
  }

  /// Uploads an image and returns its public https URL (what posts and photos need).
  static Future<String> uploadImage(List<int> bytes, String filename) async =>
      (await uploadImageFile(bytes, filename)).url;

  /// Same upload, with the server's storage path too (the brand kit keeps it).
  static Future<({String url, String path})> uploadImageFile(
    List<int> bytes,
    String filename,
  ) async {
    final res = await _api.upload(
      '/gbp/upload',
      field: 'file',
      bytes: bytes,
      filename: filename,
    );
    final url = asStr(res['url']);
    if (url.isEmpty) {
      throw ApiException('Image upload failed. Please try again.');
    }
    return (url: url, path: asStr(res['path']));
  }
}
