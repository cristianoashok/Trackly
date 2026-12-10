import 'package:material_ui/material_ui.dart';

import '../../state/trackly_controller.dart';
import '../widgets/nocturne_widgets.dart';
import 'home_screen.dart';
import 'insights_screen.dart';
import 'settings_screen.dart';

/// Root of the app: the three dock tabs kept alive in an IndexedStack with
/// one shared floating dock.
class MainShell extends StatefulWidget {
  final TracklyController controller;

  const MainShell({super.key, required this.controller});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  // Built once, so tab switches never recreate the screens.
  late final List<Widget> _tabs = [
    HomeScreen(controller: widget.controller),
    InsightsScreen(controller: widget.controller),
    SettingsScreen(controller: widget.controller),
  ];

  @override
  void initState() {
    super.initState();
    // A fresh start always begins on Jobs with the dock visible.
    TracklyPrefs.tab.value = 0;
    TracklyPrefs.dockHidden.value = false;
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: TracklyPrefs.tab,
      builder: (context, tab, _) => PopScope(
        canPop: tab == 0,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) TracklyPrefs.tab.value = 0;
        },
        child: Scaffold(
          backgroundColor: Colors.black,
          extendBody: true,
          body: IndexedStack(index: tab, children: _tabs),
          bottomNavigationBar: ValueListenableBuilder<bool>(
            valueListenable: TracklyPrefs.dockHidden,
            builder: (context, hidden, _) => hidden
                ? const SizedBox.shrink()
                : NocturneDock(
                    current: tab,
                    onSelect: (i) {
                      if (TracklyPrefs.tab.value != i) {
                        TracklyPrefs.tab.value = i;
                      }
                    },
                  ),
          ),
        ),
      ),
    );
  }
}
