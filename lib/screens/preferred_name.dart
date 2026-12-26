import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../state/app_state.dart';
import '../widgets/auth_layout.dart';

class PreferredNameScreen extends StatefulWidget {
  const PreferredNameScreen({
    super.key,
    required this.owner,
    this.editing = false,
  });

  final String owner;
  final bool editing;

  @override
  State<PreferredNameScreen> createState() => _PreferredNameScreenState();
}

class _PreferredNameScreenState extends State<PreferredNameScreen> {
  late final TextEditingController _controller;
  bool _saving = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    final state = AppStateScope.of(context, listen: false);
    _controller = TextEditingController(
      text: widget.editing && state.activeUserId == widget.owner
          ? state.preferredName
          : null,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save({bool clear = false}) async {
    if (_saving) return;
    FocusScope.of(context).unfocus();
    final state = AppStateScope.of(context, listen: false);
    setState(() {
      _saving = true;
      _failed = false;
    });
    try {
      await state.savePreferredName(
        widget.owner,
        clear ? '' : _controller.text,
      );
      // The authenticated gate replaces the welcome screen before the tutorial.
      if (mounted && widget.editing) Navigator.of(context).pop();
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _failed = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppStateScope.of(context);
    if (state.activeUserId != widget.owner) {
      if (widget.editing) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && ModalRoute.of(context)?.isCurrent == true) {
            Navigator.of(context).pop();
          }
        });
      }
      return const SizedBox.shrink();
    }
    final field = TextField(
      controller: _controller,
      maxLength: AppState.preferredNameLimit,
      enabled: !_saving,
      textCapitalization: TextCapitalization.words,
      textInputAction: TextInputAction.done,
      onSubmitted: (_) => _save(),
      decoration: InputDecoration(
        labelText: widget.editing ? 'Name' : 'Preferred name',
        helperText: 'Optional',
        prefixIcon: const Icon(Icons.person_outline_rounded),
        errorText: _failed ? 'Could not save. Please try again.' : null,
        errorMaxLines: 3,
      ),
    );
    if (widget.editing) {
      return AlertDialog(
        scrollable: true,
        title: const Text('Preferred Name'),
        content: field,
        actions: [
          if (state.preferredName != null)
            TextButton(
              onPressed: _saving ? null : () => _save(clear: true),
              child: const Text('Remove'),
            ),
          TextButton(
            onPressed: _saving ? null : () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: Text(_saving ? 'Saving…' : 'Save'),
          ),
        ],
      );
    }
    return AuthLayout(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const AuthHeader(
            title: 'Welcome to SpeakSync!',
            subtitle: 'What should we call you?',
          ),
          const SizedBox(height: 22),
          AuthFormSurface(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                field,
                const Text(
                  'You can change this anytime in Settings.',
                  style: TextStyle(color: mutedText),
                ),
                const SizedBox(height: 20),
                AuthSubmitButton(
                  label: 'Continue',
                  busy: _saving,
                  onPressed: _save,
                ),
                TextButton(
                  onPressed: _saving ? null : () => _save(clear: true),
                  child: const Text('Skip'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
