import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../services/admin_service.dart';
import '../services/api_service.dart';
import '../theme/brand.dart';
import 'admin_ui.dart';
import 'brand_kit_card.dart' show PickedLogo;

/// The server accepts pictures up to 4 MB.
const kSiteImageMaxBytes = 4 * 1024 * 1024;

/// A picture from a web address, or [fallback] while it is missing or cannot
/// be shown (an SVG, for one).
class AdminThumb extends StatelessWidget {
  const AdminThumb({
    super.key,
    required this.url,
    required this.fallback,
    this.fit = BoxFit.contain,
  });

  final String url;
  final Widget fallback;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    if (url.trim().isEmpty) return fallback;
    return Image.network(
      url.trim(),
      fit: fit,
      errorBuilder: (_, _, _) => fallback,
      loadingBuilder: (_, child, progress) =>
          progress == null ? child : const Center(child: _Spinner()),
    );
  }
}

class _Spinner extends StatelessWidget {
  const _Spinner();

  @override
  Widget build(BuildContext context) => const SizedBox(
    width: 18,
    height: 18,
    child: CircularProgressIndicator(strokeWidth: 2),
  );
}

/// Picks a picture from the gallery. Null when the person backs out.
Future<PickedLogo?> pickSiteImage() async {
  final XFile? picked;
  try {
    picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 1600,
      imageQuality: 90,
    );
  } catch (_) {
    throw ApiException(
      'Could not open your photos. Allow photo access for Eydia in your phone settings.',
    );
  }
  if (picked == null) return null;
  final bytes = await picked.readAsBytes();
  final lower = picked.name.toLowerCase();
  final ext = [
    '.png',
    '.webp',
    '.gif',
  ].firstWhere(lower.endsWith, orElse: () => '.jpg');
  return PickedLogo(bytes, 'picture$ext');
}

/// A picture for the website: a preview, an Upload button, and a box for a
/// web address. What is uploaded fills the box.
class AdminImageField extends StatefulWidget {
  const AdminImageField({
    super.key,
    required this.controller,
    required this.label,
    required this.uploadLabel,
    this.problem,
    this.previewHeight = 72,
    this.pick = pickSiteImage,
    this.upload = AdminService.uploadSiteImage,
    this.onChanged,
  });

  final TextEditingController controller;
  final String label;
  final String uploadLabel;
  final String? problem;
  final double previewHeight;
  final Future<PickedLogo?> Function() pick;
  final Future<String> Function(List<int> bytes, String name) upload;
  final VoidCallback? onChanged;

  @override
  State<AdminImageField> createState() => _AdminImageFieldState();
}

class _AdminImageFieldState extends State<AdminImageField> {
  bool _uploading = false;
  String? _error;

  Future<void> _choose() async {
    if (_uploading) return;
    setState(() => _error = null);
    try {
      final p = await widget.pick();
      if (p == null || !mounted) return;
      if (p.bytes.isEmpty) {
        setState(() => _error = 'That picture could not be read.');
        return;
      }
      if (p.bytes.length > kSiteImageMaxBytes) {
        setState(() => _error = 'That picture is bigger than 4 MB.');
        return;
      }
      setState(() => _uploading = true);
      final url = await widget.upload(p.bytes, p.name);
      if (!mounted) return;
      widget.controller.text = url;
      widget.onChanged?.call();
    } catch (e) {
      if (mounted) setState(() => _error = friendlyException(e).message);
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final url = widget.controller.text;
    final problem = _error ?? widget.problem;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: widget.controller,
          keyboardType: TextInputType.url,
          onChanged: (_) {
            setState(() => _error = null);
            widget.onChanged?.call();
          },
          decoration: adminInput(
            widget.label,
            hint: 'https://...',
          ).copyWith(errorText: problem, errorMaxLines: 3),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            if (url.trim().isNotEmpty)
              Container(
                height: widget.previewHeight,
                width: widget.previewHeight * 1.6,
                margin: const EdgeInsets.only(right: 12),
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: track),
                ),
                child: AdminThumb(
                  url: url,
                  fallback: const Center(
                    child: Icon(
                      Icons.image_not_supported_rounded,
                      color: muted,
                    ),
                  ),
                ),
              ),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _uploading ? null : _choose,
                icon: _uploading
                    ? const _Spinner()
                    : const Icon(Icons.upload_rounded, size: 18),
                label: Text(_uploading ? 'Uploading...' : widget.uploadLabel),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
