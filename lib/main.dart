import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import 'app.dart';
import 'auth_service.dart';
import 'firebase_options.dart';
import 'services/session_retention.dart';
import 'state/app_state.dart';
import 'storage/hive_repository.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final repository = HiveRepository();

  AuthService authService;
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    authService = FirebaseAuthService(
      sessionRetention: SessionRetention(
        read: () => repository.keepSignedIn,
        write: repository.setKeepSignedIn,
      ),
    );
  } catch (_) {
    authService = const UnavailableAuthService();
  }

  AppState appState;
  try {
    await repository.initializeStorage();
    appState = AppState(repository: repository, useDemoData: false);
  } catch (error) {
    appState = AppState(
      initialStorageError: error.toString(),
      useDemoData: false,
    );
  }
  await appState.initialize();
  try {
    await authService.restoreSession();
  } catch (_) {
    // Do not open authenticated screens if startup sign-out could not be
    // completed. Existing local rehearsal records remain untouched.
    authService = const UnavailableAuthService(
      'Unable to restore your sign-in session safely. Restart SpeakSync and try again.',
    );
  }

  runApp(SpeakSyncApp(appState: appState, authService: authService));
}
