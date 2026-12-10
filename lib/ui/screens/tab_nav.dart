import 'package:material_ui/material_ui.dart';

import '../../state/trackly_controller.dart';
import '../widgets/nocturne_widgets.dart';

/// Switches the dock tab (0 Jobs, 1 Insights, 2 Settings). The three tabs
/// live in one shell with a single dock, so nothing is pushed or replaced.
void goToTab(
  BuildContext context,
  TracklyController controller, {
  required int from,
  required int to,
}) {
  Navigator.of(context).popUntil((route) => route.isFirst);
  TracklyPrefs.tab.value = to;
}
