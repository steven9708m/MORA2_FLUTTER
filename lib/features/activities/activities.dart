part of '../../app.dart';

class ActividadesPage extends StatefulWidget {
  final User currentUser;
  final LeaderProfile leader;

  const ActividadesPage({
    super.key,
    required this.currentUser,
    required this.leader,
  });

  @override
  State<ActividadesPage> createState() => _ActividadesPageState();
}

class _ActividadesPageState extends State<ActividadesPage> {
  final _searchController = TextEditingController();
  String? selectedLeaderId;
  String? selectedZone;
  String search = '';
  String selectedStatus = 'todos';
  String selectedPeriod = 'todas';
  Future<QuerySnapshot<Map<String, dynamic>>>? _leadersFuture;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _clearFilters() => setState(() {
    _searchController.clear();
    search = '';
    selectedStatus = 'todos';
    selectedPeriod = 'todas';
    selectedLeaderId = null;
    selectedZone = null;
  });

  @override
  void initState() {
    super.initState();
    if (isAdmin(widget.leader.role)) {
      _leadersFuture = db.collection('leaders').get();
    }
  }

  @override
  Widget build(BuildContext context) {
    final mobile = MediaQuery.of(context).size.width < 1100;
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _activitiesStream(),
      builder: (context, snap) {
        if (snap.hasError) return _ErrorState(_errorMessage(snap.error!));
        if (!snap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final docs = _sortActivitiesByProximity(snap.data!.docs);
        final now = DateTime.now();
        final today = DateTime(now.year, now.month, now.day);
        bool upcoming(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
          final date = _extractDate(doc.data()['fecha']);
          return date != null &&
              !DateTime(date.year, date.month, date.day).isBefore(today);
        }

        final next = docs
            .where((d) => upcoming(d) && d.data()['estado'] != 'cerrada')
            .firstOrNull;
        final filtered = docs.where((doc) {
          final data = doc.data();
          return (search.isEmpty ||
                  safeString(data, 'nombre').toLowerCase().contains(search) ||
                  safeString(
                    data,
                    'descripcion',
                  ).toLowerCase().contains(search)) &&
              (selectedStatus == 'todos' || data['estado'] == selectedStatus) &&
              (selectedPeriod == 'todas' ||
                  (selectedPeriod == 'proximas' && upcoming(doc)) ||
                  (selectedPeriod == 'pasadas' &&
                      _extractDate(data['fecha']) != null &&
                      !upcoming(doc)));
        }).toList();
        return ListView(
          children: [
            const Text(
              'Actividades y asistencia',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            const Text(
              'Organiza los encuentros y completa la asistencia.',
              style: TextStyle(color: JVTheme.muted),
            ),
            const SizedBox(height: 18),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                PopupMenuButton<String>(
                  tooltip: 'Exportar Excel',
                  child: const Padding(
                    padding: EdgeInsets.all(12),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.download_outlined, size: 18),
                        SizedBox(width: 8),
                        Text('Exportar Excel'),
                      ],
                    ),
                  ),
                  onSelected: (choice) {
                    if (choice == 'activities') {
                      final selectedSearch = search;
                      final selectedState = selectedStatus;
                      final period = selectedPeriod;
                      _showCollectionExport(
                        context,
                        type: DataExportType.activities,
                        query: db
                            .collection('actividades')
                            .where('archived', isEqualTo: false),
                        leader: widget.leader,
                        scope:
                            'Estado: ${selectedState == 'todos' ? 'Todos' : _activityStatusLabel(selectedState)} · Período: ${{'todas': 'Todas', 'proximas': 'Próximas', 'pasadas': 'Pasadas'}[period]}${selectedSearch.isEmpty ? '' : ' · Búsqueda: $selectedSearch'}',
                        include: (data) {
                          final date = _extractDate(data['fecha']);
                          final day = date == null
                              ? null
                              : DateTime(date.year, date.month, date.day);
                          return (selectedSearch.isEmpty ||
                                  safeString(
                                    data,
                                    'nombre',
                                  ).toLowerCase().contains(selectedSearch) ||
                                  safeString(
                                    data,
                                    'descripcion',
                                  ).toLowerCase().contains(selectedSearch)) &&
                              (selectedState == 'todos' ||
                                  data['estado'] == selectedState) &&
                              (period == 'todas' ||
                                  (day != null &&
                                      (period == 'proximas'
                                          ? !day.isBefore(today)
                                          : day.isBefore(today))));
                        },
                      );
                      return;
                    }
                    showAttendanceExportDialog(
                      context: context,
                      firestore: db,
                      activities: docs
                          .map(
                            (doc) => AttendanceExportActivity(
                              id: doc.id,
                              data: doc.data(),
                            ),
                          )
                          .toList(),
                      user: AttendanceExportUser(
                        uid: widget.currentUser.uid,
                        name: widget.leader.name,
                        role: widget.leader.role,
                        zone: widget.leader.zone,
                      ),
                    );
                  },
                  itemBuilder: (_) => [
                    const PopupMenuItem(
                      value: 'activities',
                      child: Text('Listado de actividades'),
                    ),
                    PopupMenuItem(
                      value: 'attendance',
                      enabled: docs.isNotEmpty && kIsWeb,
                      child: const Text('Reporte de asistencia'),
                    ),
                  ],
                ),
                if (isAdmin(widget.leader.role))
                  FilledButton.icon(
                    onPressed: () => _showActividadDialog(context),
                    icon: const Icon(Icons.add),
                    label: const Text('Nueva actividad'),
                  ),
              ],
            ),
            const SizedBox(height: 18),
            TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: 'Buscar actividad…',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searchController.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Limpiar búsqueda',
                        onPressed: () => setState(() {
                          _searchController.clear();
                          search = '';
                        }),
                        icon: const Icon(Icons.close),
                      ),
              ),
              onChanged: (value) =>
                  setState(() => search = value.toLowerCase().trim()),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final period in {
                  'todas': 'Todas',
                  'proximas': 'Próximas',
                  'pasadas': 'Pasadas',
                }.entries)
                  ChoiceChip(
                    label: Text(period.value),
                    selected: selectedPeriod == period.key,
                    onSelected: (_) =>
                        setState(() => selectedPeriod = period.key),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Card(
              child: ExpansionTile(
                title: const Text('Filtros y opciones'),
                subtitle: Text(
                  [
                        if (selectedStatus != 'todos')
                          _activityStatusLabel(selectedStatus),
                        if (selectedLeaderId != null) 'Líder seleccionado',
                        if (selectedZone != null) selectedZone!,
                      ].join(' · ').isEmpty
                      ? 'Estado y alcance de la asistencia'
                      : [
                          if (selectedStatus != 'todos')
                            _activityStatusLabel(selectedStatus),
                          if (selectedLeaderId != null) 'Líder seleccionado',
                          if (selectedZone != null) selectedZone!,
                        ].join(' · '),
                ),
                childrenPadding: const EdgeInsets.all(16),
                children: [
                  DropdownButtonFormField<String>(
                    key: ValueKey('activity-status-$selectedStatus'),
                    initialValue: selectedStatus,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Estado'),
                    items: const [
                      DropdownMenuItem(value: 'todos', child: Text('Todos')),
                      DropdownMenuItem(
                        value: 'programada',
                        child: Text('Programada'),
                      ),
                      DropdownMenuItem(value: 'activa', child: Text('Activa')),
                      DropdownMenuItem(
                        value: 'cerrada',
                        child: Text('Cerrada'),
                      ),
                    ],
                    onChanged: (value) =>
                        setState(() => selectedStatus = value ?? 'todos'),
                  ),
                  if (isAdmin(widget.leader.role)) ...[
                    const SizedBox(height: 16),
                    const Text(
                      'Estos filtros se aplican al abrir la asistencia.',
                    ),
                    const SizedBox(height: 12),
                    FutureBuilder<QuerySnapshot<Map<String, dynamic>>>(
                      future: _leadersFuture,
                      builder: (context, leaders) {
                        if (leaders.hasError) {
                          return const _EmptyData(
                            'No se pudieron cargar los líderes.',
                          );
                        }
                        if (!leaders.hasData) {
                          return const LinearProgressIndicator();
                        }
                        return Column(
                          children: [
                            DropdownButtonFormField<String>(
                              key: ValueKey(
                                'attendance-leader-${selectedLeaderId ?? ''}',
                              ),
                              initialValue: selectedLeaderId ?? '',
                              isExpanded: true,
                              decoration: const InputDecoration(
                                labelText: 'Líder para asistencia',
                              ),
                              items: [
                                const DropdownMenuItem(
                                  value: '',
                                  child: Text('Todos'),
                                ),
                                for (final doc in leaders.data!.docs)
                                  DropdownMenuItem(
                                    value: doc.id,
                                    child: Text(
                                      safeString(
                                        doc.data(),
                                        'name',
                                        'Sin nombre',
                                      ),
                                    ),
                                  ),
                              ],
                              onChanged: (value) => setState(
                                () => selectedLeaderId = value == ''
                                    ? null
                                    : value,
                              ),
                            ),
                            const SizedBox(height: 12),
                            DropdownButtonFormField<String>(
                              key: ValueKey(
                                'attendance-zone-${selectedZone ?? ''}',
                              ),
                              initialValue: selectedZone ?? '',
                              isExpanded: true,
                              decoration: const InputDecoration(
                                labelText: 'Zona para asistencia',
                              ),
                              items: [
                                const DropdownMenuItem(
                                  value: '',
                                  child: Text('Todas'),
                                ),
                                for (final zone
                                    in leaders.data!.docs
                                        .map(
                                          (doc) => _normalizeLeaderZone(
                                            safeString(doc.data(), 'zone'),
                                          ),
                                        )
                                        .where((zone) => zone.isNotEmpty)
                                        .toSet())
                                  DropdownMenuItem(
                                    value: zone,
                                    child: Text(zone),
                                  ),
                              ],
                              onChanged: (value) => setState(
                                () => selectedZone = value == '' ? null : value,
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${filtered.length} ${filtered.length == 1 ? 'actividad' : 'actividades'}',
                    style: const TextStyle(color: JVTheme.muted),
                  ),
                ),
                if (search.isNotEmpty ||
                    selectedStatus != 'todos' ||
                    selectedPeriod != 'todas' ||
                    selectedLeaderId != null ||
                    selectedZone != null)
                  TextButton(
                    onPressed: _clearFilters,
                    child: const Text('Limpiar filtros'),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            if (filtered.isEmpty)
              const _EmptyData(
                'No hay actividades para los filtros seleccionados.',
              )
            else
              _buildActivityArchive(context, filtered, next?.id, mobile),
          ],
        );
      },
    );
  }

  Widget _buildActivityArchive(
    BuildContext context,
    List<QueryDocumentSnapshot<Map<String, dynamic>>> activities,
    String? nextActivityId,
    bool mobile,
  ) {
    final nearestFirst = selectedPeriod == 'proximas';
    final sorted = activities.toList()
      ..sort((a, b) {
        final aDate = _extractDate(a.data()['fecha']);
        final bDate = _extractDate(b.data()['fecha']);
        if (aDate == null && bDate == null) {
          return safeString(
            a.data(),
            'nombre',
          ).compareTo(safeString(b.data(), 'nombre'));
        }
        if (aDate == null) return 1;
        if (bDate == null) return -1;
        final dateComparison = nearestFirst
            ? aDate.compareTo(bDate)
            : bDate.compareTo(aDate);
        if (dateComparison != 0) return dateComparison;
        return safeString(
          a.data(),
          'nombre',
        ).compareTo(safeString(b.data(), 'nombre'));
      });

    final grouped =
        <int, Map<int, List<QueryDocumentSnapshot<Map<String, dynamic>>>>>{};
    for (final activity in sorted) {
      final date = _extractDate(activity.data()['fecha']);
      final year = date?.year ?? 0;
      final month = date?.month ?? 0;
      grouped
          .putIfAbsent(year, () => {})
          .putIfAbsent(month, () => [])
          .add(activity);
    }

    final years = grouped.keys.toList()
      ..sort((a, b) {
        if (a == 0) return 1;
        if (b == 0) return -1;
        return nearestFirst ? a.compareTo(b) : b.compareTo(a);
      });
    final now = DateTime.now();

    return Column(
      children: [
        for (final year in years)
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            decoration: BoxDecoration(
              color: const Color(0xFFFAFAFC),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE5E7EB)),
            ),
            child: ExpansionTile(
              key: PageStorageKey('activity-year-$selectedPeriod-$year'),
              initiallyExpanded: year == now.year || year == years.first,
              shape: const Border(),
              collapsedShape: const Border(),
              leading: const Icon(
                Icons.folder_outlined,
                color: Color(0xFF4F46E5),
              ),
              title: Text(
                year == 0 ? 'Sin fecha válida' : '$year',
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w900,
                ),
              ),
              subtitle: Text(
                '${grouped[year]!.values.fold<int>(0, (total, items) => total + items.length)} actividades',
              ),
              children: _buildMonthGroups(
                context,
                year,
                grouped[year]!,
                nextActivityId,
                mobile,
                now,
                nearestFirst,
              ),
            ),
          ),
      ],
    );
  }

  List<Widget> _buildMonthGroups(
    BuildContext context,
    int year,
    Map<int, List<QueryDocumentSnapshot<Map<String, dynamic>>>> months,
    String? nextActivityId,
    bool mobile,
    DateTime now,
    bool nearestFirst,
  ) {
    final monthKeys = months.keys.toList()
      ..sort((a, b) {
        if (a == 0) return 1;
        if (b == 0) return -1;
        return nearestFirst ? a.compareTo(b) : b.compareTo(a);
      });

    return [
      for (final month in monthKeys)
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
          child: Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFE8EAF1)),
            ),
            child: ExpansionTile(
              key: PageStorageKey(
                'activity-month-$selectedPeriod-$year-$month',
              ),
              initiallyExpanded:
                  (year == now.year && month == now.month) ||
                  month == monthKeys.first,
              shape: const Border(),
              collapsedShape: const Border(),
              leading: Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: const Color(0xFFEDEBFF),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  month == 0 ? '--' : month.toString().padLeft(2, '0'),
                  style: const TextStyle(
                    color: Color(0xFF4F46E5),
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              title: Text(
                month == 0 ? 'Sin mes' : _spanishMonthName(month),
                style: const TextStyle(fontWeight: FontWeight.w900),
              ),
              subtitle: Text(
                '${months[month]!.length} ${months[month]!.length == 1 ? "actividad" : "actividades"}',
              ),
              childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              children: [
                for (var index = 0; index < months[month]!.length; index++) ...[
                  _buildActivityItem(
                    context,
                    months[month]![index],
                    nextActivityId == months[month]![index].id,
                    mobile,
                  ),
                  if (index != months[month]!.length - 1)
                    const Divider(height: 20),
                ],
              ],
            ),
          ),
        ),
    ];
  }

  String _spanishMonthName(int month) {
    const months = [
      'Enero',
      'Febrero',
      'Marzo',
      'Abril',
      'Mayo',
      'Junio',
      'Julio',
      'Agosto',
      'Septiembre',
      'Octubre',
      'Noviembre',
      'Diciembre',
    ];
    if (month < 1 || month > months.length) return 'Sin mes';
    return months[month - 1];
  }

  Widget _buildActivityItem(
    BuildContext context,
    QueryDocumentSnapshot<Map<String, dynamic>> d,
    bool isNextActivity,
    bool mobile,
  ) {
    final data = d.data();
    final status = safeString(data, 'estado', 'programada');
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
      onTap: () => _openAttendance(context, d.id, data),
      title: Text(
        safeString(data, 'nombre', 'Actividad'),
        style: const TextStyle(fontWeight: FontWeight.w700),
      ),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${_formatAnyDate(data['fecha'])} · ${_activityStatusLabel(status)}',
            ),
            if (safeString(data, 'descripcion').isNotEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Text(
                  safeString(data, 'descripcion'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            if (isNextActivity)
              const Text(
                'Próximo encuentro',
                style: TextStyle(color: JVTheme.primary),
              ),
            const SizedBox(height: 4),
            Text(
              status == 'cerrada'
                  ? 'Consultar asistencia'
                  : 'Completar asistencia',
              style: const TextStyle(color: JVTheme.primary),
            ),
          ],
        ),
      ),
      trailing: isAdmin(widget.leader.role)
          ? _RecordMenu(
              label: 'Opciones de ${safeString(data, 'nombre', 'actividad')}',
              onEdit: () =>
                  _showActividadDialog(context, docId: d.id, initial: data),
              onArchive: () => _deleteDoc('actividades', d.id, context),
            )
          : const Icon(Icons.chevron_right),
    );
  }

  void _openAttendance(
    BuildContext context,
    String activityId,
    Map<String, dynamic> activityData,
  ) {
    final query = <String, String>{
      if (selectedLeaderId != null) 'leader': selectedLeaderId!,
      if (selectedZone != null) 'zone': selectedZone!,
    };
    context.push(
      Uri(
        path: '/actividades/$activityId',
        queryParameters: query.isEmpty ? null : query,
      ).toString(),
    );
  }
}

Future<void> _showActividadDialog(
  BuildContext context, {
  String? docId,
  Map<String, dynamic>? initial,
}) async {
  final formKey = GlobalKey<FormState>();
  final name = TextEditingController(text: safeString(initial ?? {}, 'nombre'));
  final date = TextEditingController(
    text: _formatAnyDate(initial?['fecha'] ?? Timestamp.now()),
  );
  final description = TextEditingController(
    text: safeString(initial ?? {}, 'descripcion'),
  );
  var status = safeString(initial ?? {}, 'estado', 'programada');
  try {
    await _showEditor(
      context,
      title: docId == null ? 'Nueva actividad' : 'Editar actividad',
      formKey: formKey,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextFormField(
            controller: name,
            maxLength: 150,
            decoration: const InputDecoration(labelText: 'Nombre'),
            validator: _required,
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: date,
            readOnly: true,
            onTap: () => _pickDateIntoController(context, date),
            decoration: const InputDecoration(
              labelText: 'Fecha',
              suffixIcon: Icon(Icons.calendar_today_outlined),
            ),
            validator: (v) =>
                parseDate(v) == null ? 'Selecciona una fecha válida.' : null,
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: description,
            maxLines: 3,
            maxLength: 3000,
            decoration: const InputDecoration(labelText: 'Descripción'),
            validator: _required,
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: status,
            decoration: const InputDecoration(labelText: 'Estado'),
            items: ['programada', 'activa', 'cerrada']
                .map(
                  (v) => DropdownMenuItem(
                    value: v,
                    child: Text(_activityStatusLabel(v)),
                  ),
                )
                .toList(),
            onChanged: (v) => status = v!,
          ),
        ],
      ),
      onSave: () async {
        await (docId == null
                ? db.collection('actividades').doc()
                : db.collection('actividades').doc(docId))
            .set({
              if (docId == null) 'archived': false,
              'nombre': name.text.trim(),
              'fecha': dateTimestamp(date.text),
              'descripcion': description.text.trim(),
              'estado': status,
              'createdAt':
                  initial?['createdAt'] ?? FieldValue.serverTimestamp(),
              'updatedAt': FieldValue.serverTimestamp(),
            }, SetOptions(merge: true));
        return 'Actividad guardada.';
      },
    );
  } finally {
    name.dispose();
    date.dispose();
    description.dispose();
  }
}
