import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../data_export.dart';

class DataExportDialog extends StatefulWidget {
  final DataExportType type;
  final String scope;
  final Future<List<Map<String, dynamic>>> Function() load;
  final void Function(Uint8List, String) download;
  final String Function(Object) errorMessage;
  final bool downloadAvailable;
  const DataExportDialog({
    super.key,
    required this.type,
    required this.scope,
    required this.load,
    required this.download,
    required this.errorMessage,
    this.downloadAvailable = true,
  });

  @override
  State<DataExportDialog> createState() => _DataExportDialogState();
}

class _DataExportDialogState extends State<DataExportDialog> {
  bool busy = false;
  String? error, notice;
  Future<void> export() async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
      notice = null;
    });
    try {
      final records = await widget.load();
      if (!mounted) return;
      if (records.isEmpty) {
        setState(() => notice = 'No hay datos para los filtros seleccionados.');
        return;
      }
      final now = DateTime.now();
      final bytes = createDataWorkbook(
        type: widget.type,
        records: records,
        scope: widget.scope,
        generatedAt: now,
      );
      final filename =
          '${widget.type.filename}_${now.toIso8601String().replaceAll(RegExp(r'[:.]'), '-')}.xlsx';
      widget.download(bytes, filename);
      if (mounted) {
        setState(() => busy = false);
        Navigator.pop(context, 'Excel generado: ${records.length} registros.');
      }
    } catch (failure) {
      if (mounted) setState(() => error = widget.errorMessage(failure));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    child: AlertDialog(
      title: Text('Exportar ${widget.type.title.toLowerCase()}'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(widget.scope),
              const SizedBox(height: 12),
              const Text(
                'Se incluirán todas las páginas de estos filtros, sin registros archivados. El archivo tendrá una hoja de datos y un resumen.',
              ),
              if (!widget.downloadAvailable) ...[
                const SizedBox(height: 12),
                const Text(
                  'Abre la versión web para descargar el archivo Excel.',
                ),
              ],
              if (busy) ...[
                const SizedBox(height: 16),
                const LinearProgressIndicator(),
                const SizedBox(height: 8),
                const Text('Consultando datos y preparando Excel…'),
              ],
              if (error != null) ...[
                const SizedBox(height: 12),
                Text(
                  error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
              if (notice != null) ...[
                const SizedBox(height: 12),
                Text(notice!),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: busy ? null : () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton.icon(
          onPressed: busy || !widget.downloadAvailable ? null : export,
          icon: const Icon(Icons.download_outlined),
          label: Text(busy ? 'Generando…' : 'Descargar Excel'),
        ),
      ],
    ),
  );
}
