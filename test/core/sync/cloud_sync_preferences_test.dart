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
  });

  test('يحفظ الموافقة لكل حساب على حدة ويمكن إيقافها', () async {
    await preferences.saveEnabled('firebase-user-a', true);

    expect(await preferences.readEnabled('firebase-user-a'), isTrue);
    expect(
      await preferences.readAutomaticRecoveryEnabled('firebase-user-a'),
      isFalse,
    );
    expect(await preferences.readEnabled('firebase-user-b'), isFalse);

    await preferences.markManualSyncStarted('firebase-user-a');
    expect(
      await preferences.readAutomaticRecoveryEnabled('firebase-user-a'),
      isTrue,
    );

    await preferences.saveEnabled('firebase-user-a', false);
    expect(await preferences.readEnabled('firebase-user-a'), isFalse);
    expect(
      await preferences.readAutomaticRecoveryEnabled('firebase-user-a'),
      isFalse,
    );

    await preferences.saveEnabled('firebase-user-a', true);
    expect(
      await preferences.readAutomaticRecoveryEnabled('firebase-user-a'),
      isFalse,
    );
  });

  test('يرفض حفظ موافقة سحابية لحساب زائر', () async {
    await expectLater(
      preferences.saveEnabled('guest-local', true),
      throwsArgumentError,
    );
    expect(await preferences.readEnabled(' guest-local '), isFalse);
  });
}
