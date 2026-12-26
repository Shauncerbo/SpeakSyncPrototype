/// Device-local preference only. Firebase continues to manage credentials.
/// Native Firebase Auth persists sessions, so opt-out is enforced at startup
/// before any authenticated screen can load.
class SessionRetention {
  const SessionRetention({required this.read, required this.write});

  final bool Function() read;
  final Future<void> Function(bool) write;

  bool get keepSignedIn {
    try {
      return read();
    } catch (_) {
      // An unreadable preference must not expose an existing account.
      return false;
    }
  }

  Future<void> enforceStartup({
    required bool hasUser,
    required Future<void> Function() signOut,
  }) async {
    if (hasUser && !keepSignedIn) await signOut();
  }
}
