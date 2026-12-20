import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:speaksync_prototype/core/app_theme.dart';
import 'package:speaksync_prototype/screens/practice_flow.dart';
import 'package:speaksync_prototype/screens/progress_screens.dart';
import 'package:speaksync_prototype/state/app_state.dart';
import 'package:speaksync_prototype/widgets/rehearsal_report_widgets.dart';

import 'phase_4d1_overall_scoring_test.dart' show makeSession;

void main() {
  for (final saved in [false, true]) {
    testWidgets(
      '${saved ? 'Saved' : 'Completed'} report uses shared accessible summary and actual scores',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(320, 640);
        addTearDown(tester.view.reset);
        final session = makeSession();
        final state = AppState()..setCurrentReport(session);
        await tester.pumpWidget(
          AppStateScope(
            notifier: state,
            child: MaterialApp(
              theme: buildAppTheme(),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  textScaler: TextScaler.linear(1.8),
                  disableAnimations: true,
                ),
                child: child!,
              ),
              home: saved
                  ? SessionDetailsScreen(session: session)
                  : const ReportScreen(),
            ),
          ),
        );
        await tester.pump();
        expect(find.byType(RehearsalReportSummary), findsOneWidget);
        final summary = find.byType(RehearsalReportSummary);
        expect(
          find.descendant(
            of: summary,
            matching: find.text(
              session.provisionalOverallScore!.toStringAsFixed(2),
            ),
          ),
          findsOneWidget,
        );
        expect(
          find.text(
            'Performance score · Measurement accuracy requires device testing',
          ),
          findsOneWidget,
        );
        expect(find.byType(VisualMeasurementCards), findsOneWidget);
        final transcript = find.byType(RehearsalTranscriptCard);
        await tester.ensureVisible(transcript);
        await tester.pump();
        expect(
          find.descendant(of: transcript, matching: find.byType(SelectionArea)),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: transcript,
            matching: find.text(session.textTranscript!),
          ),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'Unavailable visual measurement has no zero-valued progress bar',
    (tester) async {
      final session = makeSession(goodUs: 0, faceUs: null, facingUs: null);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: Scaffold(body: VisualMeasurementCards(session: session)),
        ),
      );
      expect(find.text('0%'), findsOneWidget);
      expect(find.text('Unavailable'), findsOneWidget);
      final bars = tester.widgetList<LinearProgressIndicator>(
        find.byType(LinearProgressIndicator),
      );
      expect(bars.map((bar) => bar.value), [0.0]);
      expect(tester.takeException(), isNull);
    },
  );
}
