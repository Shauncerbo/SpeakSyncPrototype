import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:speaksync_prototype/services/session_retention.dart';
import 'package:speaksync_prototype/storage/hive_repository.dart';
import 'package:speaksync_prototype/storage/hive_box_names.dart';
import 'package:speaksync_prototype/models/user_model.dart';

void main() {
  test(
    'privacy acceptance receipt is local, versioned and account scoped',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'privacy-acceptance-',
      );
      try {
        final repository = HiveRepository();
        await repository.initializeStorage(storagePath: directory.path);
        await repository.saveUserProfile(
          User(
            userId: 'uid-a',
            firstName: 'Test',
            lastName: 'Student',
            email: 'test@example.test',
            createdAt: DateTime(2026),
          ),
        );
        await repository.recordPrivacyAcceptance(
          'uid-a',
          'test-policy-version',
        );
        await Hive.close();
        await HiveRepository().initializeStorage(storagePath: directory.path);
        final metadata = Hive.box<dynamic>(HiveBoxNames.applicationMetadata);
        final receipt =
            metadata.get(StorageMetadataKeys.privacyAcceptance('uid-a')) as Map;
        expect(receipt['version'], 'test-policy-version');
        expect(DateTime.tryParse(receipt['acceptedAt'] as String), isNotNull);
        expect(receipt.keys, unorderedEquals(['version', 'acceptedAt']));
        expect(
          metadata.get(StorageMetadataKeys.privacyAcceptance('uid-b')),
          isNull,
        );
      } finally {
        await Hive.close();
        await directory.delete(recursive: true);
      }
    },
  );
  test(
    'retention choice persists across Hive reopen without storing passwords',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'session-retention-',
      );
      try {
        var repository = HiveRepository();
        await repository.initializeStorage(storagePath: directory.path);
        expect(repository.keepSignedIn, isTrue);
        await repository.setKeepSignedIn(false);
        await Hive.close();
        repository = HiveRepository();
        await repository.initializeStorage(storagePath: directory.path);
        final policy = SessionRetention(
          read: () => repository.keepSignedIn,
          write: repository.setKeepSignedIn,
        );
        var signOuts = 0;
        Future<void> signOut() async {
          signOuts++;
        }

        await policy.enforceStartup(hasUser: true, signOut: signOut);
        expect(signOuts, 1);
        await policy.write(true);
        await policy.enforceStartup(hasUser: true, signOut: signOut);
        expect(signOuts, 1);
        await policy.enforceStartup(hasUser: false, signOut: signOut);
        expect(signOuts, 1);
      } finally {
        await Hive.close();
        await directory.delete(recursive: true);
      }
    },
  );

  test(
    'unreadable preference fails closed before restoring an account',
    () async {
      final policy = SessionRetention(
        read: () => throw StateError('storage unavailable'),
        write: (_) async {},
      );
      var signedOut = false;
      await policy.enforceStartup(
        hasUser: true,
        signOut: () async {
          signedOut = true;
        },
      );
      expect(signedOut, isTrue);
    },
  );
}
