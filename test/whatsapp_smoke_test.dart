import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:review_flow/models/agents_models.dart';
import 'package:review_flow/models/ai_media_models.dart';
import 'package:review_flow/models/invoicing_models.dart';
import 'package:review_flow/models/seo_models.dart';
import 'package:review_flow/screens/invoice_catalog.dart';
import 'package:review_flow/screens/invoice_catalog_sheets.dart';
import 'package:review_flow/screens/invoice_create_screen.dart';
import 'package:review_flow/screens/invoice_expenses.dart';
import 'package:review_flow/screens/admin_companies_screen.dart';
import 'package:review_flow/screens/admin_dashboard_screen.dart';
import 'package:review_flow/screens/admin_payments_screen.dart';
import 'package:review_flow/screens/admin_plans_screen.dart';
import 'package:review_flow/screens/admin_support_screen.dart';
import 'package:review_flow/models/account_models.dart';
import 'package:review_flow/screens/message_info_sheet.dart';
import 'package:review_flow/models/admin_ai_models.dart';
import 'package:review_flow/screens/admin_ai_insights_screen.dart';
import 'package:review_flow/screens/billing_screen.dart';
import 'package:review_flow/models/gbp_models.dart';
import 'package:review_flow/screens/gbp_locations_screen.dart';
import 'package:review_flow/widgets/ai_suggest_box.dart';
import 'package:review_flow/widgets/website_card.dart';
import 'package:review_flow/screens/login_screen.dart';
import 'package:review_flow/screens/send_location_sheet.dart';
import 'package:review_flow/widgets/hot_lead_card.dart';
import 'package:review_flow/widgets/location_tile.dart';
import 'package:review_flow/widgets/otp_sign_in_form.dart';
import 'package:review_flow/screens/plan_gate_screen.dart';
import 'package:review_flow/screens/profile_screen.dart';
import 'package:review_flow/services/products.dart';
import 'package:review_flow/screens/admin_pricing_screen.dart';
import 'package:review_flow/screens/invoice_profile_screen.dart';
import 'package:review_flow/screens/invoice_detail_screen.dart';
import 'package:review_flow/screens/invoice_sheets.dart';
import 'package:review_flow/screens/invoicing_screen.dart';
import 'package:review_flow/screens/ai_studio_screen.dart';
import 'package:review_flow/models/team_models.dart';
import 'package:review_flow/screens/seo_screen.dart';
import 'package:review_flow/screens/seo_sheets.dart';
import 'package:review_flow/models/whatsapp_models.dart';
import 'package:review_flow/screens/team_member_sheet.dart';
import 'package:review_flow/screens/team_screen.dart';
import 'package:review_flow/screens/agents_screen.dart';
import 'package:review_flow/screens/assign_agent_sheet.dart';
import 'package:review_flow/screens/whatsapp_analytics_screen.dart';
import 'package:review_flow/screens/whatsapp_blacklist_screen.dart';
import 'package:review_flow/screens/whatsapp_bots_screen.dart';
import 'package:review_flow/screens/whatsapp_bulk_create_screen.dart';
import 'package:review_flow/screens/whatsapp_bulk_detail_screen.dart';
import 'package:review_flow/screens/whatsapp_campaign_create_screen.dart';
import 'package:review_flow/screens/whatsapp_campaign_detail_screen.dart';
import 'package:review_flow/screens/whatsapp_campaigns_screen.dart';
import 'package:review_flow/screens/whatsapp_chat_screen.dart';
import 'package:review_flow/screens/whatsapp_chatbot_screen.dart';
import 'package:review_flow/screens/whatsapp_connect_sheet.dart';
import 'package:review_flow/screens/whatsapp_contact_info_sheet.dart';
import 'package:review_flow/screens/whatsapp_contact_sheet.dart';
import 'package:review_flow/screens/whatsapp_contacts_screen.dart';
import 'package:review_flow/screens/whatsapp_inbox_screen.dart';
import 'package:review_flow/screens/whatsapp_more_screen.dart';
import 'package:review_flow/screens/whatsapp_number_sheet.dart';
import 'package:review_flow/screens/whatsapp_screen.dart';
import 'package:review_flow/screens/whatsapp_shell.dart';
import 'package:review_flow/screens/whatsapp_template_create_screen.dart';
import 'package:review_flow/screens/whatsapp_template_picker.dart';
import 'package:review_flow/screens/whatsapp_template_sheet.dart';
import 'package:review_flow/screens/whatsapp_templates_screen.dart';
import 'package:review_flow/screens/whatsapp_workflow_screen.dart';

import 'test_helpers.dart';

// Smoke test: every WhatsApp screen and sheet builds without throwing and
// leaves no timer running after it is removed. There is no server in a test,
// so the screens end up on their error or empty states; that is expected, the
// test only guards against crashes (and against timers that never stop).

final _conversation = WaConversation.fromJson({
  'id': 'conv-1',
  'status': 'open',
  'unread_count': 2,
  'window_open': true,
  'last_message_preview': 'Hello',
  'contact': {'id': 'c1', 'name': 'Priya', 'phone': '919876543210'},
});

final _number = WaNumber.fromJson({
  'id': 'num-1',
  'phone_number_id': '123',
  'display_phone_number': '+91 98765 43210',
  'verified_name': 'Eydia',
  'quality_rating': 'GREEN',
  'status': 'connected',
  'is_default': true,
  'is_registered': false,
});

final _contact = WaContactRecord.fromJson({
  'id': 'c1',
  'phone': '919876543210',
  'name': 'Priya',
  'tag_list': 'vip, delhi',
  'is_hot': true,
});

final _template = WaTemplate.fromJson({
  'id': 't1',
  'name': 'order_update',
  'language': 'en_US',
  'category': 'UTILITY',
  'status': 'APPROVED',
  'components': [
    {'type': 'BODY', 'text': 'Hi, your order is on its way.'},
    {
      'type': 'BUTTONS',
      'buttons': [
        {'type': 'QUICK_REPLY', 'text': 'Thanks'},
      ],
    },
  ],
});

final Map<String, Widget Function()> _cases = {
  'WhatsAppScreen (home)': () => const WhatsAppScreen(),
  'WhatsAppShell (all tabs)': () => const WhatsAppShell(),
  'WhatsAppMoreScreen': () => WhatsAppMoreScreen(onOpenHome: () {}),
  'WhatsAppInboxScreen': () => const WhatsAppInboxScreen(),
  'WhatsAppInboxScreen (embedded)': () =>
      const WhatsAppInboxScreen(embedded: true),
  'WhatsAppChatScreen': () => WhatsAppChatScreen(conversation: _conversation),
  'WhatsAppContactsScreen': () => const WhatsAppContactsScreen(),
  'WhatsAppContactsScreen (embedded)': () =>
      const WhatsAppContactsScreen(embedded: true),
  'WhatsAppBlacklistScreen': () => const WhatsAppBlacklistScreen(),
  'WhatsAppTemplatesScreen': () => const WhatsAppTemplatesScreen(),
  'WhatsAppTemplateCreateScreen': () => const WhatsAppTemplateCreateScreen(),
  'WhatsAppCampaignsScreen': () => const WhatsAppCampaignsScreen(),
  'WhatsAppCampaignsScreen (embedded)': () =>
      const WhatsAppCampaignsScreen(embedded: true),
  'WhatsAppCampaignDetailScreen': () =>
      const WhatsAppCampaignDetailScreen(campaignId: 'camp-1'),
  'WhatsAppCampaignCreateScreen': () => const WhatsAppCampaignCreateScreen(),
  'WhatsAppBulkCreateScreen': () => const WhatsAppBulkCreateScreen(),
  'WhatsAppBulkDetailScreen': () =>
      const WhatsAppBulkDetailScreen(bulkId: 'bulk-1'),
  'WhatsAppBotsScreen': () => const WhatsAppBotsScreen(),
  'WhatsAppChatbotScreen': () =>
      const WhatsAppChatbotScreen(chatbotId: 'bot-1'),
  'WhatsAppWorkflowScreen': () =>
      const WhatsAppWorkflowScreen(workflowId: 'flow-1'),
  'WhatsAppAnalyticsScreen': () => const WhatsAppAnalyticsScreen(),
  'WhatsAppConnectSheet': () => const WhatsAppConnectSheet(),
  'WhatsAppNumberSheet': () => WhatsAppNumberSheet(number: _number),
  'WhatsAppContactSheet (new)': () => const WhatsAppContactSheet(),
  'WhatsAppContactSheet (edit)': () => WhatsAppContactSheet(contact: _contact),
  'WhatsAppTemplateSheet': () => WhatsAppTemplateSheet(template: _template),
  'WhatsAppContactInfoSheet': () =>
      WhatsAppContactInfoSheet(conversation: _conversation),
  'WhatsAppTemplatePicker': () => const WhatsAppTemplatePicker(),
  'AiStudioScreen': () => const AiStudioScreen(),
  'AiMediaViewer (picture)': () => const AiMediaViewer(
    media: AiMedia(
      id: 'm1',
      prompt: 'A festive Diwali offer banner',
      imageData:
          'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
      source: 'ai',
    ),
  ),
  'AiMediaViewer (no picture)': () => const AiMediaViewer(
    media: AiMedia(id: 'm2', prompt: 'A banner', source: 'fallback'),
  ),
  'InvoicingScreen': () => const InvoicingScreen(),
  'InvoiceCreateScreen': () => const InvoiceCreateScreen(),
  'InvoiceDetailScreen': () =>
      const InvoiceDetailScreen(invoiceId: 'i1', number: 'INV-0001'),
  'InvoiceLineSheet (new)': () => const InvoiceLineSheet(
    services: [
      InvoiceServiceItem(
        id: 's1',
        name: 'Logo design',
        price: 500,
        gstPercent: 18,
      ),
    ],
  ),
  'InvoiceLineSheet (edit)': () => const InvoiceLineSheet(
    initial: DraftLine(
      description: 'Hosting',
      quantity: 1,
      unitPrice: 1000,
      gstPercent: 5,
    ),
  ),
  'CustomerSheet (new)': () => const CustomerSheet(),
  'CustomerSheet (edit)': () => const CustomerSheet(
    customer: InvoiceCustomer(
      id: 'c1',
      name: 'Asha Rao',
      email: 'asha@example.com',
      gstin: '27ABCDE1234F1Z5',
    ),
  ),
  'InvoiceCatalogTab': () => const InvoiceCatalogTab(),
  'InvoiceExpensesTab': () => const InvoiceExpensesTab(),
  'InvoiceProfileScreen': () => const InvoiceProfileScreen(),
  'AdminPricingScreen': () => const AdminPricingScreen(),
  'PlanGateScreen (product)': () => PlanGateScreen(
    product: Product.whatsapp,
    onUnlocked: () {},
    onSignedOut: () {},
    onBack: () {},
  ),
  'PlanGateScreen (no plan)': () =>
      PlanGateScreen(onUnlocked: () {}, onSignedOut: () {}),
  'AdminCompaniesScreen': () => const AdminCompaniesScreen(),
  'AdminPlansScreen': () => const AdminPlansScreen(),
  'AdminSupportScreen': () => const AdminSupportScreen(),
  'ProfileScreen (platform admin)': () =>
      ProfileScreen(onSignedOut: () {}, platformAdmin: true),
  'AdminPaymentsScreen': () => const AdminPaymentsScreen(),
  'AdminDashboardScreen': () => AdminDashboardScreen(
    onOpenCompanies: (_) {},
    onOpenPlans: () {},
    onOpenPayments: () {},
  ),
  'AdminBillingSettingsTab': () => const AdminBillingSettingsTab(),
  'ExpenseSheet': () => const ExpenseSheet(categories: ['Rent', 'Ads']),
  'ServiceSheet (new)': () => const ServiceSheet(
    categories: [InvoiceCategory(id: 'g1', name: 'Design')],
  ),
  'ServiceSheet (edit)': () => const ServiceSheet(
    categories: [InvoiceCategory(id: 'g1', name: 'Design')],
    service: InvoiceServiceItem(
      id: 's1',
      name: 'Logo design',
      price: 500,
      gstPercent: 18,
      categoryId: 'g1',
      category: 'Design',
    ),
  ),
  'CategorySheet': () => const CategorySheet(),
  'SeoScreen': () => const SeoScreen(),
  'SeoKeywordSheet': () => const SeoKeywordSheet(
    places: [
      SeoPlace(id: 'l1', name: 'Main shop'),
      SeoPlace(id: 'l2', name: 'Second shop'),
    ],
    initialKeyword: 'bakery in pune',
    initialCity: 'Pune',
  ),
  'SeoCompetitorSheet': () => const SeoCompetitorSheet(),
  'SeoHistorySheet': () => const SeoHistorySheet(
    keyword: SeoKeyword(id: 'k1', keyword: 'bakery in pune'),
  ),
  'SeoRankResultSheet': () => const SeoRankResultSheet(
    keyword: SeoKeyword(id: 'k1', keyword: 'bakery in pune'),
    result: SeoRankResult(
      source: 'ai',
      rank: 'Top 3',
      summary: 'You show well.',
      tips: ['Post weekly', 'Reply to reviews'],
    ),
  ),
  'SeoAnalysisSheet': () => const SeoAnalysisSheet(
    competitor: SeoCompetitor(id: 'c1', name: 'Rival Bakery'),
    analysis: SeoAnalysis(
      source: 'ai',
      summary: 'You lead on reviews.',
      strengths: ['4.6 stars'],
      gaps: ['Fewer posts'],
      actions: ['Post weekly'],
      myName: 'Main shop',
      myAverage: 4.6,
      myReviews: 120,
    ),
  ),
  'TeamScreen': () => const TeamScreen(),
  'TeamMemberSheet (new)': () => const TeamMemberSheet(features: _teamFeatures),
  'TeamMemberSheet (edit)': () => const TeamMemberSheet(
    features: _teamFeatures,
    member: TeamMember(
      id: 'u1',
      name: 'Asha Rao',
      email: 'asha@example.com',
      features: ['inbox'],
    ),
  ),
  'AgentsScreen': () => const AgentsScreen(),
  'AgentDetailScreen': () => const AgentDetailScreen(
    agent: WaAgent(id: 'a1', name: 'Asha Rao', email: 'asha@example.com'),
  ),
  'AssignAgentSheet': () =>
      const AssignAgentSheet(conversationId: 'c1', currentAgent: 'Asha Rao'),
  'SendLocationSheet': () => const SendLocationSheet(),
  'MessageInfoSheet (failed)': () => MessageInfoSheet(
    message: WaMessage.fromJson({
      'id': 'm1',
      'direction': 'outbound',
      'type': 'text',
      'status': 'failed',
      'body': 'A long message to a customer about their order and delivery',
      'sent_at': '2026-12-24T10:00:00',
      'error_code': '131047',
      'error_message':
          'Message failed to send because more than 24 hours have passed',
    }),
  ),
  'AdminAiInsightsScreen': () => AdminAiInsightsScreen(
    load: (range) async => AdminAiInsights.fromJson({
      'range': range,
      'usd_to_inr': 88,
      'totals': {
        'range': {'usd': 8.12, 'inr': 714.86},
        'today': {'usd': 0.2, 'inr': 17.6},
        'month_to_date': {'usd': 5.5, 'inr': 484},
        'all_time': {'usd': 1234.5, 'inr': 108636},
      },
      'by_provider': [
        {
          'provider': 'anthropic',
          'calls': 1200,
          'input_tokens': 2500000,
          'output_tokens': 400000,
          'images': 30,
          'cost_usd': 6.5,
          'cost_inr': 572,
        },
      ],
      'by_model': [
        {
          'provider': 'anthropic',
          'model': 'claude-opus-5-with-a-very-long-model-name',
          'calls': 3,
          'cost_usd': 1,
          'cost_inr': 88,
        },
      ],
      'images': {
        'count': 3,
        'total': {'usd': 1, 'inr': 88},
      },
      'daily': [
        for (var i = 0; i < 30; i++) {'date': '2026-12-01', 'cost_usd': i / 10},
      ],
      'providers': {
        'gemini': {
          'has_key': true,
          'active': true,
          'model': 'gemini-3.6-flash',
          'spent_all_time_usd': 12.4,
          'remaining_inr': 3308.8,
        },
      },
      'note': 'Estimated from the app\'s own per-call usage.',
    }),
  ),
  'BillingInvoiceRow': () => Padding(
    padding: const EdgeInsets.all(16),
    child: BillingInvoiceRow(
      invoice: BillingInvoice.fromJson({
        'number': 'INV-2026-000123',
        'status': 'paid',
        'total': '₹5,310.00',
        'issued_at': '2026-12-12T10:00:00+05:30',
        'meta': {
          'plan_name': 'Growth Plus Business Premium',
          'billing_months': 18,
          'period_start': '2026-12-12',
          'period_end': '2028-06-12',
        },
      }),
    ),
  ),
  'AiSuggestBox': () => SingleChildScrollView(
    padding: const EdgeInsets.all(16),
    child: AiSuggestBox(prompt: TextEditingController()),
  ),
  'GbpLocationsScreen': () => GbpLocationsScreen(
    load: () async => GbpOverview.fromJson({
      'max_locations': 2,
      'slots_used': 1,
      'slots_available': 1,
      'locations': [
        {
          'id': 'l1',
          'name': 'Sharma Sweets and Namkeen, Main Branch on MG Road',
          'address': 'MG Road, Mumbai, Maharashtra 400001',
          'total_reviews': 12,
          'connected': true,
          'slot_no': 1,
        },
      ],
      'hidden_locations': [
        {
          'id': 'l2',
          'name': 'Second branch',
          'review_count': 3,
          'connected': false,
          'reserved': true,
          'slot_no': 2,
          'can_connect': true,
        },
      ],
      'stats': <String, dynamic>{},
      'summary': <String, dynamic>{},
    }),
  ),
  'WebsiteCard': () => WebsiteCard(
    locationId: 'l1',
    load: (_) async => const BusinessSite(
      id: 's1',
      title: 'Sharma Sweets and Namkeen, Main Branch',
      url: 'https://eydia.in/s/sharma-sweets-and-namkeen-main-branch',
    ),
  ),
  'RuleSheet (photo rule)': () => RuleSheet(
    chatbotId: 'b1',
    rule: WaChatRule.fromJson({
      'id': 'r1',
      'keyword': 'menu',
      'response_type': 'document',
      'response_text': 'Our menu card',
      'media_url': 'https://eydia.in/media/a/a-long-menu-card-file-name.pdf',
    }),
  ),
  'HotLeadCard': () => HotLeadCard(
    contactId: 'c1',
    name: 'Priya',
    score: 87,
    reason: 'Asked for the price twice and wants to visit the shop today.',
    onRemoved: () {},
  ),
  'LocationTile': () => const LocationTile(
    place: WaLocation(
      latitude: 19.076,
      longitude: 72.8777,
      name: 'Our shop on a very long road name that wraps',
      address: 'MG Road, Mumbai, Maharashtra',
    ),
  ),
  'LoginScreen': () => LoginScreen(onLoggedIn: () {}),
  'OtpSignInForm': () =>
      SingleChildScrollView(child: OtpSignInForm(onSignedIn: () {})),
};

const _teamFeatures = [
  TeamFeature(key: 'inbox', label: 'Inbox (chats)'),
  TeamFeature(key: 'contacts', label: 'Contacts'),
];

void main() {
  for (final entry in _cases.entries) {
    testWidgets('${entry.key} builds and cleans up', (tester) async {
      ignoreFontErrors();
      tester.view.physicalSize = const Size(420, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(MaterialApp(home: Scaffold(body: entry.value())));
      await tester.pump(const Duration(milliseconds: 200));
      // Let the entrance animations and failed network calls finish.
      await tester.pump(const Duration(seconds: 2));
      expectNoRealErrors(tester);

      // Remove the screen: its timers must stop, or the test fails with
      // "A Timer is still pending".
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
      expectNoRealErrors(tester);
    });

    // A small phone with the text enlarged 1.5x: nothing may overflow.
    testWidgets('${entry.key} fits a small phone at 1.5x text', (tester) async {
      ignoreFontErrors();
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(1.5)),
            child: child!,
          ),
          home: Scaffold(body: entry.value()),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump(const Duration(seconds: 2));
      expectNoRealErrors(tester);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
      expectNoRealErrors(tester);
    });
  }
}
