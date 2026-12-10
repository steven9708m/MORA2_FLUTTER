part of '../../app.dart';

class DashboardPage extends StatefulWidget {
  final User currentUser;
  final LeaderProfile leader;

  const DashboardPage({
    super.key,
    required this.currentUser,
    required this.leader,
  });

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  late Future<Map<String, int?>> _counts;
  bool get _admin => isAdmin(widget.leader.role);

  Future<Map<String, int?>> _load() =>
      appServices.dashboard.counts(uid: widget.currentUser.uid, admin: _admin);

  @override
  void initState() {
    super.initState();
    _counts = _load();
  }

  @override
  void didUpdateWidget(DashboardPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.currentUser.uid != widget.currentUser.uid ||
        oldWidget.leader.role != widget.leader.role) {
      _counts = _load();
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final wide = constraints.maxWidth >= 1000;
      final agenda = _Panel(
        title: 'Agenda del grupo',
        child: const _RecentActivitiesPanel(),
      );
      final status = const _Panel(
        title: 'Estado de actividades',
        child: _ActivityStatusPanel(),
      );
      return SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _DashboardHeader(leader: widget.leader),
            const SizedBox(height: 16),
            _DashboardFocus(
              currentUser: widget.currentUser,
              leader: widget.leader,
            ),
            const SizedBox(height: 28),
            FutureBuilder<Map<String, int?>>(
              future: _counts,
              builder: (context, snapshot) {
                final loading =
                    snapshot.connectionState != ConnectionState.done;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Resumen del grupo',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Actualizar indicadores',
                          onPressed: loading
                              ? null
                              : () => setState(() => _counts = _load()),
                          icon: const Icon(Icons.refresh, size: 20),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    LayoutBuilder(
                      builder: (context, box) {
                        final columns =
                            box.maxWidth < 300 ||
                                MediaQuery.textScalerOf(context).scale(14) > 20
                            ? 1
                            : box.maxWidth < 780
                            ? 2
                            : (_admin ? 4 : 3);
                        final metrics = <Widget>[
                          for (final entry in {
                            _Section.youth: 'Jóvenes',
                            _Section.reports: 'Reportes',
                            if (_admin) _Section.leaders: 'Líderes activos',
                          }.entries)
                            _DashboardMetric(
                              section: entry.key,
                              title: entry.value,
                              value: loading
                                  ? '—'
                                  : snapshot.data?[entry.value]?.toString() ??
                                        'No disponible',
                              caption: loading
                                  ? 'Cargando…'
                                  : _admin
                                  ? 'En todo el grupo'
                                  : entry.key == _Section.youth
                                  ? 'A tu cargo'
                                  : 'Creados por ti',
                            ),
                          StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                            stream: _activitiesStream(),
                            builder: (context, activities) => _DashboardMetric(
                              section: _Section.activities,
                              title: 'Actividades',
                              value: activities.hasError
                                  ? 'No disponible'
                                  : activities.hasData
                                  ? '${activities.data!.size}'
                                  : '—',
                              caption: 'En la agenda del grupo',
                            ),
                          ),
                        ];
                        return Wrap(
                          spacing: 12,
                          runSpacing: 12,
                          children: [
                            for (final metric in metrics)
                              SizedBox(
                                width:
                                    (box.maxWidth - (columns - 1) * 12) /
                                    columns,
                                child: metric,
                              ),
                          ],
                        );
                      },
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 28),
            if (_admin) ...[
              if (wide)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 2,
                      child: _Panel(
                        title: 'Participación del grupo',
                        eyebrow: 'ASISTENCIA POR FECHA',
                        child: _AttendanceByDateChartPanel(
                          currentUser: widget.currentUser,
                          leader: widget.leader,
                        ),
                      ),
                    ),
                    const SizedBox(width: 20),
                    Expanded(child: agenda),
                  ],
                )
              else ...[
                _Panel(
                  title: 'Participación del grupo',
                  eyebrow: 'ASISTENCIA POR FECHA',
                  child: _AttendanceByDateChartPanel(
                    currentUser: widget.currentUser,
                    leader: widget.leader,
                  ),
                ),
                const SizedBox(height: 20),
                agenda,
              ],
              const SizedBox(height: 20),
              if (wide)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Expanded(
                      flex: 2,
                      child: _Panel(
                        title: 'Asistencia por actividad',
                        child: _AttendanceByActivityPanel(),
                      ),
                    ),
                    const SizedBox(width: 20),
                    Expanded(child: status),
                  ],
                )
              else ...[
                const _Panel(
                  title: 'Asistencia por actividad',
                  child: _AttendanceByActivityPanel(),
                ),
                const SizedBox(height: 20),
                status,
              ],
            ] else ...[
              agenda,
              const SizedBox(height: 20),
              status,
            ],
          ],
        ),
      );
    },
  );
}

class _DashboardHeader extends StatelessWidget {
  final LeaderProfile leader;
  const _DashboardHeader({required this.leader});

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      gradient: const LinearGradient(
        colors: [Color(0xFF292047), Color(0xFF4A3875)],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
      borderRadius: BorderRadius.circular(16),
    ),
    child: LayoutBuilder(
      builder: (context, box) {
        final intro = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              DateFormat("EEEE d 'de' MMMM", 'es').format(DateTime.now()),
              style: const TextStyle(
                color: Color(0xFFC9C0E5),
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Semantics(
              header: true,
              child: Text(
                'Hola, ${leader.name}',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: box.maxWidth < 360 ? 24 : 30,
                  height: 1.15,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -.5,
                ),
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Revisa tus pendientes y prepara el próximo encuentro.',
              style: TextStyle(color: Color(0xFFE0DAEE), height: 1.5),
            ),
          ],
        );
        final action = Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            FilledButton.icon(
              onPressed: () => context.go(_Section.activities.location),
              style: FilledButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: const Color(0xFF35285F),
              ),
              icon: const Icon(Icons.event_note_outlined, size: 18),
              label: const Text('Ver actividades'),
            ),
            TextButton(
              onPressed: () => _showSectionGuide(context, leader: leader),
              style: TextButton.styleFrom(foregroundColor: Colors.white),
              child: const Text('Ver guía'),
            ),
          ],
        );
        if (box.maxWidth < 720) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [intro, const SizedBox(height: 14), action],
          );
        }
        return Row(
          children: [
            Expanded(child: intro),
            const SizedBox(width: 24),
            action,
          ],
        );
      },
    ),
  );
}

class _DashboardMetric extends StatelessWidget {
  final _Section section;
  final String title;
  final String value;
  final String caption;
  const _DashboardMetric({
    required this.section,
    required this.title,
    required this.value,
    required this.caption,
  });

  @override
  Widget build(BuildContext context) => Card(
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: () => context.go(section.location),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: _SectionIcon(section.icon),
                  ),
                ),
                const Icon(
                  Icons.arrow_outward_rounded,
                  size: 16,
                  color: JVTheme.muted,
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              value,
              style: TextStyle(
                fontSize: value.length > 8 ? 16 : 34,
                fontWeight: FontWeight.w700,
                letterSpacing: -1,
                color: JVTheme.ink,
              ),
            ),
            const SizedBox(height: 6),
            Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            Text(
              caption,
              style: const TextStyle(fontSize: 12, color: JVTheme.muted),
            ),
          ],
        ),
      ),
    ),
  );
}

class _AttendanceByDateChartPanel extends StatefulWidget {
  final User currentUser;
  final LeaderProfile leader;

  const _AttendanceByDateChartPanel({
    required this.currentUser,
    required this.leader,
  });

  @override
  State<_AttendanceByDateChartPanel> createState() =>
      _AttendanceByDateChartPanelState();
}

class _AttendanceByDateChartPanelState
    extends State<_AttendanceByDateChartPanel> {
  String selectedActivity = 'Todas';
  String selectedMonth = DateFormat('yyyy-MM').format(DateTime.now());

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _activitiesStream(),
      builder: (context, activitySnap) {
        if (activitySnap.hasError) {
          return const _EmptyData('No se pudieron cargar las actividades.');
        }
        if (!activitySnap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        final activities = activitySnap.data!.docs;
        if (activities.isEmpty) {
          return const _EmptyData('No hay actividades registradas.');
        }

        Query<Map<String, dynamic>> attendanceQuery = db.collection(
          'asistencias',
        );
        if (selectedMonth != 'Todos') {
          attendanceQuery = attendanceQuery
              .where(
                'activityDate',
                isGreaterThanOrEqualTo: '$selectedMonth-01',
              )
              .where('activityDate', isLessThanOrEqualTo: '$selectedMonth-31');
        }
        return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: appServices.watch('chart:$selectedMonth', attendanceQuery),
          builder: (context, chartSnap) {
            if (chartSnap.hasError) {
              return const _EmptyData('No se pudo cargar la asistencia.');
            }
            if (!chartSnap.hasData) {
              return const Center(child: CircularProgressIndicator());
            }

            final data = _loadAttendanceByDateData(
              activities: activities,
              attendanceDocs: chartSnap.data!.docs,
            );
            if (data.activityNames.isEmpty) {
              return const _EmptyData('Aún no hay asistencias registradas.');
            }

            if (selectedActivity != 'Todas' &&
                !data.activityNames.contains(selectedActivity)) {
              selectedActivity = 'Todas';
            }

            final groups = data.groupsFor(
              selectedActivity: selectedActivity,
              selectedMonth: selectedMonth,
            );
            final mobile = MediaQuery.of(context).size.width < 700;
            final visibleActivityNames = data.visibleActivityNamesFor(
              selectedActivity: selectedActivity,
              groups: groups,
            );

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    SizedBox(
                      width: mobile ? double.infinity : 300,
                      child: DropdownButtonFormField<String>(
                        initialValue: selectedActivity,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Actividad',
                          prefixIcon: Icon(Icons.event_available_outlined),
                        ),
                        items: [
                          const DropdownMenuItem(
                            value: 'Todas',
                            child: Text('Todas'),
                          ),
                          ...data.activityNames.map(
                            (name) => DropdownMenuItem(
                              value: name,
                              child: Text(
                                data.labels[name] ?? name,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        ],
                        onChanged: (value) {
                          if (value == null) return;
                          setState(() => selectedActivity = value);
                        },
                      ),
                    ),
                    SizedBox(
                      width: mobile ? double.infinity : 240,
                      child: DropdownButtonFormField<String>(
                        initialValue: selectedMonth,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Mes',
                          prefixIcon: Icon(Icons.calendar_month_outlined),
                        ),
                        items: [
                          const DropdownMenuItem(
                            value: 'Todos',
                            child: Text('Todos'),
                          ),
                          if (selectedMonth != 'Todos' &&
                              !data.monthOptions.any(
                                (m) => m.key == selectedMonth,
                              ))
                            DropdownMenuItem(
                              value: selectedMonth,
                              child: Text(
                                _formatDashboardMonth(
                                  parseDate('$selectedMonth-01')!,
                                ),
                              ),
                            ),
                          ...data.monthOptions.map(
                            (month) => DropdownMenuItem(
                              value: month.key,
                              child: Text(month.label),
                            ),
                          ),
                        ],
                        onChanged: (value) {
                          if (value == null) return;
                          setState(() => selectedMonth = value);
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                if (groups.isEmpty)
                  const _EmptyData(
                    'No hay asistencias para los filtros seleccionados.',
                  )
                else
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        height: mobile ? 280 : 320,
                        width: double.infinity,
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            final preferredWidth =
                                groups.length *
                                (visibleActivityNames.length * 22.0 + 56);
                            final chartWidth =
                                preferredWidth < constraints.maxWidth
                                ? constraints.maxWidth
                                : preferredWidth;
                            return Scrollbar(
                              child: SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: SizedBox(
                                  width: chartWidth,
                                  height: double.infinity,
                                  child: _GroupedAttendanceChart(
                                    groups: groups,
                                    activityNames: visibleActivityNames,
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 12),
                      _AttendanceChartLegend(
                        activityNames: visibleActivityNames,
                        labels: data.labels,
                      ),
                      ExpansionTile(
                        title: const Text('Ver datos del gráfico'),
                        children: [
                          for (final group in groups)
                            ListTile(
                              title: Text(group.label),
                              subtitle: Text(
                                group.countsByActivity.entries
                                    .map(
                                      (entry) =>
                                          '${data.labels[entry.key] ?? entry.key}: ${entry.value}',
                                    )
                                    .join(' · '),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
              ],
            );
          },
        );
      },
    );
  }
}

class _AttendanceByDateData {
  final List<String> activityNames;
  final Map<String, String> labels;
  final List<_AttendanceMonthOption> monthOptions;
  final List<_AttendanceDateGroup> groups;

  const _AttendanceByDateData({
    required this.activityNames,
    this.labels = const {},
    required this.monthOptions,
    required this.groups,
  });

  List<_AttendanceDateGroup> groupsFor({
    required String selectedActivity,
    required String selectedMonth,
  }) {
    final filtered = <_AttendanceDateGroup>[];
    for (final group in groups) {
      if (selectedMonth != 'Todos' &&
          DateFormat('yyyy-MM').format(group.date) != selectedMonth) {
        continue;
      }

      if (selectedActivity == 'Todas') {
        filtered.add(group);
        continue;
      }

      final count = group.countsByActivity[selectedActivity] ?? 0;
      if (count == 0) continue;
      filtered.add(
        _AttendanceDateGroup(
          date: group.date,
          label: group.label,
          countsByActivity: {selectedActivity: count},
        ),
      );
    }
    return filtered;
  }

  List<String> visibleActivityNamesFor({
    required String selectedActivity,
    required List<_AttendanceDateGroup> groups,
  }) {
    if (selectedActivity != 'Todas') return [selectedActivity];
    final names =
        groups
            .expand((group) => group.countsByActivity.keys)
            .where((name) => activityNames.contains(name))
            .toSet()
            .toList()
          ..sort();
    return names;
  }
}

class _AttendanceMonthOption {
  final String key;
  final String label;

  const _AttendanceMonthOption({required this.key, required this.label});
}

class _AttendanceDateGroup {
  final DateTime date;
  final String label;
  final Map<String, int> countsByActivity;

  const _AttendanceDateGroup({
    required this.date,
    required this.label,
    required this.countsByActivity,
  });
}

_AttendanceByDateData _loadAttendanceByDateData({
  required List<QueryDocumentSnapshot<Map<String, dynamic>>> activities,
  required List<QueryDocumentSnapshot<Map<String, dynamic>>> attendanceDocs,
}) {
  final activityById = <String, QueryDocumentSnapshot<Map<String, dynamic>>>{};

  for (final activity in activities) {
    final name = safeString(activity.data(), 'nombre', 'Actividad').trim();
    if (name.isEmpty) continue;
    activityById[activity.id] = activity;
  }

  if (activityById.isEmpty) {
    return const _AttendanceByDateData(
      activityNames: [],
      monthOptions: [],
      groups: [],
    );
  }

  final catalogActivityNames = activityById.keys.toList();
  final labels = {
    for (final activity in activityById.values)
      activity.id:
          '${safeString(activity.data(), 'nombre')} · ${_formatAnyDate(activity.data()['fecha'])}',
  };
  final catalogMonths = <String, DateTime>{};

  for (final activity in activityById.values) {
    final date = _extractDate(activity.data()['fecha']);
    if (date == null) continue;
    final normalizedMonth = DateTime(date.year, date.month);
    catalogMonths[DateFormat('yyyy-MM').format(normalizedMonth)] =
        normalizedMonth;
  }

  final monthOptions =
      catalogMonths.entries
          .map(
            (entry) => _AttendanceMonthOption(
              key: entry.key,
              label: _formatDashboardMonth(entry.value),
            ),
          )
          .toList()
        ..sort((a, b) => a.key.compareTo(b.key));

  final grouped = <String, _MutableAttendanceDateGroup>{};
  for (final attendance in _uniqueAttendance(attendanceDocs)) {
    final data = attendance.data();
    if (data['attended'] != true) continue;
    final activityId = safeString(data, 'activityId');
    final activity = activityById[activityId];
    if (activity == null) continue;

    final activityData = activity.data();
    final date = _extractDate(activityData['fecha']);
    if (date == null) continue;

    final normalizedDate = DateTime(date.year, date.month, date.day);
    final key = DateFormat('yyyy-MM-dd').format(normalizedDate);
    final name = activityId;

    final bucket = grouped.putIfAbsent(
      key,
      () => _MutableAttendanceDateGroup(
        date: normalizedDate,
        label: DateFormat('dd/MM').format(normalizedDate),
      ),
    );
    bucket.countsByActivity[name] = (bucket.countsByActivity[name] ?? 0) + 1;
  }

  final groups =
      grouped.values
          .map(
            (group) => _AttendanceDateGroup(
              date: group.date,
              label: group.label,
              countsByActivity: Map.unmodifiable(group.countsByActivity),
            ),
          )
          .toList()
        ..sort((a, b) => a.date.compareTo(b.date));
  return _AttendanceByDateData(
    activityNames: catalogActivityNames,
    labels: labels,
    monthOptions: monthOptions,
    groups: groups,
  );
}

String _formatDashboardMonth(DateTime date) {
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
  return '${months[date.month - 1]} ${date.year}';
}

class _MutableAttendanceDateGroup {
  final DateTime date;
  final String label;
  final Map<String, int> countsByActivity = {};

  _MutableAttendanceDateGroup({required this.date, required this.label});
}

class _GroupedAttendanceChart extends StatelessWidget {
  final List<_AttendanceDateGroup> groups;
  final List<String> activityNames;

  const _GroupedAttendanceChart({
    required this.groups,
    required this.activityNames,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _GroupedAttendanceChartPainter(
        groups: groups,
        activityNames: activityNames,
      ),
    );
  }
}

class _GroupedAttendanceChartPainter extends CustomPainter {
  final List<_AttendanceDateGroup> groups;
  final List<String> activityNames;

  const _GroupedAttendanceChartPainter({
    required this.groups,
    required this.activityNames,
  });

  static const _palette = [
    Color(0xFF4F46E5),
    Color(0xFF059669),
    Color(0xFFD97706),
    Color(0xFF2563EB),
    Color(0xFFDB2777),
    Color(0xFF7C3AED),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    if (groups.isEmpty || activityNames.isEmpty) return;

    final axisPaint = Paint()
      ..color = const Color(0xFFE5E7EB)
      ..strokeWidth = 1;
    final gridPaint = Paint()
      ..color = const Color(0xFFF1F5F9)
      ..strokeWidth = 1;

    const left = 42.0;
    const right = 14.0;
    const top = 18.0;
    const bottom = 48.0;
    final chartWidth = size.width - left - right;
    final chartHeight = size.height - top - bottom;
    if (chartWidth <= 0 || chartHeight <= 0) return;

    final visibleActivities = activityNames.toList();
    if (visibleActivities.isEmpty) return;

    final maxValue = groups
        .expand(
          (group) => visibleActivities.map(
            (name) => group.countsByActivity[name] ?? 0,
          ),
        )
        .fold<int>(0, (max, value) => value > max ? value : max);
    final effectiveMax = maxValue <= 0 ? 1 : maxValue;
    final step = (effectiveMax / 4).ceil().clamp(1, effectiveMax).toInt();
    final yMax = ((effectiveMax / step).ceil() * step).clamp(1, 999999).toInt();

    for (var value = 0; value <= yMax; value += step) {
      final y = top + chartHeight - (value / yMax) * chartHeight;
      canvas.drawLine(
        Offset(left, y),
        Offset(size.width - right, y),
        gridPaint,
      );
      _drawText(
        canvas,
        '$value',
        Offset(0, y - 8),
        width: left - 8,
        style: const TextStyle(
          color: Color(0xFF6B7280),
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
        align: TextAlign.right,
      );
    }

    canvas.drawLine(
      Offset(left, top),
      Offset(left, top + chartHeight),
      axisPaint,
    );
    canvas.drawLine(
      Offset(left, top + chartHeight),
      Offset(size.width - right, top + chartHeight),
      axisPaint,
    );

    final groupWidth = chartWidth / groups.length;
    final barGap = visibleActivities.length == 1 ? 0.0 : 3.0;
    final barsWidth = groupWidth * .68;
    final barWidth =
        ((barsWidth - barGap * (visibleActivities.length - 1)) /
                visibleActivities.length)
            .clamp(4.0, 24.0)
            .toDouble();

    for (var groupIndex = 0; groupIndex < groups.length; groupIndex++) {
      final group = groups[groupIndex];
      final groupStart = left + groupIndex * groupWidth;
      final barsStart =
          groupStart +
          (groupWidth -
                  (barWidth * visibleActivities.length) -
                  barGap * (visibleActivities.length - 1)) /
              2;

      for (
        var activityIndex = 0;
        activityIndex < visibleActivities.length;
        activityIndex++
      ) {
        final activity = visibleActivities[activityIndex];
        final value = group.countsByActivity[activity] ?? 0;
        if (value == 0) continue;

        final barHeight = (value / yMax) * chartHeight;
        final x = barsStart + activityIndex * (barWidth + barGap);
        final y = top + chartHeight - barHeight;
        final rect = RRect.fromRectAndRadius(
          Rect.fromLTWH(x, y, barWidth, barHeight),
          const Radius.circular(5),
        );
        final paint = Paint()
          ..color = _palette[activityIndex % _palette.length];
        canvas.drawRRect(rect, paint);

        if (barHeight > 16 || value < 100) {
          _drawText(
            canvas,
            '$value',
            Offset(x - 8, y - 16),
            width: barWidth + 16,
            style: const TextStyle(
              color: Color(0xFF111827),
              fontSize: 10,
              fontWeight: FontWeight.w800,
            ),
            align: TextAlign.center,
          );
        }
      }

      _drawText(
        canvas,
        group.label,
        Offset(groupStart, top + chartHeight + 12),
        width: groupWidth,
        style: const TextStyle(
          color: Color(0xFF6B7280),
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
        align: TextAlign.center,
      );
    }
  }

  void _drawText(
    Canvas canvas,
    String text,
    Offset offset, {
    required double width,
    required TextStyle style,
    TextAlign align = TextAlign.left,
  }) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textAlign: align,
      textDirection: ui.TextDirection.ltr,
      maxLines: 1,
      ellipsis: '...',
    )..layout(maxWidth: width);
    painter.paint(canvas, offset);
  }

  @override
  bool shouldRepaint(covariant _GroupedAttendanceChartPainter oldDelegate) {
    return oldDelegate.groups != groups ||
        oldDelegate.activityNames != activityNames;
  }
}

class _AttendanceChartLegend extends StatelessWidget {
  final List<String> activityNames;

  final Map<String, String> labels;
  const _AttendanceChartLegend({
    required this.activityNames,
    this.labels = const {},
  });

  static const _palette = _GroupedAttendanceChartPainter._palette;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 12,
      runSpacing: 8,
      children: activityNames.toList().asMap().entries.map((entry) {
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                color: _palette[entry.key % _palette.length],
                borderRadius: BorderRadius.circular(3),
              ),
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                labels[entry.value] ?? entry.value,
                style: const TextStyle(
                  color: Color(0xFF4B5563),
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        );
      }).toList(),
    );
  }
}

class _ActivityStatusPanel extends StatelessWidget {
  const _ActivityStatusPanel();

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _activitiesStream(),
      builder: (context, snap) {
        if (snap.hasError) {
          return const _EmptyData('No se pudieron cargar las actividades.');
        }
        if (!snap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final docs = snap.data!.docs
            .where((doc) => doc.data()['archived'] != true)
            .toList();
        final counts = {
          'Activas': docs.where((d) => d.data()['estado'] == 'activa').length,
          'Programadas': docs
              .where((d) => d.data()['estado'] == 'programada')
              .length,
          'Cerradas': docs.where((d) => d.data()['estado'] == 'cerrada').length,
        };
        if (docs.isEmpty) {
          return const _EmptyData('No hay actividades registradas.');
        }
        return Column(
          children: [
            for (final entry in counts.entries)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        entry.key,
                        style: const TextStyle(color: JVTheme.muted),
                      ),
                    ),
                    Text(
                      '${entry.value}',
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}

class _RecentActivitiesPanel extends StatelessWidget {
  const _RecentActivitiesPanel();

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _activitiesStream(),
      builder: (context, snap) {
        if (snap.hasError) {
          return const _EmptyData('No se pudieron cargar las actividades.');
        }
        if (!snap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final docs = _sortActivitiesByProximity(
          snap.data!.docs.where((doc) => doc.data()['archived'] != true),
        ).take(5).toList();
        if (docs.isEmpty) {
          return const _EmptyData('No hay actividades registradas.');
        }

        return Column(
          children: docs.map((d) {
            final data = d.data();
            return ListTile(
              onTap: () =>
                  context.push('/actividades/${Uri.encodeComponent(d.id)}'),
              contentPadding: EdgeInsets.zero,
              leading: CircleAvatar(
                backgroundColor: const Color(0xFFEDE6FF),
                child: Icon(
                  Icons.event_note,
                  color: _activityStatusColor(safeString(data, 'estado')),
                ),
              ),
              title: Text(
                safeString(data, 'nombre', 'Actividad'),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                '${_formatAnyDate(data["fecha"])} · ${_activityStatusLabel(safeString(data, "estado", "programada"))}',
              ),
              trailing: const Icon(
                Icons.chevron_right,
                size: 18,
                color: JVTheme.muted,
              ),
            );
          }).toList(),
        );
      },
    );
  }
}

class _AttendanceByActivityPanel extends StatelessWidget {
  const _AttendanceByActivityPanel();

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _activitiesStream(),
      builder: (context, actSnap) {
        if (actSnap.hasError) {
          return const _EmptyData('No se pudieron cargar las actividades.');
        }
        if (!actSnap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final acts =
            (actSnap.data!.docs.toList()..sort(
                  (a, b) => _formatAnyDate(
                    b.data()['fecha'],
                  ).compareTo(_formatAnyDate(a.data()['fecha'])),
                ))
                .take(10)
                .toList();
        if (acts.isEmpty) {
          return const _EmptyData('No hay actividades registradas.');
        }

        return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: appServices.watch(
            'summary:${acts.map((d) => d.id).join(',')}',
            db
                .collection('asistencias')
                .where('activityId', whereIn: acts.map((d) => d.id).toList()),
          ),
          builder: (context, sumSnap) {
            if (sumSnap.hasError) {
              return const _EmptyData('No se pudo cargar la asistencia.');
            }
            if (!sumSnap.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final list = _loadActivityAttendanceSummaries(
              acts,
              sumSnap.data!.docs,
            );
            if (list.isEmpty) {
              return const _EmptyData('Aún no hay asistencias registradas.');
            }

            return Column(
              children: list.map((e) {
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        e.activityName,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 8),
                      LinearProgressIndicator(
                        value: e.total == 0 ? 0 : e.attended / e.total,
                        minHeight: 12,
                        borderRadius: BorderRadius.circular(99),
                      ),
                      const SizedBox(height: 6),
                      Text('${e.attended}/${e.total} registros'),
                    ],
                  ),
                );
              }).toList(),
            );
          },
        );
      },
    );
  }
}

class _ActivityAttendanceSummary {
  final String activityName;
  final int attended;
  final int total;

  _ActivityAttendanceSummary({
    required this.activityName,
    required this.attended,
    required this.total,
  });
}

List<_ActivityAttendanceSummary> _loadActivityAttendanceSummaries(
  List<QueryDocumentSnapshot<Map<String, dynamic>>> acts,
  List<QueryDocumentSnapshot<Map<String, dynamic>>> attendanceDocs,
) {
  final totalsByActivity = <String, int>{};
  final attendedByActivity = <String, int>{};

  for (final doc in _uniqueAttendance(attendanceDocs)) {
    final data = doc.data();
    final activityId = safeString(data, 'activityId');
    if (activityId.isEmpty) continue;
    totalsByActivity[activityId] = (totalsByActivity[activityId] ?? 0) + 1;
    if (data['attended'] == true) {
      attendedByActivity[activityId] =
          (attendedByActivity[activityId] ?? 0) + 1;
    }
  }

  final out = <_ActivityAttendanceSummary>[];
  for (final act in acts) {
    out.add(
      _ActivityAttendanceSummary(
        activityName: safeString(act.data(), 'nombre', 'Actividad'),
        attended: attendedByActivity[act.id] ?? 0,
        total: totalsByActivity[act.id] ?? 0,
      ),
    );
  }
  out.sort((a, b) => b.attended.compareTo(a.attended));
  return out;
}

class _Panel extends StatelessWidget {
  final String title;
  final Widget child;
  final String? eyebrow;

  const _Panel({required this.title, required this.child, this.eyebrow});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (eyebrow != null) ...[
              Text(
                eyebrow!,
                style: const TextStyle(
                  color: Color(0xFF6B7280),
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
            ],
            Text(
              title,
              style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 16),
            child,
          ],
        ),
      ),
    );
  }
}

class _EmptyData extends StatelessWidget {
  final String message;

  const _EmptyData(this.message);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 12),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: const Color(0xFFF3F4F6),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(Icons.info_outline, color: Color(0xFF6B7280)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(color: Color(0xFF6B7280)),
            ),
          ),
        ],
      ),
    );
  }
}

class _RoleLockedCard extends StatelessWidget {
  final String message;

  const _RoleLockedCard({required this.message});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          ),
        ),
      ),
    );
  }
}
