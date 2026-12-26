import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:speaksync_prototype/app.dart';
import 'package:speaksync_prototype/core/app_theme.dart';
import 'package:speaksync_prototype/data/dummy_data.dart';
import 'package:speaksync_prototype/screens/practice_flow.dart';
import 'package:speaksync_prototype/services/internet_connectivity_service.dart';
import 'package:speaksync_prototype/state/app_state.dart';

import 'phase_4d1_overall_scoring_test.dart' show makeSession;

class _Online implements InternetConnectivity {
  @override
  Future<bool> check() async => true;
  @override
  Stream<bool> get statusChanges => const Stream.empty();
}

Widget harness(
  AppState state, {
  required Widget screen,
  bool largeText = false,
}) => AppStateScope(
  notifier: state,
  child: AppTimingScope(
    splashDuration: Duration.zero,
    internetConnectivity: _Online(),
    enforceDeviceReadiness: false,
    child: MaterialApp(
      theme: buildAppTheme(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          disableAnimations: largeText,
          textScaler: TextScaler.linear(largeText ? 1.5 : 1),
        ),
        child: child!,
      ),
      home: screen,
    ),
  ),
);

Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> choose(WidgetTester tester, String key, String value) async {
  await tapVisible(tester, find.byKey(Key(key)));
  await tester.tap(find.text(value).last);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'validation reveals the invalid title and follows keyboard resize',
    (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        harness(AppState(), screen: const PracticeSetupScreen()),
      );
      final title = find.byKey(const Key('speech_title'));
      await tester.showKeyboard(title);
      tester.view.viewInsets = const FakeViewPadding(bottom: 130);
      await tester.pump();
      final next = find.byKey(const Key('setup_details_continue'));
      await tester.ensureVisible(next);
      await tester.pumpAndSettle();
      await tester.tap(next);
      await tester.pump();
      final error = find.text('Please enter a speech title.');
      expect(error, findsOneWidget);
      expect(tester.testTextInput.isVisible, isTrue);
      await tester.pump(const Duration(milliseconds: 60));
      tester.view.viewInsets = const FakeViewPadding(bottom: 260);
      await tester.pumpAndSettle();
      expect(tester.getBottomLeft(error).dy, lessThan(380));
      expect(tester.getTopLeft(title).dy, greaterThanOrEqualTo(kToolbarHeight));
      expect(tester.testTextInput.isVisible, isTrue);
    },
  );

  testWidgets(
    'new topic rejects duplicate titles across spelling case and speech type',
    (tester) async {
      final state = AppState(useDemoData: false);
      await state.activateAuthenticatedUser(
        userId: 'student-a',
        email: 'a@example.test',
      );
      final session = makeSession(
        ownerUserId: 'student-a',
        title: 'Public Speaking',
      );
      state.setCurrentReport(session);
      await state.saveCurrentReport();
      await tester.pumpWidget(
        harness(state, screen: const PracticeSetupScreen()),
      );
      await tester.enterText(
        find.byKey(const Key('speech_title')),
        '  PUBLIC   SPEAKING!  ',
      );
      await choose(tester, 'speech_type', 'Persuasive');
      await choose(tester, 'duration', '3 minutes');
      await tapVisible(tester, find.byKey(const Key('setup_details_continue')));
      expect(find.textContaining('Topic title already used'), findsOneWidget);
      expect(find.text('Step 1 of 3'), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('speech_title')),
        'My new topic',
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Topic title already used'), findsNothing);
      expect(state.sessions, hasLength(1));
    },
  );

  testWidgets(
    'explicit repeat allows the same topic, other accounts can use its name',
    (tester) async {
      final state = AppState(useDemoData: false);
      await state.activateAuthenticatedUser(
        userId: 'student-a',
        email: 'a@example.test',
      );
      final session = makeSession(
        ownerUserId: 'student-a',
        title: 'Public Speaking',
        languageMode: 'English',
      );
      state.setCurrentReport(session);
      await state.saveCurrentReport();
      await tester.pumpWidget(
        harness(state, screen: PracticeSetupScreen(initialSession: session)),
      );
      await choose(tester, 'duration', '3 minutes');
      await tapVisible(tester, find.byKey(const Key('setup_details_continue')));
      expect(find.text('Step 2 of 3'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await state.activateAuthenticatedUser(
        userId: 'student-b',
        email: 'b@example.test',
      );
      await tester.pumpWidget(
        harness(state, screen: const PracticeSetupScreen()),
      );
      await tester.enterText(
        find.byKey(const Key('speech_title')),
        'Public Speaking',
      );
      await choose(tester, 'speech_type', 'Impromptu');
      await choose(tester, 'duration', '3 minutes');
      await tapVisible(tester, find.byKey(const Key('setup_details_continue')));
      expect(find.text('Step 2 of 3'), findsOneWidget);
      expect(state.sessions, isEmpty);
    },
  );
  testWidgets(
    'setup dropdown values and labels remain visible with large text',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 568);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        harness(
          AppState(),
          screen: const PracticeSetupScreen(),
          largeText: true,
        ),
      );
      for (final (field, value) in [
        ('speech_type', 'Impromptu'),
        ('duration', '15 minutes'),
      ]) {
        await choose(tester, field, value);
        final selected = find.byKey(ValueKey('setup_selected_$value'));
        expect(selected, findsOneWidget);
        final bounds = tester.getRect(find.byKey(Key(field)));
        final text = tester.getRect(selected);
        expect(text.top, greaterThan(bounds.top));
        expect(text.bottom, lessThanOrEqualTo(bounds.bottom));
        expect(text.height, greaterThan(20));
        expect(tester.takeException(), isNull);
      }
    },
  );
  testWidgets(
    'three-step setup retains reference, title and monitoring through Back navigation',
    (tester) async {
      final state = AppState();
      final session = initialSessions().firstWhere(
        (session) => session.speechType == 'Prepared',
      );
      final historyCount = state.sessions.length;
      await tester.pumpWidget(
        harness(state, screen: PracticeSetupScreen(initialSession: session)),
      );
      expect(find.text('Step 1 of 3'), findsOneWidget);
      expect(find.byKey(const Key('setup_live_feedback')), findsNothing);
      for (final field in ['speech_title', 'speech_content']) {
        expect(
          tester
              .widget<TextField>(
                find.descendant(
                  of: find.byKey(Key(field)),
                  matching: find.byType(TextField),
                ),
              )
              .readOnly,
          isTrue,
        );
      }
      expect(find.byKey(const Key('language_mode')), findsNothing);
      expect(find.text('Speech delivery: English'), findsOneWidget);
      for (final field in ['speech_type']) {
        expect(
          tester
              .widget<DropdownButton<String>>(
                find.descendant(
                  of: find.byKey(Key(field)),
                  matching: find.byType(DropdownButton<String>),
                ),
              )
              .onChanged,
          isNull,
        );
      }
      expect(find.byKey(const Key('replace_speech_document')), findsNothing);
      expect(find.byKey(const Key('remove_speech_document')), findsNothing);
      expect(find.byKey(const Key('choose_speech_document')), findsNothing);
      await choose(tester, 'duration', '15 minutes');
      await tapVisible(tester, find.byKey(const Key('setup_details_continue')));
      expect(find.text('Step 2 of 3'), findsOneWidget);
      expect(find.text('Monitoring Preferences'), findsOneWidget);
      expect(find.byKey(const Key('speech_title')), findsNothing);
      await tapVisible(
        tester,
        find.byKey(const Key('camera_attention_monitoring')),
      );
      await tapVisible(tester, find.byKey(const Key('setup_live_feedback')));
      await tapVisible(tester, find.byKey(const Key('setup_back')));
      expect(find.text('Step 1 of 3'), findsOneWidget);
      expect(
        tester
            .widget<TextFormField>(find.byKey(const Key('speech_title')))
            .controller!
            .text,
        session.title,
      );
      expect(
        tester
            .widget<TextFormField>(find.byKey(const Key('speech_content')))
            .controller!
            .text,
        session.referenceScript,
      );
      expect(find.text(session.referenceDocumentName!), findsOneWidget);
      expect(find.text('15 minutes'), findsOneWidget);
      await tapVisible(tester, find.byKey(const Key('setup_details_continue')));
      expect(
        tester
            .widget<SwitchListTile>(
              find.byKey(const Key('camera_attention_monitoring')),
            )
            .value,
        isFalse,
      );
      expect(
        tester
            .widget<SwitchListTile>(
              find.byKey(const Key('setup_live_feedback')),
            )
            .value,
        isFalse,
      );
      await tapVisible(tester, find.byKey(const Key('setup_continue')));
      expect(find.byType(DeviceCheckScreen), findsOneWidget);
      expect(find.text('Step 3 of 3'), findsOneWidget);
      expect(find.text('Readiness Check'), findsOneWidget);
      expect(find.text('Ambient noise check'), findsOneWidget);
      expect(state.currentSetup?.speechTitle, session.title);
      expect(state.currentSetup?.speechType, 'Prepared');
      expect(state.currentSetup?.languageMode, 'Automatic');
      expect(
        state.sessions.firstWhere((item) => item.id == session.id).languageMode,
        session.languageMode,
      );
      expect(state.currentSetup?.speechContent, session.referenceScript);
      expect(
        state.currentSetup?.referenceDocumentName,
        session.referenceDocumentName,
      );
      expect(state.currentSetup?.selectedDuration, '15 minutes');
      expect(state.currentSetup?.monitorCameraAttention, isFalse);
      expect(state.currentSetup?.enableLiveFeedback, isFalse);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Step 2 of 3'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Step 1 of 3'), findsOneWidget);
      expect(
        tester
            .widget<TextFormField>(find.byKey(const Key('speech_title')))
            .controller!
            .text,
        session.title,
      );
      expect(state.sessions, hasLength(historyCount));
      expect(state.currentReport, isNull);
    },
  );

  testWidgets('missing reference script prevents continuing to monitoring', (
    tester,
  ) async {
    final state = AppState();
    await tester.pumpWidget(
      harness(state, screen: const PracticeSetupScreen()),
    );
    await tester.enterText(
      find.byKey(const Key('speech_title')),
      'Example speech',
    );
    await choose(tester, 'speech_type', 'Persuasive');
    await choose(tester, 'duration', '1 minute');
    await tapVisible(tester, find.byKey(const Key('setup_details_continue')));
    expect(
      find.text('Please type, paste, or upload your reference script.'),
      findsOneWidget,
    );
    expect(find.text('Step 1 of 3'), findsOneWidget);
    expect(find.byKey(const Key('setup_live_feedback')), findsNothing);
    expect(state.currentSetup, isNull);
  });

  testWidgets(
    'small large-text guided setup supports keyboard and monitoring screen',
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final state = AppState();
      final sample = initialSessions().firstWhere(
        (session) => session.speechType == 'Impromptu',
      );
      await tester.pumpWidget(
        harness(
          state,
          screen: PracticeSetupScreen(initialSession: sample),
          largeText: true,
        ),
      );
      tester.view.viewInsets = const FakeViewPadding(bottom: 180);
      await tester.pump();
      expect(
        tester
            .widget<TextField>(
              find.descendant(
                of: find.byKey(const Key('speech_title')),
                matching: find.byType(TextField),
              ),
            )
            .readOnly,
        isTrue,
      );
      expect(tester.takeException(), isNull);
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      await choose(tester, 'duration', '3 minutes');
      await tapVisible(tester, find.byKey(const Key('setup_details_continue')));
      expect(find.text('Step 2 of 3'), findsOneWidget);
      await tester.ensureVisible(find.byKey(const Key('setup_live_feedback')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tapVisible(tester, find.byKey(const Key('setup_back')));
      expect(find.text('Step 1 of 3'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
