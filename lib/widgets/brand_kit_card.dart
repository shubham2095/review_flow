import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';

import '../models/account_models.dart';
import '../services/access_problem.dart';
import '../services/brand_kit.dart';
import '../services/gbp_service.dart';
import '../theme/brand.dart';
import 'gradient_button.dart';
import 'wa_ui.dart';

/// A picked logo: the bytes and a file name the server will accept.
class PickedLogo {
  const PickedLogo(this.bytes, this.name);

  final Uint8List bytes;
  final String name;
}

/// Logo, colours and contact details that AI post images are made with.
/// [onSave] gets only the fields to send and answers whether it worked.
class BrandKitCard extends StatefulWidget {
  const BrandKitCard({
    super.key,
    required this.brand,
    required this.onSave,
    this.pickLogo,
    this.uploadLogo,
  });

  final AutomationBrand brand;
  final Future<bool> Function(Map<String, String> fields) onSave;

  /// Replace the photo picker and the upload (tests).
  final Future<PickedLogo?> Function()? pickLogo;
  final Future<({String url, String path})> Function(PickedLogo logo)?
  uploadLogo;

  @override
  State<BrandKitCard> createState() => _BrandKitCardState();
}

class _BrandKitCardState extends State<BrandKitCard> {
  late final _tagline = TextEditingController(text: widget.brand.tagline);
  late final _phone = TextEditingController(text: widget.brand.phone);
  late final _website = TextEditingController(text: widget.brand.website);
  late final _email = TextEditingController(text: widget.brand.email);
  late String _primary = normalizeHex(widget.brand.primaryColor) ?? '';
  late String _secondary = normalizeHex(widget.brand.secondaryColor) ?? '';
  bool _saving = false;
  bool _uploading = false;
  String? _problem;

  @override
  void dispose() {
    _tagline.dispose();
    _phone.dispose();
    _website.dispose();
    _email.dispose();
    super.dispose();
  }

  Future<PickedLogo?> _pick() async {
    XFile? picked;
    try {
      picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1200,
        imageQuality: 90,
      );
    } catch (_) {
      if (mounted) {
        showToast(
          context,
          'Could not open your photos. Check the photo permission for Eydia.',
        );
      }
      return null;
    }
    if (picked == null) return null;
    final bytes = await picked.readAsBytes();
    final lower = picked.name.toLowerCase();
    // The server accepts jpg, png, webp and gif by the ending of the name.
    final ext = [
      '.png',
      '.webp',
      '.gif',
    ].firstWhere(lower.endsWith, orElse: () => '.jpg');
    return PickedLogo(bytes, 'logo$ext');
  }

  Future<void> _changeLogo() async {
    if (_uploading || _saving) return;
    final logo = await (widget.pickLogo ?? _pick)();
    if (logo == null || !mounted) return;
    setState(() => _uploading = true);
    try {
      final up =
          await (widget.uploadLogo ??
              (l) => GbpService.uploadImageFile(l.bytes, l.name))(logo);
      if (!mounted) return;
      final ok = await widget.onSave({
        'logo_url': up.url,
        'logo_path': up.path,
      });
      if (ok && mounted) showToast(context, 'Logo saved.');
    } catch (e) {
      if (mounted) showToast(context, errorLine(e));
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _save() async {
    if (_saving || _uploading) return;
    final problem = brandKitProblem(
      primary: _primary,
      secondary: _secondary,
      email: _email.text,
      website: _website.text,
    );
    if (problem != null) {
      setState(() => _problem = problem);
      return;
    }
    setState(() {
      _problem = null;
      _saving = true;
    });
    final ok = await widget.onSave({
      if (normalizeHex(_primary) != null)
        'primary_color': normalizeHex(_primary)!,
      if (normalizeHex(_secondary) != null)
        'secondary_color': normalizeHex(_secondary)!,
      'tagline': _tagline.text.trim(),
      'phone': _phone.text.trim(),
      'website': _website.text.trim(),
      'email': _email.text.trim(),
    });
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) showToast(context, 'Brand kit saved.');
  }

  @override
  Widget build(BuildContext context) {
    final logo = widget.brand.logoUrl;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Brand kit',
            style: GoogleFonts.plusJakartaSans(
              fontWeight: FontWeight.w800,
              color: ink,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Add your logo, colours and contact details. The AI then makes '
            'branded post images with a headline and your logo, instead of '
            'plain photos.',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 12.5,
              height: 1.35,
              color: muted,
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: track),
                ),
                clipBehavior: Clip.antiAlias,
                child: logo.isEmpty
                    ? Center(
                        child: Text(
                          'No logo',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 11,
                            color: muted,
                          ),
                        ),
                      )
                    : Image.network(
                        logo,
                        fit: BoxFit.contain,
                        semanticLabel: 'Your logo',
                        errorBuilder: (_, _, _) => const Icon(
                          Icons.broken_image_outlined,
                          color: muted,
                        ),
                      ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    onPressed: _uploading || _saving ? null : _changeLogo,
                    icon: _uploading
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.upload_rounded, size: 18),
                    label: Text(
                      _uploading
                          ? 'Uploading...'
                          : (logo.isEmpty ? 'Upload logo' : 'Change logo'),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _ColourRow(
            label: 'Main colour',
            value: _primary,
            fallback: defaultPrimary,
            onChanged: (v) => setState(() => _primary = v),
          ),
          const SizedBox(height: 12),
          _ColourRow(
            label: 'Second colour',
            value: _secondary,
            fallback: defaultSecondary,
            onChanged: (v) => setState(() => _secondary = v),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _tagline,
            maxLength: 160,
            textCapitalization: TextCapitalization.sentences,
            decoration: waInputDecoration(
              'Tagline',
              hint: 'Your growth, our expertise',
              onWhite: true,
            ),
          ),
          const SizedBox(height: 4),
          TextField(
            controller: _phone,
            maxLength: 40,
            keyboardType: TextInputType.phone,
            decoration: waInputDecoration(
              'Phone',
              hint: '+91 98765 43210',
              onWhite: true,
            ),
          ),
          const SizedBox(height: 4),
          TextField(
            controller: _website,
            maxLength: 200,
            keyboardType: TextInputType.url,
            autocorrect: false,
            decoration: waInputDecoration(
              'Website',
              hint: 'www.example.com',
              onWhite: true,
            ),
          ),
          const SizedBox(height: 4),
          TextField(
            controller: _email,
            maxLength: 120,
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            decoration: waInputDecoration(
              'Email',
              hint: 'info@example.com',
              onWhite: true,
            ),
          ),
          if (_problem != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                _problem!,
                style: GoogleFonts.plusJakartaSans(color: bad, fontSize: 12.5),
              ),
            ),
          const SizedBox(height: 4),
          GradientButton(
            label: 'Save brand kit',
            busy: _saving,
            onPressed: _saving || _uploading ? null : _save,
          ),
        ],
      ),
    );
  }
}

/// A row of colour dots plus a box to type any colour.
class _ColourRow extends StatefulWidget {
  const _ColourRow({
    required this.label,
    required this.value,
    required this.fallback,
    required this.onChanged,
  });

  final String label;

  /// "#RRGGBB", or empty when nothing is chosen (the web's default shows).
  final String value;
  final String fallback;
  final ValueChanged<String> onChanged;

  @override
  State<_ColourRow> createState() => _ColourRowState();
}

class _ColourRowState extends State<_ColourRow> {
  late final _hex = TextEditingController(text: widget.value);

  @override
  void dispose() {
    _hex.dispose();
    super.dispose();
  }

  void _pick(String v) {
    _hex.text = v;
    widget.onChanged(v);
  }

  @override
  Widget build(BuildContext context) {
    final shown = normalizeHex(widget.value) ?? widget.fallback;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          widget.label,
          style: GoogleFonts.plusJakartaSans(
            fontWeight: FontWeight.w700,
            fontSize: 13,
            color: ink,
          ),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final s in brandSwatches)
              Semantics(
                button: true,
                selected: shown == s,
                label: '${widget.label} $s',
                child: GestureDetector(
                  onTap: () => _pick(s),
                  child: Container(
                    width: 36,
                    height: 36,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: colorFromHex(s),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: shown == s ? brand : track,
                        width: shown == s ? 3 : 1,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: colorFromHex(shown),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: track),
              ),
            ),
            const SizedBox(width: 10),
            SizedBox(
              width: 140,
              child: TextField(
                controller: _hex,
                maxLength: 7,
                autocorrect: false,
                textCapitalization: TextCapitalization.characters,
                decoration: InputDecoration(
                  counterText: '',
                  isDense: true,
                  hintText: widget.fallback,
                  labelText: 'Colour code',
                ),
                onChanged: (v) => widget.onChanged(normalizeHex(v) ?? v.trim()),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
