import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:speaksync_prototype/core/app_theme.dart';
import 'package:speaksync_prototype/login.dart';
import 'package:speaksync_prototype/screens/home_screen.dart';
import 'package:speaksync_prototype/state/app_state.dart';

Color? _renderedColor(WidgetTester tester, String label) => tester
    .widget<RichText>(
      find
          .byWidgetPredicate(
            (widget) =>
                widget is RichText && widget.text.toPlainText() == label,
          )
          .first,
    )
    .text
    .style
    ?.color;

void main() {
  testWidgets('light surface body and list text have explicit dark colors', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: const Scaffold(
          body: Column(
            children: [
              Text('Page text'),
              Card(child: Text('Card text')),
              ListTile(
                title: Text('List title'),
                subtitle: Text('List subtitle'),
              ),
            ],
          ),
        ),
      ),
    );
    for (final label in ['Page text', 'Card text', 'List title']) {
      final ink = _renderedColor(tester, label);
      expect(ink, navy);
      final background = label == 'Page text' ? pageBackground : surface;
      expect(
        (background.computeLuminance() + .05) / (ink!.computeLuminance() + .05),
        greaterThanOrEqualTo(7),
      );
    }
    final subtitle = _renderedColor(tester, 'List subtitle');
    expect(subtitle, isNotNull);
    expect(subtitle!.computeLuminance(), lessThan(.25));
  });

  testWidgets('dark backgrounds retain readable light text', (tester) async {
    await tester.pumpWidget(
      AppStateScope(
        notifier: AppState(useDemoData: false),
        child: MaterialApp(
          theme: buildAppTheme(),
          home: HomeScreen(onViewProgress: () {}),
        ),
      ),
    );
    expect(_renderedColor(tester, 'Practice with purpose.'), Colors.white);
    await tester.pumpWidget(
      MaterialApp(theme: buildAppTheme(), home: const LoginScreen()),
    );
    expect(_renderedColor(tester, 'Sign In'), Colors.white);
    expect(tester.takeException(), isNull);
  });
}
