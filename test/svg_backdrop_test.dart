import 'package:fixerror/src/ui/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const mono =
      '<svg xmlns="http://www.w3.org/2000/svg" width="48" height="48" viewBox="0 0 48 48">'
      '<rect width="48" height="48" rx="12" fill="#22b8cf" fill-opacity="0.15"/>'
      '<g transform="translate(9 9) scale(1.25)" fill="none" stroke="#22b8cf"><path d="M3 12h18"/></g></svg>';
  const flag =
      '<svg xmlns="http://www.w3.org/2000/svg" width="48" height="48" viewBox="0 0 48 48">'
      '<rect width="48" height="48" rx="12" fill="#22b8cf" fill-opacity="0.15"/>'
      '<g transform="translate(9 9) scale(1.25)"><rect x="2" y="9.67" width="20" height="4.66" fill="#0039A6"/>'
      '<path d="M2 14h20" fill="#D52B1E"/></g></svg>';

  test('подложка значка убирается, поля обрезаются', () {
    final s = svgStripBackdrop(mono);
    expect(s, isNot(contains('rx="12"')));
    expect(s, contains('viewBox="9 9 30 30"'));
    expect(svgIsMono(s), isTrue);
  });

  test('флаг без подложки остаётся цветным', () {
    final s = svgStripBackdrop(flag);
    expect(s, isNot(contains('fill-opacity="0.15"')));
    expect(s, contains('fill="#0039A6"'));
    expect(svgIsMono(s), isFalse);
  });

  test('значок без подложки не меняется', () {
    const plain = '<svg viewBox="0 0 24 24"><path d="M3 12h18" stroke="#000"/></svg>';
    expect(svgStripBackdrop(plain), plain);
    const small = '<svg viewBox="0 0 24 24"><rect x="2" y="2" width="20" height="4" fill="#f00"/></svg>';
    expect(svgStripBackdrop(small), small);
  });
}
