import 'dart:async';

import 'package:geolocator/geolocator.dart';

/// Where the phone is right now.
class DevicePoint {
  const DevicePoint(this.latitude, this.longitude);

  final double latitude;
  final double longitude;

  /// "19.07600, 72.87770", the form the "Send a location" box accepts.
  String get text =>
      '${latitude.toStringAsFixed(5)}, ${longitude.toStringAsFixed(5)}';
}

enum LocationProblemKind { serviceOff, denied, deniedForever, unavailable }

/// Why the phone's position could not be read, in words for the person.
class LocationProblem implements Exception {
  const LocationProblem(this.kind, this.message);

  final LocationProblemKind kind;
  final String message;

  /// A button that opens the phone's settings can help (the person has to
  /// switch something on there).
  bool get canOpenSettings =>
      kind == LocationProblemKind.serviceOff ||
      kind == LocationProblemKind.deniedForever;

  @override
  String toString() => message;
}

/// What is wrong, from the state of the location switch and the permission, or
/// null when the position can be read.
LocationProblem? locationProblemFor({
  required bool serviceEnabled,
  required LocationPermission permission,
}) {
  if (!serviceEnabled) {
    return const LocationProblem(
      LocationProblemKind.serviceOff,
      'Location is switched off on your phone. Turn it on in the settings, '
      'then try again.',
    );
  }
  switch (permission) {
    case LocationPermission.denied:
      return const LocationProblem(
        LocationProblemKind.denied,
        'Eydia needs permission to read your location. You can also paste a '
        'Google Maps link instead.',
      );
    case LocationPermission.deniedForever:
      return const LocationProblem(
        LocationProblemKind.deniedForever,
        'Location is turned off for Eydia. Allow it in your phone settings, '
        'or paste a Google Maps link instead.',
      );
    case LocationPermission.unableToDetermine:
      return const LocationProblem(
        LocationProblemKind.unavailable,
        'Could not tell if location is allowed. Try again, or paste a Google '
        'Maps link instead.',
      );
    case LocationPermission.whileInUse:
    case LocationPermission.always:
      return null;
  }
}

/// The phone's position, read only when the person asks for it ("Use my
/// current location") and never kept: it goes into the chat as a pin.
class DeviceLocation {
  DeviceLocation._();

  /// Asks for permission when needed, then reads the position. Throws a
  /// [LocationProblem] with a message that is fit to show.
  static Future<DevicePoint> current() async {
    final enabled = await Geolocator.isLocationServiceEnabled();
    var permission = await Geolocator.checkPermission();
    if (enabled && permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    final problem = locationProblemFor(
      serviceEnabled: enabled,
      permission: permission,
    );
    if (problem != null) throw problem;
    try {
      final p = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 20),
        ),
      );
      return DevicePoint(p.latitude, p.longitude);
    } on TimeoutException {
      throw const LocationProblem(
        LocationProblemKind.unavailable,
        'Could not find your location in time. Go near a window or outside, '
        'and try again.',
      );
    } catch (_) {
      throw const LocationProblem(
        LocationProblemKind.unavailable,
        'Could not read your location. Try again, or paste a Google Maps '
        'link instead.',
      );
    }
  }

  /// Opens the page of phone settings that can fix [problem].
  static Future<void> openSettingsFor(LocationProblem problem) async {
    try {
      if (problem.kind == LocationProblemKind.serviceOff) {
        await Geolocator.openLocationSettings();
      } else {
        await Geolocator.openAppSettings();
      }
    } catch (_) {
      // Nothing more can be done from here.
    }
  }
}

/// Opens this app's page in the phone's settings (to allow the microphone or
/// the location after saying no once).
Future<void> openPhoneSettings() async {
  try {
    await Geolocator.openAppSettings();
  } catch (_) {
    // Nothing more can be done from here.
  }
}
