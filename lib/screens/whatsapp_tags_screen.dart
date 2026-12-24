import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../models/whatsapp_models.dart';
import '../services/access_problem.dart';
import '../services/api_service.dart';
import '../services/nav_access.dart';
import '../services/session.dart';
import '../services/whatsapp_service.dart';
import '../theme/brand.dart';
import '../widgets/offline_banner.dart';
import '../widgets/skeleton.dart';
import '../widgets/state_view.dart';
import '../widgets/wa_ui.dart';

/// The account's tags: the list used by the tag filter, the quick picks on a
/// contact and campaign targeting. A new tag can be added here (it is also
/// created by itself when a contact gets a tag). Removing a tag only takes it
/// off this list: contacts that already carry the tag keep it.
class WhatsAppTagsScreen extends StatefulWidget {
  const WhatsAppTagsScreen({
    super.key,
    this.loadTags,
    this.createTag,
    this.deleteTag,
  });

  final Future<List<WaTag>> Function()? loadTags;
  final Future<WaTag> Function(String name)? createTag;
  final Future<void> Function(String id)? deleteTag;

  @override
  State<WhatsAppTagsScreen> createState() => _WhatsAppTagsScreenState();
}

class _WhatsAppTagsScreenState extends State<WhatsAppTagsScreen> {
  final _name = TextEditingController();
  List<WaTag> _tags = [];
  bool _loading = true;
  bool _busy = false;
  Object? _error;
  String? _problem;

  bool get _canAdd =>
      navAllowed(Session.current, const NavRule(perm: 'contacts.create'));
  bool get _canDelete =>
      navAllowed(Session.current, const NavRule(perm: 'contacts.delete'));

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final list = await (widget.loadTags ?? WhatsAppService.tags)();
      if (!mounted) return;
      setState(() {
        _tags = list;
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

  Future<void> _add() async {
    final name = _name.text.trim();
    if (name.isEmpty || _busy) return;
    if (name.length > 64) {
      setState(() => _problem = 'A tag can have at most 64 letters.');
      return;
    }
    if (RegExp(r'[,;|]').hasMatch(name)) {
      setState(() => _problem = 'Add one tag at a time, without , ; or |.');
      return;
    }
    if (_tags.any((t) => t.name.toLowerCase() == name.toLowerCase())) {
      setState(() => _problem = 'You already have a tag called $name.');
      return;
    }
    setState(() {
      _busy = true;
      _problem = null;
    });
    try {
      final tag = await (widget.createTag ?? WhatsAppService.createTag)(name);
      if (!mounted) return;
      _name.clear();
      setState(() {
        _tags = [
          ..._tags,
          tag,
        ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
        _busy = false;
      });
      showToast(context, 'Tag added.');
    } catch (e) {
      if (!mounted) return;
      HapticFeedback.lightImpact();
      setState(() {
        _busy = false;
        _problem = errorLine(e);
      });
    }
  }

  Future<void> _delete(WaTag tag) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Remove "${tag.name}"?'),
        content: const Text(
          'The tag is taken off your list. Contacts that already have it '
          'keep it, and it comes back on the list when you tag someone with '
          'it again.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: bad),
            child: const Text('Remove tag'),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await (widget.deleteTag ?? WhatsAppService.deleteTag)(tag.id);
      if (!mounted) return;
      setState(() {
        _tags = _tags.where((t) => t.id != tag.id).toList();
        _busy = false;
      });
      showToast(context, 'Tag removed.');
    } catch (e) {
      if (!mounted) return;
      HapticFeedback.lightImpact();
      setState(() => _busy = false);
      showToast(context, errorLine(e));
    }
  }

  Color _dot(String hex) {
    final h = hex.replaceFirst('#', '');
    final v = int.tryParse(h, radix: 16);
    if (h.length != 6 || v == null) return brand;
    return Color(0xFF000000 | v);
  }

  Widget _body() {
    final error = _error;
    if (_loading) {
      return const SkeletonList(count: 5, itemHeight: 82, headerHeight: null);
    }
    if (error != null && _tags.isEmpty) {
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
                  title: 'Could not load tags',
                  text: friendlyException(error).message,
                  onRetry: () {
                    setState(() => _loading = true);
                    _load();
                  },
                ),
        ),
      );
    }
    if (_tags.isEmpty) {
      return const StateView(
        icon: Icons.sell_outlined,
        title: 'No tags yet',
        text:
            'Tag a contact (like vip or delhi) and the tag shows up here. '
            'You can also add one above.',
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
      itemCount: _tags.length,
      itemBuilder: (_, i) {
        final t = _tags[i];
        return Container(
          margin: const EdgeInsets.only(bottom: 8),
          decoration: cardDecoration(),
          child: ListTile(
            leading: Icon(Icons.sell_rounded, color: _dot(t.color)),
            title: Text(
              t.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.plusJakartaSans(
                fontWeight: FontWeight.w700,
                color: ink,
              ),
            ),
            trailing: _canDelete
                ? IconButton(
                    tooltip: 'Remove tag ${t.name}',
                    icon: const Icon(Icons.delete_outline_rounded, color: bad),
                    onPressed: _busy ? null : () => _delete(t),
                  )
                : null,
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: surface,
      appBar: AppBar(
        title: Text(
          'Tags',
          style: GoogleFonts.plusJakartaSans(
            fontWeight: FontWeight.w800,
            color: ink,
          ),
        ),
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        foregroundColor: ink,
      ),
      body: ContentWidth(
        child: Column(
          children: [
            const OfflineBanner(),
            if (_canAdd)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: TextField(
                  controller: _name,
                  enabled: !_busy,
                  textCapitalization: TextCapitalization.none,
                  textInputAction: TextInputAction.done,
                  maxLength: 64,
                  onSubmitted: (_) => _add(),
                  onChanged: (_) {
                    if (_problem != null) setState(() => _problem = null);
                  },
                  decoration:
                      waInputDecoration(
                        'New tag',
                        hint: 'for example: vip',
                        onWhite: false,
                      ).copyWith(
                        counterText: '',
                        errorText: _problem,
                        errorMaxLines: 3,
                        suffixIcon: IconButton(
                          tooltip: 'Add tag',
                          icon: const Icon(
                            Icons.add_circle_rounded,
                            color: brand,
                          ),
                          onPressed: _busy ? null : _add,
                        ),
                      ),
                ),
              ),
            Expanded(child: _body()),
          ],
        ),
      ),
    );
  }
}
