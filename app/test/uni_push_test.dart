import 'package:flutter_test/flutter_test.dart';

import 'package:fantasy_kl/uni/push_sync.dart';

/// The server sends routes written for the old KaMSA app (e.g. "/standings",
/// "/pitch"). They must resolve to a real location in the university app.
void main() {
  test('uniRouteFor maps server routes to university-app locations', () {
    expect(uniRouteFor('/standings'), '/leagues');
    expect(uniRouteFor('/leagues'), '/leagues');
    expect(uniRouteFor('/pitch'), '/');
    expect(uniRouteFor('/team'), '/');
    expect(uniRouteFor('/fixtures'), '/fixtures');
    expect(uniRouteFor('/notifications'), '/feed');
    expect(uniRouteFor('/feed'), '/feed');
    expect(uniRouteFor('/admin'), '/admin');
    expect(uniRouteFor('/more'), '/more');
    expect(uniRouteFor('/nonsense'), '/');
    expect(uniRouteFor(''), '/');
    expect(uniRouteFor('  /fixtures '), '/fixtures');
  });
}
