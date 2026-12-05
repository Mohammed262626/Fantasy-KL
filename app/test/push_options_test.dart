import 'package:fantasy_kl/core/push.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('all four keys build FirebaseOptions', () {
    final o = firebaseOptionsFrom(
      projectId: 'kamsapl',
      appId: '1:998221148705:android:a2a9f78b641772f99b6960',
      apiKey: 'AIzaSyB36pFH1vAZ',
      senderId: '998221148705',
    );
    expect(o, isNotNull);
    expect(o!.projectId, 'kamsapl');
    expect(o.messagingSenderId, '998221148705');
    expect(o.appId, contains('android:'));
  });

  test('a missing key disables push instead of crashing', () {
    for (final missing in ['projectId', 'appId', 'apiKey', 'senderId']) {
      final o = firebaseOptionsFrom(
        projectId: missing == 'projectId' ? '' : 'kamsapl',
        appId: missing == 'appId' ? ' ' : '1:1:android:x',
        apiKey: missing == 'apiKey' ? '' : 'AIzaSy',
        senderId: missing == 'senderId' ? '' : '998221148705',
      );
      expect(o, isNull, reason: 'missing $missing must disable push');
    }
  });

  test('values are trimmed (dotenv keeps stray spaces)', () {
    final o = firebaseOptionsFrom(
      projectId: ' kamsapl ',
      appId: ' 1:1:android:x ',
      apiKey: ' AIzaSy ',
      senderId: ' 998 ',
    );
    expect(o!.projectId, 'kamsapl');
    expect(o.apiKey, 'AIzaSy');
    expect(o.messagingSenderId, '998');
  });
}
