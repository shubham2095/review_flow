import '../models/account_models.dart';
import '../models/admin_ai_models.dart';
import '../models/admin_models.dart';
import '../models/admin_pricing_models.dart';
import '../models/admin_site_models.dart';
import '../models/admin_team_models.dart';
import '../models/gbp_models.dart';
import 'api_service.dart';

/// Super admin calls (/admin/* and the admin support list).
class AdminService {
  AdminService._();

  static final _api = ApiService.instance;

  // ---- Companies ----

  static Future<({List<AdminCompany> companies, List<AdminPlanOption> plans})>
  companies() async {
    final res = await _api.get('/admin/companies');
    return (
      companies: asMaps(res['companies']).map(AdminCompany.fromJson).toList(),
      plans: asMaps(
        res['plans'],
      ).map((p) => AdminPlanOption(asStr(p['id']), asStr(p['name']))).toList(),
    );
  }

  static Future<void> createCompany(Map<String, dynamic> body) async {
    await _api.post('/admin/companies', body: body);
  }

  static Future<void> updateCompany(
    String id,
    Map<String, dynamic> body,
  ) async {
    await _api.put('/admin/companies/$id', body: body);
  }

  /// Suspends or reactivates. Returns the new status.
  static Future<String> toggleCompany(String id) async {
    final res = await _api.post('/admin/companies/$id/toggle');
    return asStr(res['status']);
  }

  /// Puts a company on a plan for [months] (1 to 120; the plan's own cycle
  /// when null). An empty [planId] removes the plan.
  static Future<void> assignPlan(
    String id,
    String planId, {
    int? months,
  }) async {
    await _api.post(
      '/admin/companies/$id/plan',
      body: {
        'plan_id': planId,
        if (planId.isNotEmpty && months != null) 'duration_months': months,
      },
    );
  }

  /// Sets the company's own GBP location limit: a number, 'unlimited', or
  /// null to go back to the plan's limit. Returns the override and the limit
  /// now in force (null is unlimited).
  static Future<({int? override, int? effective})> setLocationLimit(
    String id,
    Object? limit,
  ) async {
    final res = await _api.post(
      '/admin/companies/$id/location-limit',
      body: {'location_limit': limit},
    );
    return (
      override: res['location_limit_override'] == null
          ? null
          : asInt(res['location_limit_override']),
      effective: res['location_limit_effective'] == null
          ? null
          : asInt(res['location_limit_effective']),
    );
  }

  /// Turns the one-click GBP Lead Automation funnel on or off for a company.
  /// Returns the server's message.
  static Future<String> setLeadFlow(String id, bool enabled) async {
    final res = await _api.post(
      '/admin/companies/$id/lead-flow',
      body: {'enabled': enabled},
    );
    final text = asStr(res['message']);
    return text.isEmpty
        ? (enabled
              ? 'Lead Automation turned on.'
              : 'Lead Automation turned off.')
        : text;
  }

  static Future<int> addCredits(String id, int amount) async {
    final res = await _api.post(
      '/admin/companies/$id/credits',
      body: {'amount': amount},
    );
    return asInt(res['balance']);
  }

  static Future<List<AdminUser>> companyUsers(String id) async {
    final res = await _api.get('/admin/companies/$id/users');
    return asMaps(res['users']).map(AdminUser.fromJson).toList();
  }

  static Future<String> resetUserPassword(
    String companyId,
    String userId,
    String password,
  ) async {
    final res = await _api.post(
      '/admin/companies/$companyId/users/$userId/reset-password',
      body: {'password': password},
    );
    return asStr(res['message']);
  }

  /// What the AI providers have cost, for [range] (7d, 30d, mtd or all). An
  /// estimate from Eydia's own per-call ledger.
  static Future<AdminAiInsights> aiInsights({String range = '30d'}) async =>
      AdminAiInsights.fromJson(
        await _api.get('/admin/ai-insights?range=$range'),
      );

  /// Frees all of a company's location slots and disconnects their locations
  /// (nothing is deleted). Returns what the server says it did.
  static Future<String> resetLocations(String id) async {
    final res = await _api.post('/admin/companies/$id/reset-locations');
    final text = asStr(res['message']);
    return text.isEmpty ? 'Locations reset.' : text;
  }

  static Future<void> deleteCompany(String id) async {
    await _api.delete('/admin/companies/$id');
  }

  // ---- Plans ----

  static Future<AdminPlansData> plans() async {
    final res = await _api.get('/admin/plans');
    List<String> keys(dynamic v) =>
        v is List ? v.map((e) => e.toString()).toList() : <String>[];
    return AdminPlansData(
      asMaps(res['plans']).map(AdminPlan.fromJson).toList(),
      keys(res['limit_keys']),
      keys(res['feature_keys']),
    );
  }

  static Future<void> savePlan(String? id, Map<String, dynamic> body) async {
    if (id == null) {
      await _api.post('/admin/plans', body: body);
    } else {
      await _api.put('/admin/plans/$id', body: body);
    }
  }

  static Future<void> togglePlan(String id) async {
    await _api.post('/admin/plans/$id/toggle');
  }

  static Future<void> deletePlan(String id) async {
    await _api.delete('/admin/plans/$id');
  }

  // ---- Credit packs ----

  // ---- Coupons and pricing offers ----

  static Future<List<AdminCoupon>> coupons() async {
    final res = await _api.get('/admin/coupons');
    return asMaps(res['coupons']).map(AdminCoupon.fromJson).toList();
  }

  /// Creates a coupon, or saves one when [id] is given.
  static Future<void> saveCoupon(String? id, Map<String, dynamic> body) async {
    if (id == null) {
      await _api.post('/admin/coupons', body: body);
    } else {
      await _api.put('/admin/coupons/$id', body: body);
    }
  }

  static Future<void> deleteCoupon(String id) async {
    await _api.delete('/admin/coupons/$id');
  }

  static Future<BillingSettings> billingSettings() async =>
      BillingSettings.fromJson(
        asMap((await _api.get('/admin/billing-settings'))['settings']),
      );

  static Future<BillingSettings> saveBillingSettings(
    Map<String, dynamic> body,
  ) async => BillingSettings.fromJson(
    asMap((await _api.put('/admin/billing-settings', body: body))['settings']),
  );

  static Future<List<AdminCreditPack>> packs() async {
    final res = await _api.get('/admin/credit-packs');
    return asMaps(res['packs']).map(AdminCreditPack.fromJson).toList();
  }

  static Future<void> savePack(String? id, Map<String, dynamic> body) async {
    if (id == null) {
      await _api.post('/admin/credit-packs', body: body);
    } else {
      await _api.put('/admin/credit-packs/$id', body: body);
    }
  }

  static Future<void> togglePack(String id) async {
    await _api.post('/admin/credit-packs/$id/toggle');
  }

  static Future<void> deletePack(String id) async {
    await _api.delete('/admin/credit-packs/$id');
  }

  // ---- Payments ----

  static Future<AdminPaymentsData> payments() async {
    final res = await _api.get('/admin/payments');
    final stats = asMap(res['stats']);
    return AdminPaymentsData(
      payments: asMaps(res['payments']).map(AdminPayment.fromJson).toList(),
      count: asInt(stats['count']),
      paid: asInt(stats['paid']),
      revenue: asStr(stats['revenue']),
    );
  }

  // ---- Settings ----

  static Future<InvoiceSettings> invoiceSettings() async {
    final res = await _api.get('/admin/settings');
    return InvoiceSettings.fromJson(asMap(res['settings']));
  }

  static Future<InvoiceSettings> saveInvoiceSettings(
    Map<String, dynamic> body,
  ) async {
    final res = await _api.put('/admin/settings', body: body);
    return InvoiceSettings.fromJson(asMap(res['settings']));
  }

  static Future<AiSettingsData> aiSettings() async {
    final res = await _api.get('/admin/ai-settings');
    return AiSettingsData.fromJson(asMap(res['ai']));
  }

  static Future<AiSettingsData> saveAiSettings(
    Map<String, dynamic> body,
  ) async {
    final res = await _api.put('/admin/ai-settings', body: body);
    return AiSettingsData.fromJson(asMap(res['ai']));
  }

  /// Asks the provider for one small test image, to confirm image making
  /// works with the saved key and image model.
  static Future<AiTestResult> testAiImage(String provider) async {
    final res = await _api.post(
      '/admin/ai-settings/test-image',
      body: {'provider': provider},
      timeout: kAiTimeout,
    );
    final r = asMap(res['result']);
    final ok = r['ok'] == true;
    final message = asStr(r['message']);
    return AiTestResult(
      ok: ok,
      message: ok
          ? 'Image making works. Model ${asStr(r['model'])}.'
          : (message.isEmpty ? 'The test image could not be made.' : message),
    );
  }

  // ---- BDM team ----

  static Future<List<BdmUser>> bdms() async {
    final res = await _api.get('/admin/bdms');
    return asMaps(res['bdms']).map(BdmUser.fromJson).toList();
  }

  /// Adds a BDM login, or changes one when [id] is given.
  static Future<void> saveBdm(String? id, Map<String, dynamic> body) async {
    if (id == null) {
      await _api.post('/admin/bdms', body: body);
    } else {
      await _api.put('/admin/bdms/$id', body: body);
    }
  }

  static Future<void> deleteBdm(String id) async {
    await _api.delete('/admin/bdms/$id');
  }

  // ---- API keys (CRM) ----

  static Future<List<ApiKeyItem>> apiKeys() async {
    final res = await _api.get('/api-keys');
    return asMaps(res['keys']).map(ApiKeyItem.fromJson).toList();
  }

  /// Makes a key for one customer. The secret comes back this once only.
  static Future<NewApiKey> createApiKey(String name, String companyId) async =>
      NewApiKey.fromJson(
        await _api.post(
          '/api-keys',
          body: {'name': name, 'company_id': companyId},
        ),
      );

  static Future<void> revokeApiKey(int id) async {
    await _api.delete('/api-keys/$id');
  }

  // ---- Website: clients and work ----

  static Future<List<SiteClient>> siteClients() async {
    final res = await _api.get('/admin/clients');
    return asMaps(res['clients']).map(SiteClient.fromJson).toList();
  }

  /// Adds a client, or changes one when [id] is given.
  static Future<SiteClient> saveSiteClient(
    String? id,
    Map<String, dynamic> body,
  ) async {
    final res = id == null
        ? await _api.post('/admin/clients', body: body)
        : await _api.put('/admin/clients/$id', body: body);
    return SiteClient.fromJson(asMap(res['client']));
  }

  static Future<void> deleteSiteClient(String id) async {
    await _api.delete('/admin/clients/$id');
  }

  /// Uploads a logo or picture and returns its public address. The server
  /// takes jpg, png, webp, gif and svg up to 4 MB.
  static Future<String> uploadSiteImage(
    List<int> bytes,
    String filename,
  ) async {
    final res = await _api.upload(
      '/admin/clients/upload-logo',
      field: 'file',
      bytes: bytes,
      filename: filename,
    );
    final url = asStr(res['url']);
    if (url.isEmpty) {
      throw ApiException(
        'The picture could not be uploaded. Please try again.',
      );
    }
    return url;
  }

  static Future<SiteWorkData> siteWork() async {
    final res = await _api.get('/admin/work');
    return SiteWorkData(
      items: asMaps(res['items']).map(SiteWork.fromJson).toList(),
      categories: res['categories'] is List
          ? (res['categories'] as List).map((e) => '$e').toList()
          : const [],
    );
  }

  static Future<SiteWork> saveSiteWork(
    String? id,
    Map<String, dynamic> body,
  ) async {
    final res = id == null
        ? await _api.post('/admin/work', body: body)
        : await _api.put('/admin/work/$id', body: body);
    return SiteWork.fromJson(asMap(res['item']));
  }

  static Future<void> deleteSiteWork(String id) async {
    await _api.delete('/admin/work/$id');
  }

  // ---- Website contact details ----

  static Future<SiteSettings> siteSettings() async => SiteSettings.fromJson(
    asMap((await _api.get('/admin/site-settings'))['site_settings']),
  );

  static Future<SiteSettings> saveSiteSettings(SiteSettings s) async =>
      SiteSettings.fromJson(
        asMap(
          (await _api.put(
            '/admin/site-settings',
            body: s.toJson(),
          ))['site_settings'],
        ),
      );

  static Future<AiTestResult> testAiProvider(String provider) async {
    final res = await _api.post(
      '/admin/ai-settings/test',
      body: {'provider': provider},
      timeout: kAiTimeout,
    );
    final r = asMap(res['result']);
    final ok = r['ok'] == true;
    return AiTestResult(
      ok: ok,
      message: ok
          ? 'Working. Model ${asStr(r['model'])} replied: ${asStr(r['sample'])}'
          : asStr(r['message']),
    );
  }

  // ---- Support (all companies) ----

  /// Tickets from every company. [search] matches the ticket number and the
  /// subject on the server.
  static Future<List<SupportTicket>> tickets({
    String? status,
    String search = '',
  }) async {
    final res = await _api.get(
      supportTicketsPath(status: status, search: search),
    );
    return asMaps(res['tickets']).map(SupportTicket.fromJson).toList();
  }

  static Future<SupportTicket> replyToTicket(
    String id, {
    required String reply,
    required String status,
  }) async {
    final res = await _api.put(
      '/support/$id/reply',
      body: {'admin_reply': reply, 'status': status},
    );
    return SupportTicket.fromJson(asMap(res['ticket']));
  }
}

/// The URL for the admin ticket list, with the status and search the server
/// understands. Blank values are left out.
String supportTicketsPath({String? status, String search = ''}) {
  final q = <String, String>{
    if (status != null && status.isNotEmpty) 'status': status,
    if (search.trim().isNotEmpty) 'search': search.trim(),
  };
  if (q.isEmpty) return '/support/admin/all';
  return '/support/admin/all?${Uri(queryParameters: q).query}';
}
