import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../services/topic_attempt_tracking.dart';
import '../state/app_state.dart';
import '../widgets/common_widgets.dart';
import '../widgets/saved_rehearsal_tile.dart';
import 'progress_screens.dart';

enum _RehearsalView { topics, attempts }

class RehearsalsScreen extends StatefulWidget {
  const RehearsalsScreen({super.key});

  @override
  State<RehearsalsScreen> createState() => _RehearsalsScreenState();
}

class _RehearsalsScreenState extends State<RehearsalsScreen>
    with SingleTickerProviderStateMixin {
  _RehearsalView _view = _RehearsalView.topics;
  late final AnimationController _transition;

  @override
  void initState() {
    super.initState();
    _transition = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 150),
      value: 1,
    );
  }

  @override
  void dispose() {
    _transition.dispose();
    super.dispose();
  }

  void _select(_RehearsalView view) {
    if (_view == view) return;
    setState(() => _view = view);
    if (MediaQuery.disableAnimationsOf(context)) {
      _transition.value = 1;
    } else {
      _transition.forward(from: 0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppStateScope.of(context);
    final groups = TopicAttemptTracking.groupSessions(
      state.topicHistory,
      userId: state.activeUserId,
    );
    // Both views use the same UID-filtered, deduplicated history, including
    // incomplete records without a saved performance report.
    final attempts =
        [
          for (final group in groups)
            for (final attempt in group.attempts)
              (group: group, session: attempt),
        ]..sort((a, b) {
          final dateOrder = b.session.dateTime.compareTo(a.session.dateTime);
          return dateOrder != 0
              ? dateOrder
              : a.session.id.compareTo(b.session.id);
        });
    final byTopic = _view == _RehearsalView.topics;
    return SafeArea(
      child: CustomScrollView(
        key: const PageStorageKey('rehearsals_scroll'),
        slivers: [
          SliverToBoxAdapter(
            child: PageFrame(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SpeakSyncLogo(size: 40),
                  const SizedBox(height: 24),
                  Text(
                    'Your rehearsals',
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Revisit your speeches and practise a topic again.',
                    style: TextStyle(color: mutedText),
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<_RehearsalView>(
                      key: const Key('rehearsal_view_selector'),
                      showSelectedIcon: false,
                      segments: const [
                        ButtonSegment(
                          value: _RehearsalView.topics,
                          label: Text('By Topic'),
                          tooltip: 'Group rehearsals by topic',
                        ),
                        ButtonSegment(
                          value: _RehearsalView.attempts,
                          label: Text('All Attempts'),
                          tooltip: 'Show all saved attempts',
                        ),
                      ],
                      style: ButtonStyle(
                        minimumSize: const WidgetStatePropertyAll(Size(48, 48)),
                        foregroundColor: WidgetStateProperty.resolveWith(
                          (states) => states.contains(WidgetState.selected)
                              ? primaryBlue
                              : mutedText,
                        ),
                        backgroundColor: WidgetStateProperty.resolveWith(
                          (states) => states.contains(WidgetState.selected)
                              ? primaryBlue.withValues(alpha: .10)
                              : surface,
                        ),
                        side: const WidgetStatePropertyAll(
                          BorderSide(color: surfaceBorder),
                        ),
                      ),
                      selected: {_view},
                      onSelectionChanged: (selected) =>
                          _select(selected.single),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    byTopic
                        ? '${groups.length} ${groups.length == 1 ? 'topic' : 'topics'}'
                        : '${attempts.length} ${attempts.length == 1 ? 'attempt' : 'attempts'}',
                    style: const TextStyle(
                      color: mutedText,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (groups.isEmpty)
            const SliverToBoxAdapter(
              child: PageFrame(
                child: InfoBanner(
                  icon: Icons.mic_none_rounded,
                  title: 'No rehearsals yet',
                  message:
                      'Start Practice on Home and save your report. Your topics and attempts will appear here.',
                ),
              ),
            )
          else
            SliverList.builder(
              itemCount: byTopic ? groups.length : attempts.length,
              itemBuilder: (context, index) {
                final item = byTopic ? null : attempts[index];
                return PageFrame(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                  child: FadeTransition(
                    opacity: Tween<double>(
                      begin: .85,
                      end: 1,
                    ).animate(_transition),
                    child: byTopic
                        ? _TopicTile(
                            key: ValueKey(groups[index].key),
                            group: groups[index],
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) =>
                                    TopicAttemptsScreen(group: groups[index]),
                              ),
                            ),
                          )
                        : SavedRehearsalTile(
                            key: ValueKey(item!.session.id),
                            session: item.session,
                            attemptNumber: item.group.attemptNumberFor(
                              item.session.id,
                            ),
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) =>
                                    SessionDetailsScreen(session: item.session),
                              ),
                            ),
                          ),
                  ),
                );
              },
            ),
          const SliverToBoxAdapter(child: SizedBox(height: 18)),
        ],
      ),
    );
  }
}

class _TopicTile extends StatelessWidget {
  const _TopicTile({super.key, required this.group, required this.onTap});
  final TopicAttemptGroup group;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final best = group.bestAttempt;
    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: primaryBlue.withValues(alpha: .09),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.folder_open_rounded,
                  color: primaryBlue,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      group.topic.isEmpty ? 'Untitled topic' : group.topic,
                      style: const TextStyle(
                        color: navy,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${group.speechType} · ${group.attempts.length} ${group.attempts.length == 1 ? 'attempt' : 'attempts'}',
                      style: const TextStyle(
                        color: accentTeal,
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Latest: ${formatDate(group.latestAttempt.dateTime)}',
                      style: const TextStyle(color: mutedText, fontSize: 12),
                    ),
                    if (best != null) ...[
                      const SizedBox(height: 6),
                      Text(
                        'Best Attempt ${group.attemptNumberFor(best.id)} · ${best.rankableOverallScore!.toStringAsFixed(2)} (provisional)',
                        style: const TextStyle(
                          color: primaryBlue,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (group.bestAttemptTieNote != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          group.bestAttemptTieNote!,
                          style: const TextStyle(
                            color: mutedText,
                            fontSize: 12,
                            height: 1.35,
                          ),
                        ),
                      ],
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 6),
              const Icon(Icons.chevron_right_rounded, color: mutedText),
            ],
          ),
        ),
      ),
    );
  }
}
