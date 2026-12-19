import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../models/practice_session.dart';
import '../services/topic_attempt_tracking.dart';
import '../state/app_state.dart';
import '../widgets/common_widgets.dart';
import '../widgets/speaking_pace_card.dart';
import '../widgets/filler_frequency_card.dart';
import '../widgets/performance_scoring_panel.dart';
import '../widgets/coaching_tips_panel.dart';
import '../widgets/rehearsal_report_widgets.dart';
import '../widgets/topic_progress_analytics.dart';
import 'practice_flow.dart';

class ProgressScreen extends StatefulWidget {
  const ProgressScreen({super.key});

  @override
  State<ProgressScreen> createState() => _ProgressScreenState();
}

class _ProgressScreenState extends State<ProgressScreen> {
  String? _selectedTopicKey;
  String? _selectedOwner;

  @override
  Widget build(BuildContext context) {
    final state = AppStateScope.of(context);
    final sessions = state.sessions
        .where(
          (session) =>
              !session.isDemoSession &&
              !session.isPrototypeData &&
              !session.isIncompleteRehearsal,
        )
        .toList();
    final groups = TopicAttemptTracking.groupSessions(
      state.topicHistory,
      userId: state.activeUserId,
    );
    final selection = _selectedOwner == state.activeUserId
        ? _selectedTopicKey
        : null;
    final group = groups.isEmpty
        ? null
        : groups.firstWhere(
            (group) => group.key == selection,
            orElse: () => groups.first,
          );
    final totalTime = sessions.fold(
      Duration.zero,
      (total, session) => total + session.duration,
    );
    final now = DateTime.now();
    final weekStart = now.subtract(const Duration(days: 7));
    final weeklyCount = sessions
        .where(
          (session) =>
              !session.dateTime.isBefore(weekStart) &&
              !session.dateTime.isAfter(now),
        )
        .length;
    final latest = group?.latestAttempt;
    final hasComparableEndpoints =
        group != null &&
        group.attempts.length >= 2 &&
        [group.firstAttempt, group.latestAttempt].every(
          (session) =>
              session.isStoredRehearsal &&
              !session.isDemoSession &&
              !session.isPrototypeData &&
              !session.isIncompleteRehearsal,
        );
    final comparisons = hasComparableEndpoints
        ? group.improvementComparisons
        : const <TopicMetricComparison>[];

    return SafeArea(
      child: CustomScrollView(
        key: const PageStorageKey('progress_dashboard_scroll'),
        slivers: [
          SliverToBoxAdapter(
            child: PageFrame(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SpeakSyncLogo(size: 40),
                  const SizedBox(height: 24),
                  Text(
                    'Your progress',
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'See how your practice is changing over time.',
                    style: TextStyle(color: mutedText),
                  ),
                  const SizedBox(height: 24),
                  const SectionHeader('Practice activity'),
                  const SizedBox(height: 12),
                  ResponsiveCardGrid(
                    columns: 3,
                    children: [
                      MetricCard(
                        icon: Icons.event_repeat_rounded,
                        label: 'Last 7 days',
                        value:
                            '$weeklyCount ${weeklyCount == 1 ? 'rehearsal' : 'rehearsals'}',
                      ),
                      MetricCard(
                        icon: Icons.schedule_rounded,
                        label: 'Total practice time',
                        value: totalTime.inMinutes == 0
                            ? '${totalTime.inSeconds} sec'
                            : '${totalTime.inMinutes} min',
                        color: accentTeal,
                      ),
                      MetricCard(
                        icon: Icons.history_rounded,
                        label: 'Completed rehearsals',
                        value: '${sessions.length}',
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  const SectionHeader('Topic progress'),
                  const SizedBox(height: 6),
                  const Text(
                    'Compare attempts of the same speech topic and type.',
                    style: TextStyle(color: mutedText, fontSize: 13),
                  ),
                  const SizedBox(height: 12),
                  if (group == null)
                    const InfoBanner(
                      icon: Icons.topic_outlined,
                      title: 'No practiced topics yet',
                      message:
                          'Save your first rehearsal to start tracking topic-based progress.',
                    )
                  else ...[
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
                      '${group.attempts.length} ${group.attempts.length == 1 ? 'attempt' : 'attempts'} · ${group.rankedAttempts.length} eligible overall scores',
                      style: const TextStyle(color: mutedText, fontSize: 12),
                    ),
                    const SizedBox(height: 16),
                    TopicProgressAnalytics(
                      key: ValueKey((group.ownerUserId, group.key)),
                      group: group,
                    ),
                    const SizedBox(height: 18),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: ExpansionTile(
                          title: const Text(
                            'Delivery measurements',
                            style: TextStyle(
                              color: navy,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          subtitle: const Text(
                            'First-to-latest WPM, fillers and visual measurements',
                            style: TextStyle(color: mutedText, fontSize: 12),
                          ),
                          children: [
                            if (comparisons.isEmpty)
                              const Padding(
                                padding: EdgeInsets.only(bottom: 14),
                                child: Text(
                                  'Comparable final measurements are unavailable for these attempts.',
                                  style: TextStyle(color: mutedText),
                                ),
                              )
                            else
                              for (final comparison in comparisons)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 8),
                                  child: _TopicImprovementCard(
                                    comparison: comparison,
                                  ),
                                ),
                          ],
                        ),
                      ),
                    ),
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
                  const SizedBox(height: 18),
                  const Text(
                    'Manage saved attempts and open individual reports in Rehearsals.',
                    style: TextStyle(color: mutedText, fontSize: 12),
                  ),
                ],
              ),
            ),
          ),
        ],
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
        side: const BorderSide(color: Color(0xFFE2E8F0)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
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
                    style: const TextStyle(
                      color: navy,
                      fontSize: 15,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    message,
                    style: const TextStyle(
                      color: Color(0xFF526277),
                      fontSize: 13,
                      height: 1.4,
                    ),
                  ),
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
          style: const TextStyle(color: mutedText, fontSize: 12),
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
        const Text(
          'PROVISIONAL SCORE',
          style: TextStyle(
            color: mutedText,
            fontSize: 10,
            fontWeight: FontWeight.w700,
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
          padding: const EdgeInsets.all(14),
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
    final comparisons = group.improvementComparisons;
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
                        '${group.attempts.length} recorded ${group.attempts.length == 1 ? 'attempt' : 'attempts'} · ${group.rankedAttempts.length} eligible for ranking',
                        style: const TextStyle(color: Color(0xFFD3DFEB)),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Latest: ${formatDate(group.latestAttempt.dateTime)}',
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
                      ? 'Highest provisional Overall Score: ${bestAttempt!.rankableOverallScore!.toStringAsFixed(2)}. Limited visual coverage may affect comparisons.'
                      : group.rankedAttempts.length == 1
                      ? 'Complete another eligible attempt to compare scores.'
                      : 'Ranking unavailable until valid scores are available.',
                  color: group.rankingAvailable ? warningOrange : primaryBlue,
                ),
                if (group.rankingAvailable) ...[
                  const SizedBox(height: 24),
                  const SectionHeader('Provisional ranking'),
                  const SizedBox(height: 6),
                  const Text(
                    'Individual comparison only. Results and visual coverage are not academically validated.',
                    style: TextStyle(color: Color(0xFF617085), fontSize: 12),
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
                const SectionHeader('Improvement'),
                const SizedBox(height: 10),
                if (group.attempts.length < 2)
                  const InfoBanner(
                    icon: Icons.insights_outlined,
                    title: 'Complete another attempt',
                    message:
                        'Comparable improvement appears after this topic is rehearsed again.',
                  )
                else if (comparisons.isEmpty)
                  const InfoBanner(
                    icon: Icons.insights_outlined,
                    title: 'Comparable measurements unavailable',
                    message:
                        'The first and latest attempts do not share enough measured data. Disabled monitors and unavailable analysis are not treated as zero.',
                  )
                else
                  ...comparisons.map(
                    (comparison) => Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _TopicImprovementCard(comparison: comparison),
                    ),
                  ),
                const SizedBox(height: 18),
                const SectionHeader('Attempt history'),
                const SizedBox(height: 6),
                const Text(
                  'Attempt numbers follow chronological order, not ranking.',
                  style: TextStyle(color: Color(0xFF617085), fontSize: 13),
                ),
                const SizedBox(height: 12),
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

class _TopicImprovementCard extends StatelessWidget {
  const _TopicImprovementCard({required this.comparison});

  final TopicMetricComparison comparison;

  @override
  Widget build(BuildContext context) {
    final (icon, color) = switch (comparison.trend) {
      TopicMetricTrend.improved => (Icons.trending_up_rounded, accentTeal),
      TopicMetricTrend.declined => (Icons.trending_down_rounded, warningOrange),
      TopicMetricTrend.unchanged => (Icons.trending_flat_rounded, primaryBlue),
    };
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: color),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    comparison.label,
                    style: const TextStyle(
                      color: navy,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${comparison.firstValue} → ${comparison.latestValue}',
                    style: const TextStyle(
                      color: Color(0xFF334155),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    comparison.summary,
                    style: const TextStyle(
                      color: Color(0xFF617085),
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
          ],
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
        : 'Provisional score: ${score.toStringAsFixed(2)}';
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
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _AttemptMetric(
                    label: 'Provisional overall',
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
                        : '${pace.round()} WPM',
                    score: scoreText(scoring.pace.score),
                  ),
                  _AttemptMetric(
                    label: 'Fillers',
                    value: !session.monitorFillers
                        ? 'Off'
                        : !fillersAvailable
                        ? 'Unavailable'
                        : '${fillerAnalysis.total} (${fillerAnalysis.perMinute!.toStringAsFixed(1)}/min)',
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
                const SizedBox(height: 30),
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
                const SizedBox(height: 12),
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
                const SizedBox(height: 12),
                ProvisionalScoringPanel(summary: session.performanceScoring),
                const SizedBox(height: 26),
                SectionHeader(
                  session.speechAudioIncomplete == true
                      ? 'Observed fillers in partial transcript'
                      : 'Filler frequencies',
                ),
                const SizedBox(height: 12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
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
                  const SizedBox(height: 26),
                  const SectionHeader('Text transcript'),
                  const SizedBox(height: 12),
                  RehearsalTranscriptCard(transcript: session.textTranscript!),
                ],
                if (session.hasScriptComparison) ...[
                  const SizedBox(height: 26),
                  ScriptComparisonSummary(
                    documentName: session.referenceDocumentName,
                    result: session.scriptComparison!,
                  ),
                ],
                const SizedBox(height: 26),
                const SectionHeader('Upper-body feedback'),
                const SizedBox(height: 12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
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
                const SizedBox(height: 26),
                const SectionHeader('Coaching tips'),
                const SizedBox(height: 12),
                CoachingTipsPanel(session: session),
                const SizedBox(height: 26),
                const SectionHeader('Next steps'),
                const SizedBox(height: 12),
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
