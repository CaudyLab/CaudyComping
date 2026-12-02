import 'package:flutter_test/flutter_test.dart';

import 'package:caudy_comping/utils/geo.dart';

void main() {
  test('formatDistance affiche les mètres puis les kilomètres', () {
    expect(Geo.formatDistance(500), '500 m');
    expect(Geo.formatDistance(2500), '2.50 km');
  });

  test('distance Haversine entre deux latitudes', () {
    final distance = Geo.distanceMeters(0, 0, 1, 0);
    expect(distance, closeTo(111195, 1000));
  });

  test('formatDuration', () {
    expect(Geo.formatDuration(const Duration(seconds: 45)), '45 s');
    expect(Geo.formatDuration(const Duration(minutes: 3)), '3 min 00 s');
  });
}
