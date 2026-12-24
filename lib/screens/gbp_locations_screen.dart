import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:url_launcher/url_launcher.dart';

import '../models/gbp_models.dart';
import '../services/access_problem.dart';
import '../services/api_service.dart';
import '../services/gbp_service.dart';
import '../services/location_slots.dart';
import '../services/location_store.dart';
import '../services/platform_rules.dart';
import '../services/web_handoff.dart';
import '../theme/brand.dart';
import '../widgets/offline_banner.dart';
import '../widgets/skeleton.dart';
import '../widgets/state_view.dart';
import '../widgets/wa_ui.dart';

/// The server calls this screen makes, replaceable in tests.
class LocationActions {
  const LocationActions({
    this.connect = GbpService.connectLocation,
    this.disconnect = GbpService.disconnectLocation,
    this.keepOnly = GbpService.keepOnlyLocation,
    this.disconnectGoogle = GbpService.disconnectGoogle,
    this.remove = GbpService.removeLocation,
    this.openUrl = _launch,
  });

  static Future<bool> _launch(Uri uri) =>
      launchUrl(uri, mode: LaunchMode.externalApplication);

  final Future<String> Function(String id) connect;
  final Future<String> Function(String id) disconnect;
  final Future<String> Function(String id) keepOnly;
  final Future<String> Function() disconnectGoogle;
  final Future<String> Function(String id) remove;
  final Future<bool> Function(Uri uri) openUrl;
}

/// Manage locations: which of the account's Google locations hold one of the
/// plan's slots (connected) and which do not, connect and disconnect them,
/// keep only one, or disconnect Google. Buying more slots is not done in the
/// app: on Android a button opens the website, the iPhone only says the slots
/// are used (platform_rules.dart).
class GbpLocationsScreen extends StatefulWidget {
  const GbpLocationsScreen({
    super.key,
    this.load,
    this.actions = const LocationActions(),
  });

  /// Loads the numbers; replaceable in tests.
  final Future<GbpOverview> Function()? load;
  final LocationActions actions;

  @override
  State<GbpLocationsScreen> createState() => _GbpLocationsScreenState();
}

class _GbpLocationsScreenState extends State<GbpLocationsScreen> {
  GbpOverview? _data;
  Object? _error;
  bool _loading = true;

  /// The location being changed (or 'google'): everything else waits.
  String? _busy;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final data = await (widget.load ?? GbpService.overview)();
      await LocationStore.setLocations(data.locations);
      if (!mounted) return;
      setState(() {
        _data = data;
        _error = null;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  void _toast(String text) {
    if (mounted) showToast(context, text);
  }

  /// Runs [action], says what the server answered, and reloads the numbers.
  Future<void> _run(
    String key,
    Future<String> Function() action, {
    String Function(Object error)? onError,
  }) async {
    if (_busy != null) return;
    setState(() => _busy = key);
    try {
      _toast(await action());
      await _load();
    } catch (e) {
      HapticFeedback.lightImpact();
      _toast(onError != null ? onError(e) : errorLine(e));
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<void> _connect(GbpLocation l) => _run(
    l.id,
    () => widget.actions.connect(l.id),
    onError: (e) => connectRefusedMessage(friendlyException(e)),
  );

  Future<void> _disconnect(GbpLocation l) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Disconnect ${l.name}?'),
        content: const Text(
          'It stops showing in your dashboard. Nothing is deleted. Its slot '
          'stays reserved, and only this location can use it again.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Disconnect'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await _run(l.id, () => widget.actions.disconnect(l.id));
  }

  Future<void> _keepOnly(GbpLocation l, int others) async {
    final ok = await _confirmTyped(
      title: 'Keep only ${l.name}?',
      body:
          'This permanently removes the other $others '
          '${others == 1 ? 'location' : 'locations'} from Eydia, with their '
          'reviews, posts and photos. A later sync will not bring them back. '
          'Your listings on Google are not touched. This cannot be undone.',
      word: kConfirmRemoveOthers,
      action: 'Remove the others',
    );
    if (ok != true || !mounted) return;
    await _run(l.id, () => widget.actions.keepOnly(l.id));
  }

  /// One location, for good: it and its reviews, posts and photos.
  Future<void> _remove(GbpLocation l) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Remove ${l.name}?'),
        content: const Text(
          'This permanently removes the location from Eydia with its reviews, '
          'posts and photos. A later sync will not bring it back. Your '
          'listing on Google is not touched. This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: bad),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await _run(l.id, () => widget.actions.remove(l.id));
  }

  /// The live listing: a Google search for the name and address finds it.
  Future<void> _viewOnGoogle(GbpLocation l) async {
    final q = [l.name, l.address].where((e) => e.isNotEmpty).join(', ');
    final uri = Uri.https('www.google.com', '/search', {'q': q});
    try {
      if (!await widget.actions.openUrl(uri)) {
        _toast('No app found to open this.');
      }
    } catch (_) {
      _toast('No app found to open this.');
    }
  }

  Future<void> _disconnectGoogle() async {
    final ok = await _confirmTyped(
      title: 'Disconnect Google?',
      body:
          'Eydia signs out of your Google account and removes every location '
          'synced from it, with their reviews, posts and photos. Your '
          'listings on Google are not touched. You can connect Google again '
          'later and sync, but what Eydia kept is gone. This cannot be undone.',
      word: kConfirmDisconnectGoogle,
      action: 'Disconnect Google',
    );
    if (ok != true || !mounted) return;
    await _run('google', widget.actions.disconnectGoogle);
  }

  Future<bool?> _confirmTyped({
    required String title,
    required String body,
    required String word,
    required String action,
  }) {
    return showDialog<bool>(
      context: context,
      builder: (ctx) => _TypedConfirmDialog(
        title: title,
        body: body,
        word: word,
        action: action,
      ),
    );
  }

  Future<void> _moreOnWeb() async {
    try {
      await openInWeb(next: '/billing');
    } catch (e) {
      _toast(errorLine(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: surface,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        foregroundColor: ink,
        title: Text(
          'Locations',
          style: GoogleFonts.plusJakartaSans(
            fontWeight: FontWeight.w800,
            color: ink,
          ),
        ),
      ),
      body: Column(
        children: [
          const OfflineBanner(),
          Expanded(child: _content()),
        ],
      ),
    );
  }

  Widget _content() {
    final data = _data;
    if (_loading && data == null) {
      return const SkeletonList(count: 4, itemHeight: 110, headerHeight: 120);
    }
    if (data == null) {
      final access = accessProblem(_error!);
      return Center(
        child: SingleChildScrollView(
          child: access != null
              ? StateView(
                  icon: access.icon,
                  title: access.title,
                  text: access.text,
                )
              : StateView.error(
                  title: 'Could not load your locations',
                  text: errorLine(_error!),
                  onRetry: _load,
                ),
        ),
      );
    }

    final q = _query.trim().toLowerCase();
    bool match(GbpLocation l) => q.isEmpty || l.name.toLowerCase().contains(q);
    final total = data.locations.length + data.hiddenLocations.length;
    final connected = data.locations.where(match).toList();
    final others = data.hiddenLocations.where(match).toList();
    final full = slotsFull(data);

    return RefreshIndicator(
      color: brand,
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          _SlotsCard(
            data: data,
            onMore: (full && planPurchaseLinkAllowed) ? _moreOnWeb : null,
          ),
          if (total > 5)
            Padding(
              padding: const EdgeInsets.only(top: 14),
              child: TextField(
                onChanged: (v) => setState(() => _query = v),
                textInputAction: TextInputAction.search,
                decoration: waInputDecoration(
                  'Search locations',
                  onWhite: true,
                ).copyWith(prefixIcon: const Icon(Icons.search_rounded)),
              ),
            ),
          if (q.isNotEmpty && connected.isEmpty && others.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 24),
              child: Text(
                'No locations match "$_query".',
                textAlign: TextAlign.center,
                style: GoogleFonts.plusJakartaSans(color: muted),
              ),
            ),
          if (total == 0)
            const Padding(
              padding: EdgeInsets.only(top: 24),
              child: StateView(
                icon: Icons.place_outlined,
                title: 'No locations yet',
                text:
                    'Connect Google and sync from the dashboard to bring in '
                    'your business locations.',
              ),
            ),
          if (connected.isNotEmpty) ...[
            _Heading('Connected (${connected.length})'),
            for (final l in connected)
              _LocationTile(
                location: l,
                busy: _busy == l.id,
                disabled: _busy != null,
                connected: true,
                onDisconnect: () => _disconnect(l),
                onKeepOnly: total > 1 ? () => _keepOnly(l, total - 1) : null,
                onRemove: () => _remove(l),
                onViewGoogle: () => _viewOnGoogle(l),
              ),
          ],
          if (others.isNotEmpty) ...[
            _Heading('Not connected (${others.length})'),
            for (final l in others)
              _LocationTile(
                location: l,
                busy: _busy == l.id,
                disabled: _busy != null,
                connected: false,
                blockedReason: connectBlockedReason(l, data),
                onConnect: () => _connect(l),
                onRemove: () => _remove(l),
                onViewGoogle: () => _viewOnGoogle(l),
              ),
          ],
          const SizedBox(height: 28),
          _GoogleCard(
            busy: _busy == 'google',
            disabled: _busy != null,
            onDisconnect: _disconnectGoogle,
          ),
        ],
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 22, 4, 10),
      child: Semantics(
        header: true,
        child: Text(
          text,
          style: GoogleFonts.plusJakartaSans(
            fontSize: 15,
            fontWeight: FontWeight.w800,
            color: ink,
          ),
        ),
      ),
    );
  }
}

/// "1 of 2 location slots used", a bar, and what the slots mean.
class _SlotsCard extends StatelessWidget {
  const _SlotsCard({required this.data, this.onMore});

  final GbpOverview data;

  /// Set only where buying is allowed and the slots are full (Android).
  final VoidCallback? onMore;

  @override
  Widget build(BuildContext context) {
    final fraction = slotFraction(data);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            slotSummary(data),
            style: GoogleFonts.plusJakartaSans(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: ink,
            ),
          ),
          if (fraction != null) ...[
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: fraction,
                minHeight: 8,
                backgroundColor: track,
                color: fraction >= 1 ? warn : brand,
              ),
            ),
          ],
          const SizedBox(height: 10),
          Text(
            'A connected location shows in your dashboard, reviews and '
            'posts. When you disconnect one, its slot stays reserved: only '
            'that same location can use it again.',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 12.5,
              height: 1.4,
              color: muted,
            ),
          ),
          if (slotsFull(data)) ...[
            const SizedBox(height: 10),
            Text(
              'All the slots on your plan are in use.',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: warn,
              ),
            ),
          ],
          if (onMore != null)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: onMore,
                style: TextButton.styleFrom(
                  minimumSize: const Size(48, 44),
                  padding: EdgeInsets.zero,
                ),
                icon: const Icon(Icons.open_in_new_rounded, size: 18),
                label: const Text('Get more locations on the website'),
              ),
            ),
        ],
      ),
    );
  }
}

class _LocationTile extends StatelessWidget {
  const _LocationTile({
    required this.location,
    required this.busy,
    required this.disabled,
    required this.connected,
    this.blockedReason,
    this.onConnect,
    this.onDisconnect,
    this.onKeepOnly,
    this.onRemove,
    this.onViewGoogle,
  });

  final GbpLocation location;
  final bool busy;

  /// Another location is being changed.
  final bool disabled;
  final bool connected;
  final String? blockedReason;
  final VoidCallback? onConnect;
  final VoidCallback? onDisconnect;
  final VoidCallback? onKeepOnly;
  final VoidCallback? onRemove;
  final VoidCallback? onViewGoogle;

  @override
  Widget build(BuildContext context) {
    final l = location;
    final slot = l.slotNo;
    final reviews = l.reviewCount;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(14, 12, 6, 8),
      decoration: cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  l.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: ink,
                  ),
                ),
              ),
              if (onKeepOnly != null ||
                  onRemove != null ||
                  onViewGoogle != null)
                PopupMenuButton<String>(
                  tooltip: 'More for ${l.name}',
                  enabled: !disabled,
                  onSelected: (v) {
                    switch (v) {
                      case 'only':
                        onKeepOnly?.call();
                      case 'remove':
                        onRemove?.call();
                      case 'google':
                        onViewGoogle?.call();
                    }
                  },
                  itemBuilder: (_) => [
                    if (onViewGoogle != null)
                      const PopupMenuItem(
                        value: 'google',
                        child: Text('View on Google'),
                      ),
                    if (connected && onKeepOnly != null)
                      const PopupMenuItem(
                        value: 'only',
                        child: Text('Keep only this location'),
                      ),
                    if (onRemove != null)
                      const PopupMenuItem(
                        value: 'remove',
                        child: Text('Remove permanently'),
                      ),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 2),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Text(
              [
                if (l.address.isNotEmpty) l.address,
                '$reviews ${reviews == 1 ? 'review' : 'reviews'}',
              ].join(' · '),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.plusJakartaSans(fontSize: 12, color: muted),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (connected && slot != null)
                InfoChip('Slot $slot', icon: Icons.link_rounded, color: good),
              if (!connected && l.reserved)
                InfoChip(
                  slot == null ? 'Slot reserved' : 'Slot $slot reserved',
                  icon: Icons.lock_clock_rounded,
                  color: warn,
                ),
              if (connected)
                TextButton(
                  onPressed: (disabled || busy) ? null : onDisconnect,
                  style: TextButton.styleFrom(
                    minimumSize: const Size(48, 44),
                    foregroundColor: bad,
                  ),
                  child: busy ? const _Spinner() : const Text('Disconnect'),
                )
              else
                FilledButton.tonal(
                  onPressed: (disabled || busy || blockedReason != null)
                      ? null
                      : onConnect,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(48, 44),
                  ),
                  child: busy ? const _Spinner() : const Text('Connect'),
                ),
            ],
          ),
          if (!connected && blockedReason != null)
            Padding(
              padding: const EdgeInsets.only(top: 4, right: 8, bottom: 4),
              child: Text(
                blockedReason!,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 11.5,
                  color: muted,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Spinner extends StatelessWidget {
  const _Spinner();

  @override
  Widget build(BuildContext context) => const SizedBox(
    width: 16,
    height: 16,
    child: CircularProgressIndicator(strokeWidth: 2),
  );
}

class _GoogleCard extends StatelessWidget {
  const _GoogleCard({
    required this.busy,
    required this.disabled,
    required this.onDisconnect,
  });

  final bool busy;
  final bool disabled;
  final VoidCallback onDisconnect;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: bad.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: bad.withValues(alpha: 0.18)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Google account',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 14.5,
              fontWeight: FontWeight.w800,
              color: ink,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Disconnecting signs Eydia out of Google and removes every '
            'synced location from Eydia. Your listings on Google are not '
            'touched.',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 12.5,
              height: 1.4,
              color: muted,
            ),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: (disabled || busy) ? null : onDisconnect,
            style: OutlinedButton.styleFrom(
              foregroundColor: bad,
              minimumSize: const Size(48, 48),
              side: BorderSide(color: bad.withValues(alpha: 0.5)),
            ),
            icon: busy ? const _Spinner() : const Icon(Icons.link_off_rounded),
            label: const Text('Disconnect Google'),
          ),
        ],
      ),
    );
  }
}

/// A warning that needs the person to type a word before the red button works.
class _TypedConfirmDialog extends StatefulWidget {
  const _TypedConfirmDialog({
    required this.title,
    required this.body,
    required this.word,
    required this.action,
  });

  final String title;
  final String body;
  final String word;
  final String action;

  @override
  State<_TypedConfirmDialog> createState() => _TypedConfirmDialogState();
}

class _TypedConfirmDialogState extends State<_TypedConfirmDialog> {
  final _typed = TextEditingController();

  @override
  void dispose() {
    _typed.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ready = confirmWordMatches(_typed.text, widget.word);
    return AlertDialog(
      title: Text(widget.title),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.body),
            const SizedBox(height: 14),
            TextField(
              controller: _typed,
              autofocus: true,
              textCapitalization: TextCapitalization.characters,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: 'Type ${widget.word} to confirm',
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: bad),
          onPressed: ready ? () => Navigator.pop(context, true) : null,
          child: Text(widget.action),
        ),
      ],
    );
  }
}
