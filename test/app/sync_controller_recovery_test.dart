import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../lib/app/app_providers.dart';
import '../../lib/app/local_app_data.dart';
import '../../lib/core/sync/cloud_sync_preferences.dart';
import '../../lib/core/sync/sync_manager.dart';
import '../../lib/core/sync/sync_operation.dart';
import '../../lib/features/auth/domain/entities/user.dart';
import '../helpers/database_test_support.dart';

final class _FailingRemote implements RemoteSyncAdapter {
  int pushAttempts = 0;

  @override
  Future<void> push(SyncOperation operation) async {
    pushAttempts++;
    throw StateError('network unavailable');
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const preferences = CloudSyncPreferences();
  final user = User(
    id: 'firebase-organizer',
    name: 'منظم',
    email: 'organizer@example.test',
    role: 'organizer',
    createdAt: DateTime.utc(2026),
  );

  test('لا يسمح بالاسترداد قبل أول مزامنة يدوية بعد الموافقة', () async {
    SharedPreferences.setMockInitialValues({});
    final data = LocalAppData.testing(await openTestDatabase());
    final container = ProviderContainer(
      overrides: [
        currentUserProvider.overrideWith((ref) async => user),
        localAppDataProvider.overrideWith((ref) async => data),
      ],
    );
    addTearDown(container.dispose);
    await preferences.saveEnabled(user.id, true);

    await container
        .read(syncControllerProvider.notifier)
        .synchronize(initiatedByUser: false);
    expect(container.read(syncControllerProvider).hasError, isTrue);
    expect(await preferences.readAutomaticRecoveryEnabled(user.id), isFalse);

    await container.read(syncControllerProvider.notifier).synchronize();
    expect(container.read(syncControllerProvider).hasValue, isTrue);
    expect(await preferences.readAutomaticRecoveryEnabled(user.id), isTrue);
  });

  test(
    'الفشل الشبكي بعد الطلب اليدوي يظل مؤهلاً للاسترداد وإعادة المحاولة',
    () async {
      SharedPreferences.setMockInitialValues({});
      final remote = _FailingRemote();
      final data = LocalAppData.testing(
        await openTestDatabase(),
        scopeUid: user.id,
        remoteAdapter: remote,
      );
      await data.syncQueue.enqueue(
        ownerUid: user.id,
        entityType: 'event',
        entityId: 'event-1',
        operation: SyncOperationType.create,
        payload: {'id': 'event-1', 'organizer_id': user.id},
      );
      final container = ProviderContainer(
        overrides: [
          currentUserProvider.overrideWith((ref) async => user),
          localAppDataProvider.overrideWith((ref) async => data),
        ],
      );
      addTearDown(container.dispose);
      await preferences.saveEnabled(user.id, true);

      await container.read(syncControllerProvider.notifier).synchronize();
      expect(
        container.read(syncControllerProvider).valueOrNull?.availability,
        SyncAvailability.failed,
      );
      expect(remote.pushAttempts, 1);
      expect(await preferences.readAutomaticRecoveryEnabled(user.id), isTrue);
      expect(
        (await data.syncQueue.pending(ownerUid: user.id)).single.attempts,
        1,
      );

      await container
          .read(syncControllerProvider.notifier)
          .synchronize(initiatedByUser: false);
      expect(remote.pushAttempts, 2);
      expect(
        (await data.syncQueue.pending(ownerUid: user.id)).single.attempts,
        2,
      );
    },
  );
}
