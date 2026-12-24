import 'dart:convert';

import '../models/account_models.dart';
import '../models/gbp_models.dart';
import 'api_service.dart';
import 'support_paths.dart';

/// Automation, billing (read only), profile and support calls.
class AccountService {
  AccountService._();

  static final _api = ApiService.instance;

  // ---- Automation ----

  /// Each location has its own settings and brand kit. A null location lets
  /// the server use the main one.
  static Future<AutomationData> automation({String? locationId}) async =>
      AutomationData.fromJson(
        await _api.get('/gbp/automation${_loc(locationId)}'),
      );

  static Future<AutomationData> updateAutomation(
    Map<String, dynamic> body, {
    String? locationId,
  }) async => AutomationData.fromJson(
    await _api.put('/gbp/automation${_loc(locationId)}', body: body),
  );

  /// Runs the automations that are on right now instead of waiting for the
  /// server's hourly run. The AI works for a while, hence the long wait.
  static Future<AutomationRun> runAutomationNow({String? locationId}) async {
    final res = await _api.post(
      '/gbp/automation/run${_loc(locationId)}',
      timeout: kAiTimeout,
    );
    final message = asStr(res['message']);
    return AutomationRun(
      data: AutomationData.fromJson(res),
      message: message.isEmpty ? 'Automation ran.' : message,
    );
  }

  static String _loc(String? id) =>
      id == null || id.isEmpty ? '' : '?location=$id';

  // ---- Billing (payment itself happens on the web) ----

  static Future<SubscriptionInfo?> subscription() async {
    final res = await _api.get('/billing');
    final sub = res['subscription'];
    return sub is Map<String, dynamic> ? SubscriptionInfo.fromJson(sub) : null;
  }

  static Future<CreditsInfo> credits() async =>
      CreditsInfo.fromJson(await _api.get('/credits'));

  static Future<List<BillingInvoice>> invoices() async {
    final res = await _api.get('/billing/invoices');
    return asMaps(res['invoices']).map(BillingInvoice.fromJson).toList();
  }

  // ---- Profile ----

  static Future<void> updateProfile({
    String? name,
    String? phone,
    String? address,
    String? avatarDataUrl,
    String? email,
    String? companyName,
  }) async {
    await _api.put(
      '/auth/profile',
      body: {
        'name': ?name,
        'phone': ?phone,
        'address': ?address,
        'avatar_url': ?avatarDataUrl,
        'email': ?email,
        // Renames the workspace (the server added this for mobile sign-ups).
        'company_name': ?companyName,
      },
    );
  }

  static String avatarDataUrl(List<int> bytes, {String mime = 'image/jpeg'}) =>
      'data:$mime;base64,${base64Encode(bytes)}';

  /// [current] is optional: a mobile-number account has no password yet, and
  /// the server does not ask for the current one (the signed-in session is the
  /// proof).
  static Future<void> changePassword({
    String? current,
    required String password,
  }) async {
    await _api.post(
      '/auth/change-password',
      body: {
        'current_password': ?current,
        'password': password,
        'password_confirmation': password,
      },
    );
  }

  // ---- Support ----

  /// One page of this company's tickets (20 a page), newest first.
  static Future<TicketPage> tickets({
    String? status,
    String search = '',
    int page = 1,
  }) async {
    final res = await _api.get(
      supportTicketsPath(
        base: '/support',
        status: status,
        search: search,
        page: page,
      ),
    );
    return TicketPage.fromJson(res);
  }

  /// One ticket as the server has it now (a reply may have come in).
  static Future<SupportTicket> ticket(String id) async {
    final res = await _api.get('/support/$id');
    return SupportTicket.fromJson(asMap(res['ticket']));
  }

  static Future<SupportTicket> createTicket({
    required String subject,
    required String description,
    required String category,
    String priority = 'medium',
  }) async {
    final res = await _api.post(
      '/support',
      body: {
        'subject': subject,
        'description': description,
        'category': category,
        'priority': priority,
      },
    );
    return SupportTicket.fromJson(asMap(res['ticket']));
  }
}
