import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../models/admin_site_models.dart';
import '../services/admin_service.dart';
import '../services/api_service.dart';
import '../theme/brand.dart';
import '../widgets/admin_image_field.dart';
import '../widgets/admin_ui.dart';
import '../widgets/brand_kit_card.dart' show PickedLogo;
import '../widgets/fade_in.dart';
import '../widgets/skeleton.dart';

/// What the work screen asks the server to do. Tests give their own.
class WorkActions {
  const WorkActions({
    this.load = AdminService.siteWork,
    this.save = AdminService.saveSiteWork,
    this.delete = AdminService.deleteSiteWork,
    this.pick = pickSiteImage,
    this.upload = AdminService.uploadSiteImage,
  });

  final Future<SiteWorkData> Function() load;
  final Future<SiteWork> Function(String? id, Map<String, dynamic> body) save;
  final Future<void> Function(String id) delete;
  final Future<PickedLogo?> Function() pick;
  final Future<String> Function(List<int> bytes, String name) upload;
}

/// The portfolio shown category by category in "Our Work" on the website.
class AdminWorkScreen extends StatefulWidget {
  const AdminWorkScreen({super.key, this.actions = const WorkActions()});

  final WorkActions actions;

  @override
  State<AdminWorkScreen> createState() => _AdminWorkScreenState();
}

class _AdminWorkScreenState extends State<AdminWorkScreen> {
  SiteWorkData _data = const SiteWorkData(items: [], categories: []);
  bool _loading = true;
  String? _error;
  final Set<String> _busy = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final d = await widget.actions.load();
      if (!mounted) return;
      setState(() {
        _data = d;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = friendlyException(e).message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _snack(String text) {
    if (!mounted) return;
    NoticeScope.show(context, text);
  }

  Future<void> _form([SiteWork? w]) async {
    final saved = await showAdminSheet<bool>(
      context,
      (_) => _WorkForm(
        work: w,
        categories: _data.categories,
        actions: widget.actions,
      ),
    );
    if (saved == true) {
      _snack(w == null ? 'Work added' : 'Work updated');
      await _load();
    }
  }

  Future<void> _toggle(SiteWork w) async {
    setState(() => _busy.add(w.id));
    try {
      await widget.actions.save(w.id, w.toBody(isActive: !w.isActive));
      _snack(w.isActive ? 'Hidden from the website' : 'Shown on the website');
      await _load();
    } catch (e) {
      _snack(friendlyException(e).message);
    } finally {
      if (mounted) setState(() => _busy.remove(w.id));
    }
  }

  Future<void> _delete(SiteWork w) async {
    final ok = await adminConfirm(
      context,
      title: 'Remove ${w.title}?',
      text: 'It disappears from "Our Work" on the website.',
      action: 'Remove',
      danger: true,
    );
    if (!ok) return;
    setState(() => _busy.add(w.id));
    try {
      await widget.actions.delete(w.id);
      _snack('Work removed');
      await _load();
    } catch (e) {
      _snack(friendlyException(e).message);
    } finally {
      if (mounted) setState(() => _busy.remove(w.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final groups = groupWork(_data.items, _data.categories);
    return Scaffold(
      backgroundColor: surface,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _form(),
        backgroundColor: royalIndigo,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add work'),
      ),
      body: RefreshIndicator(
        color: brand,
        onRefresh: _load,
        child: _loading
            ? const SkeletonList(count: 4, itemHeight: 150, headerHeight: 40)
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  if (_error != null)
                    AdminMessage(
                      icon: Icons.cloud_off_rounded,
                      title: 'Could not load work',
                      text: _error!,
                      onRetry: _load,
                    )
                  else if (_data.items.isEmpty)
                    const AdminMessage(
                      icon: Icons.work_outline_rounded,
                      title: 'No work yet',
                      text:
                          'Add your first project. It shows on the website under its category.',
                    )
                  else
                    for (final g in groups) ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
                        child: Text(
                          '${g.$1} (${g.$2.length})',
                          style: GoogleFonts.plusJakartaSans(
                            fontWeight: FontWeight.w800,
                            fontSize: 14,
                            color: ink,
                          ),
                        ),
                      ),
                      for (var i = 0; i < g.$2.length; i++)
                        FadeIn(
                          delay: i < 6 ? i * 40 : 0,
                          child: _WorkCard(
                            work: g.$2[i],
                            busy: _busy.contains(g.$2[i].id),
                            onEdit: () => _form(g.$2[i]),
                            onToggle: () => _toggle(g.$2[i]),
                            onDelete: () => _delete(g.$2[i]),
                          ),
                        ),
                    ],
                ],
              ),
      ),
    );
  }
}

class _WorkCard extends StatelessWidget {
  const _WorkCard({
    required this.work,
    required this.busy,
    required this.onEdit,
    required this.onToggle,
    required this.onDelete,
  });

  final SiteWork work;
  final bool busy;
  final VoidCallback onEdit;
  final VoidCallback onToggle;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final w = work;
    return Opacity(
      opacity: w.isActive ? 1 : 0.6,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        clipBehavior: Clip.antiAlias,
        decoration: cardDecoration(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AspectRatio(
              aspectRatio: 16 / 7,
              child: Container(
                color: const Color(0xFFEEF1FF),
                child: AdminThumb(
                  url: w.imageUrl,
                  fit: BoxFit.cover,
                  fallback: Center(
                    child: Text(
                      w.category,
                      style: GoogleFonts.plusJakartaSans(
                        fontWeight: FontWeight.w800,
                        color: royalIndigo,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 4, 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          w.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.plusJakartaSans(
                            fontWeight: FontWeight.w800,
                            fontSize: 14.5,
                            color: ink,
                          ),
                        ),
                        if (w.description.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(
                              w.description,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 12,
                                color: muted,
                              ),
                            ),
                          ),
                        if (!w.isActive)
                          const Padding(
                            padding: EdgeInsets.only(top: 6),
                            child: AdminBadge('Hidden', warn),
                          ),
                      ],
                    ),
                  ),
                  if (busy)
                    const Padding(
                      padding: EdgeInsets.all(12),
                      child: SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                  else
                    PopupMenuButton<String>(
                      tooltip: 'More for ${w.title}',
                      onSelected: (v) {
                        switch (v) {
                          case 'edit':
                            onEdit();
                          case 'toggle':
                            onToggle();
                          case 'delete':
                            onDelete();
                        }
                      },
                      itemBuilder: (_) => [
                        const PopupMenuItem(value: 'edit', child: Text('Edit')),
                        PopupMenuItem(
                          value: 'toggle',
                          child: Text(
                            w.isActive
                                ? 'Hide from website'
                                : 'Show on website',
                          ),
                        ),
                        const PopupMenuItem(
                          value: 'delete',
                          child: Text('Remove', style: TextStyle(color: bad)),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WorkForm extends StatefulWidget {
  const _WorkForm({
    required this.work,
    required this.categories,
    required this.actions,
  });

  final SiteWork? work;
  final List<String> categories;
  final WorkActions actions;

  @override
  State<_WorkForm> createState() => _WorkFormState();
}

class _WorkFormState extends State<_WorkForm> {
  late final _title = TextEditingController(text: widget.work?.title ?? '');
  late final _category = TextEditingController(
    text:
        widget.work?.category ??
        (widget.categories.isEmpty ? '' : widget.categories.first),
  );
  late final _image = TextEditingController(text: widget.work?.imageUrl ?? '');
  late final _link = TextEditingController(text: widget.work?.link ?? '');
  late final _description = TextEditingController(
    text: widget.work?.description ?? '',
  );
  late final _order = TextEditingController(
    text: '${widget.work?.sortOrder ?? 0}',
  );
  late bool _active = widget.work?.isActive ?? true;
  bool _busy = false;
  final Map<String, String> _problems = {};
  String? _failure;

  @override
  void dispose() {
    _title.dispose();
    _category.dispose();
    _image.dispose();
    _link.dispose();
    _description.dispose();
    _order.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final title = _title.text.trim();
    final category = _category.text.trim();
    final p = <String, String>{};
    if (title.isEmpty) p['title'] = 'Enter a title.';
    if (title.length > 200) p['title'] = 'At most 200 letters.';
    if (category.isEmpty) p['category'] = 'Choose or type a category.';
    if (category.length > 80) p['category'] = 'At most 80 letters.';
    final img = siteLinkProblem(_image.text);
    if (img != null) p['image'] = img;
    final link = siteLinkProblem(_link.text);
    if (link != null) p['link'] = link;
    if (_description.text.trim().length > 2000) {
      p['description'] = 'At most 2000 letters.';
    }
    setState(() {
      _problems
        ..clear()
        ..addAll(p);
      _failure = null;
    });
    if (p.isNotEmpty) {
      HapticFeedback.mediumImpact();
      return;
    }
    setState(() => _busy = true);
    try {
      await widget.actions.save(
        widget.work?.id,
        SiteWork(
          id: widget.work?.id ?? '',
          title: title,
          category: category,
          imageUrl: _image.text,
          link: _link.text,
          description: _description.text,
          sortOrder: int.tryParse(_order.text.trim()) ?? 0,
          isActive: _active,
        ).toBody(),
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _failure = friendlyException(e).message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          12,
          20,
          20 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AdminSheetHeader(widget.work == null ? 'Add work' : 'Edit work'),
            TextField(
              controller: _title,
              textCapitalization: TextCapitalization.sentences,
              decoration: adminInput(
                'Title',
                hint: 'Acme Realty website',
              ).copyWith(errorText: _problems['title']),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _category,
              textCapitalization: TextCapitalization.words,
              onChanged: (_) => setState(() {}),
              decoration: adminInput(
                'Category',
                hint: 'Websites',
              ).copyWith(errorText: _problems['category']),
            ),
            if (widget.categories.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    for (final c in widget.categories)
                      ChoiceChip(
                        label: Text(c),
                        selected: _category.text.trim() == c,
                        onSelected: (_) => setState(() => _category.text = c),
                      ),
                  ],
                ),
              ),
            const SizedBox(height: 12),
            AdminImageField(
              controller: _image,
              label: 'Picture address (a screenshot or thumbnail)',
              uploadLabel: 'Upload picture',
              problem: _problems['image'],
              previewHeight: 64,
              pick: widget.actions.pick,
              upload: widget.actions.upload,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _link,
              keyboardType: TextInputType.url,
              decoration: adminInput(
                'Link (live site or case study, optional)',
                hint: 'https://client.com',
              ).copyWith(errorText: _problems['link'], errorMaxLines: 2),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _description,
              maxLines: 3,
              textCapitalization: TextCapitalization.sentences,
              decoration: adminInput(
                'Description (optional)',
                hint: 'What you built or delivered',
              ).copyWith(errorText: _problems['description']),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _order,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: adminInput('Order (0 shows first)'),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Show on the website'),
              value: _active,
              onChanged: (v) => setState(() => _active = v),
            ),
            if (_failure != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  _failure!,
                  style: GoogleFonts.plusJakartaSans(
                    color: bad,
                    fontSize: 12.5,
                  ),
                ),
              ),
            FilledButton(
              onPressed: _busy ? null : _save,
              child: _busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Text(widget.work == null ? 'Add work' : 'Save changes'),
            ),
          ],
        ),
      ),
    );
  }
}
