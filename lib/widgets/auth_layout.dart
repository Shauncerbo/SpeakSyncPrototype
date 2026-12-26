import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import 'brand_waves.dart';
import 'common_widgets.dart';

/// Shared, keyboard-safe authentication layout. Authentication stays in the
/// screens; this widget only provides the visual structure.
class AuthLayout extends StatelessWidget {
  const AuthLayout({super.key, this.appBar, required this.child});

  final PreferredSizeWidget? appBar;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnnotatedRegion(
    value: lightSystemBars,
    child: Scaffold(
      backgroundColor: pageBackground,
      appBar: appBar,
      body: Stack(
        children: [
          const Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: 96,
            child: BrandWaves(subtle: true),
          ),
          SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) => SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: constraints.maxHeight),
                  child: Center(
                    child: PageFrame(
                      maxWidth: 480,
                      padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
                      child: child,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class AuthHeader extends StatelessWidget {
  const AuthHeader({super.key, required this.title, required this.subtitle});

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const SpeakSyncLogo(size: 42),
      const SizedBox(height: 18),
      Text(
        title,
        style: Theme.of(context).textTheme.headlineMedium?.copyWith(
          color: navy,
          fontWeight: FontWeight.w800,
        ),
      ),
      const SizedBox(height: 5),
      Text(subtitle, style: const TextStyle(color: mutedText, height: 1.4)),
    ],
  );
}

class AuthFormSurface extends StatelessWidget {
  const AuthFormSurface({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    child: Padding(padding: const EdgeInsets.all(18), child: child),
  );
}

class AuthSubmitButton extends StatelessWidget {
  const AuthSubmitButton({
    super.key,
    required this.label,
    required this.busy,
    required this.onPressed,
  });

  final String label;
  final bool busy;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => FilledButton(
    onPressed: busy ? null : onPressed,
    style: FilledButton.styleFrom(
      minimumSize: const Size(double.infinity, 52),
      backgroundColor: primaryBlue,
      foregroundColor: surface,
    ),
    child: busy
        ? Semantics(
            label: 'Please wait',
            liveRegion: true,
            child: MediaQuery.disableAnimationsOf(context)
                ? const Text('Please wait…')
                : const SizedBox.square(
                    dimension: 22,
                    child: CircularProgressIndicator(strokeWidth: 2.5),
                  ),
          )
        : Text(label),
  );
}

Widget passwordVisibilityControl({
  required bool hidden,
  required VoidCallback onPressed,
}) => IconButton(
  tooltip: hidden ? 'Show password' : 'Hide password',
  onPressed: onPressed,
  icon: Icon(
    hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined,
  ),
);
