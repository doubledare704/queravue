import 'package:flutter_test/flutter_test.dart';
import 'package:queravue/features/compare/domain/data_compare_models.dart';

void main() {
  test('extended JSON numbers and ids read as plain values', () {
    expect(readableDocumentValue('{"\$numberInt":"1"}'), '1');
    expect(
      readableDocumentValue('{"\$numberLong":"9000000000"}'),
      '9000000000',
    );
    expect(
      readableDocumentValue('{"\$oid":"64b7f0c2a1b2c3d4e5f60718"}'),
      'ObjectId("64b7f0c2a1b2c3d4e5f60718")',
    );
  });

  test('anything else is left alone', () {
    expect(readableDocumentValue('abc'), 'abc');
    expect(
      readableDocumentValue('{"\$date":"2026-01-01"}'),
      '{"\$date":"2026-01-01"}',
    );
    expect(readableDocumentValue('{"\$numberInt":'), '{"\$numberInt":');
  });

  test('a document key is labelled by its readable values', () {
    expect(const DiffRowKey(['{"\$numberInt":"2"}']).displayLabel, '2');
  });
}
