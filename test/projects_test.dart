import 'package:flutter_test/flutter_test.dart';
import 'package:noxo/projects/projects.dart';

void main() {
  // Friday 4 December 2026, 10:00.
  final now = DateTime(2026, 12, 4, 10);

  group('parseCapture', () {
    test('project, kind, text and reminder', () {
      final c = parseCapture('#noxo idée : chasse au curseur @lundi', now);
      expect(c.project, 'noxo');
      expect(c.kind, NoteKind.idea);
      expect(c.text, 'chasse au curseur');
      expect(c.remindAt, DateTime(2026, 12, 7, 9));
    });

    test('kind words, accents optional', () {
      expect(parseCapture('tache : appeler Paul', now).kind, NoteKind.task);
      expect(parseCapture('Question: quel moteur ?', now).kind, NoteKind.question);
      expect(parseCapture('lien : https://x.fr', now).kind, NoteKind.resource);
      // Not a kind word: the text stays whole.
      final c = parseCapture('Note : à relire', now);
      expect(c.kind, NoteKind.idea);
      expect(c.text, 'Note : à relire');
    });

    test('no project goes to the inbox; underscores are spaces', () {
      expect(parseCapture('une idée en vrac', now).project, isNull);
      expect(parseCapture('#maison_neuve tâche : devis', now).project, 'maison neuve');
    });

    test('a word after @ that is not a date stays in the text', () {
      final c = parseCapture('écrire à @paul', now);
      expect(c.remindAt, isNull);
      expect(c.text, 'écrire à @paul');
    });
  });

  group('parseWhen', () {
    test('relative days', () {
      expect(parseWhen('demain', null, null, now), DateTime(2026, 12, 5, 9));
      expect(parseWhen('après-demain', '14', '30', now), DateTime(2026, 12, 6, 14, 30));
      expect(parseWhen('+3j', null, null, now), DateTime(2026, 12, 7, 9));
      expect(parseWhen('+2s', null, null, now), DateTime(2026, 12, 18, 9));
      expect(parseWhen('+1m', null, null, now), DateTime(2027, 1, 4, 9));
    });

    test('weekday: the next one, never today', () {
      expect(parseWhen('vendredi', null, null, now), DateTime(2026, 12, 11, 9));
      expect(parseWhen('samedi', null, null, now), DateTime(2026, 12, 5, 9));
    });

    test('dates: past ones are next year', () {
      expect(parseWhen('25/12', null, null, now), DateTime(2026, 12, 25, 9));
      expect(parseWhen('1/3', null, null, now), DateTime(2027, 3, 1, 9));
      expect(parseWhen('1/3/28', null, null, now), DateTime(2028, 3, 1, 9));
      expect(parseWhen('32/1', null, null, now), isNull);
    });

    test('time only: today, or tomorrow if past', () {
      expect(parseWhen('14h', null, null, now), DateTime(2026, 12, 4, 14));
      expect(parseWhen('8:15', null, null, now), DateTime(2026, 12, 5, 8, 15));
    });

    test('today after the default hour: right away', () {
      expect(parseWhen("aujourd'hui", null, null, now), now);
    });
  });

  group('ProjectBook', () {
    test('capture creates the project once, whatever the case or accents', () {
      final book = ProjectBook();
      final a = book.capture('#Rénovation tâche : devis @demain', now);
      final b = book.capture('#renovation idée : verrière', now);
      expect(a.newProject, isTrue);
      expect(b.newProject, isFalse);
      expect(b.project!.id, a.project!.id);
      expect(book.notesOf(a.project!.id), hasLength(2));
      expect(book.capture('#vide', now).note, isNull);
      expect(book.liveProjects, hasLength(2));
    });

    test('reminders: due, then no longer news once brought', () {
      final book = ProjectBook();
      final n = book.capture('#noxo rappel test @14h', now).note!;
      expect(book.dueReminders(now), isEmpty);
      expect(book.laterToday(now), hasLength(1));
      final later = DateTime(2026, 12, 4, 14, 1);
      expect(book.newReminders(later), hasLength(1));
      book.putNote(n.copyWith(reminded: true, updatedAt: later));
      expect(book.newReminders(later), isEmpty);
      expect(book.dueReminders(later), hasLength(1));
    });

    test('ideas untouched for two weeks come back, until seen', () {
      final book = ProjectBook();
      final n = book.capture('#noxo une vieille idée', now).note!;
      book.capture('#noxo tâche : pas concernée', now);
      final later = now.add(kStaleAfter);
      expect(book.stale(later).map((n) => n.id), [n.id]);
      book.putNote(n.copyWith(reviewedAt: later, updatedAt: later));
      expect(book.stale(later), isEmpty);
    });

    test('finished projects do not bring their ideas back', () {
      final book = ProjectBook();
      final r = book.capture('#ancien une idée', now);
      book.putProject(r.project!.copyWith(status: ProjectStatus.done, updatedAt: now));
      expect(book.stale(now.add(kStaleAfter)), isEmpty);
    });

    test('deleting a project deletes its notes', () {
      final book = ProjectBook();
      final r = book.capture('#jetable une idée', now);
      book.deleteProject(r.project!.id, now);
      expect(book.liveProjects, isEmpty);
      expect(book.liveNotes, isEmpty);
      expect(book.notes, hasLength(1));
    });

    test('json round trip', () {
      final book = ProjectBook();
      book.capture('#noxo question : quel LLM ? @lundi 14h', now);
      final copy = ProjectBook.fromJson(book.toJson());
      final note = copy.liveNotes.single;
      expect(note.kind, NoteKind.question);
      expect(note.text, 'quel LLM ?');
      expect(note.remindAt, DateTime(2026, 12, 7, 14));
      expect(copy.projects[note.projectId]!.name, 'noxo');
    });

    test('merge keeps the latest change of each record', () {
      final pc = ProjectBook();
      final n = pc.capture('#noxo idée', now).note!;
      final phone = ProjectBook.fromJson(pc.toJson());
      final t1 = now.add(const Duration(minutes: 1));
      final t2 = now.add(const Duration(minutes: 2));
      phone.putNote(n.copyWith(text: 'idée revue', updatedAt: t1));
      pc.putNote(n.copyWith(done: true, updatedAt: t2));
      phone.capture('#noxo autre idée', t1);
      pc.merge(phone);
      expect(pc.notes[n.id]!.done, isTrue);
      expect(pc.notes[n.id]!.text, 'idée');
      expect(pc.liveNotes, hasLength(2));
    });
  });
}
