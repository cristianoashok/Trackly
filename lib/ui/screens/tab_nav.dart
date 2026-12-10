import 'package:material_ui/material_ui.dart';

import '../../state/trackly_controller.dart';
import '../widgets/glass_surface.dart';
import 'insights_screen.dart';
import 'settings_screen.dart';

/// Moves between the three dock tabs (0 Jobs, 1 Insights, 2 Settings).
/// Jobs is the root route; the other two are pushed on top of it.
void goToTab(
  BuildContext context,
  TracklyController controller, {
  required int from,
  required int to,
}) {
  if (from == to) return;
  final nav = Navigator.of(context);
  if (to == 0) {
    nav.popUntil((route) => route.isFirst);
    return;
  }
  final route = TracklyPageRoute<void>(
    builder: (_) => to == 1
        ? InsightsScreen(controller: controller)
        : SettingsScreen(controller: controller),
  );
  if (from == 0) {
    nav.push(route);
  } else {
    nav.pushReplacement(route);
  }
}
