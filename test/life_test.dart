import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:noxo/life/life_controller.dart';
import 'package:noxo/life/review.dart';
import 'package:noxo/life/tasks.dart';

void main() {
  // Monday 21 December 2026.
  final morning = DateTime(2026, 12, 21, 8);

  group('recurrence', () {
    test('next occurrences', () {
      expect(Recurrence.weekly([1, 4]).nextAfter(DateTime(2026, 12, 21)), DateTime(2026, 12, 24));
      expect(const Recurrence.weekdays().nextAfter(DateTime(2026, 12, 25)), DateTime(2026, 12, 28));
      // The 31st falls on the last day of short months.
      expect(const Recurrence.monthly(31).nextAfter(DateTime(2027, 1, 31)), DateTime(2027, 2, 28));
      expect(Recurrence.weekly([1, 4]).label, 'chaque lundi et jeudi');
    });
  });

  group('LifeStore', () {
    test('a one-off task is done and logged', () {
      final s = LifeStore();
      final t = s.addTask('Courses', morning, day: morning);
      expect(s.dueToday(morning).single.id, t.id);
      s.complete(t.id, morning.add(const Duration(hours: 1)));
      expect(s.dueToday(morning), isEmpty);
      expect(s.doneOn(morning).single.title, 'Courses');
      s.uncomplete(t.id, morning);
      expect(s.dueToday(morning), hasLength(1));
      expect(s.doneOn(morning), isEmpty);
    });

    test('a recurring task moves on when done', () {
      final s = LifeStore();
      final t = s.addTask(
        'Sport',
        morning,
        day: morning,
        minutes: 18 * 60,
        repeat: Recurrence.weekly([1, 4]),
      );
      s.complete(t.id, morning);
      expect(s.tasks[t.id]!.day, DateTime(2026, 12, 24));
      expect(s.tasks[t.id]!.done, isFalse);
      expect(s.doneOn(morning).single.title, 'Sport');
    });

    test('a missed recurring task rolls over instead of piling up', () {
      final s = LifeStore();
      final t = s.addTask(
        'Médicaments',
        morning,
        day: DateTime(2026, 12, 18),
        minutes: 8 * 60,
        repeat: const Recurrence.daily(),
      );
      expect(s.rollOver(morning), isTrue);
      expect(s.tasks[t.id]!.day, DateTime(2026, 12, 21));
      expect(s.overdue(morning), isEmpty);
    });

    test('reminders: due, snoozed, seen', () {
      final s = LifeStore();
      final t = s.addTask('Garage', morning, day: morning, minutes: 9 * 60);
      s.addTask('Plus tard', morning, day: morning, minutes: 15 * 60);
      expect(s.reminders(DateTime(2026, 12, 21, 8, 59)), isEmpty);
      final at9 = DateTime(2026, 12, 21, 9);
      expect(s.reminders(at9).single.id, t.id);
      s.snooze(t.id, at9, const Duration(minutes: 15));
      expect(s.reminders(DateTime(2026, 12, 21, 9, 10)), isEmpty);
      expect(s.reminders(DateTime(2026, 12, 21, 9, 15)), hasLength(1));
      s.dismissReminder(t.id, at9);
      expect(s.reminders(DateTime(2026, 12, 21, 10)), isEmpty);
      // Still to do.
      expect(s.dueToday(at9), hasLength(2));
    });

    test('the next occurrence of a recurring task reminds again', () {
      final s = LifeStore();
      final t = s.addTask(
        'Pilule',
        morning,
        day: morning,
        minutes: 8 * 60,
        repeat: const Recurrence.daily(),
      );
      s.dismissReminder(t.id, morning);
      expect(s.reminders(morning), isEmpty);
      final tomorrow = DateTime(2026, 12, 22, 8);
      s.rollOver(tomorrow);
      expect(s.reminders(tomorrow), hasLength(1));
    });

    test('slip to tomorrow moves one-off tasks only', () {
      final s = LifeStore();
      s.addTask('Lessive', morning, day: morning);
      s.addTask('Vieux', morning, day: DateTime(2026, 12, 19));
      s.addTask('Pilule', morning, day: morning, repeat: const Recurrence.daily());
      expect(s.slipToTomorrow(morning), 2);
      expect(s.dueToday(morning).single.title, 'Pilule');
      expect(s.upcoming(morning).map((t) => t.title), containsAll(['Lessive', 'Vieux']));
    });

    test('project progress, next step and order', () {
      final s = LifeStore();
      final p = s.addProject('Salle de bain', morning);
      final a = s.addTask('Devis', morning, projectId: p.id);
      final b = s.addTask('Choisir carrelage', morning, projectId: p.id);
      s.addTask('Commander', morning, projectId: p.id);
      expect(s.progress(p.id).next!.id, a.id);
      s.complete(a.id, morning);
      expect(s.progress(p.id).percent, 33);
      expect(s.progress(p.id).next!.id, b.id);
      s.moveStep(b.id, morning, 1);
      expect(s.progress(p.id).next!.title, 'Commander');
      // Steps without a date stay out of "un jour".
      expect(s.someday(), isEmpty);
      expect(s.findProject('salle'), isNotNull);
      expect(s.findProject('Salle-de-bain'), isNotNull);
      s.deleteProject(p.id, morning);
      expect(s.activeProjects(), isEmpty);
      expect(s.steps(p.id), isEmpty);
    });

    test('survives a round trip', () {
      final s = LifeStore();
      final p = s.addProject('Site', morning, deadline: DateTime(2027, 1, 15));
      final t = s.addTask(
        'Sport',
        morning,
        day: morning,
        minutes: 1110,
        repeat: Recurrence.weekly([1, 4]),
        projectId: p.id,
      );
      s.complete(t.id, morning);
      final back = LifeStore.fromJson(jsonDecode(jsonEncode(s.toJson())));
      final bt = back.tasks[t.id]!;
      expect(bt.title, 'Sport');
      expect(bt.minutes, 1110);
      expect(bt.repeat, Recurrence.weekly([1, 4]));
      expect(bt.day, DateTime(2026, 12, 24));
      expect(back.projects[p.id]!.deadline, DateTime(2027, 1, 15));
      expect(back.log.single.projectId, p.id);
      expect(LifeStore.fromJson('nope').tasks, isEmpty);
    });

    test('merge keeps the latest change of each item', () {
      final pc = LifeStore();
      final t = pc.addTask('Pain', morning, day: morning);
      final phone = LifeStore.fromJson(jsonDecode(jsonEncode(pc.toJson())));
      phone.complete(t.id, morning.add(const Duration(minutes: 5)));
      phone.addTask('Lait', morning.add(const Duration(minutes: 6)));
      pc.rename(t.id, morning.add(const Duration(minutes: 1)), 'Baguette');
      pc.merge(phone);
      expect(pc.tasks[t.id]!.done, isTrue);
      expect(pc.tasks.values.map((t) => t.title), contains('Lait'));
      expect(pc.log, hasLength(1));
      pc.merge(phone);
      expect(pc.log, hasLength(1));
    });
  });

  group('review', () {
    test('evening review tells what was done, what is left, the projects and tomorrow', () {
      final s = LifeStore();
      final p = s.addProject('Garage', morning);
      final step = s.addTask('Vider', morning, projectId: p.id);
      s.addTask('Ranger', morning, projectId: p.id);
      final c = s.addTask('Courses', morning, day: morning);
      s.addTask('Lessive', morning, day: morning);
      s.addTask('Dentiste', morning, day: DateTime(2026, 12, 22), minutes: 9 * 60);
      s.complete(c.id, morning);
      s.complete(step.id, morning);
      final evening = DateTime(2026, 12, 21, 20);
      expect(
        eveningReview(s, evening),
        'Bonsoir ! 2 tâches bouclées aujourd\'hui : « Courses » et « Vider ». '
        'Il reste « Lessive » : on glisse à demain ? '
        '« Garage » avance : 50 %. Ensuite : Ranger. '
        'Demain : une tâche, dès 09:00 (Dentiste).',
      );
    });

    test('eveningDue once, from 19:00', () {
      expect(eveningDue(DateTime(2026, 12, 21, 18, 59), null), isFalse);
      expect(eveningDue(DateTime(2026, 12, 21, 19), null), isTrue);
      expect(eveningDue(DateTime(2026, 12, 21, 19), '2026-12-21'), isFalse);
    });

    test('project notes: close deadline and stale project', () {
      final s = LifeStore();
      final old = DateTime(2026, 12, 1);
      final p = s.addProject('Site web', old);
      s.addTask('Maquette', old, projectId: p.id);
      s.addProject('Cadeau', morning, deadline: DateTime(2026, 12, 23));
      expect(projectNotes(s, morning), [
        'Projet « Cadeau » : échéance dans 2 jours, 0 % fait.',
        'Projet « Site web » : rien depuis 20 jours. Prochaine étape : Maquette.',
      ]);
    });

    test('labels', () {
      expect(dayLabel(DateTime(2026, 12, 22), morning), 'demain');
      expect(dayLabel(DateTime(2026, 12, 25), morning), 'vendredi');
      expect(dayLabel(DateTime(2027, 1, 15), morning), 'ven. 15 janv. 2027');
      final s = LifeStore();
      final t = s.addTask(
        'Sport',
        morning,
        day: DateTime(2026, 12, 24),
        minutes: 1110,
        repeat: Recurrence.weekly([1, 4]),
      );
      expect(whenLabel(t, morning), 'jeudi 18:30 · chaque lundi et jeudi');
      expect(briefTasks(s, DateTime(2026, 12, 24, 8)), ['18:30 Sport']);
    });
  });

  group('notes and statuses', () {
    test('ideas do not count in progress and come back to review', () {
      final s = LifeStore();
      final old = DateTime(2026, 12, 1);
      final p = s.addProject('Noxo', old);
      s.addTask('Chasse au curseur', old, projectId: p.id, kind: TaskKind.idea);
      s.addTask('Coder', old, projectId: p.id);
      final q = s.addTask('Quel modèle ?', old, kind: TaskKind.question);
      expect(s.progress(p.id).total, 1);
      expect(s.progress(p.id).next!.title, 'Coder');
      expect(s.inbox().single.id, q.id);
      expect(s.someday(), isEmpty);
      expect(s.toReview(morning).map((t) => t.title), ['Chasse au curseur', 'Quel modèle ?']);
      s.keep(q.id, morning);
      expect(s.toReview(morning).single.title, 'Chasse au curseur');
    });

    test('paused projects are left in peace', () {
      final s = LifeStore();
      final p = s.addProject('Site web', DateTime(2026, 12, 1));
      s.addTask('Maquette', DateTime(2026, 12, 1), projectId: p.id);
      expect(projectNotes(s, morning), hasLength(1));
      s.setStatus(p.id, morning, ProjectStatus.paused);
      expect(projectNotes(s, morning), isEmpty);
      final back = LifeStore.fromJson(jsonDecode(jsonEncode(s.toJson())));
      expect(back.projects[p.id]!.status, ProjectStatus.paused);
    });

    test('a #tag creates its project when it does not exist', () {
      final life = LifeController(store: LifeStore(), save: (_) async {}, clock: () => morning);
      expect(life.addFromText('#maison_neuve'), isTrue);
      expect(life.store.activeProjects().single.title, 'maison neuve');
      expect(life.store.tasks, isEmpty);
      life.addFromText('Demander le devis #maison demain 14h');
      final t = life.store.tasks.values.single;
      expect(t.projectId, life.store.activeProjects().single.id);
      expect(t.minutes, 14 * 60);
      expect(life.addFromText('   '), isFalse);
    });
  });
}
