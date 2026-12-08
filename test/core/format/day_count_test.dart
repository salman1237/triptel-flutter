import 'package:flutter_test/flutter_test.dart';
import 'package:triptel/core/format/day_count.dart';

void main() {
  test('"1 day", never "1 days" (a 1-day Day Pass is real since FR-F06b)', () {
    expect(dayCountLabel(1), '1 day');
    expect(dayCountLabel(7), '7 days');
    expect(dayCountLabel(365), '365 days');
  });
}
