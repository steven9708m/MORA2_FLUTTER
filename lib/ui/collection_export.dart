part of '../app.dart';

Future<void> _showCollectionExport(
  BuildContext context, {
  required DataExportType type,
  required Query<Map<String, dynamic>> query,
  required LeaderProfile leader,
  required String scope,
  bool Function(Map<String, dynamic>)? include,
}) async {
  final message = await showDialog<String>(
    context: context,
    barrierDismissible: false,
    builder: (_) => DataExportDialog(
      type: type,
      scope: scope,
      downloadAvailable: kIsWeb,
      download: _downloadBytes,
      errorMessage: _errorMessage,
      load: () async {
        final rows = await loadExportData(query, include: include);
        if (rows.isEmpty ||
            ![
              DataExportType.youth,
              DataExportType.records,
              DataExportType.reports,
            ].contains(type)) {
          return rows;
        }
        final names = isAdmin(leader.role)
            ? {
                for (final row in await loadExportData(
                  db.collection('leaders'),
                ))
                  row['id'] as String: safeString(row, 'name'),
              }
            : {leader.uid: leader.name};
        return rows
            .map(
              (row) => {
                ...row,
                'leaderName': names[row['leaderId']] ?? row['leaderName'] ?? '',
              },
            )
            .toList();
      },
    ),
  );
  if (message != null && context.mounted) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }
}

class _ExcelExportButton extends StatelessWidget {
  final DataExportType type;
  final Query<Map<String, dynamic>> query;
  final LeaderProfile leader;
  final String scope;
  const _ExcelExportButton({
    required this.type,
    required this.query,
    required this.leader,
    required this.scope,
  });
  @override
  Widget build(BuildContext context) => TextButton.icon(
    onPressed: () => _showCollectionExport(
      context,
      type: type,
      query: query,
      leader: leader,
      scope: scope,
    ),
    icon: const Icon(Icons.download_outlined, size: 18),
    label: const Text('Exportar Excel'),
  );
}
