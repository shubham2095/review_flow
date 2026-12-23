import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/gbp_models.dart';
import '../services/access_problem.dart';
import '../services/gbp_service.dart';
import '../theme/brand.dart';
import 'wa_ui.dart';

/// "Your website": Eydia builds a one-page site from the location's Business
/// Info (services, hours, call and WhatsApp buttons, a map). Make it, open it,
/// copy or share the link, and rebuild it after Business Info changes. Making
/// it needs an active plan that includes Google; the server's answer is shown
/// if not.
class WebsiteCard extends StatefulWidget {
  const WebsiteCard({
    super.key,
    this.locationId,
    this.load,
    this.generate,
    this.open,
  });

  /// The location (null = the account's main one, as the server picks).
  final String? locationId;

  /// The server calls and the browser; replaceable in tests.
  final Future<BusinessSite?> Function(String? locationId)? load;
  final Future<BusinessSite> Function(String? locationId)? generate;
  final Future<bool> Function(Uri url)? open;

  @override
  State<WebsiteCard> createState() => _WebsiteCardState();
}

class _WebsiteCardState extends State<WebsiteCard> {
  BusinessSite? _site;
  bool _loading = true;
  bool _busy = false;
  String? _problem;

  @override
  void initState() {
    super.initState();
    _fetch();
  }

  Future<void> _fetch() async {
    setState(() {
      _loading = true;
      _problem = null;
    });
    try {
      final site = await (widget.load ?? _defaultLoad)(widget.locationId);
      if (!mounted) return;
      setState(() {
        _site = site;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _problem = errorLine(e);
      });
    }
  }

  static Future<BusinessSite?> _defaultLoad(String? id) =>
      GbpService.siteStatus(locationId: id);

  static Future<BusinessSite> _defaultGenerate(String? id) =>
      GbpService.generateSite(locationId: id);

  Future<void> _generate() async {
    if (_busy) return;
    final again = _site != null;
    if (again) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Rebuild your website?'),
          content: const Text(
            'The website is made again from your current Business Info. '
            'The link stays the same.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Rebuild'),
            ),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }
    setState(() {
      _busy = true;
      _problem = null;
    });
    try {
      final site = await (widget.generate ?? _defaultGenerate)(
        widget.locationId,
      );
      if (!mounted) return;
      setState(() {
        _site = site;
        _busy = false;
      });
      showToast(
        context,
        again ? 'Your website was rebuilt.' : 'Your website is live.',
      );
    } catch (e) {
      if (!mounted) return;
      HapticFeedback.lightImpact();
      setState(() {
        _busy = false;
        _problem = errorLine(e);
      });
    }
  }

  Future<void> _open(BusinessSite site) async {
    final uri = Uri.tryParse(site.url);
    var ok = false;
    if (uri != null) {
      try {
        ok =
            await (widget.open ??
                (u) => launchUrl(u, mode: LaunchMode.externalApplication))(uri);
      } catch (_) {
        ok = false;
      }
    }
    if (!ok && mounted) showToast(context, 'Could not open the website.');
  }

  Future<void> _copy(BusinessSite site) async {
    await Clipboard.setData(ClipboardData(text: site.url));
    if (mounted) showToast(context, 'Link copied.');
  }

  Future<void> _share(BusinessSite site, BuildContext buttonContext) async {
    // iPad needs to know where the share sheet should point from.
    final box = buttonContext.findRenderObject() as RenderBox?;
    final origin = box == null
        ? null
        : box.localToGlobal(Offset.zero) & box.size;
    try {
      await SharePlus.instance.share(
        ShareParams(
          text: site.url,
          subject: site.title.isEmpty ? null : site.title,
          sharePositionOrigin: origin,
        ),
      );
    } catch (_) {
      if (mounted) showToast(context, 'Could not open sharing.');
    }
  }

  TextStyle _text(double size, {FontWeight? weight, Color? color}) =>
      GoogleFonts.plusJakartaSans(
        fontSize: size,
        fontWeight: weight,
        color: color ?? muted,
        height: 1.4,
      );

  @override
  Widget build(BuildContext context) {
    final site = _site;
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: brand.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.public_rounded, color: brand),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    'Your website',
                    style: _text(15, weight: FontWeight.w800, color: ink),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (_loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 6),
              child: LinearProgressIndicator(minHeight: 3),
            )
          else if (site == null)
            Text(
              'Get a free one-page website for this business: your services, '
              'opening hours, call and WhatsApp buttons and a map, made from '
              'your Business Info.',
              style: _text(12.5),
            )
          else ...[
            if (site.title.isNotEmpty)
              Text(
                site.title,
                style: _text(13.5, weight: FontWeight.w700, color: ink),
              ),
            if (site.hasUrl) ...[
              const SizedBox(height: 2),
              SelectableText(
                site.url,
                style: _text(12.5, color: brand, weight: FontWeight.w600),
              ),
            ],
            if (site.publishedAt != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  'Updated ${site.publishedAt!.day}/${site.publishedAt!.month}/${site.publishedAt!.year}',
                  style: _text(11.5),
                ),
              ),
          ],
          if (_problem != null) ...[
            const SizedBox(height: 8),
            Semantics(
              liveRegion: true,
              child: Text(_problem!, style: _text(12.5, color: bad)),
            ),
          ],
          const SizedBox(height: 8),
          if (!_loading)
            Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (site != null && site.hasUrl) ...[
                  FilledButton.tonalIcon(
                    onPressed: () => _open(site),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(48, 44),
                    ),
                    icon: const Icon(Icons.open_in_new_rounded, size: 18),
                    label: const Text('Open'),
                  ),
                  IconButton(
                    tooltip: 'Copy the link',
                    onPressed: () => _copy(site),
                    icon: const Icon(Icons.copy_rounded),
                  ),
                  Builder(
                    builder: (ctx) => IconButton(
                      tooltip: 'Share the link',
                      onPressed: () => _share(site, ctx),
                      icon: const Icon(Icons.ios_share_rounded),
                    ),
                  ),
                ],
                if (_problem != null && site == null && !_busy)
                  TextButton(onPressed: _fetch, child: const Text('Retry')),
                TextButton.icon(
                  onPressed: _busy ? null : _generate,
                  style: TextButton.styleFrom(minimumSize: const Size(48, 44)),
                  icon: _busy
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Icon(
                          site == null
                              ? Icons.auto_awesome_rounded
                              : Icons.refresh_rounded,
                          size: 18,
                        ),
                  label: Text(
                    _busy
                        ? 'Building...'
                        : (site == null ? 'Create my website' : 'Rebuild'),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
