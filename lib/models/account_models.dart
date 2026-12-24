import 'gbp_models.dart';

class AutomationSettings {
  AutomationSettings({
    required this.autoReviewReplies,
    required this.autoPosts,
    required this.autoPhotos,
    required this.qrReviewAssist,
    required this.replyTone,
    required this.postFrequencyDays,
    required this.postQueueTarget,
    this.postsPerWeek = 2,
    this.lastRunAt,
  });

  factory AutomationSettings.fromJson(Map<String, dynamic> j) =>
      AutomationSettings(
        autoReviewReplies: j['auto_review_replies'] == true,
        autoPosts: j['auto_posts'] == true,
        autoPhotos: j['auto_photos'] == true,
        qrReviewAssist: j['qr_review_assist'] == true,
        replyTone: asStr(j['reply_tone']),
        postFrequencyDays: asInt(j['post_frequency_days']).clamp(1, 30),
        postQueueTarget: asInt(j['post_queue_target']).clamp(1, 12),
        postsPerWeek: j['posts_per_week'] == null
            ? (7 / asInt(j['post_frequency_days']).clamp(1, 30)).round().clamp(
                1,
                14,
              )
            : asInt(j['posts_per_week']).clamp(1, 14),
        lastRunAt: asDate(j['last_run_at']),
      );

  final bool autoReviewReplies;
  final bool autoPosts;
  final bool autoPhotos;
  final bool qrReviewAssist;
  final String replyTone;
  final int postFrequencyDays;
  final int postQueueTarget;

  /// How many AI posts the content plan schedules each week (1 to 14).
  final int postsPerWeek;
  final DateTime? lastRunAt;
}

/// The brand kit used for AI post images: logo, colours and contact details.
class AutomationBrand {
  const AutomationBrand({
    this.logoUrl = '',
    this.logoPath = '',
    this.primaryColor = '',
    this.secondaryColor = '',
    this.tagline = '',
    this.phone = '',
    this.email = '',
    this.website = '',
  });

  factory AutomationBrand.fromJson(Map<String, dynamic> j) => AutomationBrand(
    logoUrl: asStr(j['logo_url']),
    logoPath: asStr(j['logo_path']),
    primaryColor: asStr(j['primary_color']),
    secondaryColor: asStr(j['secondary_color']),
    tagline: asStr(j['tagline']),
    phone: asStr(j['phone']),
    email: asStr(j['email']),
    website: asStr(j['website']),
  );

  final String logoUrl;
  final String logoPath;
  final String primaryColor;
  final String secondaryColor;
  final String tagline;
  final String phone;
  final String email;
  final String website;
}

class AutomationData {
  AutomationData({
    required this.settings,
    required this.business,
    required this.hasLocation,
    required this.reviewUrl,
    required this.assistUrl,
    required this.assistUrlPreview,
    this.brand = const AutomationBrand(),
  });

  factory AutomationData.fromJson(Map<String, dynamic> j) => AutomationData(
    settings: AutomationSettings.fromJson(asMap(j['automation'])),
    business: asStr(j['business']),
    hasLocation: j['has_location'] == true,
    reviewUrl: asStr(j['review_url']),
    assistUrl: asStr(j['assist_url']),
    assistUrlPreview: asStr(j['assist_url_preview']),
    brand: AutomationBrand.fromJson(asMap(j['brand'])),
  );

  final AutomationBrand brand;
  final AutomationSettings settings;
  final String business;
  final bool hasLocation;
  final String reviewUrl;

  /// Set only while QR review assist is switched on.
  final String assistUrl;

  /// Always available when the business has a review link, even if assist is off.
  final String assistUrlPreview;
}

/// The answer to "Run now": the fresh settings and the line to show.
class AutomationRun {
  const AutomationRun({required this.data, required this.message});

  final AutomationData data;
  final String message;
}

class SubscriptionInfo {
  SubscriptionInfo({
    required this.status,
    required this.planName,
    this.currentPeriodEnd,
    this.trialEndsAt,
    this.cancelledAt,
  });

  factory SubscriptionInfo.fromJson(Map<String, dynamic> j) {
    final plan = asMap(j['plan']);
    return SubscriptionInfo(
      status: asStr(j['status']),
      planName: asStr(plan['name']),
      currentPeriodEnd: asDate(j['current_period_end']),
      trialEndsAt: asDate(j['trial_ends_at']),
      cancelledAt: asDate(j['cancelled_at']),
    );
  }

  final String status;
  final String planName;
  final DateTime? currentPeriodEnd;
  final DateTime? trialEndsAt;
  final DateTime? cancelledAt;
}

class CreditEntry {
  CreditEntry({
    required this.delta,
    required this.description,
    required this.balanceAfter,
    this.at,
  });

  factory CreditEntry.fromJson(Map<String, dynamic> j) => CreditEntry(
    delta: asInt(j['delta']),
    description: asStr(j['description']).isEmpty
        ? asStr(j['action'])
        : asStr(j['description']),
    balanceAfter: asInt(j['balance_after']),
    at: asDate(j['at']),
  );

  final int delta;
  final String description;
  final int balanceAfter;
  final DateTime? at;
}

class CreditsInfo {
  CreditsInfo({
    required this.balance,
    required this.allowance,
    required this.ledger,
    this.resetAt,
  });

  factory CreditsInfo.fromJson(Map<String, dynamic> j) => CreditsInfo(
    balance: asInt(j['balance']),
    allowance: asInt(j['allowance']),
    resetAt: asDate(j['reset_at']),
    ledger: asMaps(j['ledger']).map(CreditEntry.fromJson).toList(),
  );

  final int balance;
  final int allowance;
  final DateTime? resetAt;
  final List<CreditEntry> ledger;
}

/// "1 month", "6 months", "1 year", "2 years" from a count of months: the same
/// wording the server prints on the receipt.
String durationLabelForMonths(int months) {
  if (months <= 0) return '';
  if (months % 12 == 0) {
    final years = months ~/ 12;
    return years == 1 ? '1 year' : '$years years';
  }
  return months == 1 ? '1 month' : '$months months';
}

/// How long the purchase covers, in words, or '' when it cannot be told.
///
/// The server records the months bought (`billing_months`) and the period's
/// dates. The months win; without them the span between the dates is used. The
/// plan's base period ("monthly", "yearly") is NOT used: a monthly-priced plan
/// bought for 6 months must never read "monthly" (older receipts carry that
/// wrong word, so it is ignored). A receipt that already says "6 months" in
/// words ([label]) is kept.
String invoiceDuration({
  int? months,
  DateTime? start,
  DateTime? end,
  String label = '',
}) {
  if (months != null && months > 0) return durationLabelForMonths(months);
  if (start != null && end != null) {
    final span = (end.year - start.year) * 12 + (end.month - start.month);
    if (span > 0) return durationLabelForMonths(span);
  }
  final text = label.trim();
  return RegExp(r'^\d+\s+(month|year)s?$', caseSensitive: false).hasMatch(text)
      ? text
      : '';
}

class BillingInvoice {
  BillingInvoice({
    required this.number,
    required this.status,
    required this.total,
    this.issuedAt,
    this.paidAt,
    this.planName = '',
    this.duration = '',
    this.periodStart,
    this.periodEnd,
  });

  factory BillingInvoice.fromJson(Map<String, dynamic> j) {
    final meta = asMap(j['meta']);
    final months = meta['billing_months'] == null
        ? null
        : asInt(meta['billing_months']);
    final start = asDate(meta['period_start']);
    final end = asDate(meta['period_end']);
    return BillingInvoice(
      number: asStr(j['number']),
      status: asStr(j['status']),
      total: asStr(j['total']),
      issuedAt: asDate(j['issued_at']),
      paidAt: asDate(j['paid_at']),
      planName: asStr(meta['plan_name']),
      duration: invoiceDuration(
        months: months,
        start: start,
        end: end,
        label: asStr(meta['billing_period']),
      ),
      periodStart: start,
      periodEnd: end,
    );
  }

  final String number;
  final String status;
  final String total;
  final DateTime? issuedAt;
  final DateTime? paidAt;

  /// The plan on the receipt ("Growth").
  final String planName;

  /// What it covers in words ("6 months"), or '' when unknown.
  final String duration;

  /// The dates the purchase covers.
  final DateTime? periodStart;
  final DateTime? periodEnd;

  /// "Growth plan, 6 months", or whatever part is known.
  String get planLine {
    final parts = [
      if (planName.isNotEmpty) '$planName plan',
      if (duration.isNotEmpty) duration,
    ];
    return parts.join(', ');
  }
}

class SupportTicket {
  SupportTicket({
    required this.id,
    required this.ticketId,
    required this.subject,
    required this.description,
    required this.status,
    required this.priority,
    this.category,
    this.adminReply,
    this.createdAt,
    this.repliedAt,
    this.userName,
    this.userEmail,
    this.tenantName,
  });

  factory SupportTicket.fromJson(Map<String, dynamic> j) => SupportTicket(
    id: asStr(j['id']),
    ticketId: asStr(j['ticket_id']),
    subject: asStr(j['subject']),
    description: asStr(j['description']),
    status: asStr(j['status']),
    priority: asStr(j['priority']),
    category: j['category']?.toString(),
    adminReply: j['admin_reply']?.toString(),
    createdAt: asDate(j['created_at']),
    repliedAt: asDate(j['replied_at']),
    userName: j['user_name']?.toString(),
    userEmail: j['user_email']?.toString(),
    tenantName: j['tenant_name']?.toString(),
  );

  final String id;
  final String ticketId;
  final String subject;
  final String description;
  final String status;
  final String priority;
  final String? category;
  final String? adminReply;
  final DateTime? createdAt;
  final DateTime? repliedAt;

  /// Only filled for the super admin ticket list.
  final String? userName;
  final String? userEmail;
  final String? tenantName;

  bool get hasReply => (adminReply ?? '').trim().isNotEmpty;
}
