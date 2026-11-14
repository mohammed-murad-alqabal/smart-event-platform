import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../lib/core/sync/cloud_sync_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const preferences = CloudSyncPreferences();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('لا يرفع أي شيء قبل الموافقة الصريحة', () async {
    expect(await preferences.readEnabled('firebase-user-a'), isFalse);
    expect(await preferences.readEnabled('guest-local'), isFalse);
    expect(
      await preferences.readBackgroundSyncConsent('firebase-user-a'),
      isFalse,
    );
  });

  test('يحفظ موافقة السحابة لكل حساب على حدة ويمكن إيقافها', () async {
    await preferences.saveEnabled('firebase-user-a', true);

    expect(await preferences.readEnabled('firebase-user-a'), isTrue);
    expect(
      await preferences.readAutomaticRecoveryEnabled('firebase-user-a'),
      isFalse,
    );
    expect(
      await preferences.readBackgroundRecoveryEnabled('firebase-user-a'),
      isFalse,
    );
    expect(await preferences.readEnabled('firebase-user-b'), isFalse);

    await preferences.markManualSyncStarted('firebase-user-a');
    expect(
      await preferences.readAutomaticRecoveryEnabled('firebase-user-a'),
      isTrue,
    );
    expect(
      await preferences.readBackgroundRecoveryEnabled('firebase-user-a'),
      isFalse,
      reason: 'موافقة السحابة القديمة لا تفعّل مهام الخلفية تلقائياً.',
    );

    await preferences.saveEnabled('firebase-user-a', false);
    expect(await preferences.readEnabled('firebase-user-a'), isFalse);
    expect(
      await preferences.readAutomaticRecoveryEnabled('firebase-user-a'),
      isFalse,
    );
    expect(
      await preferences.readBackgroundSyncConsent('firebase-user-a'),
      isFalse,
    );

    await preferences.saveEnabled('firebase-user-a', true);
    expect(
      await preferences.readAutomaticRecoveryEnabled('firebase-user-a'),
      isFalse,
    );
    expect(
      await preferences.readBackgroundRecoveryEnabled('firebase-user-a'),
      isFalse,
    );
  });

  test('يتطلب موافقة سحابية قبل حفظ background opt-in ويعزل موافقة الخلفية لكل UID', () async {
    await expectLater(
      preferences.saveBackgroundSyncConsent('firebase-user-a', true),
      throwsStateError,
    );

    await preferences.saveEnabled('firebase-user-a', true);
    await preferences.saveBackgroundSyncConsent('firebase-user-a', true);
    expect(
      await preferences.readBackgroundRecoveryEnabled('firebase-user-a'),
      isFalse,
      reason: 'تسجيل موافقة الخلفية وحده لا يتجاوز حاجز المحاولة اليدوية.',
    );
    await preferences.markManualSyncStarted('firebase-user-a');

    expect(
      await preferences.readBackgroundSyncConsent('firebase-user-a'),
      isTrue,
    );
    expect(
      await preferences.readBackgroundRecoveryEnabled('firebase-user-a'),
      isTrue,
    );
    expect(
      await preferences.readBackgroundRecoveryEnabled('firebase-user-b'),
      isFalse,
    );

    await preferences.saveEnabled('firebase-user-a', false);
    expect(
      await preferences.readBackgroundSyncConsent('firebase-user-a'),
      isFalse,
    );
    expect(
      await preferences.readBackgroundRecoveryEnabled('firebase-user-a'),
      isFalse,
    );
  });

  test('رفض background consent يعطل فقط مهام الخلفية', () async {
    await preferences.saveEnabled('firebase-user-a', true);
    await preferences.markManualSyncStarted('firebase-user-a');
    await preferences.saveBackgroundSyncConsent('firebase-user-a', true);
    await preferences.saveBackgroundSyncConsent('firebase-user-a', false);

    expect(
      await preferences.readAutomaticRecoveryEnabled('firebase-user-a'),
      isTrue,
    );
    expect(
      await preferences.readBackgroundRecoveryEnabled('firebase-user-a'),
      isFalse,
    );
  });

  test('يرفض حفظ موافقات لحساب زائر', () async {
    await expectLater(
      preferences.saveEnabled('guest-local', true),
      throwsArgumentError,
    );
    await expectLater(
      preferences.saveBackgroundSyncConsent('guest-local', true),
      throwsArgumentError,
    );
    expect(await preferences.readEnabled(' guest-local '), isFalse);
  });
}
