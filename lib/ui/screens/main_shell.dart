import 'package:material_ui/material_ui.dart';

import '../../state/trackly_controller.dart';
import '../widgets/nocturne_widgets.dart';
import 'home_screen.dart';
import 'insights_screen.dart';
import 'settings_screen.dart';

/// Root of the app: the three dock tabs kept alive in an IndexedStack with
/// one shared floating dock, so switching tabs never redraws the dock.
class MainShell extends StatelessWidget {
  final TracklyController controller;

  const MainShell({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: TracklyPrefs.tab,
      builder: (context, tab, _) => ValueListenableBuilder<bool>(
        valueListenable: TracklyPrefs.dockHidden,
        builder: (context, hidden, _) => PopScope(
          canPop: tab == 0,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) TracklyPrefs.tab.value = 0;
          },
          child: Scaffold(
            backgroundColor: Colors.black,
            extendBody: true,
            body: IndexedStack(
              index: tab,
              children: [
                HomeScreen(controller: controller),
                InsightsScreen(controller: controller),
                SettingsScreen(controller: controller),
              ],
            ),
            bottomNavigationBar: hidden
                ? null
                : NocturneDock(
                    current: tab,
                    onSelect: (i) => TracklyPrefs.tab.value = i,
                  ),
          ),
        ),
      ),
    );
  }
}
