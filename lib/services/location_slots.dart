import '../models/gbp_models.dart';
import 'api_service.dart';
import 'platform_rules.dart';

// Wording and rules for the plan's location slots, in one place so the screen
// stays simple and the iPhone never offers a way to buy.

/// "1 of 2 location slots used", or a line for a plan with no limit.
String slotSummary(GbpOverview o) {
  final max = o.maxLocations;
  if (max == null) return 'Your plan has no limit on locations.';
  final noun = max == 1 ? 'location slot' : 'location slots';
  return '${o.slotsUsed} of $max $noun used';
}

/// How full the slots are, 0 to 1; null for a plan with no limit.
double? slotFraction(GbpOverview o) {
  final max = o.maxLocations;
  if (max == null || max <= 0) return null;
  return (o.slotsUsed / max).clamp(0.0, 1.0);
}

/// No free slot is left on a plan that has a limit.
bool slotsFull(GbpOverview o) {
  final free = o.slotsAvailable;
  return free != null && free <= 0;
}

/// Why a location cannot be connected right now, or null when it can.
String? connectBlockedReason(GbpLocation l, GbpOverview o) {
  if (l.canConnect) return null;
  return slotsFull(o)
      ? 'No free slot. All the slots on your plan are in use.'
      : 'No slot available for this location.';
}

/// What to say when connecting a location was refused. The server's own
/// sentence ends with "upgrade your plan"; the iPhone app never points to
/// buying (platform_rules.dart), so there it only says the slots are used.
String connectRefusedMessage(ApiException e, {bool? ios}) {
  final onIos = ios ?? isIos;
  final limit =
      e.code == 'limit_reached' ||
      e.message.toLowerCase().contains('location limit');
  if (limit && onIos) {
    return 'All the location slots on your plan are in use.';
  }
  return e.message;
}

/// The words a person types to confirm an action that cannot be undone.
const kConfirmRemoveOthers = 'REMOVE';
const kConfirmDisconnectGoogle = 'DISCONNECT';

bool confirmWordMatches(String typed, String word) =>
    typed.trim().toUpperCase() == word;
