import 'dart:typed_data';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:excel/excel.dart';
import 'core/validation.dart';

enum DataExportType {
  youth('Jóvenes', 'jovenes'),
  activities('Actividades', 'actividades'),
  reports('Reportes', 'reportes'),
  records('Registros', 'registros'),
  leaders('Líderes', 'lideres');

  final String title, filename;
  const DataExportType(this.title, this.filename);
}

/// The caller supplies the same authorized, filtered query as the screen,
/// without its UI page limit. Fetch all batches, never a partial export.
Future<List<Map<String, dynamic>>> loadExportData(
  Query<Map<String, dynamic>> query, {
  bool Function(Map<String, dynamic>)? include,
}) async {
  final result = <Map<String, dynamic>>[];
  QueryDocumentSnapshot<Map<String, dynamic>>? cursor;
  while (true) {
    final page =
        await (cursor == null ? query : query.startAfterDocument(cursor))
            .limit(500)
            .get(const GetOptions(source: Source.server));
    for (final doc in page.docs) {
      final data = doc.data();
      if (data['archived'] != true && (include == null || include(data))) {
        result.add({...data, 'id': doc.id});
      }
    }
    if (page.docs.length < 500) break;
    cursor = page.docs.last;
  }
  return result;
}

Uint8List createDataWorkbook({
  required DataExportType type,
  required List<Map<String, dynamic>> records,
  required String scope,
  required DateTime generatedAt,
}) {
  final workbook = Excel.createExcel();
  final summary = workbook['Resumen'];
  final sheet = workbook[type.title];
  workbook.delete('Sheet1');
  workbook.setDefaultSheet(type.title);
  summary.appendRow([TextCellValue('Exportación de ${type.title}')]);
  summary.appendRow([TextCellValue('Alcance'), TextCellValue(scope)]);
  summary.appendRow([TextCellValue('Registros'), IntCellValue(records.length)]);
  summary.appendRow([
    TextCellValue('Generado'),
    TextCellValue(generatedAt.toIso8601String()),
  ]);
  summary.appendRow([
    TextCellValue('Incluye'),
    TextCellValue(
      'Todas las páginas de los filtros seleccionados. Sin archivados.',
    ),
  ]);
  summary.setColumnWidth(0, 24);
  summary.setColumnWidth(1, 90);
  String text(Map<String, dynamic> row, String key) =>
      row[key]?.toString() ?? '';
  Object? date(Map<String, dynamic> row, String key) => parseDate(row[key]);
  String yes(Map<String, dynamic> row, String key) => row[key] == true
      ? 'Sí'
      : row[key] == false
      ? 'No'
      : '';
  final Map<String, Object? Function(Map<String, dynamic>)> columns;
  switch (type) {
    case DataExportType.youth:
      columns = {
        'Nombre': (r) => text(r, 'nombre'),
        'Edad': (r) => parseDate(r['fechaNacimiento']) == null
            ? r['edad']
            : ageOn(parseDate(r['fechaNacimiento'])!, generatedAt),
        'Fecha de nacimiento': (r) => date(r, 'fechaNacimiento'),
        'Teléfono': (r) => text(r, 'telefono'),
        'Líder': (r) => text(r, 'leaderName'),
        'Clase Nuevo': (r) => yes(r, 'claseNuevo'),
        'Clase Doctrina': (r) => yes(r, 'claseDoctrina'),
        'Clase Maestro': (r) => yes(r, 'claseMaestro'),
        'Clase Liderazgo': (r) => yes(r, 'claseLiderazgo'),
        'Bautismo': (r) => yes(r, 'bautismo'),
        'ID líder': (r) => text(r, 'leaderId'),
      };
    case DataExportType.activities:
      columns = {
        'Actividad': (r) => text(r, 'nombre'),
        'Fecha': (r) => date(r, 'fecha'),
        'Estado': (r) => text(r, 'estado'),
        'Descripción': (r) => text(r, 'descripcion'),
      };
    case DataExportType.reports:
      columns = {
        'Fecha': (r) => date(r, 'fecha'),
        'Semana': (r) => text(r, 'semana'),
        'Asistencia': (r) => r['asistencia'],
        'Observaciones': (r) => text(r, 'observaciones'),
        'Líder': (r) => text(r, 'leaderName'),
        'ID líder': (r) => text(r, 'leaderId'),
      };
    case DataExportType.records:
      columns = {
        'Título': (r) => text(r, 'titulo'),
        'Descripción': (r) => text(r, 'descripcion'),
        'Líder': (r) => text(r, 'leaderName'),
        'ID líder': (r) => text(r, 'leaderId'),
        'Fecha de registro': (r) => date(r, 'createdAt'),
      };
    case DataExportType.leaders:
      columns = {
        'Nombre': (r) => text(r, 'name'),
        'Correo': (r) => text(r, 'email'),
        'Zona': (r) => text(r, 'zone'),
        'Rol': (r) => text(r, 'role'),
        'Estado': (r) => text(r, 'status'),
      };
  }
  columns['ID'] = (r) => text(r, 'id');
  sheet.appendRow(columns.keys.map(TextCellValue.new).toList());
  for (final record in records) {
    sheet.appendRow(
      columns.values.map((value) {
        final v = value(record);
        if (v == null) return null;
        if (v is DateTime) {
          return DateCellValue(year: v.year, month: v.month, day: v.day);
        }
        if (v is int) return IntCellValue(v);
        if (v is num) return DoubleCellValue(v.toDouble());
        // Explicit text preserves telephone zeros and treats formula-like input as text.
        return TextCellValue(v.toString());
      }).toList(),
    );
  }
  for (var col = 0; col < columns.length; col++) {
    final label = columns.keys.elementAt(col);
    sheet.setColumnWidth(
      col,
      ['Descripción', 'Observaciones'].contains(label)
          ? 60
          : label == 'Edad'
          ? 10
          : 26,
    );
    sheet
        .cell(CellIndex.indexByColumnRow(columnIndex: col, rowIndex: 0))
        .cellStyle = CellStyle(
      backgroundColorHex: 'FF4F46E5'.excelColor,
      fontColorHex: ExcelColor.white,
      bold: true,
      textWrapping: TextWrapping.WrapText,
    );
    for (var row = 1; row <= records.length; row++) {
      final cell = sheet.cell(
        CellIndex.indexByColumnRow(columnIndex: col, rowIndex: row),
      );
      final style = CellStyle(
        backgroundColorHex: (row.isEven ? 'FFF5F4FA' : 'FFFFFFFF').excelColor,
        verticalAlign: VerticalAlign.Top,
        textWrapping: TextWrapping.WrapText,
      );
      if (cell.value is DateCellValue) {
        style.numberFormat = CustomDateTimeNumFormat(formatCode: 'yyyy-mm-dd');
      }
      cell.cellStyle = style;
    }
  }
  sheet.setRowHeight(0, 30);
  final bytes = workbook.encode();
  if (bytes == null) throw StateError('No se pudo generar el archivo Excel.');
  return Uint8List.fromList(bytes);
}
