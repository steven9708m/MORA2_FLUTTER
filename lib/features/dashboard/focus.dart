part of '../../app.dart';

class _DashboardFocus extends StatelessWidget {
  final User currentUser;
  final LeaderProfile leader;
  const _DashboardFocus({required this.currentUser, required this.leader});

  @override
  Widget build(BuildContext context) => _Panel(
    title: 'Prioridades',
    child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _activitiesStream(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const _EmptyData('No se pudo cargar la agenda.');
        }
        if (!snapshot.hasData) return const LinearProgressIndicator();
        final now = DateTime.now();
        final today = DateTime(now.year, now.month, now.day);
        final recent = DashboardRepository.recentOpenActivities(
          snapshot.data!.docs,
          now: now,
        );
        final recentIds = recent.map((d) => d.id).toSet();
        final upcoming = _sortActivitiesByProximity(
          snapshot.data!.docs.where((doc) {
            final date = _extractDate(doc.data()['fecha']);
            return date != null &&
                !recentIds.contains(doc.id) &&
                doc.data()['estado'] != 'cerrada' &&
                !DateTime(date.year, date.month, date.day).isBefore(today);
          }),
        );
        final nextStep = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Próximo encuentro',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            if (upcoming.isNotEmpty)
              _FocusActivity(
                activity: upcoming.first,
                detail: _formatRelativeActivityDate(
                  upcoming.first.data()['fecha'],
                ),
                icon: Icons.event_available_outlined,
              )
            else
              const Text(
                'No hay encuentros próximos en la agenda.',
                style: TextStyle(color: JVTheme.muted),
              ),
          ],
        );
        final pendingStep = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Asistencia por completar',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text(
              isAdmin(leader.role)
                  ? 'Hasta 5 actividades abiertas de los últimos 30 días, con la lista actual del grupo.'
                  : 'Hasta 5 actividades abiertas de los últimos 30 días, con tus jóvenes a cargo.',
              style: const TextStyle(fontSize: 12, color: JVTheme.muted),
            ),
            const SizedBox(height: 8),
            if (recent.isEmpty)
              const _EmptyData(
                'No hay actividades abiertas recientes para revisar.',
              )
            else
              _PendingAttendance(
                key: ValueKey(
                  '${currentUser.uid}:${leader.role}:${recent.map((d) => d.id).join(',')}',
                ),
                activities: recent,
                uid: currentUser.uid,
                admin: isAdmin(leader.role),
              ),
          ],
        );
        return LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth >= 720) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 2, child: pendingStep),
                  const SizedBox(width: 28),
                  Expanded(child: nextStep),
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                pendingStep,
                const SizedBox(height: 16),
                const Divider(height: 1),
                const SizedBox(height: 16),
                nextStep,
              ],
            );
          },
        );
      },
    ),
  );
}

class _PendingAttendance extends StatelessWidget {
  final List<QueryDocumentSnapshot<Map<String, dynamic>>> activities;
  final String uid;
  final bool admin;
  const _PendingAttendance({
    super.key,
    required this.activities,
    required this.uid,
    required this.admin,
  });

  @override
  Widget build(BuildContext context) {
    Query<Map<String, dynamic>> youth = db
        .collection('jovenes')
        .where('archived', isEqualTo: false);
    Query<Map<String, dynamic>> attendance = db
        .collection('asistencias')
        .where('activityId', whereIn: activities.map((d) => d.id).toList());
    if (!admin) {
      youth = youth.where('leaderId', isEqualTo: uid);
      attendance = attendance.where('leaderId', isEqualTo: uid);
    }
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: appServices.watch('focus-roster', youth),
      builder: (context, people) {
        if (people.hasError) {
          return const _EmptyData('No se pudieron consultar los jóvenes.');
        }
        if (!people.hasData) return const LinearProgressIndicator();
        if (people.data!.docs.isEmpty) {
          return const _EmptyData(
            'No tienes jóvenes activos para marcar asistencia.',
          );
        }
        return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: appServices.watch('focus-attendance', attendance),
          builder: (context, records) {
            if (records.hasError) {
              return const _EmptyData(
                'No se pudieron comprobar los pendientes.',
              );
            }
            if (!records.hasData) return const LinearProgressIndicator();
            final pending = DashboardRepository.pendingCounts(
              activities.map((d) => d.id),
              people.data!.docs.map((d) => d.id),
              records.data!.docs,
            );
            final incomplete = activities
                .where((d) => pending[d.id]! > 0)
                .toList();
            if (incomplete.isEmpty) {
              return const _EmptyData(
                'Asistencia al día en las actividades revisadas.',
              );
            }
            return Column(
              children: [
                for (final activity in incomplete)
                  _FocusActivity(
                    activity: activity,
                    detail:
                        '${pending[activity.id]} sin marcar · ${_formatAnyDate(activity.data()['fecha'])}',
                    icon: Icons.fact_check_outlined,
                  ),
              ],
            );
          },
        );
      },
    );
  }
}

class _FocusActivity extends StatelessWidget {
  final QueryDocumentSnapshot<Map<String, dynamic>> activity;
  final String detail;
  final IconData icon;
  const _FocusActivity({
    required this.activity,
    required this.detail,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.only(bottom: 6),
    clipBehavior: Clip.antiAlias,
    child: ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 10),
      leading: _SectionIcon(icon),
      title: Text(
        safeString(activity.data(), 'nombre', 'Actividad'),
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      subtitle: Text(detail),
      trailing: const Icon(Icons.chevron_right),
      onTap: () =>
          context.push('/actividades/${Uri.encodeComponent(activity.id)}'),
    ),
  );
}
