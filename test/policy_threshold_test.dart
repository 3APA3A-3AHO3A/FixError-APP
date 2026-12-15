import 'package:fixerror/src/policy.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('порог трафика: проценты и единицы', () {
    const gb = 1024 * 1024 * 1024;
    expect(trafficThreshold('10%', 100 * gb), 10 * gb);
    expect(trafficThreshold('5', 100 * gb), 5 * gb);
    expect(trafficThreshold('5GB', 100 * gb), 5 * gb);
    expect(trafficThreshold('500 МБ', 100 * gb), 500 * 1024 * 1024);
    expect(trafficThreshold('мусор', 100 * gb), isNull);
  });
}
