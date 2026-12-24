import 'package:flutter/material.dart';

/// Tolerant JSON readers: Laravel sends decimals as strings and omits empty fields.
int asInt(dynamic v) => num.tryParse(v?.toString() ?? '')?.toInt() ?? 0;
double asDouble(dynamic v) =>
    num.tryParse(v?.toString() ?? '')?.toDouble() ?? 0;
String asStr(dynamic v) => v?.toString() ?? '';
DateTime? asDate(dynamic v) =>
    v == null ? null : DateTime.tryParse(v.toString())?.toLocal();

Map<String, dynamic> asMap(dynamic v) =>
    v is Map<String, dynamic> ? v : <String, dynamic>{};

List<Map<String, dynamic>> asMaps(dynamic v) =>
    v is List ? v.whereType<Map<String, dynamic>>().toList() : [];

Color _hexColor(String? hex, Color fallback) {
  if (hex == null || hex.isEmpty) return fallback;
  final clean = hex.replaceFirst('#', '');
  final value = int.tryParse(clean.length == 6 ? 'FF$clean' : clean, radix: 16);
  return value == null ? fallback : Color(value);
}

class GbpLocation {
  GbpLocation({
    required this.id,
    required this.name,
    this.address = '',
    this.phone = '',
    this.website = '',
    this.category = '',
    this.rating = 0,
    this.reviewCount = 0,
    this.isVerified = false,
    this.isHidden = false,
    this.lastSyncedAt,
    this.connected = true,
    this.reserved = false,
    this.locked = false,
    this.canConnect = false,
    this.slotNo,
  });

  factory GbpLocation.fromJson(Map<String, dynamic> j) {
    final total = j['total_reviews'] ?? j['review_count'];
    final avg = j['avg_rating'] ?? j['rating'];
    return GbpLocation(
      id: asStr(j['id']),
      name: asStr(j['name']),
      address: asStr(j['address']),
      phone: asStr(j['phone']),
      website: asStr(j['website']),
      category: asStr(j['category']),
      rating: asDouble(avg),
      reviewCount: asInt(total),
      isVerified: j['is_verified'] == true,
      isHidden: j['is_hidden'] == true,
      lastSyncedAt: asDate(j['last_synced_at']),
      // Plan slots (GET /gbp/overview). A list that does not carry these
      // fields (GET /gbp/locations) is read as "connected", as before.
      connected: j['connected'] != false,
      reserved: j['reserved'] == true,
      locked: j['locked'] == true,
      canConnect: j['can_connect'] == true,
      slotNo: j['slot_no'] == null ? null : asInt(j['slot_no']),
    );
  }

  final String id;
  final String name;
  final String address;
  final String phone;
  final String website;
  final String category;
  final double rating;
  final int reviewCount;
  final bool isVerified;
  final bool isHidden;
  final DateTime? lastSyncedAt;

  /// Whether this location holds one of the plan's location slots. Only a
  /// connected location can be the active profile.
  final bool connected;

  /// The slot is kept for this location after a disconnect: only this
  /// location can take it again.
  final bool reserved;

  /// Shown but not usable (not connected, so no data of its own).
  final bool locked;

  /// There is a free slot, or this location already owns one, so Connect works.
  final bool canConnect;

  /// Which slot it holds (1, 2, ...), when connected or reserved.
  final int? slotNo;

  /// Can be chosen in the switcher and used as `?location=`.
  bool get usable => connected && !locked;
}

/// The website Eydia builds from a location's Business Info (GET /gbp/site).
class BusinessSite {
  const BusinessSite({
    required this.id,
    required this.url,
    this.title = '',
    this.status = '',
    this.publishedAt,
  });

  factory BusinessSite.fromJson(Map<String, dynamic> j) => BusinessSite(
    id: asStr(j['id']),
    url: asStr(j['url']),
    title: asStr(j['title']),
    status: asStr(j['status']),
    publishedAt: asDate(j['published_at']),
  );

  final String id;
  final String url;
  final String title;

  /// "published" once it is live.
  final String status;
  final DateTime? publishedAt;

  /// Has an address people can open.
  bool get hasUrl => url.trim().isNotEmpty;
}

class GbpReview {
  GbpReview({
    required this.id,
    required this.authorName,
    required this.rating,
    this.locationId,
    this.locationName,
    this.authorPhoto,
    this.comment,
    this.reply,
    this.draftReply,
    this.sentiment,
    this.repliedAt,
    this.reviewedAt,
  });

  factory GbpReview.fromJson(Map<String, dynamic> j) {
    final loc = j['location'];
    return GbpReview(
      id: asStr(j['id']),
      authorName: asStr(j['author_name']),
      rating: asInt(j['rating']),
      locationId: loc is Map ? asStr(loc['id']) : null,
      locationName: loc is Map ? asStr(loc['name']) : null,
      authorPhoto: j['author_photo']?.toString(),
      comment: j['comment']?.toString(),
      reply: j['reply']?.toString(),
      draftReply: j['draft_reply']?.toString(),
      sentiment: j['sentiment']?.toString(),
      repliedAt: asDate(j['replied_at']),
      reviewedAt: asDate(j['reviewed_at']),
    );
  }

  final String id;
  final String authorName;
  final int rating;
  final String? locationId;
  final String? locationName;
  final String? authorPhoto;
  final String? comment;
  final String? reply;
  final String? draftReply;
  final String? sentiment;
  final DateTime? repliedAt;
  final DateTime? reviewedAt;

  bool get hasReply => (reply ?? '').trim().isNotEmpty;
}

class HealthSub {
  HealthSub({
    required this.key,
    required this.label,
    required this.icon,
    required this.score,
    required this.detail,
    required this.color,
  });

  factory HealthSub.fromJson(Map<String, dynamic> j) => HealthSub(
    key: asStr(j['key']),
    label: asStr(j['label']),
    icon: asStr(j['icon']),
    score: asInt(j['score']).clamp(0, 100),
    detail: asStr(j['detail']),
    color: _hexColor(j['color']?.toString(), const Color(0xFF4C6FFF)),
  );

  final String key;
  final String label;
  final String icon;
  final int score;
  final String detail;
  final Color color;
}

class HealthAction {
  HealthAction({
    required this.priority,
    required this.icon,
    required this.module,
    required this.cta,
    required this.title,
    required this.why,
  });

  factory HealthAction.fromJson(Map<String, dynamic> j) => HealthAction(
    priority: asStr(j['priority']),
    icon: asStr(j['icon']),
    module: asStr(j['module']),
    cta: asStr(j['cta']),
    title: asStr(j['title'] ?? j['text']),
    why: asStr(j['why']),
  );

  final String priority;
  final String icon;
  final String module;
  final String cta;
  final String title;
  final String why;
}

class GbpHealth {
  GbpHealth({
    required this.score,
    required this.grade,
    required this.subScores,
    required this.actions,
  });

  factory GbpHealth.fromJson(Map<String, dynamic> j) => GbpHealth(
    score: asInt(j['score']).clamp(0, 100),
    grade: asStr(j['grade']),
    subScores: asMaps(j['sub_scores']).map(HealthSub.fromJson).toList(),
    actions: asMaps(j['actions']).map(HealthAction.fromJson).toList(),
  );

  final int score;
  final String grade;
  final List<HealthSub> subScores;
  final List<HealthAction> actions;

  /// The backend scores the Google connection 0 or 100.
  bool get googleConnected =>
      subScores.any((s) => s.key == 'connection' && s.score > 0);
}

class GbpOverview {
  GbpOverview({
    required this.locations,
    required this.hiddenLocations,
    required this.totalReviews,
    required this.averageRating,
    required this.replied,
    required this.unreplied,
    required this.ratingDistribution,
    required this.health,
    required this.posts,
    required this.photos,
    required this.creditBalance,
    required this.plan,
    required this.lastSyncedAt,
    required this.recentReviews,
    this.maxLocations,
    this.slotsUsed = 0,
    this.slotsConnected = 0,
    this.slotsAvailable,
    this.trends = const ReviewTrends(),
  });

  factory GbpOverview.fromJson(Map<String, dynamic> j) {
    final stats = asMap(j['stats']);
    final summary = asMap(j['summary']);
    final dist = <int, int>{};
    final rawDist = stats['rating_distribution'];
    if (rawDist is Map) {
      rawDist.forEach((k, v) => dist[asInt(k)] = asInt(v));
    } else if (rawDist is List) {
      for (var i = 0; i < rawDist.length; i++) {
        dist[i] = asInt(rawDist[i]);
      }
    }
    return GbpOverview(
      locations: asMaps(j['locations']).map(GbpLocation.fromJson).toList(),
      hiddenLocations: asMaps(
        j['hidden_locations'],
      ).map((m) => GbpLocation.fromJson({...m, 'is_hidden': true})).toList(),
      totalReviews: asInt(stats['total_reviews']),
      averageRating: asDouble(stats['average_rating']),
      replied: asInt(stats['replied']),
      unreplied: asInt(stats['unreplied']),
      ratingDistribution: dist,
      health: GbpHealth.fromJson(asMap(j['health'])),
      posts: asInt(summary['posts']),
      photos: asInt(summary['photos']),
      creditBalance: asInt(summary['credit_balance']),
      plan: asStr(summary['plan']),
      lastSyncedAt: asDate(summary['last_synced_at']),
      recentReviews: asMaps(
        j['recent_reviews'],
      ).map(GbpReview.fromJson).toList(),
      // null = no limit on the plan.
      maxLocations: j['max_locations'] == null
          ? null
          : asInt(j['max_locations']),
      slotsUsed: asInt(j['slots_used']),
      slotsConnected: asInt(j['slots_connected']),
      slotsAvailable: j['slots_available'] == null
          ? null
          : asInt(j['slots_available']),
      trends: ReviewTrends.fromJson(asMap(j['charts'])),
    );
  }

  /// The plan's location limit (null = unlimited) and how many slots are
  /// taken, connected, and still free (null = unlimited).
  final int? maxLocations;
  final int slotsUsed;
  final int slotsConnected;
  final int? slotsAvailable;

  final List<GbpLocation> locations;
  final List<GbpLocation> hiddenLocations;
  final int totalReviews;
  final double averageRating;
  final int replied;
  final int unreplied;
  final Map<int, int> ratingDistribution;
  final GbpHealth health;
  final int posts;
  final int photos;
  final int creditBalance;
  final String plan;
  final DateTime? lastSyncedAt;
  final List<GbpReview> recentReviews;

  /// Month-by-month review numbers for the charts (empty when none).
  final ReviewTrends trends;

  bool get googleConnected => health.googleConnected;
}

/// The "charts" part of the overview: the last months of reviews.
class ReviewTrends {
  const ReviewTrends({
    this.labels = const [],
    this.avgRating = const [],
    this.responseDays = const [],
    this.counts = const [],
    this.breakdown = const {},
    this.avgResponseDays = 0,
  });

  factory ReviewTrends.fromJson(Map<String, dynamic> j) {
    List<double?> nums(dynamic v) => v is List
        ? [for (final e in v) e == null ? null : asDouble(e)]
        : <double?>[];
    final raw = asMap(j['breakdown']);
    return ReviewTrends(
      labels: [
        if (j['trend_labels'] is List)
          for (final l in j['trend_labels'] as List) l.toString(),
      ],
      avgRating: nums(j['trend_avg']),
      responseDays: nums(j['trend_resp']),
      counts: [
        if (j['trend_count'] is List)
          for (final c in j['trend_count'] as List) asInt(c),
      ],
      breakdown: {
        for (final e in raw.entries)
          asInt(e.key): [
            if (e.value is List)
              for (final c in e.value as List) asInt(c),
          ],
      },
      avgResponseDays: asDouble(j['avg_response']),
    );
  }

  final List<String> labels;
  final List<double?> avgRating;
  final List<double?> responseDays;
  final List<int> counts;
  final Map<int, List<int>> breakdown;
  final double avgResponseDays;

  int get totalReviews => counts.fold(0, (a, b) => a + b);

  /// The tallest month, for the bar scale.
  int get maxMonthly {
    var best = 0;
    for (var i = 0; i < labels.length; i++) {
      var sum = 0;
      for (final list in breakdown.values) {
        if (i < list.length) sum += list[i];
      }
      if (sum > best) best = sum;
    }
    return best;
  }

  /// Worth drawing: at least one month has a review.
  bool get hasData => labels.isNotEmpty && totalReviews > 0;

  String get countsText => [
    for (var i = 0; i < labels.length && i < counts.length; i++)
      '${labels[i]} ${counts[i]}',
  ].join(', ');

  /// "Jan 4.5 out of 5, Feb no data" for a screen reader.
  String describe(List<double?> values, String unit) => [
    for (var i = 0; i < labels.length && i < values.length; i++)
      values[i] == null
          ? '${labels[i]} no data'
          : '${labels[i]} ${values[i]} $unit',
  ].join(', ');
}

class GbpSyncResult {
  GbpSyncResult({
    required this.synced,
    required this.locations,
    required this.reviews,
    required this.message,
  });

  factory GbpSyncResult.fromJson(Map<String, dynamic> j) => GbpSyncResult(
    synced: asInt(j['synced']),
    locations: asInt(j['locations']),
    reviews: asInt(j['reviews']),
    message: asStr(j['message']),
  );

  final int synced;
  final int locations;
  final int reviews;
  final String message;
}

class GbpPost {
  GbpPost({
    required this.id,
    required this.type,
    required this.summary,
    required this.status,
    this.locationId,
    this.locationName,
    this.imageUrl,
    this.ctaType,
    this.ctaUrl,
    this.title,
    this.couponCode,
    this.terms,
    this.eventStart,
    this.eventEnd,
    this.publishedAt,
    this.scheduledAt,
    this.createdAt,
  });

  factory GbpPost.fromJson(Map<String, dynamic> j) {
    final loc = j['location'];
    return GbpPost(
      id: asStr(j['id']),
      type: asStr(j['type']).isEmpty ? 'STANDARD' : asStr(j['type']),
      summary: asStr(j['summary']),
      status: asStr(j['status']),
      locationId: loc is Map ? asStr(loc['id']) : null,
      locationName: loc is Map ? asStr(loc['name']) : null,
      imageUrl: j['image_url']?.toString(),
      ctaType: j['cta_type']?.toString(),
      ctaUrl: j['cta_url']?.toString(),
      title: j['title']?.toString(),
      couponCode: j['coupon_code']?.toString(),
      terms: j['terms']?.toString(),
      eventStart: asDate(j['event_start']),
      eventEnd: asDate(j['event_end']),
      publishedAt: asDate(j['published_at']),
      scheduledAt: asDate(j['scheduled_at']),
      createdAt: asDate(j['created_at']),
    );
  }

  final String id;
  final String type;
  final String summary;
  final String status;
  final String? locationId;
  final String? locationName;
  final String? imageUrl;
  final String? ctaType;
  final String? ctaUrl;
  final String? title;
  final String? couponCode;
  final String? terms;
  final DateTime? eventStart;
  final DateTime? eventEnd;
  final DateTime? publishedAt;
  final DateTime? scheduledAt;
  final DateTime? createdAt;

  bool get isPublished => status == 'PUBLISHED';
  bool get hasImage => (imageUrl ?? '').isNotEmpty;
}

class GbpPhoto {
  GbpPhoto({
    required this.id,
    required this.imageUrl,
    required this.category,
    required this.status,
    this.locationId,
    this.locationName,
    this.caption,
    this.publishedAt,
    this.scheduledAt,
  });

  factory GbpPhoto.fromJson(Map<String, dynamic> j) {
    final loc = j['location'];
    return GbpPhoto(
      id: asStr(j['id']),
      imageUrl: asStr(j['image_url']),
      category: asStr(j['category']),
      status: asStr(j['status']),
      locationId: loc is Map ? asStr(loc['id']) : null,
      locationName: loc is Map ? asStr(loc['name']) : null,
      caption: j['caption']?.toString(),
      publishedAt: asDate(j['published_at']),
      scheduledAt: asDate(j['scheduled_at']),
    );
  }

  final String id;
  final String imageUrl;
  final String category;
  final String status;
  final String? locationId;
  final String? locationName;
  final String? caption;
  final DateTime? publishedAt;
  final DateTime? scheduledAt;

  bool get isPublished => status == 'PUBLISHED';
}

/// Text written by the AI (post body or photo caption).
class AiText {
  AiText({required this.text, required this.source, required this.credits});

  final String text;
  final String source;
  final int credits;

  bool get isAi => source == 'ai';
}

class DailyPoint {
  DailyPoint(this.date, this.value);

  final String date;
  final int value;
}

class InsightsData {
  InsightsData({
    required this.connected,
    required this.days,
    required this.impressions,
    required this.calls,
    required this.websiteClicks,
    required this.directions,
    required this.series,
    required this.message,
    this.locationName,
    this.conversations = 0,
    this.bookings = 0,
  });

  factory InsightsData.fromJson(Map<String, dynamic> j) {
    final m = asMap(j['metrics']);
    final loc = asMap(j['location']);
    return InsightsData(
      connected: j['connected'] == true,
      days: asInt(j['days']),
      impressions: asInt(m['impressions']),
      calls: asInt(m['CALL_CLICKS']),
      websiteClicks: asInt(m['WEBSITE_CLICKS']),
      directions: asInt(m['BUSINESS_DIRECTION_REQUESTS']),
      conversations: asInt(m['BUSINESS_CONVERSATIONS']),
      bookings: asInt(m['BUSINESS_BOOKINGS']),
      series: asMaps(
        j['series'],
      ).map((p) => DailyPoint(asStr(p['date']), asInt(p['value']))).toList(),
      message: asStr(j['message']),
      locationName: loc.isEmpty ? null : asStr(loc['name']),
    );
  }

  final bool connected;
  final int days;
  final int impressions;
  final int calls;
  final int websiteClicks;
  final int directions;
  final int conversations;
  final int bookings;
  final List<DailyPoint> series;
  final String message;
  final String? locationName;

  int get interactions => calls + websiteClicks + directions;
}

class OptimizeResult {
  OptimizeResult({
    required this.source,
    required this.summary,
    required this.actions,
    required this.health,
    required this.credits,
  });

  factory OptimizeResult.fromJson(Map<String, dynamic> j) => OptimizeResult(
    source: asStr(j['source']),
    summary: asStr(j['summary']),
    actions: asMaps(j['actions']).map(HealthAction.fromJson).toList(),
    health: GbpHealth.fromJson(asMap(j['health'])),
    credits: asInt(j['credits']),
  );

  final String source;
  final String summary;
  final List<HealthAction> actions;
  final GbpHealth health;
  final int credits;

  bool get isAi => source == 'ai';
}

class HoursRow {
  HoursRow({
    required this.day,
    required this.open,
    required this.close,
    required this.closed,
  });

  factory HoursRow.fromJson(Map<String, dynamic> j) => HoursRow(
    day: asStr(j['day']),
    open: asStr(j['open']).isEmpty ? '09:00' : asStr(j['open']),
    close: asStr(j['close']).isEmpty ? '18:00' : asStr(j['close']),
    closed: j['closed'] == true,
  );

  String day;
  String open;
  String close;
  bool closed;

  HoursRow copy() =>
      HoursRow(day: day, open: open, close: close, closed: closed);

  Map<String, dynamic> toJson() => {
    'day': day,
    'open': open,
    'close': close,
    'closed': closed,
  };
}

class BusinessProfile {
  BusinessProfile({
    required this.id,
    required this.name,
    required this.category,
    required this.description,
    required this.phone,
    required this.chatUrl,
    required this.website,
    required this.address,
    required this.serviceArea,
    required this.hours,
    required this.labels,
    required this.openingDate,
    required this.reviewUrl,
    this.attributes = const {},
    required this.shareWhatsapp,
    required this.rating,
    required this.reviewCount,
    required this.isVerified,
    required this.linkedToGoogle,
  });

  factory BusinessProfile.fromJson(Map<String, dynamic> j) {
    final share = asMap(j['share']);
    List<String> strings(dynamic v) =>
        v is List ? v.map((e) => e.toString()).toList() : <String>[];
    return BusinessProfile(
      id: j['id']?.toString(),
      name: asStr(j['name']),
      category: asStr(j['category']),
      description: asStr(j['description']),
      phone: asStr(j['phone']),
      chatUrl: asStr(j['chat_url']),
      website: asStr(j['website']),
      address: asStr(j['address']),
      serviceArea: strings(j['service_area']),
      hours: asMaps(j['hours']).map(HoursRow.fromJson).toList(),
      labels: strings(j['labels']),
      openingDate: asStr(j['opening_date']),
      reviewUrl: asStr(j['review_url']),
      attributes: {
        for (final e in asMap(j['attributes']).entries) e.key: strings(e.value),
      },
      shareWhatsapp: asStr(share['whatsapp']),
      rating: asDouble(j['rating']),
      reviewCount: asInt(j['review_count']),
      isVerified: j['is_verified'] == true,
      linkedToGoogle: asStr(j['google_location_id']).isNotEmpty,
    );
  }

  final String? id;
  final String name;
  final String category;
  final String description;
  final String phone;
  final String chatUrl;
  final String website;
  final String address;
  final List<String> serviceArea;
  final List<HoursRow> hours;
  final List<String> labels;
  final String openingDate;
  final String reviewUrl;

  /// Highlights by group ("From the business", "Parking", ...).
  final Map<String, List<String>> attributes;
  final String shareWhatsapp;
  final double rating;
  final int reviewCount;
  final bool isVerified;
  final bool linkedToGoogle;
}

class PageMeta {
  PageMeta({
    required this.total,
    required this.perPage,
    required this.currentPage,
    required this.lastPage,
  });

  factory PageMeta.fromJson(
    Map<String, dynamic> j, {
    required int fallbackTotal,
  }) => PageMeta(
    total: j.containsKey('total') ? asInt(j['total']) : fallbackTotal,
    perPage: asInt(j['per_page']),
    currentPage: j.containsKey('current_page') ? asInt(j['current_page']) : 1,
    lastPage: j.containsKey('last_page') ? asInt(j['last_page']) : 1,
  );

  final int total;
  final int perPage;
  final int currentPage;
  final int lastPage;

  bool get hasMore => currentPage < lastPage;
}

class PagedResult<T> {
  PagedResult(this.items, this.meta);

  final List<T> items;
  final PageMeta meta;
}

class GbpConnection {
  GbpConnection({
    required this.connected,
    required this.needsReconnect,
    this.googleEmail,
    this.connectedAt,
    this.lastSyncedAt,
    this.lastError,
  });

  factory GbpConnection.fromJson(Map<String, dynamic> j) => GbpConnection(
    connected: j['connected'] == true,
    needsReconnect: j['needs_reconnect'] == true,
    googleEmail: j['google_email']?.toString(),
    connectedAt: asDate(j['connected_at']),
    lastSyncedAt: asDate(j['last_synced_at']),
    lastError: j['last_error']?.toString(),
  );

  final bool connected;

  /// A connection exists but Google no longer accepts its token.
  final bool needsReconnect;
  final String? googleEmail;
  final DateTime? connectedAt;
  final DateTime? lastSyncedAt;
  final String? lastError;
}
