import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../models/practice_session.dart';
import '../services/topic_attempt_tracking.dart';
import '../services/rehearsal_activity.dart';
import '../state/app_state.dart';
import '../widgets/common_widgets.dart';
import '../widgets/speaking_pace_card.dart';
import '../widgets/filler_frequency_card.dart';
import '../widgets/performance_scoring_panel.dart';
import '../widgets/coaching_tips_panel.dart';
import '../widgets/rehearsal_report_widgets.dart';
import '../widgets/topic_progress_analytics.dart';
import '../widgets/rehearsal_activity_panel.dart';
import '../widgets/combined_performance_trend.dart';
import 'practice_flow.dart';

class ProgressScreen extends StatefulWidget {
  const ProgressScreen({super.key, this.initialTopicKey});
  final String? initialTopicKey;

  @override
  State<ProgressScreen> createState() => _ProgressScreenState();
}

class _ProgressScreenState extends State<ProgressScreen> {
  String? _selectedTopicKey;
  String? _selectedOwner;

  @override
  Widget build(BuildContext context) {
    final state = AppStateScope.of(context);
    final activity = RehearsalActivity(
      state.sessions,
      userId: state.activeUserId,
      now: DateTime.now(),
    );
    final groups = TopicAttemptTracking.groupSessions(
      state.topicHistory,
      userId: state.activeUserId,
    );
    final selection = _selectedOwner == state.activeUserId
        ? _selectedTopicKey
        : _selectedOwner == null
        ? widget.initialTopicKey
        : null;
    final group = groups.isEmpty
        ? null
        : groups.firstWhere(
            (group) => group.key == selection,
            orElse: () => groups.first,
          );
    final latest = group?.latestAttempt;

    return ColoredBox(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: SafeArea(
        child: CustomScrollView(
          key: const PageStorageKey('progress_dashboard_scroll'),
          slivers: [
            SliverToBoxAdapter(
              child: PageFrame(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SpeakSyncLogo(size: 40),
                    UiStyle.sectionGap,
                    Text(
                      'Your progress',
                      style: Theme.of(context).textTheme.headlineMedium,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'See how your practice is changing over time.',
                      style: TextStyle(color: mutedText),
                    ),
                    UiStyle.sectionGap,
                    const SectionHeader('Practice activity'),
                    UiStyle.headingGap,
                    RehearsalActivityPanel(activity: activity),
                    UiStyle.sectionGap,
                    const SectionHeader('Topic progress'),
                    const SizedBox(height: 6),
                    Text(
                      'Compare attempts of the same speech topic and type.',
                      style: TextStyle(color: mutedText, fontSize: 13),
                    ),
                    UiStyle.headingGap,
                    if (group == null) ...[
                      const InfoBanner(
                        icon: Icons.topic_outlined,
                        title: 'No practiced topics yet',
                        message:
                            'Save your first rehearsal to start tracking topic-based progress.',
                      ),
                      UiStyle.sectionGap,
                      const CombinedPerformanceTrend(trends: null),
                    ] else ...[
                      InputDecorator(
                        decoration: const InputDecoration(
                          labelText: 'Speech topic',
                          prefixIcon: Icon(Icons.topic_outlined),
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<String>(
                            key: const Key('progress_topic_selector'),
                            value: group.key,
                            isExpanded: true,
                            itemHeight: null,
                            dropdownColor: Theme.of(
                              context,
                            ).colorScheme.surface,
                            items: [
                              for (final item in groups)
                                DropdownMenuItem(
                                  value: item.key,
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 8,
                                    ),
                                    child: Text(
                                      '${item.topic.isEmpty ? 'Untitled topic' : item.topic} · ${item.speechType}',
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(color: navy),
                                    ),
                                  ),
                                ),
                            ],
                            onChanged: (value) {
                              if (value == null) return;
                              setState(() {
                                _selectedTopicKey = value;
                                _selectedOwner = state.activeUserId;
                              });
                            },
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        '${group.attempts.length} ${group.attempts.length == 1 ? 'attempt' : 'attempts'} · ${group.completedAttempts.length} completed · ${group.rankedAttempts.length} eligible overall scores',
                        style: UiStyle.caption,
                      ),
                      const SizedBox(height: 16),
                      TopicProgressAnalytics(
                        key: ValueKey((group.ownerUserId, group.key)),
                        group: group,
                      ),
                      if (group.completedAttempts.length >= 2) ...[
                        const SizedBox(height: 18),
                        _WeakestAreaCard(
                          session:
                              latest != null &&
                                  !latest.isDemoSession &&
                                  !latest.isPrototypeData &&
                                  !latest.isIncompleteRehearsal
                              ? latest
                              : null,
                        ),
                      ],
                    ],
                    const SizedBox(height: 18),
                    Text(
                      'Manage saved attempts and open individual reports in Rehearsals.',
                      style: UiStyle.caption,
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

class _WeakestAreaCard extends StatelessWidget {
  const _WeakestAreaCard({required this.session});

  final PracticeSession? session;

  @override
  Widget build(BuildContext context) {
    final latest = session;
    if (latest == null) {
      return const _ProgressInsightCard(
        title: 'Practice focus',
        message: 'Complete a rehearsal to receive a coaching focus.',
        icon: Icons.track_changes_rounded,
        color: accentTeal,
      );
    }

    final tips = latest.measuredCoachingTips;
    return _ProgressInsightCard(
      title: 'Practice focus',
      message: tips.isEmpty
          ? 'No corrective coaching focus was generated from the available measurements.'
          : tips.first,
      icon: Icons.track_changes_rounded,
      color: accentTeal,
    );
  }
}

class _ProgressInsightCard extends StatelessWidget {
  const _ProgressInsightCard({
    required this.title,
    required this.message,
    required this.icon,
    required this.color,
  });

  final String title;
  final String message;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: surfaceBorder),
      ),
      child: Padding(
        padding: UiStyle.cardPadding,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: color.withValues(alpha: .12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: color, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      color: navy,
                      fontSize: 15,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(message, style: UiStyle.caption),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RankingCard extends StatelessWidget {
  const _RankingCard({
    required this.rank,
    required this.session,
    required this.isBest,
    required this.attemptNumber,
    required this.onTap,
  });

  final int rank;
  final PracticeSession session;
  final bool isBest;
  final int attemptNumber;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final highlight = isBest ? warningOrange : primaryBlue;
    final rankBadge = Container(
      width: 42,
      height: 42,
      padding: const EdgeInsets.all(5),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: highlight.withValues(alpha: .12),
        shape: BoxShape.circle,
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          '#$rank',
          style: TextStyle(
            color: isBest ? const Color(0xFF9A5B00) : primaryBlue,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (isBest) ...[
          const _AttemptBadge(label: 'BEST ATTEMPT', best: true),
          const SizedBox(height: 5),
        ],
        Text(
          'Attempt $attemptNumber',
          style: const TextStyle(
            color: navy,
            fontSize: 15,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          '${formatDate(session.dateTime)} · ${session.speechType}',
          style: UiStyle.caption,
        ),
      ],
    );
    Widget score({required bool compact}) => Column(
      crossAxisAlignment: compact
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.end,
      children: [
        Text(
          session.rankableOverallScore?.toStringAsFixed(2) ?? 'Unavailable',
          style: TextStyle(
            color: isBest ? const Color(0xFF9A5B00) : primaryBlue,
            fontSize: 22,
            fontWeight: FontWeight.w900,
          ),
        ),
        SizedBox(
          width: compact ? null : 118,
          child: Text(
            'Overall Performance Score',
            textAlign: compact ? TextAlign.start : TextAlign.end,
            style: const TextStyle(
              color: mutedText,
              fontSize: 10,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
    return Card(
      key: Key('ranked_attempt_${session.id}'),
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: isBest ? warningOrange.withValues(alpha: .55) : surfaceBorder,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: UiStyle.cardPadding,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final compact =
                  constraints.maxWidth < 340 ||
                  MediaQuery.textScalerOf(context).scale(14) > 18;
              if (compact) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        rankBadge,
                        const SizedBox(width: 12),
                        Expanded(child: details),
                        const Icon(
                          Icons.chevron_right_rounded,
                          color: mutedText,
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    score(compact: true),
                  ],
                );
              }
              return Row(
                children: [
                  rankBadge,
                  const SizedBox(width: 12),
                  Expanded(child: details),
                  const SizedBox(width: 12),
                  score(compact: false),
                  const SizedBox(width: 4),
                  const Icon(Icons.chevron_right_rounded, color: mutedText),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class TopicAttemptsScreen extends StatelessWidget {
  const TopicAttemptsScreen({super.key, required this.group});

  final TopicAttemptGroup group;

  @override
  Widget build(BuildContext context) {
    final state = AppStateScope.of(context);
    if (state.activeUserId == null ||
        state.activeUserId != this.group.ownerUserId) {
      return Scaffold(
        appBar: AppBar(title: const Text('Topic Attempts')),
        body: const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'This topic is unavailable for the current account.',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    }
    final matches = TopicAttemptTracking.groupSessions(
      state.topicHistory,
      userId: state.activeUserId,
    ).where((item) => item.key == this.group.key);
    if (matches.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('Topic Attempts')),
        body: const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'No saved attempts are available for this topic.',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    }
    final group = matches.single;
    final bestAttempt = group.bestAttempt;
    final bestAttemptNumber = bestAttempt == null
        ? null
        : group.attemptNumberFor(bestAttempt.id);
    final comparisons = group.savedDeliveryComparisons;
    final singleBaseline = group.completedAttempts.length == 1;
    return Scaffold(
      appBar: AppBar(title: const Text('Topic Attempts')),
      body: SafeArea(
        child: SingleChildScrollView(
          child: PageFrame(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: navy,
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        group.speechType,
                        style: const TextStyle(
                          color: cyanAccent,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Topic: ${group.topic}',
                        key: const Key('topic_attempts_title'),
                        style: const TextStyle(
                          color: surface,
                          fontSize: 25,
                          height: 1.2,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '${group.attempts.length} recorded ${group.attempts.length == 1 ? 'attempt' : 'attempts'} · ${group.completedAttempts.length} completed · ${group.rankedAttempts.length} eligible for ranking',
                        style: const TextStyle(color: Color(0xFFD3DFEB)),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Latest: Attempt ${group.attemptNumberFor(group.latestAttempt.id)} · ${formatDate(group.latestAttempt.dateTime)}',
                        style: const TextStyle(
                          color: Color(0xFFD3DFEB),
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 18),
                      FilledButton.icon(
                        key: const Key('practice_topic_again'),
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => PracticeSetupScreen(
                              initialSession: group.latestAttempt,
                            ),
                          ),
                        ),
                        icon: const Icon(Icons.replay_rounded),
                        label: const Text('Practice This Topic Again'),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(double.infinity, 54),
                          backgroundColor: cyanAccent,
                          foregroundColor: navy,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                const SectionHeader('Attempt Ranking'),
                const SizedBox(height: 6),
                const Text(
                  'Ranking requires at least two eligible attempts with valid Overall Performance Scores.',
                  style: UiStyle.caption,
                ),
                const SizedBox(height: 10),
                InfoBanner(
                  icon: group.rankingAvailable
                      ? Icons.emoji_events_outlined
                      : Icons.info_outline_rounded,
                  title: group.rankingAvailable
                      ? 'Best Attempt: Attempt $bestAttemptNumber'
                      : group.rankedAttempts.length == 1
                      ? 'One eligible attempt'
                      : 'Ranking unavailable',
                  message: group.rankingAvailable
                      ? 'Overall Performance Score: ${bestAttempt!.rankableOverallScore!.toStringAsFixed(2)}. ${group.bestAttemptTieNote ?? 'Limited visual coverage may affect comparisons.'}'
                      : group.rankedAttempts.length == 1
                      ? 'Complete another eligible attempt to compare scores.'
                      : 'Ranking unavailable until valid scores are available.',
                  color: group.rankingAvailable ? warningOrange : primaryBlue,
                ),
                if (group.rankingAvailable) ...[
                  UiStyle.headingGap,
                  const Text(
                    'Individual comparison only. Measurement accuracy and visual coverage still require device validation.',
                    style: TextStyle(color: Color(0xFF617085), fontSize: 12),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    TopicAttemptTracking.rankingTiePolicy,
                    style: UiStyle.caption,
                  ),
                  const SizedBox(height: 10),
                  ...group.rankedAttempts.indexed.map(
                    (entry) => Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _RankingCard(
                        rank: entry.$1 + 1,
                        session: entry.$2,
                        attemptNumber: group.attemptNumberFor(entry.$2.id),
                        isBest: bestAttempt?.id == entry.$2.id,
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) =>
                                SessionDetailsScreen(session: entry.$2),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 26),
                if (singleBaseline) ...[
                  const SectionHeader('Performance Baseline'),
                  const SizedBox(height: 8),
                  Text(
                    'Attempt ${group.attemptNumberFor(group.completedAttempts.single.id)} is your current baseline. Complete another rehearsal of this topic to compare your available performance measurements.',
                    style: const TextStyle(color: mutedText, height: 1.4),
                  ),
                ] else if (group.completedAttempts.length >= 2) ...[
                  const SectionHeader('Performance Changes'),
                  const SizedBox(height: 10),
                  TopicDeliveryChanges(
                    key: PageStorageKey((
                      'topic_delivery',
                      group.ownerUserId,
                      group.key,
                    )),
                    comparisons: comparisons,
                    initiallyExpanded: true,
                  ),
                ] else
                  const Text(
                    'Complete and save a rehearsal to establish a performance baseline.',
                    style: TextStyle(color: mutedText),
                  ),
                const SizedBox(height: 18),
                const SectionHeader('Attempt History'),
                const SizedBox(height: 6),
                const Text(
                  'Attempt numbers follow chronological order, not ranking.',
                  style: TextStyle(color: Color(0xFF617085), fontSize: 13),
                ),
                UiStyle.headingGap,
                ...group.attempts.indexed.map(
                  (entry) => Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _TopicAttemptCard(
                      attemptNumber: entry.$1 + 1,
                      session: entry.$2,
                      isLatest: entry.$1 == group.attempts.length - 1,
                      isBest: bestAttempt?.id == entry.$2.id,
                      performanceRank: group.performanceRankFor(entry.$2.id),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              SessionDetailsScreen(session: entry.$2),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TopicAttemptCard extends StatelessWidget {
  const _TopicAttemptCard({
    required this.attemptNumber,
    required this.session,
    required this.isLatest,
    required this.isBest,
    required this.performanceRank,
    required this.onTap,
  });

  final int attemptNumber;
  final PracticeSession session;
  final bool isLatest;
  final bool isBest;
  final int? performanceRank;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final pace = session.monitorPace && session.speechAudioIncomplete != true
        ? session.speakingPace.wordsPerMinute
        : null;
    final scoring = session.performanceScoring;
    final scoreAllowed =
        !session.isDemoSession &&
        !session.isPrototypeData &&
        !session.isIncompleteRehearsal;
    String? scoreText(double? score) => !scoreAllowed || score == null
        ? null
        : 'Performance score: ${score.toStringAsFixed(2)}';
    final fillerAnalysis = session.fillerAnalysis;
    final fillersAvailable =
        session.monitorFillers &&
        session.speechAudioIncomplete != true &&
        fillerAnalysis.hasTranscript &&
        fillerAnalysis.perMinute != null;
    return Card(
      key: Key('topic_attempt_$attemptNumber'),
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: isBest
              ? warningOrange.withValues(alpha: .65)
              : const Color(0xFFE2E8F0),
        ),
      ),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(15),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Attempt $attemptNumber',
                      style: const TextStyle(
                        color: navy,
                        fontSize: 17,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  const Icon(Icons.chevron_right_rounded),
                ],
              ),
              if (isLatest || session.isIncompleteRehearsal || isBest) ...[
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    if (isLatest) const _AttemptBadge(label: 'LATEST'),
                    if (session.isIncompleteRehearsal)
                      const _AttemptBadge(label: 'INCOMPLETE'),
                    if (isBest)
                      const _AttemptBadge(label: 'BEST ATTEMPT', best: true),
                  ],
                ),
              ],
              const SizedBox(height: 4),
              Text(
                '${formatDate(session.dateTime)} • ${formatDuration(session.duration)}${performanceRank == null ? '' : ' • Rank #$performanceRank'}',
                style: const TextStyle(color: Color(0xFF617085), fontSize: 12),
              ),
              UiStyle.headingGap,
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _AttemptMetric(
                    label: 'Overall Performance Score',
                    value:
                        (scoreAllowed ? scoring.overall.score : null)
                            ?.toStringAsFixed(2) ??
                        'Unavailable',
                  ),
                  _AttemptMetric(
                    label: 'Pace',
                    value: !session.monitorPace
                        ? 'Off'
                        : pace == null
                        ? 'Unavailable'
                        : '${pace.toStringAsFixed(1)} WPM',
                    score: scoreText(scoring.pace.score),
                  ),
                  _AttemptMetric(
                    label: 'Fillers',
                    value: !session.monitorFillers
                        ? 'Off'
                        : !fillersAvailable
                        ? 'Unavailable'
                        : '${fillerAnalysis.total} (${fillerAnalysis.perMinute!.toStringAsFixed(2)}/min)',
                    score: scoreText(scoring.fillers.score),
                  ),
                  _AttemptMetric(
                    label: 'Posture',
                    value: !session.monitorBodyLanguage
                        ? 'Off'
                        : session.measuredPosturePercentage == null
                        ? 'Unavailable'
                        : '${session.measuredPosturePercentage}%',
                    score: scoreText(scoring.posture.score),
                  ),
                  _AttemptMetric(
                    label: 'Camera-facing',
                    value: !session.monitorCameraAttention
                        ? 'Off'
                        : session.measuredAttentionPercentage == null
                        ? 'Unavailable'
                        : '${session.measuredAttentionPercentage}%',
                    score: scoreText(scoring.cameraFacing.score),
                  ),
                ],
              ),
              if (session.speechAudioIncomplete == null &&
                  session.provisionalOverallScore != null) ...[
                const SizedBox(height: 8),
                const Text(
                  'Not rankable: recording completeness was not recorded.',
                  style: TextStyle(color: Color(0xFF617085), fontSize: 12),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _AttemptBadge extends StatelessWidget {
  const _AttemptBadge({required this.label, this.best = false});

  final String label;
  final bool best;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
    decoration: BoxDecoration(
      color: (best ? warningOrange : accentTeal).withValues(alpha: .12),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(
      label,
      style: TextStyle(
        color: best ? const Color(0xFF9A5B00) : accentTeal,
        fontSize: 9,
        fontWeight: FontWeight.w900,
      ),
    ),
  );
}

class _AttemptMetric extends StatelessWidget {
  const _AttemptMetric({required this.label, required this.value, this.score});

  final String label;
  final String value;
  final String? score;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minWidth: 118),
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
    decoration: BoxDecoration(
      color: const Color(0xFFF3F6FA),
      borderRadius: BorderRadius.circular(10),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: const TextStyle(color: Color(0xFF617085), fontSize: 10),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: const TextStyle(
            color: navy,
            fontSize: 12,
            fontWeight: FontWeight.w800,
          ),
        ),
        if (score != null) ...[
          const SizedBox(height: 4),
          Text(
            score!,
            style: const TextStyle(
              color: primaryBlue,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ],
    ),
  );
}

class SessionDetailsScreen extends StatelessWidget {
  const SessionDetailsScreen({super.key, required this.session});
  final PracticeSession session;

  @override
  Widget build(BuildContext context) {
    if (session.ownerUserId != null) {
      final state = AppStateScope.of(context);
      if (session.ownerUserId != state.activeUserId) {
        return const Scaffold(
          body: Center(
            child: Text('This report is unavailable for the current account.'),
          ),
        );
      }
    }
    final fillerAnalysis = session.fillerAnalysis;
    final fillers = fillerAnalysis.counts.entries.where(
      (entry) => session.monitorFillers && entry.value > 0,
    );
    return Scaffold(
      appBar: AppBar(title: const Text('Session Details')),
      body: SafeArea(
        child: SingleChildScrollView(
          child: PageFrame(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                RehearsalReportSummary(session: session),
                UiStyle.sectionGap,
                if (session.isIncompleteRehearsal) ...[
                  const InfoBanner(
                    icon: Icons.info_outline_rounded,
                    title: 'Incomplete rehearsal',
                    message:
                        'No completed report was saved for this attempt. It cannot be ranked.',
                  ),
                  const SizedBox(height: 14),
                ],
                const SectionHeader('Measured feedback'),
                UiStyle.headingGap,
                SpeakingPaceCard(
                  pace: session.speakingPace,
                  enabled: session.monitorPace,
                  audioIncomplete: session.speechAudioIncomplete == true,
                ),
                FillerFrequencyCard(
                  analysis: fillerAnalysis,
                  enabled: session.monitorFillers,
                  audioIncomplete: session.speechAudioIncomplete == true,
                ),
                if (session.speechAudioIncomplete == true) ...[
                  const SizedBox(height: 10),
                  const InfoBanner(
                    icon: Icons.mic_off_outlined,
                    title: 'Incomplete speech recording',
                    message:
                        'The microphone was muted or the app was backgrounded. The transcript may omit speech; pace, filler, and overall scores are unavailable.',
                  ),
                ],
                if (session.speechAudioIncomplete == null &&
                    session.provisionalOverallScore != null) ...[
                  const SizedBox(height: 10),
                  const InfoBanner(
                    icon: Icons.info_outline_rounded,
                    title: 'Recording completeness unknown',
                    message:
                        'This older report did not record whether speech capture was interrupted. Its existing score is not eligible for ranking.',
                  ),
                ],
                const SizedBox(height: 10),
                VisualCoverageBanner(session: session),
                const SizedBox(height: 10),
                VisualMeasurementCards(session: session),
                const SizedBox(height: 14),
                const SectionHeader('Performance Scores'),
                UiStyle.headingGap,
                ProvisionalScoringPanel(summary: session.performanceScoring),
                UiStyle.sectionGap,
                SectionHeader(
                  session.speechAudioIncomplete == true
                      ? 'Observed fillers in partial transcript'
                      : 'Filler frequencies',
                ),
                UiStyle.headingGap,
                Card(
                  child: Padding(
                    padding: UiStyle.cardPadding,
                    child: fillers.isEmpty
                        ? Text(
                            !session.monitorFillers
                                ? 'Filler monitoring was off for this rehearsal.'
                                : fillerAnalysis.hasTranscript
                                ? 'No listed filler words were found in the transcript.'
                                : 'Filler detection requires a transcript.',
                          )
                        : Column(
                            children: fillers
                                .map(
                                  (entry) => ListTile(
                                    contentPadding: EdgeInsets.zero,
                                    leading: CircleAvatar(
                                      backgroundColor: warningOrange.withValues(
                                        alpha: .1,
                                      ),
                                      foregroundColor: statusTextColor(
                                        warningOrange,
                                      ),
                                      child: Text('${entry.value}'),
                                    ),
                                    title: Text(
                                      entry.key,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    trailing: Text(
                                      entry.value == 1
                                          ? '1 time'
                                          : '${entry.value} times',
                                    ),
                                  ),
                                )
                                .toList(),
                          ),
                  ),
                ),
                if (session.textTranscript != null) ...[
                  UiStyle.sectionGap,
                  const SectionHeader('Text transcript'),
                  UiStyle.headingGap,
                  RehearsalTranscriptCard(transcript: session.textTranscript!),
                ],
                if (session.hasScriptComparison) ...[
                  UiStyle.sectionGap,
                  ScriptComparisonSummary(
                    documentName: session.referenceDocumentName,
                    result: session.scriptComparison!,
                  ),
                ],
                UiStyle.sectionGap,
                const SectionHeader('Upper-body feedback'),
                UiStyle.headingGap,
                Card(
                  child: Padding(
                    padding: UiStyle.cardPadding,
                    child: Text(
                      session.postureCoachingRecommendation,
                      style: const TextStyle(
                        color: Color(0xFF334155),
                        height: 1.5,
                        fontSize: 15,
                      ),
                    ),
                  ),
                ),
                UiStyle.sectionGap,
                const SectionHeader('Coaching tips'),
                UiStyle.headingGap,
                CoachingTipsPanel(session: session),
                UiStyle.sectionGap,
                const SectionHeader('Next steps'),
                UiStyle.headingGap,
                FilledButton.icon(
                  key: const Key('practice_topic_again_details'),
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          PracticeSetupScreen(initialSession: session),
                    ),
                  ),
                  icon: const Icon(Icons.replay_rounded),
                  label: const Text('Practice This Topic Again'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(double.infinity, 54),
                  ),
                ),
                const SizedBox(height: 10),
                OutlinedButton(
                  onPressed: () => Navigator.of(context).pop(),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(double.infinity, 52),
                  ),
                  child: const Text('Back'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
