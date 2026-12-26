import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../models/practice_session.dart';
import '../services/home_performance_overview.dart';
import '../services/topic_attempt_tracking.dart';
import '../state/app_state.dart';
import '../widgets/common_widgets.dart';
import '../widgets/home_performance_overview_panel.dart';
import '../widgets/saved_rehearsal_tile.dart';
import 'practice_flow.dart';
import 'progress_screens.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({
    super.key,
    required this.onViewProgress,
    this.onViewTopicProgress,
    this.onViewRehearsals,
  });
  final VoidCallback onViewProgress;
  final ValueChanged<String>? onViewTopicProgress;
  final VoidCallback? onViewRehearsals;

  @override
  Widget build(BuildContext context) {
    final state = AppStateScope.of(context);
    final overview = HomePerformanceOverview.fromHistory(
      state.topicHistory,
      userId: state.activeUserId,
    );
    final sessions = [...state.sessions]
      ..sort((a, b) => b.dateTime.compareTo(a.dateTime));
    final latest = sessions.isEmpty ? null : sessions.first;
    final now = DateTime.now();
    final weekStart = now.subtract(const Duration(days: 7));
    final latestWeekSessions = sessions
        .where(
          (session) =>
              !session.dateTime.isBefore(weekStart) &&
              !session.dateTime.isAfter(now),
        )
        .length
        .clamp(0, 3);
    final time = state.totalPracticeTime;
    final viewRehearsals = onViewRehearsals ?? onViewProgress;

    void openReport(PracticeSession session) => Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SessionDetailsScreen(session: session),
      ),
    );

    return ColoredBox(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: SafeArea(
        child: CustomScrollView(
          key: const PageStorageKey('home_scroll'),
          slivers: [
            SliverToBoxAdapter(
              child: PageFrame(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SpeakSyncLogo(size: 40),
                    UiStyle.sectionGap,
                    Text(
                      state.preferredName == null
                          ? 'Welcome to SpeakSync!'
                          : 'Hello, ${state.preferredName}!',
                      style: Theme.of(context).textTheme.headlineMedium
                          ?.copyWith(fontWeight: FontWeight.w800, color: navy),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Make time for your next practice.',
                      style: TextStyle(color: mutedText, fontSize: 15),
                    ),
                    const SizedBox(height: 20),
                    if (state.isDemoUser) ...[
                      const InfoBanner(
                        icon: Icons.science_outlined,
                        title: 'Demo records',
                        message:
                            'Sample rehearsals are for demonstration only, not student performance evidence.',
                      ),
                      const SizedBox(height: 16),
                    ],
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [navy, splashDepth],
                        ),
                        borderRadius: BorderRadius.circular(24),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Row(
                            children: [
                              Icon(
                                Icons.graphic_eq_rounded,
                                color: cyanAccent,
                                size: 24,
                              ),
                              SizedBox(width: 9),
                              Expanded(
                                child: Text(
                                  'YOUR REHEARSAL',
                                  style: TextStyle(
                                    color: cyanAccent,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 1,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          UiStyle.headingGap,
                          const Text(
                            'Practice with purpose.',
                            style: TextStyle(
                              color: surface,
                              fontSize: 25,
                              height: 1.2,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 7),
                          const Text(
                            'Choose a speech, rehearse, and get feedback on your delivery.',
                            style: TextStyle(
                              color: onNavySecondary,
                              height: 1.4,
                              fontSize: 14,
                            ),
                          ),
                          const SizedBox(height: 18),
                          FilledButton.icon(
                            key: const Key('start_practice'),
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(double.infinity, 52),
                              backgroundColor: cyanAccent,
                              foregroundColor: navy,
                            ),
                            onPressed: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => const PracticeSetupScreen(),
                              ),
                            ),
                            icon: const Icon(Icons.mic_rounded),
                            label: const Text('Start Practice'),
                          ),
                        ],
                      ),
                    ),
                    UiStyle.sectionGap,
                    const SectionHeader('Your practice'),
                    UiStyle.headingGap,
                    ResponsiveCardGrid(
                      children: [
                        MetricCard(
                          icon: Icons.history_rounded,
                          label: 'Total rehearsals',
                          value: '${sessions.length}',
                          onTap: viewRehearsals,
                        ),
                        MetricCard(
                          icon: Icons.schedule_rounded,
                          label: 'Practice time',
                          value: time.inMinutes == 0
                              ? '${time.inSeconds} sec'
                              : '${time.inMinutes} min',
                          color: accentTeal,
                          onTap: onViewProgress,
                        ),
                      ],
                    ),
                    UiStyle.headingGap,
                    _WeeklyGoalCard(
                      completed: latestWeekSessions,
                      onTap: () => _showWeeklyGoalInfo(context),
                    ),
                    UiStyle.sectionGap,
                    HomePerformanceOverviewPanel(
                      overview: overview,
                      onViewProgress:
                          overview.latest == null || onViewTopicProgress == null
                          ? onViewProgress
                          : () => onViewTopicProgress!(
                              TopicAttemptTracking.topicKey(
                                overview.latest!.title,
                                overview.latest!.speechType,
                              ),
                            ),
                    ),
                    UiStyle.sectionGap,
                    SectionHeader(
                      'Recent rehearsal',
                      trailing: TextButton(
                        onPressed: viewRehearsals,
                        child: const Text('View all'),
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (latest != null)
                      SavedRehearsalTile(
                        session: latest,
                        onTap: () => openReport(latest),
                      )
                    else
                      const InfoBanner(
                        icon: Icons.mic_none_rounded,
                        title: 'No rehearsals yet',
                        message: 'Your latest saved report will appear here.',
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

void _showWeeklyGoalInfo(BuildContext context) {
  showDialog<void>(
    context: context,
    animationStyle: dialogMotion(context),
    builder: (context) => AlertDialog(
      scrollable: true,
      icon: Icon(Icons.flag_outlined, color: accentTeal),
      title: const Text('Weekly practice goal'),
      content: const Text(
        'Complete three rehearsals in the last seven days. '
        'Each saved rehearsal adds to your progress and helps you build a consistent speaking habit.',
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Got it'),
        ),
      ],
    ),
  );
}

class _WeeklyGoalCard extends StatelessWidget {
  const _WeeklyGoalCard({required this.completed, required this.onTap});

  final int completed;
  final VoidCallback onTap;
  static const int target = 3;

  @override
  Widget build(BuildContext context) {
    final progress = completed / target;
    const accent = accentTeal;
    return Material(
      color: accent.withValues(alpha: .08),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: accent.withValues(alpha: .24)),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: UiStyle.cardPadding,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: .12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(Icons.flag_outlined, color: accent, size: 21),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Text(
                      'Weekly practice goal',
                      style: TextStyle(
                        color: navy,
                        fontSize: 15,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  Text(
                    '$completed/$target',
                    style: TextStyle(
                      color: accent,
                      fontSize: 17,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Icon(Icons.info_outline_rounded, color: accent, size: 18),
                ],
              ),
              UiStyle.headingGap,
              ClipRRect(
                borderRadius: BorderRadius.circular(5),
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 7,
                  color: accent,
                  backgroundColor: accent.withValues(alpha: .13),
                ),
              ),
              const SizedBox(height: 7),
              Text(
                completed >= target
                    ? 'Goal completed — keep your momentum going!'
                    : '${target - completed} more rehearsal${target - completed == 1 ? '' : 's'} to reach your goal.',
                style: UiStyle.caption,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
