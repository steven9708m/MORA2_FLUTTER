part of '../../app.dart';

class JovenesPage extends StatefulWidget {
  final User currentUser;
  final LeaderProfile leader;

  const JovenesPage({
    super.key,
    required this.currentUser,
    required this.leader,
  });

  @override
  State<JovenesPage> createState() => _JovenesPageState();
}

class _JovenesPageState extends State<JovenesPage> {
  final _searchController = TextEditingController();
  String search = '';
  String? selectedOwner;
  Timer? _searchTimer;
  bool _showArchived = false;
  @override
  void dispose() {
    _searchTimer?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _clearFilters() {
    _searchTimer?.cancel();
    _searchController.clear();
    setState(() {
      search = '';
      selectedOwner = null;
    });
  }

  Query<Map<String, dynamic>> _query() {
    Query<Map<String, dynamic>> query = db
        .collection('jovenes')
        .where('archived', isEqualTo: _showArchived);
    final owner = isAdmin(widget.leader.role)
        ? selectedOwner
        : widget.currentUser.uid;
    if (owner != null) query = query.where('leaderId', isEqualTo: owner);
    if (search.isNotEmpty) {
      return query.orderBy('searchName').startAt([search]).endAt([
        '$search\uf8ff',
      ]);
    }
    return query.orderBy('createdAt', descending: true);
  }

  Stream<Map<String, String>> _leaderNamesStream() {
    if (!isAdmin(widget.leader.role)) {
      return Stream.value({widget.currentUser.uid: widget.leader.name});
    }

    return appServices.watch('leaders', db.collection('leaders')).map((snap) {
      return {
        for (final doc in snap.docs)
          doc.id: safeString(doc.data(), 'name', 'Sin nombre'),
      };
    });
  }

  @override
  Widget build(BuildContext context) {
    final viewportWidth = MediaQuery.sizeOf(context).width;
    final mobile = viewportWidth < 900;

    return Column(
      children: [
        if (!mobile && MediaQuery.viewInsetsOf(context).bottom == 0)
          _SectionIntro(_Section.youth, widget.leader),
        Align(
          alignment: Alignment.centerLeft,
          child: SegmentedButton<bool>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: false, label: Text('Activos')),
              ButtonSegment(value: true, label: Text('Archivados')),
            ],
            selected: {_showArchived},
            onSelectionChanged: (value) =>
                setState(() => _showArchived = value.single),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          alignment: WrapAlignment.spaceBetween,
          children: [
            SizedBox(
              width: viewportWidth < 680 ? double.infinity : 320,
              child: TextField(
                controller: _searchController,
                decoration: InputDecoration(
                  hintText: 'Nombre que empieza por…',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: _searchController.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Limpiar búsqueda',
                          onPressed: () {
                            _searchTimer?.cancel();
                            _searchController.clear();
                            setState(() => search = '');
                          },
                          icon: const Icon(Icons.close),
                        ),
                ),
                onChanged: (v) {
                  _searchTimer?.cancel();
                  _searchTimer = Timer(const Duration(milliseconds: 300), () {
                    if (mounted) {
                      setState(() => search = v.toLowerCase().trim());
                    }
                  });
                },
              ),
            ),
            if (!_showArchived)
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  _ExcelExportButton(
                    type: DataExportType.youth,
                    query: _query(),
                    leader: widget.leader,
                    scope: [
                      isAdmin(widget.leader.role)
                          ? (selectedOwner == null
                                ? 'Todos los líderes'
                                : 'Líder seleccionado en la lista')
                          : 'Mis jóvenes',
                      if (search.isNotEmpty) 'Nombre que empieza por: $search',
                    ].join(' · '),
                  ),
                  FilledButton.icon(
                    onPressed: () => _showJovenDialog(
                      context,
                      currentUser: widget.currentUser,
                      currentLeader: widget.leader,
                    ),
                    icon: const Icon(Icons.add),
                    label: const Text('Nuevo joven'),
                  ),
                ],
              ),
          ],
        ),
        const SizedBox(height: 14),
        Expanded(
          child: Card(
            child: StreamBuilder<Map<String, String>>(
              stream: _leaderNamesStream(),
              builder: (context, leaderSnap) {
                if (leaderSnap.hasError) {
                  return _ErrorState(_errorMessage(leaderSnap.error!));
                }
                if (!leaderSnap.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }

                final leaderNames = leaderSnap.data!;

                return Column(
                  children: [
                    if (isAdmin(widget.leader.role))
                      Padding(
                        padding: const EdgeInsets.all(12),
                        child: DropdownButtonFormField<String>(
                          key: ValueKey('youth-owner-${selectedOwner ?? ''}'),
                          initialValue: selectedOwner ?? '',
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Filtrar por líder',
                          ),
                          items: [
                            const DropdownMenuItem(
                              value: '',
                              child: Text('Todos los líderes'),
                            ),
                            ...leaderNames.entries.map(
                              (entry) => DropdownMenuItem(
                                value: entry.key,
                                child: Text(entry.value),
                              ),
                            ),
                          ],
                          onChanged: (value) => setState(
                            () => selectedOwner = value == '' ? null : value,
                          ),
                        ),
                      ),
                    Expanded(
                      child: PagedQuery(
                        key: ValueKey(_showArchived),
                        query: _query(),
                        builder: (context, snap) {
                          if (snap.hasError) {
                            return _ErrorState(_errorMessage(snap.error!));
                          }
                          if (!snap.hasData) {
                            return const Center(
                              child: CircularProgressIndicator(),
                            );
                          }

                          final docs = snap.data!.docs;

                          if (docs.isEmpty) {
                            return Center(
                              child: SingleChildScrollView(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 4,
                                ),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      search.isNotEmpty || selectedOwner != null
                                          ? 'No hay jóvenes para estos filtros.'
                                          : _showArchived
                                          ? 'No hay jóvenes archivados.'
                                          : 'Todavía no hay jóvenes registrados.',
                                      textAlign: TextAlign.center,
                                    ),
                                    if (search.isNotEmpty ||
                                        selectedOwner != null)
                                      TextButton(
                                        onPressed: _clearFilters,
                                        child: const Text('Limpiar filtros'),
                                      ),
                                  ],
                                ),
                              ),
                            );
                          }

                          if (!mobile) {
                            return _JovenesDataTable(
                              docs: docs,
                              leaderNames: leaderNames,
                              onHistory: (id) => _openHistory(context, id),
                              buildAction: (doc) => _buildAction(context, doc),
                            );
                          }

                          return ListView.separated(
                            padding: const EdgeInsets.all(14),
                            itemCount: docs.length,
                            separatorBuilder: (_, __) =>
                                const Divider(height: 22),
                            itemBuilder: (context, index) {
                              final d = docs[index];
                              final data = d.data();
                              final leaderName = _leaderDisplayName(
                                data,
                                leaderNames,
                              );

                              return Card(
                                child: Padding(
                                  padding: const EdgeInsets.all(12),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        safeString(data, 'nombre'),
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w800,
                                          fontSize: 16,
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        'Líder: $leaderName · Edad: ${_ageDisplay(data)} · ${_phoneDisplay(data)}',
                                      ),
                                      const SizedBox(height: 10),
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Align(
                                              alignment: Alignment.centerLeft,
                                              child: TextButton.icon(
                                                onPressed: () =>
                                                    _openHistory(context, d.id),
                                                icon: const Icon(
                                                  Icons.person_outline,
                                                ),
                                                label: const Text(
                                                  'Ver historial',
                                                ),
                                              ),
                                            ),
                                          ),
                                          _buildAction(context, d),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          );
                        },
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildAction(
    BuildContext context,
    QueryDocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data();
    if (_showArchived) {
      return TextButton(
        onPressed: () => _showRestoreDialog(doc.id, data),
        child: const Text('Recuperar'),
      );
    }
    return _RecordMenu(
      label: 'Opciones de ${safeString(data, 'nombre')}',
      onEdit: () => _showJovenDialog(
        context,
        currentUser: widget.currentUser,
        currentLeader: widget.leader,
        docId: doc.id,
        initial: data,
      ),
      onArchive: () => _deleteDoc('jovenes', doc.id, context),
    );
  }

  Future<void> _showRestoreDialog(String id, Map<String, dynamic> data) async {
    final admin = isAdmin(widget.leader.role);
    final formKey = GlobalKey<FormState>();
    final currentLeader = safeString(data, 'leaderId');

    try {
      final activeLeaders = admin
          ? (await db
                    .collection('leaders')
                    .where('status', isEqualTo: 'activo')
                    .get())
                .docs
          : <QueryDocumentSnapshot<Map<String, dynamic>>>[];
      if (!mounted) return;
      String? leaderId = activeLeaders.any((doc) => doc.id == currentLeader)
          ? currentLeader
          : null;

      await _showEditor(
        context,
        title: 'Recuperar joven',
        formKey: formKey,
        saveLabel: 'Recuperar',
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'La ficha de ${safeString(data, 'nombre', 'este joven')} volverá a la lista de activos con su historial de asistencia.',
            ),
            if (admin) ...[
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                initialValue: leaderId,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Líder responsable',
                ),
                items: [
                  for (final doc in activeLeaders)
                    DropdownMenuItem(
                      value: doc.id,
                      child: Text(
                        safeString(doc.data(), 'name'),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                validator: (value) =>
                    value == null ? 'Selecciona un líder activo.' : null,
                onChanged: (value) => leaderId = value,
              ),
            ],
          ],
        ),
        onSave: () async {
          await appServices.restoreYouth(id, leaderId: leaderId);
          return 'Joven recuperado.';
        },
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(_errorMessage(error))));
      }
    }
  }

  void _openHistory(BuildContext context, String jovenId) {
    context.push('/jovenes/${Uri.encodeComponent(jovenId)}');
  }
}

class _JovenesDataTable extends StatelessWidget {
  final List<QueryDocumentSnapshot<Map<String, dynamic>>> docs;
  final Map<String, String> leaderNames;
  final ValueChanged<String> onHistory;
  final Widget Function(QueryDocumentSnapshot<Map<String, dynamic>>)
  buildAction;

  const _JovenesDataTable({
    required this.docs,
    required this.leaderNames,
    required this.onHistory,
    required this.buildAction,
  });

  @override
  Widget build(BuildContext context) {
    return Scrollbar(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(10),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: DataTable(
            columnSpacing: 28,
            columns: const [
              DataColumn(label: Text('Nombre')),
              DataColumn(label: Text('Acciones')),
              DataColumn(label: Text('Líder')),
              DataColumn(label: Text('Edad')),
              DataColumn(label: Text('Teléfono')),
              DataColumn(label: Text('Formación')),
              DataColumn(label: Text('Bautismo')),
            ],
            rows: docs.map((d) {
              final data = d.data();
              return DataRow(
                cells: [
                  DataCell(
                    _TableText(
                      safeString(data, 'nombre', 'Sin nombre'),
                      width: 260,
                      strong: true,
                    ),
                  ),
                  DataCell(
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TextButton(
                          onPressed: () => onHistory(d.id),
                          child: const Text('Ver historial'),
                        ),
                        buildAction(d),
                      ],
                    ),
                  ),
                  DataCell(
                    _TableText(
                      _leaderDisplayName(data, leaderNames),
                      width: 200,
                    ),
                  ),
                  DataCell(_TableText(_ageDisplay(data), width: 80)),
                  DataCell(_TableText(_phoneDisplay(data), width: 150)),
                  DataCell(_TableText(_formationSummary(data), width: 300)),
                  DataCell(
                    Chip(label: Text(safeBool(data, 'bautismo') ? 'Sí' : 'No')),
                  ),
                ],
              );
            }).toList(),
          ),
        ),
      ),
    );
  }

  String _formationSummary(Map<String, dynamic> data) {
    final completed = [
      if (safeBool(data, 'claseNuevo')) 'Nuevo',
      if (safeBool(data, 'claseDoctrina')) 'Doctrina',
      if (safeBool(data, 'claseMaestro')) 'Maestro',
      if (safeBool(data, 'claseLiderazgo')) 'Liderazgo',
    ];

    return completed.isEmpty ? 'Sin clases registradas' : completed.join(', ');
  }
}

Future<void> _showJovenDialog(
  BuildContext context, {
  required User currentUser,
  required LeaderProfile currentLeader,
  String? docId,
  Map<String, dynamic>? initial,
}) async {
  final formKey = GlobalKey<FormState>();
  final data = initial ?? {};
  final name = TextEditingController(text: safeString(data, 'nombre'));
  final birth = TextEditingController(
    text: _formatAnyDate(data['fechaNacimiento']),
  );
  final phone = TextEditingController(text: safeString(data, 'telefono'));
  var leaderId = safeString(data, 'leaderId', currentUser.uid);
  var leaderName = safeString(data, 'leaderName', currentLeader.name);
  final formation = {
    for (final key in [
      'claseNuevo',
      'claseDoctrina',
      'claseMaestro',
      'claseLiderazgo',
      'bautismo',
    ])
      key: safeBool(data, key),
  };
  const labels = {
    'claseNuevo': 'Clase de Nuevo',
    'claseDoctrina': 'Clase de Doctrina',
    'claseMaestro': 'Clase de Maestro',
    'claseLiderazgo': 'Clase de Liderazgo',
    'bautismo': 'Bautismo',
  };
  try {
    final leaders = isAdmin(currentLeader.role)
        ? (await db
                  .collection('leaders')
                  .where('status', isEqualTo: 'activo')
                  .get())
              .docs
        : <QueryDocumentSnapshot<Map<String, dynamic>>>[];
    if (!context.mounted) return;
    await _showEditor(
      context,
      title: docId == null ? 'Nuevo joven' : 'Editar joven',
      formKey: formKey,
      content: StatefulBuilder(
        builder: (context, update) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: name,
              maxLength: 150,
              decoration: const InputDecoration(labelText: 'Nombre y apellido'),
              validator: _required,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: birth,
              readOnly: true,
              validator: (value) => validateBirthDate(value),
              onTap: () async {
                await _pickDateIntoController(context, birth, birthDate: true);
                if (context.mounted) update(() {});
              },
              decoration: InputDecoration(
                labelText: 'Fecha de nacimiento',
                suffixIcon: const Icon(Icons.calendar_today_outlined),
                helperText: parseDate(birth.text) == null
                    ? null
                    : 'Edad: ${ageOn(parseDate(birth.text)!, DateTime.now())} años',
              ),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: phone,
              maxLength: 30,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                labelText: 'Teléfono (opcional)',
              ),
              validator: (v) =>
                  (v ?? '').isEmpty ||
                      RegExp(r'^[+0-9 ()-]{5,30}$').hasMatch(v!)
                  ? null
                  : 'Revisa el teléfono.',
            ),
            if (isAdmin(currentLeader.role)) ...[
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: leaderId,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Líder responsable',
                ),
                items: [
                  if (!leaders.any((d) => d.id == leaderId))
                    DropdownMenuItem(value: leaderId, child: Text(leaderName)),
                  ...leaders.map(
                    (d) => DropdownMenuItem(
                      value: d.id,
                      child: Text(
                        safeString(d.data(), 'name'),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ],
                onChanged: (id) {
                  leaderId = id!;
                  leaderName = safeString(
                    leaders.firstWhere((d) => d.id == id).data(),
                    'name',
                  );
                },
              ),
            ],
            const SizedBox(height: 12),
            for (final key in formation.keys)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(labels[key]!),
                value: formation[key]!,
                onChanged: (value) => update(() => formation[key] = value),
              ),
          ],
        ),
      ),
      onSave: () async {
        final payload = {
          if (docId == null) 'archived': false,
          'nombre': name.text.trim(),
          'searchName': name.text.trim().toLowerCase(),
          'fechaNacimiento': dateTimestamp(birth.text),
          'edad': ageOn(parseDate(birth.text)!, DateTime.now()),
          'telefono': phone.text.trim(),
          ...formation,
          'leaderId': leaderId,
          'leaderName': leaderName,
          'createdAt': initial?['createdAt'] ?? FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        };
        await (docId == null
                ? db.collection('jovenes').doc()
                : db.collection('jovenes').doc(docId))
            .set(payload, SetOptions(merge: true));
        return 'Joven guardado.';
      },
    );
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(_errorMessage(e))));
    }
  } finally {
    name.dispose();
    birth.dispose();
    phone.dispose();
  }
}

class HistorialJovenPage extends StatelessWidget {
  final String jovenId;
  final User currentUser;
  final LeaderProfile leader;

  const HistorialJovenPage({
    super.key,
    required this.jovenId,
    required this.currentUser,
    required this.leader,
  });

  @override
  Widget build(BuildContext context) {
    final mobile = MediaQuery.of(context).size.width < 900;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Volver a jóvenes',
          onPressed: () => context.canPop()
              ? context.pop()
              : context.go(_Section.youth.location),
          icon: const Icon(Icons.arrow_back),
        ),
        title: const Text('Historial del joven'),
      ),
      body: Padding(
        padding: const EdgeInsets.all(18),
        child: FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
          future: db.collection('jovenes').doc(jovenId).get(),
          builder: (context, jovenSnap) {
            if (jovenSnap.hasError) {
              return _ErrorState(_errorMessage(jovenSnap.error!));
            }
            if (!jovenSnap.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final jovenData = jovenSnap.data!.data();
            if (jovenData == null) {
              return const Center(child: Text('Joven no encontrado.'));
            }

            if (!isAdmin(leader.role) &&
                safeString(jovenData, 'leaderId') != currentUser.uid) {
              return const Center(
                child: Text('No tienes permiso para ver este historial.'),
              );
            }

            final infoCard = Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      safeString(jovenData, 'nombre', 'Joven'),
                      style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Consulta la ficha, su formación y su asistencia a los encuentros.',
                    ),
                    const SizedBox(height: 12),
                    Text('Edad: ${_ageDisplay(jovenData)}'),
                    Text(
                      'Fecha de nacimiento: ${_formatAnyDate(jovenData["fechaNacimiento"])}',
                    ),
                    Text('Teléfono: ${_phoneDisplay(jovenData)}'),
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _boolChip('Nuevo', jovenData['claseNuevo']),
                        _boolChip('Doctrina', jovenData['claseDoctrina']),
                        _boolChip('Maestro', jovenData['claseMaestro']),
                        _boolChip('Liderazgo', jovenData['claseLiderazgo']),
                        _boolChip('Bautismo', jovenData['bautismo']),
                      ],
                    ),
                  ],
                ),
              ),
            );

            final historyCard = Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                  stream: db
                      .collection('asistencias')
                      .where('jovenId', isEqualTo: jovenId)
                      .snapshots(),
                  builder: (context, asSnap) {
                    if (asSnap.hasError) {
                      return _ErrorState(_errorMessage(asSnap.error!));
                    }
                    if (!asSnap.hasData) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    final asistencias = asSnap.data!.docs;
                    if (asistencias.isEmpty) {
                      return const Center(
                        child: Text('No hay historial de asistencia.'),
                      );
                    }

                    return FutureBuilder<List<_HistorialItem>>(
                      future: _buildHistorial(asistencias),
                      builder: (context, histSnap) {
                        if (histSnap.hasError) {
                          return _ErrorState(_errorMessage(histSnap.error!));
                        }
                        if (!histSnap.hasData) {
                          return const Center(
                            child: CircularProgressIndicator(),
                          );
                        }
                        final items = histSnap.data!;
                        final attended = items.where((e) => e.attended).length;

                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Asistencia: $attended/${items.length}',
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 12),
                            ListView.separated(
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              itemCount: items.length,
                              separatorBuilder: (_, __) =>
                                  const Divider(height: 20),
                              itemBuilder: (context, index) {
                                final item = items[index];
                                return ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  leading: CircleAvatar(
                                    backgroundColor: item.attended
                                        ? Colors.green.withValues(alpha: .12)
                                        : Colors.red.withValues(alpha: .12),
                                    child: Icon(
                                      item.attended ? Icons.check : Icons.close,
                                      color: item.attended
                                          ? Colors.green
                                          : Colors.red,
                                    ),
                                  ),
                                  title: Text(item.activityName),
                                  subtitle: Text('Fecha: ${item.activityDate}'),
                                  trailing: Text(
                                    item.attended ? 'Asistió' : 'Faltó',
                                    style: TextStyle(
                                      color: item.attended
                                          ? Colors.green
                                          : Colors.red,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                );
                              },
                            ),
                          ],
                        );
                      },
                    );
                  },
                ),
              ),
            );

            if (mobile) {
              return ListView(
                children: [infoCard, const SizedBox(height: 16), historyCard],
              );
            }

            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: SingleChildScrollView(child: infoCard)),
                const SizedBox(width: 16),
                Expanded(
                  flex: 2,
                  child: SingleChildScrollView(child: historyCard),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _HistorialItem {
  final String activityName;
  final String activityDate;
  final bool attended;

  _HistorialItem({
    required this.activityName,
    required this.activityDate,
    required this.attended,
  });
}

Future<List<_HistorialItem>> _buildHistorial(
  List<QueryDocumentSnapshot<Map<String, dynamic>>> asistencias,
) async {
  final activityIds = asistencias
      .map((e) => safeString(e.data(), 'activityId'))
      .where((e) => e.isNotEmpty)
      .toSet()
      .toList();

  final activitiesById = <String, Map<String, dynamic>>{};
  for (final chunk in _chunkList(activityIds, 10)) {
    if (chunk.isEmpty) continue;
    final snap = await db
        .collection('actividades')
        .where(FieldPath.documentId, whereIn: chunk)
        .get();
    for (final doc in snap.docs) {
      activitiesById[doc.id] = doc.data();
    }
  }

  final out = <_HistorialItem>[];
  for (final a in asistencias) {
    final data = a.data();
    final activityId = safeString(data, 'activityId');
    final actData = activitiesById[activityId] ?? const <String, dynamic>{};
    out.add(
      _HistorialItem(
        activityName: safeString(actData, 'nombre', 'Actividad'),
        activityDate: _formatAnyDate(actData['fecha']),
        attended: (data['attended'] ?? false) == true,
      ),
    );
  }
  out.sort((a, b) => b.activityDate.compareTo(a.activityDate));
  return out;
}

Widget _boolChip(String text, dynamic value) {
  final ok = value == true;
  return Chip(
    label: Text('$text: ${ok ? "Sí" : "No"}'),
    backgroundColor: ok
        ? Colors.green.withValues(alpha: .12)
        : Colors.grey.shade200,
  );
}
