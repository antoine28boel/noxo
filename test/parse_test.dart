import 'package:flutter_test/flutter_test.dart';
import 'package:noxo/life/parse.dart';
import 'package:noxo/life/tasks.dart';

void main() {
  // Monday 21 December 2026, 10:00.
  final now = DateTime(2026, 12, 21, 10);

  test('day and time', () {
    final p = parseTask('Appeler le garage demain 9h', now);
    expect(p.title, 'Appeler le garage');
    expect(p.day, DateTime(2026, 12, 22));
    expect(p.minutes, 9 * 60);
    expect(p.repeat.repeats, isFalse);
  });

  test('weekly on several days with minutes', () {
    final p = parseTask('Sport chaque lundi et jeudi à 18h30', now);
    expect(p.title, 'Sport');
    expect(p.repeat, Recurrence.weekly([1, 4]));
    expect(p.minutes, 18 * 60 + 30);
    expect(p.day, DateTime(2026, 12, 21)); // today, still ahead
  });

  test('daily with a time already past starts tomorrow', () {
    final p = parseTask('Médicaments tous les jours à 8h', now);
    expect(p.title, 'Médicaments');
    expect(p.repeat, const Recurrence.daily());
    expect(p.day, DateTime(2026, 12, 22));
  });

  test('monthly', () {
    final p = parseTask('Payer le loyer le 5 de chaque mois', now);
    expect(p.title, 'Payer le loyer');
    expect(p.repeat, const Recurrence.monthly(5));
    expect(p.day, DateTime(2027, 1, 5));
  });

  test('project tag and weekday', () {
    final p = parseTask('Envoyer le devis #maison vendredi', now);
    expect(p.title, 'Envoyer le devis');
    expect(p.project, 'maison');
    expect(p.day, DateTime(2026, 12, 25));
    expect(p.minutes, isNull);
  });

  test('same weekday means next week', () {
    expect(parseTask('Réunion lundi', now).day, DateTime(2026, 12, 28));
  });

  test('explicit dates', () {
    expect(parseTask('Anniversaire Léa le 3 janvier', now).day, DateTime(2027, 1, 3));
    expect(parseTask('Anniversaire Léa le 3 janvier', now).title, 'Anniversaire Léa');
    expect(parseTask('Vaccin 15/02', now).day, DateTime(2027, 2, 15));
    expect(parseTask('Facture le 28', now).day, DateTime(2026, 12, 28));
  });

  test('relative', () {
    final p = parseTask('Rappeler Paul dans 2 heures', now);
    expect(p.title, 'Rappeler Paul');
    expect(p.day, DateTime(2026, 12, 21));
    expect(p.minutes, 12 * 60);
    expect(parseTask('Réviser dans trois jours', now).day, DateTime(2026, 12, 24));
    expect(parseTask('Sortir les poubelles ce soir', now).minutes, 19 * 60);
    expect(parseTask('Pharmacie après-demain matin', now).day, DateTime(2026, 12, 23));
  });

  test('time alone', () {
    expect(parseTask('Pause à 15h', now).day, DateTime(2026, 12, 21));
    expect(parseTask('Pause à 7h', now).day, DateTime(2026, 12, 22));
  });

  test('plain text keeps numbers', () {
    final p = parseTask('Acheter 3 pommes', now);
    expect(p.title, 'Acheter 3 pommes');
    expect(p.day, isNull);
  });

  test('weekdays', () {
    final p = parseTask('Point équipe en semaine à 9h30', now);
    expect(p.title, 'Point équipe');
    expect(p.repeat, const Recurrence.weekdays());
    expect(p.day, DateTime(2026, 12, 22));
  });

  test('notes, @ markers and short offsets', () {
    final idea = parseTask('#noxo idée : chasse au curseur @lundi', now);
    expect(idea.kind, TaskKind.idea);
    expect(idea.title, 'Chasse au curseur');
    expect(idea.project, 'noxo');
    expect(idea.day, DateTime(2026, 12, 28));
    final q = parseTask('question : quel modèle local ?', now);
    expect(q.kind, TaskKind.question);
    expect(q.title, 'Quel modèle local ?');
    expect(parseTask('Relancer le plombier +3j', now).day, DateTime(2026, 12, 24));
    expect(parseTask('Devis @25/12 14h', now).minutes, 14 * 60);
    expect(parseTask('#maison_neuve', now).title, '');
  });
}
