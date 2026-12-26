import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../state/app_state.dart';
import '../widgets/app_tutorial.dart';
import '../widgets/common_widgets.dart';
import 'home_screen.dart';
import 'progress_screens.dart';
import 'rehearsals_screen.dart';
import 'settings_screens.dart';

class MainShell extends StatefulWidget {
  const MainShell({super.key, this.initialIndex = 0});
  final int initialIndex;
  static const homeIndex = 0;
  static const rehearsalsIndex = 1;
  static const progressIndex = 2;
  static const settingsIndex = 3;

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell>
    with SingleTickerProviderStateMixin {
  late int _index;
  late final AnimationController _tabAnimation;
  bool _tutorialScheduled = false;
  bool _tutorialVisible = false;
  ({String owner, String topic, int request})? _detail;

  @override
  void initState() {
    super.initState();
    _index = widget.initialIndex.clamp(0, MainShell.settingsIndex);
    _tabAnimation = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 160),
      value: 1,
    );
  }

  void _select(int value) {
    if (_index == value) return;
    setState(() => _index = value);
    if (MediaQuery.disableAnimationsOf(context)) {
      _tabAnimation.value = 1;
    } else {
      _tabAnimation.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _tabAnimation.dispose();
    super.dispose();
  }

  void _scheduleFirstLoginTutorial(AppState state) {
    if (_tutorialScheduled ||
        _tutorialVisible ||
        state.isLoading ||
        !state.shouldShowFirstLoginTutorial) {
      return;
    }
    _tutorialScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      _tutorialScheduled = false;
      if (!mounted || !state.shouldShowFirstLoginTutorial) return;
      _tutorialVisible = true;
      final owner = state.activeUserId;
      final completed = await showSpeakSyncTutorial(context);
      _tutorialVisible = false;
      if (completed && mounted && state.activeUserId == owner) {
        await state.markFirstLoginTutorialCompleted();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = AppStateScope.of(context);
    if (_detail != null && _detail!.owner != state.activeUserId) {
      _detail = null;
    }
    _scheduleFirstLoginTutorial(state);
    final pages = <Widget>[
      HomeScreen(
        onViewProgress: () => _select(MainShell.progressIndex),
        onViewTopicProgress: (topic) {
          final owner = state.activeUserId;
          if (owner == null) return;
          _detail = (
            owner: owner,
            topic: topic,
            request: (_detail?.request ?? 0) + 1,
          );
          _select(MainShell.progressIndex);
        },
        onViewRehearsals: () => _select(MainShell.rehearsalsIndex),
      ),
      const RehearsalsScreen(),
      ProgressScreen(
        key: ValueKey((state.activeUserId, _detail?.request)),
        initialTopicKey: _detail?.owner == state.activeUserId
            ? _detail?.topic
            : null,
      ),
      const SettingsScreen(),
    ];

    return PopScope(
      canPop: _index == MainShell.homeIndex,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _index != MainShell.homeIndex) {
          _select(MainShell.homeIndex);
        }
      },
      child: AnnotatedRegion(
        value: lightSystemBars,
        child: Scaffold(
          body: SafeArea(
            bottom: false,
            child: state.isLoading
                ? const Center(
                    child: AppLoadingIndicator(
                      label: 'Loading your rehearsals',
                    ),
                  )
                : LayoutBuilder(
                    builder: (context, constraints) => Column(
                      children: [
                        if (state.storageError != null)
                          ConstrainedBox(
                            constraints: BoxConstraints(
                              maxHeight: constraints.maxHeight * .5,
                            ),
                            child: SingleChildScrollView(
                              child: MaterialBanner(
                                content: Text(
                                  state.hasPersistentStorage
                                      ? 'Some saved data could not be loaded. Try reopening the app or check device storage.'
                                      : 'Local storage is unavailable. New results are temporary and will not persist after the app closes.',
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: state.clearStorageError,
                                    child: const Text('Dismiss'),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        Expanded(
                          child: FadeTransition(
                            opacity: Tween<double>(
                              begin: .85,
                              end: 1,
                            ).animate(_tabAnimation),
                            child: IndexedStack(
                              index: _index,
                              children: [
                                for (final (index, page) in pages.indexed)
                                  TickerMode(
                                    enabled: index == _index,
                                    child: page,
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
          ),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _index,
            animationDuration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 180),
            indicatorColor: primaryBlue.withValues(alpha: .12),
            onDestinationSelected: _select,
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.home_outlined),
                selectedIcon: Icon(Icons.home_rounded),
                label: 'Home',
              ),
              NavigationDestination(
                icon: Icon(Icons.history_outlined),
                selectedIcon: Icon(Icons.history_rounded),
                label: 'Rehearsals',
              ),
              NavigationDestination(
                icon: Icon(Icons.insights_outlined),
                selectedIcon: Icon(Icons.insights_rounded),
                label: 'Progress',
              ),
              NavigationDestination(
                icon: Icon(Icons.settings_outlined),
                selectedIcon: Icon(Icons.settings_rounded),
                label: 'Settings',
              ),
            ],
          ),
        ),
      ),
    );
  }
}
