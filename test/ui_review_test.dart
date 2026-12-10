import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:grupo_juvenil_morados/app.dart';
import 'package:grupo_juvenil_morados/app_theme.dart';
import 'package:grupo_juvenil_morados/data/app_services.dart';
import 'package:grupo_juvenil_morados/ui/async_editor.dart';
import 'package:grupo_juvenil_morados/ui/data_export_dialog.dart';

class _User extends Fake implements User {
  @override
  String get uid => 'admin';
  @override
  String get email => 'admin@example.com';
}

class _Auth extends Fake implements FirebaseAuth {
  @override
  User get currentUser => _User();
  @override
  Stream<User?> authStateChanges() => Stream.value(currentUser);
}

class _Functions extends Fake implements FirebaseFunctions {}

class _RestoringServices extends AppServices {
  _RestoringServices(AppServices services)
    : super(
        auth: services.auth,
        firestore: services.firestore,
        functions: services.functions,
      );

  @override
  Future<void> restoreYouth(String id, {String? leaderId}) async {
    await firestore.doc('jovenes/$id').update({
      'archived': false,
      if (leaderId != null) 'leaderId': leaderId,
    });
  }
}

Widget host(Widget child) => MaterialApp(
  debugShowCheckedModeBanner: false,
  theme: JVTheme.light,
  locale: const Locale('es'),
  supportedLocales: const [Locale('es')],
  localizationsDelegates: GlobalMaterialLocalizations.delegates,
  home: child,
);

Future<void> seed() async {
  final db = FakeFirebaseFirestore();
  appServices = AppServices(
    auth: _Auth(),
    firestore: db,
    functions: _Functions(),
  );
  await db.doc('leaders/admin').set({
    'name': 'María López',
    'email': 'admin@example.com',
    'role': 'admin',
    'status': 'activo',
    'zone': 'Zona 1',
  });
  for (var i = 0; i < 30; i++) {
    await db.collection('jovenes').doc('young-$i').set({
      'nombre': 'Joven ${i.toString().padLeft(2, '0')}',
      'searchName': 'joven ${i.toString().padLeft(2, '0')}',
      'edad': 18,
      'telefono': '6000-0000',
      'leaderId': 'admin',
      'leaderName': 'María López',
      'fechaNacimiento': Timestamp.fromDate(DateTime.utc(2008, 1, 1)),
      'createdAt': Timestamp.fromMillisecondsSinceEpoch(i),
      'archived': false,
      'claseNuevo': false,
      'claseDoctrina': false,
      'claseMaestro': false,
      'claseLiderazgo': false,
      'bautismo': false,
    });
  }
  final now = DateTime.now();
  final activityDate = DateTime.utc(now.year, now.month, now.day);
  await db.doc('actividades/activity').set({
    'nombre': 'Encuentro juvenil',
    'descripcion': 'Una tarde para compartir y crecer juntos.',
    'fecha': Timestamp.fromDate(activityDate),
    'estado': 'activa',
    'archived': false,
  });
  await db.doc('asistencias/activity:young-0').set({
    'activityId': 'activity',
    'jovenId': 'young-0',
    'leaderId': 'admin',
    'activityDate': activityDate.toIso8601String().substring(0, 10),
    'attended': true,
    'archived': false,
  });
}

Future<void> screenshot(WidgetTester tester, String name) async {
  if (!const bool.fromEnvironment('SAVE_REVIEW_SCREENSHOTS')) return;
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(const ValueKey('capture')),
  );
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    final file = File('.verification/screens/$name.png');
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes!.buffer.asUint8List());
    image.dispose();
  });
}

void main() {
  testWidgets(
    'section guide explains the leader workflow and opens a section',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await seed();
      await appServices.firestore.doc('leaders/admin').update({
        'role': 'leader',
      });
      await tester.pumpWidget(
        const RepaintBoundary(key: ValueKey('capture'), child: JVApp()),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Guía de secciones'));
      await tester.pumpAndSettle();
      final guide = find.byType(AlertDialog);
      Finder guideText(String label) =>
          find.descendant(of: guide, matching: find.text(label));
      expect(guideText('Líderes'), findsNothing);
      expect(
        find.textContaining('Anota visitas, acuerdos o seguimientos.'),
        findsOneWidget,
      );
      await tester.ensureVisible(guideText('Reportes'));
      await tester.tap(guideText('Reportes'));
      await tester.pumpAndSettle();
      expect(find.byType(ReportesPage), findsOneWidget);
      expect(find.textContaining('el total de asistentes'), findsOneWidget);
      final router = GoRouter.of(tester.element(find.byType(HomeShell)));
      router.go('/lideres');
      await tester.pumpAndSettle();
      expect(
        find.text('Esta sección está reservada para administradores.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Volver a inicio'));
      await tester.pumpAndSettle();
      expect(find.byType(DashboardPage), findsOneWidget);
      router.go('/jovenes/young-0');
      await tester.pumpAndSettle();
      expect(find.text('Joven 00'), findsOneWidget);
      await tester.tap(find.byTooltip('Volver a jóvenes'));
      await tester.pumpAndSettle();
      expect(find.byType(JovenesPage), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );

  for (final width in [360.0, 1200.0]) {
    testWidgets('login recovery validates its own email at width $width', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      String? resetEmail;
      await tester.pumpWidget(
        RepaintBoundary(
          key: const ValueKey('capture'),
          child: host(
            LoginPage(resetPassword: (email) async => resetEmail = email),
          ),
        ),
      );
      await tester.pumpAndSettle();
      if (width >= 860 &&
          const bool.fromEnvironment('SAVE_REVIEW_SCREENSHOTS')) {
        await tester.runAsync(
          () => precacheImage(
            const AssetImage('assets/images/login_background.jpeg'),
            tester.element(find.byType(LoginPage)),
          ),
        );
        await tester.pumpAndSettle();
      }
      await screenshot(tester, 'login-${width.toInt()}');
      await tester.tap(find.text('Olvidé mi contraseña'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Enviar instrucciones'));
      await tester.pumpAndSettle();
      expect(resetEmail, isNull);
      expect(find.text('Escribe un correo válido.'), findsOneWidget);
      await tester.enterText(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextFormField),
        ),
        ' ana@example.com ',
      );
      await tester.tap(find.text('Enviar instrucciones'));
      await tester.pumpAndSettle();
      expect(resetEmail, 'ana@example.com');
      expect(find.textContaining('recibirás instrucciones'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('admin mobile lists keep details and actions usable', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await seed();
    await appServices.firestore.doc('leaders/second').set({
      'name': 'Ana Pérez',
      'email': 'ana@example.com',
      'role': 'leader',
      'status': 'inactivo',
      'zone': 'Zona 2',
    });
    await appServices.firestore.doc('reportes/report').set({
      'fecha': Timestamp.fromDate(DateTime.utc(2026, 10, 1)),
      'semana': 'Semana 1',
      'asistencia': 12,
      'observaciones': 'Visita al grupo',
      'leaderId': 'admin',
      'archived': false,
      'createdAt': Timestamp.now(),
    });
    await tester.pumpWidget(
      const RepaintBoundary(key: ValueKey('capture'), child: JVApp()),
    );
    await tester.pumpAndSettle();
    final router = GoRouter.of(tester.element(find.byType(HomeShell)));

    router.go('/lideres');
    await tester.pumpAndSettle();
    expect(find.text('Ana Pérez'), findsOneWidget);
    expect(find.text('Inactivo'), findsOneWidget);
    expect(find.byTooltip('Opciones de Ana Pérez'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await screenshot(tester, 'leaders-400');
    await tester.tap(find.byTooltip('Opciones de Ana Pérez'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Editar líder y estado'));
    await tester.pumpAndSettle();
    expect(find.text('Editar líder'), findsOneWidget);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();

    router.go('/reportes');
    await tester.pumpAndSettle();
    expect(find.text('Nuevo reporte'), findsOneWidget);
    expect(find.text('Reporte · 2026-10-01'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await screenshot(tester, 'reports-400');
    await tester.tap(find.byTooltip('Opciones de Reporte · 2026-10-01'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Editar'));
    await tester.pumpAndSettle();
    expect(find.text('Editar reporte'), findsOneWidget);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();

    router.go('/configuracion');
    await tester.pumpAndSettle();
    expect(find.byType(ConfiguracionPage), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Cerrar sesión'), 300);
    await tester.pumpAndSettle();
    expect(find.text('Cerrar sesión'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await screenshot(tester, 'settings-400');
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets('activity filters can be reset after an empty search', (
    tester,
  ) async {
    await seed();
    await tester.pumpWidget(const JVApp());
    await tester.pumpAndSettle();
    GoRouter.of(tester.element(find.byType(HomeShell))).go('/actividades');
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'sin coincidencias');
    await tester.pumpAndSettle();
    expect(find.text('0 actividades'), findsOneWidget);
    await tester.tap(find.text('Limpiar filtros'));
    await tester.pumpAndSettle();
    expect(find.text('1 actividad'), findsWidgets);
    expect(
      tester.widget<TextField>(find.byType(TextField).first).controller!.text,
      isEmpty,
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets('youth search offers a way back from no results', (tester) async {
    await seed();
    await tester.pumpWidget(const JVApp());
    await tester.pumpAndSettle();
    GoRouter.of(tester.element(find.byType(HomeShell))).go('/jovenes');
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'nadie');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('No hay jóvenes para estos filtros.'), findsOneWidget);
    await tester.tap(find.text('Limpiar filtros'));
    await tester.pumpAndSettle();
    expect(find.text('Joven 29'), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byType(TextField).first).controller!.text,
      isEmpty,
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  for (final (role, width) in [('leader', 360.0), ('admin', 1440.0)]) {
    testWidgets('$role can find and restore an archived young person', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await seed();
      appServices = _RestoringServices(appServices);
      final db = appServices.firestore;
      await db.doc('leaders/admin').update({'role': role});
      await db.doc('leaders/former').set({
        'name': 'Líder anterior',
        'status': 'inactivo',
      });
      final young = db.doc('jovenes/young-29');
      await young.update({
        'archived': true,
        if (role == 'admin') 'leaderId': 'former',
      });
      await db.doc('jovenes/young-28').update({
        'archived': true,
        'leaderId': 'former',
      });

      await tester.pumpWidget(const JVApp());
      await tester.pumpAndSettle();
      GoRouter.of(tester.element(find.byType(HomeShell))).go('/jovenes');
      await tester.pumpAndSettle();
      expect(find.text('Joven 29'), findsNothing);
      await tester.tap(find.text('Archivados'));
      await tester.pumpAndSettle();
      expect(find.text('Joven 29'), findsOneWidget);
      expect(
        find.text('Joven 28'),
        role == 'admin' ? findsOneWidget : findsNothing,
      );

      await tester.enterText(find.byType(TextField), 'joven 29');
      await tester.pumpAndSettle(const Duration(milliseconds: 350));
      expect(find.text('Joven 28'), findsNothing);
      await tester.tap(find.text('Recuperar').hitTestable());
      await tester.pumpAndSettle();
      expect(find.text('Recuperar joven'), findsOneWidget);
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect((await young.get()).data()!['archived'], isTrue);

      await tester.tap(find.text('Recuperar').hitTestable());
      await tester.pumpAndSettle();
      final dialog = find.byType(AsyncEditor);
      final confirm = find.descendant(
        of: dialog,
        matching: find.text('Recuperar'),
      );
      if (role == 'admin') {
        await tester.tap(confirm);
        await tester.pumpAndSettle();
        expect(find.text('Selecciona un líder activo.'), findsOneWidget);
        await tester.tap(
          find.descendant(of: dialog, matching: find.text('Líder responsable')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('María López').last);
        await tester.pumpAndSettle();
      }
      await tester.tap(confirm);
      await tester.pumpAndSettle();
      expect(find.text('Joven recuperado.'), findsOneWidget);
      expect(find.text('Joven 29'), findsNothing);
      final restored = (await young.get()).data()!;
      expect(restored['archived'], isFalse);
      expect(restored['leaderId'], 'admin');
      await tester.tap(find.text('Activos'));
      await tester.pumpAndSettle();
      expect(find.text('Joven 29'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    });
  }

  for (final role in ['admin', 'leader']) {
    testWidgets('mobile navigation and attendance filters work for $role', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await seed();
      await appServices.firestore.doc('leaders/admin').update({'role': role});
      await appServices.firestore.doc('asistencias/activity:young-1').set({
        'activityId': 'activity',
        'jovenId': 'young-1',
        'leaderId': 'admin',
        'attended': false,
        'archived': false,
      });
      await tester.pumpWidget(const JVApp());
      await tester.pumpAndSettle();
      final navigation = find.byType(NavigationBar);
      await tester.tap(
        find.descendant(of: navigation, matching: find.text('Jóvenes')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(JovenesPage), findsOneWidget);
      await tester.tap(
        find.descendant(of: navigation, matching: find.text('Más')),
      );
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(Drawer),
          matching: find.text('Líderes'),
        ),
        role == 'admin' ? findsOneWidget : findsNothing,
      );
      await tester.tap(
        find.descendant(
          of: find.byType(Drawer),
          matching: find.text('Reportes'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(ReportesPage), findsOneWidget);
      final router = GoRouter.of(tester.element(find.byType(HomeShell)));
      router.go('/actividades/activity');
      await tester.pumpAndSettle();
      await tester.tap(find.text('28 pendientes'));
      await tester.pumpAndSettle();
      expect(find.text('Mostrando 28 de 30 jóvenes'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Joven 00');
      await tester.pumpAndSettle();
      expect(find.text('Mostrando 0 de 30 jóvenes'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(
              find.ancestor(
                of: find.text('Presentes visibles (0)'),
                matching: find.byWidgetPredicate(
                  (widget) => widget is FilledButton,
                ),
              ),
            )
            .onPressed,
        isNull,
      );
      await tester.tap(find.byTooltip('Limpiar búsqueda'));
      await tester.pumpAndSettle();
      expect(find.text('Mostrando 28 de 30 jóvenes'), findsOneWidget);
      await tester.tap(find.text('1 ausentes'));
      await tester.pumpAndSettle();
      expect(find.text('Mostrando 1 de 30 jóvenes'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Joven 01');
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Presentes visibles (1)'));
      await tester.tap(find.text('Presentes visibles (1)'));
      await tester.pumpAndSettle();
      expect(find.text('Marcar 1 jóvenes como presentes'), findsOneWidget);
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Limpiar filtros'));
      await tester.tap(find.text('Limpiar filtros'));
      await tester.pumpAndSettle();
      expect(find.text('Mostrando 30 de 30 jóvenes'), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        isEmpty,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    });
  }

  testWidgets(
    'exports are available for activities, reports, records and leaders',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await seed();
      for (final collection in ['registros', 'reportes']) {
        await appServices.firestore.collection(collection).doc('one').set({
          'titulo': 'Registro',
          'fecha': Timestamp.now(),
          'semana': 'Semana 1',
          'leaderId': 'admin',
          'archived': false,
          'createdAt': Timestamp.now(),
        });
      }
      await tester.pumpWidget(const JVApp());
      await tester.pumpAndSettle();
      final router = GoRouter.of(tester.element(find.byType(HomeShell)));
      for (final entry in {
        'actividades': 'activities',
        'registros': 'records',
        'reportes': 'reports',
        'lideres': 'leaders',
      }.entries) {
        router.go('/${entry.key}');
        await tester.pumpAndSettle();
        await tester.tap(find.text('Exportar Excel'));
        await tester.pumpAndSettle();
        if (entry.key == 'actividades') {
          expect(find.text('Reporte de asistencia'), findsOneWidget);
          await tester.tap(find.text('Listado de actividades'));
          await tester.pumpAndSettle();
        }
        final dialog = tester.widget<DataExportDialog>(
          find.byType(DataExportDialog),
        );
        expect(dialog.type.name, entry.value);
        final rows = await dialog.load();
        expect(rows, hasLength(1));
        if (['records', 'reports'].contains(entry.value)) {
          expect(rows.single['leaderName'], 'María López');
        }
        await tester.tap(find.text('Cancelar'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );
  testWidgets('youth export honors leader ownership and name search', (
    tester,
  ) async {
    await seed();
    await appServices.firestore.doc('leaders/admin').update({'role': 'leader'});
    await appServices.firestore.doc('jovenes/other').set({
      'nombre': 'Joven 01 ajeno',
      'searchName': 'joven 01 ajeno',
      'leaderId': 'other',
      'archived': false,
      'createdAt': Timestamp.now(),
    });
    await tester.pumpWidget(const JVApp());
    await tester.pumpAndSettle();
    GoRouter.of(tester.element(find.byType(HomeShell))).go('/jovenes');
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Joven 0');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Exportar Excel'));
    await tester.pumpAndSettle();
    final dialog = tester.widget<DataExportDialog>(
      find.byType(DataExportDialog),
    );
    expect(dialog.scope, contains('Mis jóvenes'));
    expect(dialog.scope, contains('joven 0'));
    final rows = await dialog.load();
    expect(rows, hasLength(10));
    expect(rows.every((r) => r['leaderId'] == 'admin'), isTrue);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });
  testWidgets(
    'leader pending counts update live and exclude another leader roster',
    (tester) async {
      await seed();
      final db = appServices.firestore;
      await db.doc('leaders/admin').update({'role': 'leader'});
      await db.doc('jovenes/other').set({
        'leaderId': 'other',
        'archived': false,
      });
      await tester.pumpWidget(const JVApp());
      await tester.pumpAndSettle();
      expect(find.textContaining('29 sin marcar'), findsOneWidget);
      await db.doc('asistencias/activity:young-1').set({
        'activityId': 'activity',
        'jovenId': 'young-1',
        'leaderId': 'admin',
        'attended': false,
      });
      await tester.pumpAndSettle();
      expect(find.textContaining('28 sin marcar'), findsOneWidget);
      await db.doc('asistencias/activity:young-0').update({'archived': true});
      await tester.pumpAndSettle();
      expect(find.textContaining('29 sin marcar'), findsOneWidget);
      await db.doc('actividades/activity').update({'estado': 'cerrada'});
      await tester.pumpAndSettle();
      expect(find.textContaining('sin marcar'), findsNothing);
      expect(
        find.text('No hay actividades abiertas recientes para revisar.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );
  test(
    'shared queries distinguish different filters under the same key',
    () async {
      await seed();
      final db = appServices.firestore;
      final owned = appServices.watch(
        'people',
        db.collection('jovenes').where('leaderId', isEqualTo: 'admin'),
      );
      final other = appServices.watch(
        'people',
        db.collection('jovenes').where('leaderId', isEqualTo: 'other'),
      );
      final results = await Future.wait([owned.first, other.first]);
      expect(results[0].size, 30);
      expect(results[1].size, 0);
    },
  );
  setUpAll(() async {
    const fontPath = String.fromEnvironment('REVIEW_FONT_PATH');
    if (fontPath.isEmpty) return;
    final font = FontLoader('Roboto')
      ..addFont(
        File(
          fontPath,
        ).readAsBytes().then((bytes) => ByteData.sublistView(bytes)),
      );
    await font.load();
    // Flutter's test binding uses Ahem for component defaults. Substitute the
    // same real font only for optional human-review captures.
    final defaults = FontLoader('Ahem')
      ..addFont(
        File(
          fontPath,
        ).readAsBytes().then((bytes) => ByteData.sublistView(bytes)),
      );
    await defaults.load();
    final icons = FontLoader('MaterialIcons')
      ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await icons.load();
  });
  testWidgets(
    'login preserves password spaces and blocks duplicate submissions',
    (tester) async {
      final pending = Completer<void>();
      var calls = 0;
      String? password;
      await tester.pumpWidget(
        host(
          LoginPage(
            signIn: (email, pass) {
              calls++;
              password = pass;
              return pending.future;
            },
          ),
        ),
      );
      await tester.enterText(
        find.byType(TextFormField).at(0),
        'ana@example.com',
      );
      await tester.enterText(find.byType(TextFormField).at(1), ' password ');
      await tester.ensureVisible(find.text('Entrar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Entrar'));
      await tester.pump();
      expect(calls, 1);
      expect(password, ' password ');
      expect(
        tester
            .widget<FilledButton>(
              find.byWidgetPredicate((w) => w is FilledButton),
            )
            .onPressed,
        isNull,
      );
      pending.complete();
      await tester.pumpAndSettle();
    },
  );
  testWidgets('failed editor retains input and supports a successful retry', (
    tester,
  ) async {
    final controller = TextEditingController(text: 'Conservar este texto');
    addTearDown(controller.dispose);
    var attempts = 0;
    await tester.pumpWidget(
      host(
        Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showDialog<String>(
                context: context,
                builder: (_) => AsyncEditor(
                  title: 'Reporte',
                  formKey: GlobalKey<FormState>(),
                  content: TextFormField(controller: controller),
                  errorMessage: (_) => 'Error recuperable',
                  onSave: () async {
                    attempts++;
                    if (attempts == 1) throw StateError('offline');
                    return 'Guardado';
                  },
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
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(find.text('Error recuperable'), findsOneWidget);
    expect(controller.text, 'Conservar este texto');
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(find.byType(AsyncEditor), findsNothing);
  });
  for (final width in [360.0, 768.0, 1440.0]) {
    testWidgets('leader dashboard stays useful at width $width', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await seed();
      await appServices.firestore.doc('leaders/admin').update({
        'role': 'leader',
      });
      await tester.pumpWidget(const JVApp());
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Líderes activos'), findsNothing);
      expect(find.text('Participación del grupo'), findsNothing);
      await tester.ensureVisible(find.textContaining('29 sin marcar'));
      expect(find.textContaining('29 sin marcar'), findsOneWidget);
      await tester.tap(find.textContaining('29 sin marcar'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<AsistenciaPage>(find.byType(AsistenciaPage)).activityId,
        'activity',
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    });
    testWidgets('dashboard and youth adapt at width $width', (tester) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await seed();
      await tester.pumpWidget(
        const RepaintBoundary(key: ValueKey('capture'), child: JVApp()),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Accesos rápidos'), findsNothing);
      expect(find.byTooltip('Actualizar indicadores'), findsOneWidget);
      await tester.tap(find.text('Ver actividades'));
      await tester.pumpAndSettle();
      expect(find.byType(ActividadesPage), findsOneWidget);
      await screenshot(tester, 'activities-${width.toInt()}');
      await tester.ensureVisible(
        find.byTooltip('Opciones de Encuentro juvenil'),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Opciones de Encuentro juvenil'));
      await tester.pumpAndSettle();
      expect(find.text('Archivar'), findsOneWidget);
      await tester.tap(find.text('Editar'));
      await tester.pumpAndSettle();
      expect(find.text('Editar actividad'), findsOneWidget);
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      GoRouter.of(tester.element(find.byType(HomeShell))).go('/dashboard');
      await tester.pumpAndSettle();
      await screenshot(tester, 'dashboard-${width.toInt()}');
      // Exercise real routes without relying on a particular menu layout.
      final context = tester.element(find.byType(HomeShell));
      final shell = GoRouter.of(context);
      shell.go('/jovenes');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await screenshot(tester, 'youth-${width.toInt()}');
      await tester.tap(find.text('Exportar Excel'));
      await tester.pumpAndSettle();
      final exportDialog = tester.widget<DataExportDialog>(
        find.byType(DataExportDialog),
      );
      expect(await exportDialog.load(), hasLength(30));
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      final personMenu = find.byTooltip('Opciones de Joven 29');
      expect(personMenu.hitTestable(), findsOneWidget);
      await tester.tap(personMenu);
      await tester.pumpAndSettle();
      expect(find.text('Archivar'), findsOneWidget);
      await tester.tap(find.text('Editar'));
      await tester.pumpAndSettle();
      expect(find.text('Editar joven'), findsOneWidget);
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      await tester.tap(personMenu);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Archivar'));
      await tester.pumpAndSettle();
      expect(find.text('Archivar registro'), findsOneWidget);
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Página 1'), findsOneWidget);
      await tester.tap(find.byTooltip('Página siguiente'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Página 2'), findsOneWidget);
      shell.go('/actividades/activity');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('29 pendientes'), findsOneWidget);
      await screenshot(tester, 'attendance-${width.toInt()}');
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    });
  }
}
