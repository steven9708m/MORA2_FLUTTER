import 'dart:async';
import 'dart:typed_data';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:excel/excel.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grupo_juvenil_morados/data_export.dart';
import 'package:grupo_juvenil_morados/ui/data_export_dialog.dart';

void main() {
  test('export reads every batch with ownership and archive filters', () async {
    final db = FakeFirebaseFirestore();
    for (var i = 0; i < 505; i++) {
      await db.collection('jovenes').doc('y$i').set({
        'leaderId': 'one',
        'archived': false,
        'nombre': 'Joven $i',
      });
    }
    await db.doc('jovenes/archived').set({'leaderId': 'one', 'archived': true});
    await db.doc('jovenes/other').set({'leaderId': 'two', 'archived': false});
    final query = db
        .collection('jovenes')
        .where('leaderId', isEqualTo: 'one')
        .where('archived', isEqualTo: false);
    final rows = await loadExportData(query);
    expect(rows.length, 505);
    expect(rows.map((r) => r['id']).toSet().length, 505);
    expect(rows.every((r) => r['leaderId'] == 'one'), isTrue);
    final filtered = await loadExportData(
      query,
      include: (r) => r['nombre'] == 'Joven 500',
    );
    expect(filtered.single['id'], 'y500');
  });

  test('youth Excel preserves text, typed dates and numeric age', () {
    final workbook = Excel.decodeBytes(
      createDataWorkbook(
        type: DataExportType.youth,
        generatedAt: DateTime(2026, 9, 25),
        scope: 'Mis jóvenes · Nombre: Ana',
        records: [
          {
            'id': 'one',
            'nombre': '=1+1',
            'telefono': '0012345',
            'leaderName': 'María',
            'fechaNacimiento': Timestamp.fromDate(DateTime.utc(2008, 9, 26)),
            'edad': 99,
            'bautismo': false,
          },
        ],
      ),
    );
    expect(workbook.tables.keys, unorderedEquals(['Resumen', 'Jóvenes']));
    final sheet = workbook['Jóvenes'];
    expect(
      sheet.cell(CellIndex.indexByString('A2')).value,
      TextCellValue('=1+1'),
    );
    expect(sheet.cell(CellIndex.indexByString('B2')).value, IntCellValue(17));
    expect(
      sheet.cell(CellIndex.indexByString('C2')).value,
      isA<DateCellValue>(),
    );
    expect(
      sheet.cell(CellIndex.indexByString('D2')).value,
      TextCellValue('0012345'),
    );
    expect(
      sheet.cell(CellIndex.indexByString('E2')).value,
      TextCellValue('María'),
    );
    expect(
      workbook['Resumen'].cell(CellIndex.indexByString('B3')).value,
      IntCellValue(1),
    );
  });

  for (final type in DataExportType.values) {
    test('${type.title} workbook contains only its declared export fields', () {
      final workbook = Excel.decodeBytes(
        createDataWorkbook(
          type: type,
          generatedAt: DateTime(2026),
          scope: 'Prueba',
          records: [
            {
              'id': 'one',
              'asistencia': 12,
              'nombre': 'Encuentro',
              'titulo': 'Registro',
              'fecha': Timestamp.fromDate(DateTime.utc(2026, 1, 1)),
              'authSyncPending': true,
            },
          ],
        ),
      );
      expect(workbook[type.title].maxRows, 2);
      expect(
        workbook[type.title].rows.first.map((v) => v?.value?.toString()),
        isNot(contains('authSyncPending')),
      );
      if (type == DataExportType.reports) {
        expect(
          workbook[type.title].cell(CellIndex.indexByString('C2')).value,
          IntCellValue(12),
        );
      }
    });
  }

  testWidgets(
    'export blocks duplicates and retries without downloading partial data',
    (tester) async {
      var calls = 0;
      final pending = Completer<List<Map<String, dynamic>>>();
      final downloads = <Uint8List>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => showDialog<String>(
                  context: context,
                  builder: (_) => DataExportDialog(
                    type: DataExportType.records,
                    scope: 'Mis registros',
                    load: () {
                      calls++;
                      return calls == 1
                          ? pending.future
                          : Future.value([
                              {'titulo': 'Registro'},
                            ]);
                    },
                    download: (bytes, name) {
                      expect(name, endsWith('.xlsx'));
                      downloads.add(bytes);
                    },
                    errorMessage: (_) => 'Error de conexión. Reintenta.',
                  ),
                ),
                child: const Text('Abrir'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Abrir'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Descargar Excel'));
      await tester.pump();
      expect(
        tester
            .widget<FilledButton>(
              find.byWidgetPredicate((widget) => widget is FilledButton),
            )
            .onPressed,
        isNull,
      );
      expect(calls, 1);
      pending.completeError(StateError('offline'));
      await tester.pumpAndSettle();
      expect(downloads, isEmpty);
      expect(find.text('Error de conexión. Reintenta.'), findsOneWidget);
      await tester.tap(find.text('Descargar Excel'));
      await tester.pumpAndSettle();
      expect(downloads, hasLength(1));
      expect(
        Excel.decodeBytes(downloads.single).tables.keys,
        contains('Registros'),
      );
      expect(find.byType(DataExportDialog), findsNothing);
    },
  );
}
