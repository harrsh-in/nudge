import 'dart:io';

import 'package:drift/drift.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nudge/core/limits.dart';

import 'test_database.dart';

void main() {
  test('the app and the API have the same limits', () {
    final limits = {
      for (final match in RegExp(
        r'export const (\w+) = ([\d_]+);',
      ).allMatches(File('../api/src/contracts/limits.ts').readAsStringSync()))
        match[1]: num.parse('${match[2]}'.replaceAll('_', '')),
    };
    expect(limits, {
      'titleMaxLength': titleMaxLength,
      'noteMaxLength': noteMaxLength,
      'categoryNameMaxLength': categoryNameMaxLength,
      'unitMaxLength': unitMaxLength,
      'nameMaxLength': nameMaxLength,
      'maxAmount': maxAmount,
    });
  });

  // The API drops a field it does not know, so a new column without one would be lost in silence.
  test('every column the app sends is in the API contract', () {
    final database = memoryDatabase();
    addTearDown(database.close);
    String contract(String name) =>
        File('../api/src/contracts/$name.ts').readAsStringSync();

    for (final (table, file) in <(TableInfo<Table, Object?>, String)>[
      (database.categories, 'category'),
      (database.actions, 'action'),
      (database.entries, 'entry'),
      (database.activities, 'activity'),
    ]) {
      final fields = contract(file) + contract('dates');
      for (final column in table.$columns) {
        final name = column.name.replaceAllMapped(
          RegExp('_(.)'),
          (match) => match[1]!.toUpperCase(),
        );
        if (name == 'syncedAt') continue;
        expect(
          fields,
          contains(RegExp('^ +$name\\b', multiLine: true)),
          reason: '${table.actualTableName}.$name',
        );
      }
    }
    expect(database.syncedTables, hasLength(4));
  });

  test('the app sends no more rows than the API takes', () {
    expect(
      File('../api/src/contracts/sync.ts').readAsStringSync(),
      contains('export const maxRows = $maxPushRows;'),
    );
  });
}
