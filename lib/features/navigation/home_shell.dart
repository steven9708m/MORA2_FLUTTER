part of '../../app.dart';

enum _Section {
  dashboard(
    'dashboard',
    'Inicio',
    'Revisa tus pendientes y el próximo encuentro.',
    Icons.home_outlined,
    Icons.home_rounded,
  ),
  youth(
    'jovenes',
    'Jóvenes',
    'Consulta fichas, formación e historial.',
    Icons.groups_outlined,
    Icons.groups_rounded,
  ),
  activities(
    'actividades',
    'Actividades',
    'Consulta la agenda y toma asistencia.',
    Icons.event_note_outlined,
    Icons.event_note_rounded,
  ),
  records(
    'registros',
    'Registros',
    'Anota visitas, acuerdos o seguimientos.',
    Icons.list_alt_outlined,
    Icons.list_alt_rounded,
  ),
  reports(
    'reportes',
    'Reportes',
    'Resume la asistencia y las observaciones de la semana.',
    Icons.bar_chart_outlined,
    Icons.bar_chart_rounded,
  ),
  leaders(
    'lideres',
    'Líderes',
    'Administra perfiles, zonas y accesos.',
    Icons.manage_accounts_outlined,
    Icons.manage_accounts_rounded,
  ),
  settings(
    'configuracion',
    'Configuración',
    'Consulta tu perfil, tu zona y tus permisos.',
    Icons.settings_outlined,
    Icons.settings_rounded,
  );

  const _Section(
    this.path,
    this.title,
    this.summary,
    this.icon,
    this.selectedIcon,
  );

  final String path;
  final String title;
  final String summary;
  final IconData icon;
  final IconData selectedIcon;

  String get location => '/$path';

  static List<_Section> available(LeaderProfile leader) => [
    for (final section in values)
      if (section != leaders || isAdmin(leader.role)) section,
  ];

  String instructions(LeaderProfile leader) => switch (this) {
    dashboard =>
      'Abre una actividad pendiente para completar su asistencia o elige una sección del menú.',
    youth =>
      isAdmin(leader.role)
          ? 'Busca por nombre o filtra por líder. Pulsa «Ver historial» para consultar su asistencia.'
          : 'Busca a tus jóvenes por nombre. Pulsa «Ver historial» para consultar su asistencia.',
    activities =>
      isAdmin(leader.role)
          ? 'Crea encuentros y abre una actividad para marcar o revisar asistencia. Puedes elegir un líder o una zona en los filtros.'
          : 'Abre una actividad para marcar o revisar la asistencia de los jóvenes a tu cargo.',
    records =>
      'Pulsa «Nuevo registro» para guardar una nota con título y descripción.',
    reports =>
      'Pulsa «Nuevo reporte» para guardar la semana, el total de asistentes y tus observaciones.',
    leaders =>
      'Usa «Nuevo líder» para crear un perfil. En las opciones de cada líder puedes editar su estado o enviarle el acceso.',
    settings =>
      'Revisa qué información puedes consultar con tu cuenta. Desde aquí también puedes cerrar sesión.',
  };
}

class HomeShell extends StatelessWidget {
  final User currentUser;
  final LeaderProfile leader;
  final String section;

  const HomeShell({
    super.key,
    required this.currentUser,
    required this.leader,
    this.section = 'dashboard',
  });

  Widget _page(_Section current) => switch (current) {
    _Section.dashboard => DashboardPage(
      currentUser: currentUser,
      leader: leader,
    ),
    _Section.youth => JovenesPage(currentUser: currentUser, leader: leader),
    _Section.activities => ActividadesPage(
      currentUser: currentUser,
      leader: leader,
    ),
    _Section.records => RegistrosPage(currentUser: currentUser, leader: leader),
    _Section.reports => ReportesPage(currentUser: currentUser, leader: leader),
    _Section.leaders => LeadersPage(currentUser: currentUser, leader: leader),
    _Section.settings => ConfiguracionPage(
      currentUser: currentUser,
      leader: leader,
    ),
  };

  @override
  Widget build(BuildContext context) {
    final items = _Section.available(leader);
    final current = items.where((item) => item.path == section).firstOrNull;
    final width = MediaQuery.sizeOf(context).width;
    final desktop = width >= 1000;
    const shortcuts = [_Section.dashboard, _Section.youth, _Section.activities];
    final active = current == null ? -1 : shortcuts.indexOf(current);
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;

    void select(_Section item) => context.go(item.location);
    Widget menu({required bool inDrawer}) => _SectionMenu(
      items: items,
      current: current,
      leader: leader,
      showDescriptions: inDrawer || width >= 1320,
      onSelect: (item) {
        if (inDrawer) Navigator.of(context).pop();
        select(item);
      },
    );

    return Scaffold(
      backgroundColor: JVTheme.background,
      appBar: AppBar(
        titleSpacing: desktop ? 24 : 4,
        shape: const Border(bottom: BorderSide(color: JVTheme.border)),
        leading: desktop
            ? null
            : Builder(
                builder: (context) => IconButton(
                  tooltip: 'Abrir menú',
                  onPressed: Scaffold.of(context).openDrawer,
                  icon: const Icon(Icons.menu_rounded),
                ),
              ),
        title: Text(
          current?.title ?? 'JV Líderes',
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          IconButton(
            tooltip: 'Guía de secciones',
            onPressed: () => _showSectionGuide(context, leader: leader),
            icon: const Icon(Icons.help_outline_rounded),
          ),
          const SizedBox(width: 6),
        ],
      ),
      drawer: desktop
          ? null
          : Drawer(
              backgroundColor: JVTheme.surface,
              child: menu(inDrawer: true),
            ),
      bottomNavigationBar: desktop || keyboardOpen
          ? null
          : Builder(
              builder: (context) => NavigationBar(
                selectedIndex: active < 0 ? shortcuts.length : active,
                onDestinationSelected: (index) {
                  if (index == shortcuts.length) {
                    Scaffold.of(context).openDrawer();
                  } else {
                    select(shortcuts[index]);
                  }
                },
                destinations: [
                  for (final item in shortcuts)
                    NavigationDestination(
                      icon: Icon(item.icon),
                      selectedIcon: Icon(item.selectedIcon),
                      label: item.title,
                    ),
                  const NavigationDestination(
                    icon: Icon(Icons.menu),
                    label: 'Más',
                  ),
                ],
              ),
            ),
      body: Row(
        children: [
          if (desktop)
            Container(
              width: width >= 1320 ? 256 : 208,
              decoration: const BoxDecoration(
                color: JVTheme.surface,
                border: Border(right: BorderSide(color: JVTheme.border)),
              ),
              child: menu(inDrawer: false),
            ),
          Expanded(
            child: SafeArea(
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  desktop ? 24 : 12,
                  desktop ? 22 : 12,
                  desktop ? 24 : 12,
                  12,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1440),
                    child: SizedBox.expand(
                      child: current == null
                          ? _SectionUnavailable(
                              message: section == _Section.leaders.path
                                  ? 'Esta sección está reservada para administradores.'
                                  : 'La sección que buscas no está disponible.',
                            )
                          : _page(current),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionMenu extends StatelessWidget {
  final List<_Section> items;
  final _Section? current;
  final LeaderProfile leader;
  final bool showDescriptions;
  final ValueChanged<_Section> onSelect;

  const _SectionMenu({
    required this.items,
    required this.current,
    required this.leader,
    required this.showDescriptions,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final subtext = [
      isAdmin(leader.role) ? 'Administrador' : 'Líder',
      if (leader.zone.isNotEmpty) leader.zone,
    ].join(' · ');
    return Material(
      type: MaterialType.transparency,
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(12, 18, 12, 16),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 2, 8, 18),
              child: Row(
                children: [
                  const _SectionIcon(Icons.groups_rounded),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'JV Líderes',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            for (final item in items) ...[
              if (item == _Section.leaders || item == _Section.settings)
                const Divider(height: 18),
              Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 2,
                  ),
                  minLeadingWidth: 24,
                  horizontalTitleGap: 10,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  selected: current == item,
                  selectedTileColor: JVTheme.accentSurface,
                  selectedColor: JVTheme.primary,
                  leading: Icon(
                    current == item ? item.selectedIcon : item.icon,
                    size: 21,
                  ),
                  title: Text(
                    item.title,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                    ),
                  ),
                  subtitle: showDescriptions
                      ? Text(
                          item.summary,
                          style: const TextStyle(
                            color: JVTheme.muted,
                            fontSize: 12,
                            height: 1.25,
                          ),
                        )
                      : null,
                  onTap: () => onSelect(item),
                ),
              ),
            ],
            const Divider(height: 22),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 9),
              horizontalTitleGap: 9,
              leading: const Icon(Icons.account_circle_outlined),
              title: Text(
                leader.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(subtext),
            ),
            TextButton.icon(
              onPressed: () => auth.signOut(),
              icon: const Icon(Icons.logout_rounded, size: 18),
              label: const Text('Cerrar sesión'),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionIcon extends StatelessWidget {
  final IconData icon;

  const _SectionIcon(this.icon);

  @override
  Widget build(BuildContext context) => Container(
    width: 38,
    height: 38,
    decoration: BoxDecoration(
      color: JVTheme.accentSurface,
      borderRadius: BorderRadius.circular(10),
    ),
    child: Icon(icon, color: JVTheme.primary, size: 21),
  );
}

class _SectionIntro extends StatelessWidget {
  final _Section section;
  final LeaderProfile leader;

  const _SectionIntro(this.section, this.leader);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _SectionIcon(section.icon),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    section.summary,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    section.instructions(leader),
                    style: const TextStyle(color: JVTheme.muted, height: 1.35),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

void _showSectionGuide(BuildContext context, {required LeaderProfile leader}) {
  showDialog<_Section>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Guía de secciones'),
      scrollable: true,
      content: SizedBox(
        width: 460,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final item in _Section.available(leader))
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: _SectionIcon(item.icon),
                title: Text(
                  item.title,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text('${item.summary}\n${item.instructions(leader)}'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => Navigator.of(dialogContext).pop(item),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text('Cerrar'),
        ),
      ],
    ),
  ).then((item) {
    if (item != null && context.mounted) context.go(item.location);
  });
}

class _SectionUnavailable extends StatelessWidget {
  final String message;

  const _SectionUnavailable({required this.message});

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(message, textAlign: TextAlign.center),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: () => context.go(_Section.dashboard.location),
            child: const Text('Volver a inicio'),
          ),
        ],
      ),
    ),
  );
}
