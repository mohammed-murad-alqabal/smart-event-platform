import 'package:flutter_test/flutter_test.dart';

import '../../../lib/core/sync/background_sync_runner.dart';

void main() {
  group('BackgroundSyncRunner', () {
    test('يتخطى الحساب المفقود والضيف قبل فحص الموافقة أو الشبكة', () async {
      for (final uid in [null, '', 'guest-local']) {
        var consentReads = 0;
        var networkReads = 0;
        var syncCalls = 0;
        final runner = BackgroundSyncRunner(
          readCurrentUid: () async => uid,
          hasBackgroundConsent: (_) async {
            consentReads++;
            return true;
          },
          hasNetwork: () async {
            networkReads++;
            return true;
          },
          synchronize: (_) async => syncCalls++,
        );

        expect(await runner.run(), isTrue);
        expect(consentReads, 0);
        expect(networkReads, 0);
        expect(syncCalls, 0);
      }
    });

    test('لا يبدأ دون موافقة الخلفية المنفصلة', () async {
      var networkReads = 0;
      var syncCalls = 0;
      final runner = BackgroundSyncRunner(
        readCurrentUid: () async => 'uid-consented',
        hasBackgroundConsent: (_) async => false,
        hasNetwork: () async {
          networkReads++;
          return true;
        },
        synchronize: (_) async => syncCalls++,
      );

      expect(await runner.run(), isTrue);
      expect(networkReads, 0);
      expect(syncCalls, 0);
    });

    test('يتوقف بلا مزامنة إذا سحبت موافقة الخلفية أثناء الفحص', () async {
      var consentReads = 0;
      var networkReads = 0;
      var syncCalls = 0;
      final runner = BackgroundSyncRunner(
        readCurrentUid: () async => 'uid-revoked',
        hasBackgroundConsent: (_) async => ++consentReads == 1,
        hasNetwork: () async {
          networkReads++;
          return true;
        },
        synchronize: (_) async => syncCalls++,
      );

      expect(await runner.run(), isTrue);
      expect(consentReads, 2);
      expect(networkReads, 1);
      expect(syncCalls, 0);
    });

    test('يعيد طلب المحاولة عند غياب الاتصال ولا يفتح المزامنة', () async {
      var syncCalls = 0;
      final runner = BackgroundSyncRunner(
        readCurrentUid: () async => 'uid-online-later',
        hasBackgroundConsent: (_) async => true,
        hasNetwork: () async => false,
        synchronize: (_) async => syncCalls++,
      );

      expect(await runner.run(), isFalse);
      expect(syncCalls, 0);
    });

    test(
      'يتحقق من ثبات UID والموافقة قبل المزامنة ويستخدم UID الحالي فقط',
      () async {
        var uidReads = 0;
        var consentReads = 0;
        var networkReads = 0;
        final synchronizedUids = <String>[];
        final runner = BackgroundSyncRunner(
          readCurrentUid: () async {
            uidReads++;
            return 'participant-current';
          },
          hasBackgroundConsent: (uid) async {
            consentReads++;
            expect(uid, 'participant-current');
            return true;
          },
          hasNetwork: () async {
            networkReads++;
            return true;
          },
          synchronize: (uid) async => synchronizedUids.add(uid),
        );

        expect(await runner.run(), isTrue);
        expect(uidReads, 2);
        expect(consentReads, 2);
        expect(networkReads, 1);
        expect(synchronizedUids, ['participant-current']);
      },
    );

    test('يتوقف كنجاح بلا مزامنة إذا تبدل الحساب أثناء الفحص', () async {
      var uidReads = 0;
      var syncCalls = 0;
      final runner = BackgroundSyncRunner(
        readCurrentUid: () async =>
            ++uidReads == 1 ? 'uid-first' : 'uid-switched',
        hasBackgroundConsent: (_) async => true,
        hasNetwork: () async => true,
        synchronize: (_) async => syncCalls++,
      );

      expect(await runner.run(), isTrue);
      expect(uidReads, 2);
      expect(syncCalls, 0);
    });

    test(
      'يعيد false عند فشل المزامنة لكي يستطيع WorkManager إعادة المحاولة',
      () async {
        final runner = BackgroundSyncRunner(
          readCurrentUid: () async => 'uid-retry',
          hasBackgroundConsent: (_) async => true,
          hasNetwork: () async => true,
          synchronize: (_) async =>
              throw StateError('temporary network failure'),
        );

        expect(await runner.run(), isFalse);
      },
    );
  });
}
