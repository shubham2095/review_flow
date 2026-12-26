import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../models/whatsapp_models.dart';
import '../services/access_problem.dart';
import '../services/api_service.dart';
import '../services/contact_import.dart';
import '../services/nav_access.dart';
import '../services/session.dart';
import '../services/whatsapp_service.dart';
import '../theme/brand.dart';
import '../widgets/text_scale.dart';
import '../widgets/fade_in.dart';
import '../widgets/hot_scan_bar.dart';
import '../widgets/offline_banner.dart';
import '../widgets/pressable.dart';
import '../widgets/skeleton.dart';
import '../widgets/state_view.dart';
import '../widgets/wa_ui.dart';
import 'whatsapp_blacklist_screen.dart';
import 'whatsapp_contact_import_screen.dart';
import 'whatsapp_contact_sheet.dart';
import 'whatsapp_tags_screen.dart';
import 'whatsapp_inbox_screen.dart' show shortWhen;

enum _Filter { all, hot, blocked, optedOut }

/// Contacts: search, quick filters (all, hot, blocked, opted out), add, and a
/// detail sheet to edit, block or delete. Blocked numbers have their own page.
class WhatsAppContactsScreen extends StatefulWidget {
  const WhatsAppContactsScreen({
    super.key,
    this.embedded = false,
    this.fetchPage,
    this.loadTags,
  });

  /// The server calls; replaceable in tests.
  final Future<WaContactPage> Function({
    String search,
    bool hot,
    bool blocked,
    bool optedOut,
    int page,
  })?
  fetchPage;
  final Future<List<WaTag>> Function()? loadTags;

  /// Inside the WhatsApp tabs: no AppBar (the shell has the top bar) and no
  /// second offline banner. The title and the "Blocked numbers" button move
  /// into a slim header at the top of the page.
  final bool embedded;

  @override
  State<WhatsAppContactsScreen> createState() => _WhatsAppContactsScreenState();
}

class _WhatsAppContactsScreenState extends State<WhatsAppContactsScreen> {
  final _search = TextEditingController();
  final _scroll = ScrollController();
  Timer? _debounce;

  List<WaContactRecord> _items = [];
  int _page = 1;
  int _total = 0;
  bool _hasMore = false;
  bool _loading = true;
  bool _loadingMore = false;

  /// The last try at the next page failed. Nothing loads by itself until the
  /// person taps Try again, scrolls or changes the list.
  bool _moreFailed = false;
  _Filter _filter = _Filter.all;

  /// A tag chosen to narrow the list (null: every tag).
  String? _tag;
  Object? _error;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.extentAfter < 400) _loadMore();
    });
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// The server's tag filter works on a list that is never filled in, so a
  /// tag is looked up as a search word and then matched exactly here.
  Future<WaContactPage> _fetch(int page) =>
      (widget.fetchPage ?? WhatsAppService.contacts)(
        search: _tag ?? _search.text.trim(),
        hot: _filter == _Filter.hot,
        blocked: _filter == _Filter.blocked,
        optedOut: _filter == _Filter.optedOut,
        page: page,
      );

  Future<void> _load() async {
    final gen = ++_generation;
    try {
      final res = await _fetch(1);
      if (!mounted || gen != _generation) return;
      setState(() {
        _items = res.items;
        _page = res.page;
        _total = res.total;
        _hasMore = res.hasMore;
        _error = null;
        _loading = false;
        _moreFailed = false;
      });
      _fillIfShort();
    } catch (e) {
      if (!mounted || gen != _generation) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || !_hasMore || _loading) return;
    setState(() => _loadingMore = true);
    final gen = _generation;
    try {
      final res = await _fetch(_page + 1);
      if (!mounted || gen != _generation) return;
      setState(() {
        final have = _items.map((c) => c.id).toSet();
        _items = [..._items, ...res.items.where((c) => !have.contains(c.id))];
        _page = res.page;
        _hasMore = res.hasMore;
        _moreFailed = false;
      });
    } catch (_) {
      // The next scroll or a tap on Try again tries once more.
      _moreFailed = true;
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  /// What is shown. With a tag chosen, only people who have exactly that tag
  /// (the server also returns names that merely contain the word), and the
  /// typed search narrows the loaded people by name, number or email.
  List<WaContactRecord> get _visible {
    final tag = _tag;
    if (tag == null) return _items;
    final q = _search.text.trim().toLowerCase();
    return [
      for (final c in _items)
        if (hasTag(c.tags, tag) &&
            (q.isEmpty ||
                c.name.toLowerCase().contains(q) ||
                c.phone.contains(q) ||
                c.email.toLowerCase().contains(q)))
          c,
    ];
  }

  /// With a tag chosen the list can come out short; keep reading pages until
  /// the screen has something to show.
  void _fillIfShort() {
    if (_tag != null &&
        _visible.length < 12 &&
        _hasMore &&
        !_loadingMore &&
        !_moreFailed) {
      _loadMore().then((_) {
        if (mounted) _fillIfShort();
      });
    }
  }

  void _retryMore() {
    setState(() => _moreFailed = false);
    _loadMore().then((_) {
      if (mounted) _fillIfShort();
    });
  }

  void _restart() {
    setState(() => _loading = true);
    _load();
  }

  void _snack(String text) {
    if (!mounted) return;
    showToast(context, text);
  }

  Future<void> _openSheet(WaContactRecord? contact) async {
    final message = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (_) => WhatsAppContactSheet(contact: contact),
    );
    if (message == null) return;
    _snack(message);
    _load();
  }

  Future<void> _openImport() async {
    final message = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => const WhatsAppContactImportScreen()),
    );
    if (message == null || !mounted) return;
    _snack(message);
    _load();
  }

  Future<void> _openTags() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => WhatsAppTagsScreen(loadTags: widget.loadTags),
      ),
    );
  }

  Future<void> _pickTag() async {
    List<WaTag> tags;
    try {
      tags = await (widget.loadTags ?? WhatsAppService.tags)();
    } catch (e) {
      _snack(errorLine(e));
      return;
    }
    if (!mounted) return;
    final choice = await showAppSheet<({String? tag})>(
      context,
      title: 'Show contacts with the tag',
      child: Builder(
        builder: (ctx) => Column(
          children: [
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.all_inclusive_rounded),
              title: const Text('All tags'),
              trailing: _tag == null
                  ? const Icon(Icons.check_rounded, color: brand)
                  : null,
              onTap: () => Navigator.pop(ctx, (tag: null)),
            ),
            if (tags.isEmpty)
              Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  'No tags yet. Tag a contact and it shows up here.',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 13,
                    color: muted,
                  ),
                ),
              ),
            for (final t in tags)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.sell_outlined),
                title: Text(
                  t.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: _tag?.toLowerCase() == t.name.toLowerCase()
                    ? const Icon(Icons.check_rounded, color: brand)
                    : null,
                onTap: () => Navigator.pop(ctx, (tag: t.name)),
              ),
          ],
        ),
      ),
    );
    if (choice == null || !mounted || choice.tag == _tag) return;
    setState(() => _tag = choice.tag);
    _restart();
  }

  Widget _menu() {
    final canImport = navAllowed(
      Session.current,
      const NavRule(perm: 'contacts.import'),
    );
    return PopupMenuButton<String>(
      tooltip: 'More',
      icon: const Icon(Icons.more_vert_rounded),
      onSelected: (v) {
        switch (v) {
          case 'import':
            _openImport();
          case 'tags':
            _openTags();
          case 'blocked':
            _openBlocked();
        }
      },
      itemBuilder: (_) => [
        if (canImport)
          const PopupMenuItem(value: 'import', child: Text('Import contacts')),
        const PopupMenuItem(value: 'tags', child: Text('Tags')),
        const PopupMenuItem(value: 'blocked', child: Text('Blocked numbers')),
      ],
    );
  }

  Future<void> _openBlocked() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => const WhatsAppBlacklistScreen()),
    );
  }

  /// What to say when there is nothing to list, for each search and filter.
  Widget _empty() {
    if (_tag != null) {
      return StateView(
        icon: Icons.sell_outlined,
        title: 'Nobody has the tag "$_tag"',
        text: _search.text.trim().isEmpty
            ? 'Tag a contact with it and they show up here.'
            : 'Try a different name or number, or choose All tags.',
      );
    }
    if (_search.text.trim().isNotEmpty) {
      return const StateView(
        icon: Icons.search_off_rounded,
        title: 'No contacts found',
        text: 'Try a different name, number, email or tag.',
      );
    }
    switch (_filter) {
      case _Filter.hot:
        return const StateView(
          icon: Icons.local_fire_department_outlined,
          title: 'No hot leads right now',
          text: 'Contacts the AI marks as hot leads show up here.',
        );
      case _Filter.blocked:
        return const StateView(
          icon: Icons.block_rounded,
          title: 'No blocked contacts',
          text: 'Contacts you block are listed here.',
        );
      case _Filter.optedOut:
        return const StateView(
          icon: Icons.unsubscribe_outlined,
          title: 'Nobody has opted out',
          text: 'Contacts who ask to stop receiving messages show up here.',
        );
      case _Filter.all:
        return const StateView(
          icon: Icons.contacts_outlined,
          title: 'No contacts yet',
          text:
              'People who message you are added here automatically. You can also add one with the button below.',
        );
    }
  }

  Widget _body() {
    final error = _error;
    final shown = _visible;
    if (_loading && _items.isEmpty) {
      return const SkeletonList(count: 6, itemHeight: 96, headerHeight: null);
    }
    if (error != null && _items.isEmpty) {
      final access = accessProblem(error);
      return Center(
        child: SingleChildScrollView(
          child: access != null
              ? StateView(
                  icon: access.icon,
                  title: access.title,
                  text: access.text,
                )
              : StateView.error(
                  title: 'Could not load contacts',
                  text: friendlyException(error).message,
                  onRetry: _restart,
                ),
        ),
      );
    }
    return RefreshIndicator(
      color: brand,
      onRefresh: _load,
      child: shown.isEmpty
          ? ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                if (_moreFailed)
                  StateView.error(
                    title: 'Could not load more contacts',
                    text: 'Check your connection and try again.',
                    onRetry: _retryMore,
                  )
                else
                  _empty(),
              ],
            )
          : ListView.builder(
              controller: _scroll,
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
              itemCount: shown.length + (_loadingMore || _moreFailed ? 1 : 0),
              itemBuilder: (_, i) {
                if (i >= shown.length) {
                  if (_moreFailed) {
                    return Center(
                      child: TextButton.icon(
                        onPressed: _retryMore,
                        icon: const Icon(Icons.refresh_rounded),
                        label: const Text('Could not load more. Try again'),
                      ),
                    );
                  }
                  return const Padding(
                    padding: EdgeInsets.all(16),
                    child: Center(
                      child: SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                  );
                }
                final c = shown[i];
                return FadeIn(
                  delay: i < 8 ? i * 30 : 0,
                  child: _ContactTile(contact: c, onTap: () => _openSheet(c)),
                );
              },
            ),
    );
  }

  Widget _searchField() {
    return TextField(
      controller: _search,
      textInputAction: TextInputAction.search,
      onChanged: (_) {
        if (_tag != null) {
          // The tag is looked up on the server; the typed words narrow what is
          // already loaded.
          setState(() {});
          return;
        }
        _debounce?.cancel();
        _debounce = Timer(const Duration(milliseconds: 450), _restart);
      },
      decoration: InputDecoration(
        hintText: 'Search name, number, email or tag',
        prefixIcon: const Icon(Icons.search_rounded),
        suffixIcon: _search.text.isEmpty
            ? null
            : IconButton(
                tooltip: 'Clear search',
                icon: const Icon(Icons.close_rounded),
                onPressed: () {
                  _search.clear();
                  if (_tag != null) {
                    setState(() {});
                  } else {
                    _restart();
                  }
                },
              ),
        filled: true,
        fillColor: Colors.white,
        contentPadding: EdgeInsets.zero,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide.none,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const labels = {
      _Filter.all: 'All',
      _Filter.hot: 'Hot',
      _Filter.blocked: 'Blocked',
      _Filter.optedOut: 'Opted out',
    };
    final title = _loading || _error != null || _tag != null
        ? 'Contacts'
        : 'Contacts ($_total)';
    return Scaffold(
      backgroundColor: surface,
      appBar: widget.embedded
          ? null
          : AppBar(
              title: Text(
                title,
                style: GoogleFonts.plusJakartaSans(
                  fontWeight: FontWeight.w800,
                  color: ink,
                ),
              ),
              backgroundColor: Colors.white,
              surfaceTintColor: Colors.transparent,
              foregroundColor: ink,
              actions: [_menu()],
            ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openSheet(null),
        icon: const Icon(Icons.person_add_alt_1_rounded),
        label: const Text('Add contact'),
      ),
      body: ContentWidth(
        child: Column(
          children: [
            if (!widget.embedded) const OfflineBanner(),
            if (widget.embedded)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 8, 0),
                child: Row(
                  children: [
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: Text(
                          title,
                          style: GoogleFonts.plusJakartaSans(
                            fontWeight: FontWeight.w800,
                            fontSize: 18,
                            color: ink,
                          ),
                        ),
                      ),
                    ),
                    _menu(),
                  ],
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Row(
                children: [
                  Expanded(child: _searchField()),
                  IconButton(
                    tooltip: 'Filter by tag',
                    isSelected: _tag != null,
                    icon: const Icon(Icons.sell_outlined),
                    selectedIcon: const Icon(Icons.sell_rounded, color: brand),
                    onPressed: _pickTag,
                  ),
                ],
              ),
            ),
            SizedBox(
              height: textScaled(context, 48),
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 6,
                ),
                children: [
                  if (_tag != null)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: InputChip(
                        avatar: const Icon(Icons.sell_outlined, size: 16),
                        label: Text('Tag: $_tag'),
                        selected: true,
                        onPressed: _pickTag,
                        onDeleted: () {
                          setState(() => _tag = null);
                          _restart();
                        },
                        deleteButtonTooltipMessage: 'Remove tag filter',
                      ),
                    ),
                  for (final f in _Filter.values)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(labels[f]!),
                        selected: _filter == f,
                        onSelected: (_) {
                          if (_filter == f) return;
                          _filter = f;
                          _restart();
                        },
                      ),
                    ),
                ],
              ),
            ),
            if (_filter == _Filter.hot) HotScanBar(onScanned: _load),
            Expanded(child: _body()),
          ],
        ),
      ),
    );
  }
}

class _ContactTile extends StatelessWidget {
  const _ContactTile({required this.contact, required this.onTap});

  final WaContactRecord contact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = contact;
    final flags = <Widget>[
      if (c.isHot) _Flag(c.hotLabel, bad, Icons.local_fire_department_rounded),
      if (c.isBlocked) const _Flag('Blocked', muted, Icons.block_rounded),
      if (c.optedOut) const _Flag('Opted out', warn, Icons.unsubscribe_rounded),
    ];
    final spoken = StringBuffer(c.title);
    if (c.name.trim().isNotEmpty) spoken.write(', ${c.phone}');
    if (c.isHot) {
      spoken.write(', hot lead, ${hotPriorityLabel(c.hotScore)} priority');
      if (c.hotReason.trim().isNotEmpty) {
        spoken.write(', ${c.hotReason.trim()}');
      }
    }
    if (c.isBlocked) spoken.write(', blocked');
    if (c.optedOut) spoken.write(', opted out');
    if (c.tags.isNotEmpty) spoken.write(', tags ${c.tags.join(', ')}');
    return Pressable(
      onTap: onTap,
      child: Semantics(
        label: spoken.toString(),
        excludeSemantics: true,
        child: Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(14),
          decoration: cardDecoration(),
          child: Row(
            children: [
              ContactAvatar(name: c.title),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            c.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.plusJakartaSans(
                              fontWeight: FontWeight.w700,
                              color: ink,
                            ),
                          ),
                        ),
                        Text(
                          shortWhen(c.lastInteractionAt),
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 11,
                            color: muted,
                          ),
                        ),
                      ],
                    ),
                    if (c.name.trim().isNotEmpty)
                      Text(
                        c.phone,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12,
                          color: muted,
                        ),
                      ),
                    if (c.isHot && c.hotReason.trim().isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          c.hotReason.trim(),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 12,
                            height: 1.3,
                            color: ink,
                          ),
                        ),
                      ),
                    if (c.tags.isNotEmpty || flags.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          ...flags,
                          for (final t in c.tags.take(3)) _TagChip(t),
                          if (c.tags.length > 3)
                            _TagChip('+${c.tags.length - 3}'),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Flag extends StatelessWidget {
  const _Flag(this.text, this.color, this.icon);

  final String text;
  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: color),
        const SizedBox(width: 2),
        Text(
          text,
          style: GoogleFonts.plusJakartaSans(
            fontSize: 11,
            fontWeight: FontWeight.w800,
            color: color,
          ),
        ),
      ],
    );
  }
}

class _TagChip extends StatelessWidget {
  const _TagChip(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: brand.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        text,
        style: GoogleFonts.plusJakartaSans(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: brand,
        ),
      ),
    );
  }
}
