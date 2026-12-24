import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../services/device_location.dart';
import '../services/maps_link.dart';
import '../theme/brand.dart';
import '../widgets/gradient_button.dart';
import '../widgets/wa_ui.dart';

/// The place chosen in [SendLocationSheet].
class PickedLocation {
  const PickedLocation({
    required this.latitude,
    required this.longitude,
    this.name = '',
    this.address = '',
  });

  final double latitude;
  final double longitude;
  final String name;
  final String address;
}

/// "Send a location": paste a Google Maps link or "lat, lng", add a name and
/// address if wanted, or press "Use my current location" (the phone's position
/// is read only then, after asking permission, and is not kept). Closes with a
/// [PickedLocation], or null.
class SendLocationSheet extends StatefulWidget {
  const SendLocationSheet({super.key, this.resolve, this.locate});

  /// Reads the phone's position; replaceable in tests.
  final Future<DevicePoint> Function()? locate;

  /// Follows a short Maps link; replaceable in tests.
  final Future<String?> Function(String url)? resolve;

  @override
  State<SendLocationSheet> createState() => _SendLocationSheetState();
}

class _SendLocationSheetState extends State<SendLocationSheet> {
  final _link = TextEditingController();
  final _name = TextEditingController();
  final _address = TextEditingController();
  bool _busy = false;
  bool _locating = false;
  String? _problem;

  /// The location problem, when a phone setting could fix it.
  LocationProblem? _locationProblem;

  /// A name found in the link, used when none is typed.
  String _linkName = '';

  @override
  void dispose() {
    _link.dispose();
    _name.dispose();
    _address.dispose();
    super.dispose();
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim() ?? '';
    if (text.isEmpty || !mounted) return;
    setState(() {
      _link.text = text;
      _problem = null;
    });
  }

  Future<void> _useCurrent() async {
    if (_busy || _locating) return;
    setState(() {
      _locating = true;
      _problem = null;
      _locationProblem = null;
    });
    try {
      final point = await (widget.locate ?? DeviceLocation.current)();
      if (!mounted) return;
      setState(() {
        _link.text = point.text;
        _locating = false;
      });
    } on LocationProblem catch (e) {
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      setState(() {
        _locating = false;
        _problem = e.message;
        _locationProblem = e.canOpenSettings ? e : null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _locating = false;
        _problem =
            'Could not read your location. Try again, or paste a Google Maps link instead.';
      });
    }
  }

  Future<void> _send() async {
    if (_busy || _locating) return;
    final input = _link.text.trim();
    if (input.isEmpty) {
      setState(() => _problem = 'Paste a Google Maps link or the coordinates.');
      return;
    }
    setState(() {
      _busy = true;
      _problem = null;
    });
    final point = await mapPointFromInput(input, resolve: widget.resolve);
    if (!mounted) return;
    if (point == null) {
      HapticFeedback.mediumImpact();
      setState(() {
        _busy = false;
        _linkName = '';
        _problem = isShortMapsLink(input)
            ? 'Could not open that short link. Check your connection, or '
                  'paste the coordinates (like 19.0760, 72.8777) instead.'
            : 'No place found in that. Use a link from Google Maps, or '
                  'coordinates like 19.0760, 72.8777.';
      });
      return;
    }
    _linkName = point.name;
    Navigator.of(context).pop(
      PickedLocation(
        latitude: point.latitude,
        longitude: point.longitude,
        name: _name.text.trim().isNotEmpty ? _name.text.trim() : _linkName,
        address: _address.text.trim(),
      ),
    );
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
    return AppSheet(
      title: 'Send a location',
      subtitle:
          'Use your current location, or share a place from Google Maps: open '
          'it, tap Share, copy the link and paste it here.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _link,
            enabled: !_busy && !_locating,
            keyboardType: TextInputType.url,
            minLines: 1,
            maxLines: 3,
            textInputAction: TextInputAction.next,
            onChanged: (_) {
              if (_problem != null) setState(() => _problem = null);
            },
            decoration:
                waInputDecoration(
                  'Google Maps link or coordinates',
                  hint: 'https://maps.app.goo.gl/... or 19.0760, 72.8777',
                ).copyWith(
                  errorText: _problem,
                  errorMaxLines: 4,
                  suffixIcon: IconButton(
                    tooltip: 'Paste',
                    icon: const Icon(Icons.content_paste_rounded),
                    onPressed: _busy ? null : _paste,
                  ),
                ),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                TextButton.icon(
                  onPressed: _busy || _locating ? null : _useCurrent,
                  icon: _locating
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.my_location_rounded, size: 18),
                  label: Text(
                    _locating
                        ? 'Finding your location'
                        : 'Use my current location',
                  ),
                ),
                if (_locationProblem != null)
                  TextButton(
                    onPressed: () =>
                        DeviceLocation.openSettingsFor(_locationProblem!),
                    child: const Text('Open settings'),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          TextField(
            controller: _name,
            enabled: !_busy,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.next,
            decoration: waInputDecoration(
              'Place name (optional)',
              hint: 'Our shop',
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _address,
            enabled: !_busy,
            minLines: 1,
            maxLines: 2,
            textCapitalization: TextCapitalization.sentences,
            decoration: waInputDecoration('Address (optional)'),
          ),
          const SizedBox(height: 18),
          GradientButton(
            label: _busy ? 'Checking the link' : 'Send location',
            icon: Icons.near_me_rounded,
            busy: _busy,
            onPressed: _busy ? null : _send,
          ),
          const SizedBox(height: 8),
          Text(
            'The customer gets a pin they can tap to open in Maps. Sending it '
            'pauses the AI chatbot in this chat for 15 minutes, like any '
            'reply you write yourself.',
            style: _text(11.5),
          ),
        ],
      ),
    );
  }
}
