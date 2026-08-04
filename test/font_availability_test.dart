import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:nns_chart/theme/app_theme.dart';

void main() {
  test('every offered face exists in the google_fonts manifest', () {
    final available = GoogleFonts.asMap().keys.toSet();
    for (final f in ChartFont.values) {
      expect(available.contains(f.family), isTrue, reason: '${f.family} missing');
    }
    expect(available.contains('Inter'), isTrue);
  });
}
