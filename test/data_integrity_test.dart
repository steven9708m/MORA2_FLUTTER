import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grupo_juvenil_morados/core/validation.dart';
import 'package:grupo_juvenil_morados/data/app_services.dart';

void main() {
  test(
    'focus includes only five recent open activities, not future or closed ones',
    () async {
      final db = FakeFirebaseFirestore();
      for (var day = 1; day <= 10; day++) {
        await db.doc('actividades/a$day').set({
          'fecha': Timestamp.fromDate(DateTime.utc(2026, 9, day)),
          'estado': 'activa',
          'archived': false,
        });
      }
      await db.doc('actividades/closed').set({
        'fecha': Timestamp.fromDate(DateTime.utc(2026, 9, 10)),
        'estado': 'cerrada',
      });
      await db.doc('actividades/archived').set({
        'fecha': Timestamp.fromDate(DateTime.utc(2026, 9, 10)),
        'estado': 'activa',
        'archived': true,
      });
      await db.doc('actividades/future').set({
        'fecha': Timestamp.fromDate(DateTime.utc(2026, 9, 11)),
        'estado': 'activa',
      });
      await db.doc('actividades/old').set({
        'fecha': Timestamp.fromDate(DateTime.utc(2026, 8, 1)),
        'estado': 'activa',
      });
      final docs = (await db.collection('actividades').get()).docs;
      expect(
        DashboardRepository.recentOpenActivities(
          docs,
          now: DateTime(2026, 9, 10),
        ).map((d) => d.id),
        ['a10', 'a9', 'a8', 'a7', 'a6'],
      );
      expect(
        DashboardRepository.recentOpenActivities(docs, now: DateTime(2027)),
        isEmpty,
      );
    },
  );
  test(
    'pending attendance counts distinct current youth and both boolean answers',
    () async {
      final db = FakeFirebaseFirestore();
      for (final record in [
        ('one', 'a', 'y1', true, false),
        ('duplicate', 'a', 'y1', false, false),
        ('two', 'a', 'y2', false, false),
        ('archived', 'a', 'y3', true, true),
        ('unknown', 'a', 'removed-youth', true, false),
        ('other-activity', 'b', 'y3', true, false),
      ]) {
        await db.doc('asistencias/${record.$1}').set({
          'activityId': record.$2,
          'jovenId': record.$3,
          'attended': record.$4,
          'archived': record.$5,
        });
      }
      await db.doc('asistencias/invalid').set({
        'activityId': 'a',
        'jovenId': 'y3',
        'attended': 'true',
      });
      final docs = (await db.collection('asistencias').get()).docs;
      expect(
        DashboardRepository.pendingCounts(['a', 'b'], ['y1', 'y2', 'y3'], docs),
        {'a': 1, 'b': 2},
      );
      expect(DashboardRepository.pendingCounts(['a'], [], docs), {'a': 0});
      expect(DashboardRepository.pendingCounts(['a'], ['y3'], docs), {'a': 1});
    },
  );
  test(
    'dashboard counts exclude archives and scope leader ownership',
    () async {
      final db = FakeFirebaseFirestore();
      for (final collection in ['jovenes', 'reportes']) {
        await db.collection(collection).add({
          'leaderId': 'one',
          'archived': false,
        });
        await db.collection(collection).add({
          'leaderId': 'two',
          'archived': false,
        });
        await db.collection(collection).add({
          'leaderId': 'one',
          'archived': true,
        });
      }
      await db.doc('leaders/one').set({'status': 'activo'});
      await db.doc('leaders/two').set({'status': 'inactivo'});
      final repository = DashboardRepository(db);
      expect(await repository.counts(uid: 'one', admin: false), {
        'Jóvenes': 1,
        'Reportes': 1,
      });
      expect(await repository.counts(uid: 'one', admin: true), {
        'Jóvenes': 2,
        'Reportes': 2,
        'Líderes activos': 1,
      });
    },
  );
  test('dates reject overflow and future births; age changes on birthday', () {
    expect(parseDate('2026-02-31'), isNull);
    expect(parseDate('2026-13-01'), isNull);
    expect(parseDate('2024-02-29'), DateTime(2024, 2, 29));
    expect(
      validateBirthDate('2027-01-01', now: DateTime(2026, 9, 5)),
      isNotNull,
    );
    expect(ageOn(DateTime(2008, 9, 6), DateTime(2026, 9, 5)), 17);
    expect(ageOn(DateTime(2008, 9, 6), DateTime(2026, 9, 6)), 18);
  });
  test(
    'two saves use one document and a stale update cannot overwrite it',
    () async {
      final db = FakeFirebaseFirestore();
      final repository = AttendanceRepository(db);
      final payload = {
        'activityId': 'activity',
        'jovenId': 'young',
        'attended': true,
      };
      await repository.save(payload, expectedVersion: 0);
      await expectLater(
        repository.save({...payload, 'attended': false}, expectedVersion: 0),
        throwsStateError,
      );
      expect((await db.collection('asistencias').get()).size, 1);
      expect(
        (await db.doc('asistencias/activity:young').get()).data()!['attended'],
        true,
      );
      await repository.save({
        ...payload,
        'attended': false,
      }, expectedVersion: 1);
      final saved = (await db.doc('asistencias/activity:young').get()).data()!;
      expect(saved['attended'], false);
      expect(saved['version'], 2);
    },
  );
  test(
    'legacy duplicates keep the latest record separately for each activity',
    () async {
      final db = FakeFirebaseFirestore();
      for (final entry in [
        ('old', 'a', false, 1),
        ('new', 'a', true, 2),
        ('other', 'b', false, 3),
      ]) {
        await db.collection('asistencias').doc(entry.$1).set({
          'activityId': entry.$2,
          'jovenId': 'young',
          'attended': entry.$3,
          'updatedAt': Timestamp.fromMillisecondsSinceEpoch(entry.$4),
        });
      }
      await db.doc('asistencias/archived').set({
        'activityId': 'a',
        'jovenId': 'young',
        'attended': false,
        'archived': true,
        'updatedAt': Timestamp.fromMillisecondsSinceEpoch(4),
      });
      final unique = latestAttendanceDocuments(
        (await db.collection('asistencias').get()).docs,
      );
      expect(unique.length, 2);
      expect(
        unique
            .singleWhere((doc) => doc.data()['activityId'] == 'a')
            .data()['attended'],
        true,
      );
    },
  );
}
