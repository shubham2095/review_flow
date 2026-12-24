import 'package:flutter/material.dart';

/// The colours offered for the brand kit. The first two are the web's defaults.
const brandSwatches = <String>[
  '#E8622D',
  '#2160EF',
  '#16B6F2',
  '#0A7D47',
  '#25D366',
  '#C53030',
  '#AD17E6',
  '#7F66FF',
  '#F5A623',
  '#111827',
  '#667781',
  '#FFFFFF',
];

const defaultPrimary = '#E8622D';
const defaultSecondary = '#2160EF';

/// "#RRGGBB" in capitals from what a person typed ("e8622d", "#E62", ...), or
/// null when it is not a colour.
String? normalizeHex(String input) {
  var h = input.trim().replaceFirst('#', '');
  if (h.length == 3) h = h.split('').map((c) => '$c$c').join();
  if (!RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(h)) return null;
  return '#${h.toUpperCase()}';
}

/// The Flutter colour for a "#RRGGBB" string, or null.
Color? colorFromHex(String input) {
  final h = normalizeHex(input);
  if (h == null) return null;
  return Color(0xFF000000 | int.parse(h.substring(1), radix: 16));
}

/// What is wrong with the brand kit form, or null. Everything is optional.
String? brandKitProblem({
  required String primary,
  required String secondary,
  required String email,
  required String website,
}) {
  if (primary.trim().isNotEmpty && normalizeHex(primary) == null) {
    return 'The main colour must look like #E8622D.';
  }
  if (secondary.trim().isNotEmpty && normalizeHex(secondary) == null) {
    return 'The second colour must look like #2160EF.';
  }
  final e = email.trim();
  if (e.isNotEmpty && !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(e)) {
    return 'That email address does not look right.';
  }
  if (website.trim().contains(' ')) {
    return 'A website address has no spaces.';
  }
  return null;
}
