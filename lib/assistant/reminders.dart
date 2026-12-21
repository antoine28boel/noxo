// Helpers for reminders: the tool given to the PC's AI to create a task in
// Noxo, dates as the AI or the user write them, the phone notification
// services of Home Assistant. (Tasks themselves are Noxo's own, see lib/life.)

import '../life/tasks.dart';

/// "jour" / "semaine" / "mois" as said by the AI: how the task comes back,
/// starting from [due].
Recurrence repeatFromWord(String? word, DateTime due) => switch (word?.toLowerCase().trim()) {
  'jour' || 'quotidien' || 'chaque jour' => const Recurrence.daily(),
  'semaine' || 'hebdomadaire' || 'chaque semaine' => Recurrence.weekly([due.weekday]),
  'mois' || 'mensuel' || 'chaque mois' => Recurrence.monthly(due.day),
  _ => const Recurrence.none(),
};

/// "2026-11-26 10:00:00", the format of `todo.add_item`'s `due_datetime`.
String haDateTime(DateTime t) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${t.year}-${two(t.month)}-${two(t.day)} ${two(t.hour)}:${two(t.minute)}:00';
}

/// The phone notification services in `/api/services` (`notify.mobile_app_…`
/// first), as "notify.xxx".
List<String> parseNotifyServices(Object? json) {
  if (json is! List) return const [];
  for (final domain in json) {
    if (domain is! Map || domain['domain'] != 'notify') continue;
    final services = domain['services'];
    if (services is! Map) return const [];
    final names = [
      for (final name in services.keys)
        if (name is String && name != 'send_message' && name != 'persistent_notification')
          'notify.$name',
    ];
    names.sort((a, b) {
      final ma = a.startsWith('notify.mobile_app_') ? 0 : 1;
      final mb = b.startsWith('notify.mobile_app_') ? 0 : 1;
      return ma != mb ? ma - mb : a.compareTo(b);
    });
    return names;
  }
  return const [];
}

/// Reads "2026-11-26 10:00" (or with seconds, or ISO) as local time.
DateTime? parseWhen(String text) {
  final t = text.trim().replaceFirst(' ', 'T');
  final parsed = DateTime.tryParse(t);
  if (parsed == null) return null;
  return parsed.isUtc ? parsed.toLocal() : parsed;
}

/// The reminder tool given to the PC's AI.
const reminderToolDefinition = {
  'type': 'function',
  'function': {
    'name': 'creer_rappel',
    'description':
        "Ajoute une tâche dans Noxo. Avec une date et une heure, Noxo la "
        "rappellera sur le PC et le téléphone. Calcule la date à partir de la "
        "date du jour.",
    'parameters': {
      'type': 'object',
      'properties': {
        'texte': {'type': 'string', 'description': 'Ce dont il faut se souvenir'},
        'quand': {
          'type': 'string',
          'description': 'Date et heure, format AAAA-MM-JJ HH:MM (facultatif)',
        },
        'repetition': {
          'type': 'string',
          'enum': ['aucune', 'jour', 'semaine', 'mois'],
        },
      },
      'required': ['texte'],
    },
  },
};

/// What the user types in "Quand ?": "10:00", "demain 9h", "26/11 14:30",
/// "dans 20 min", "dans 2 h". A time already past today means tomorrow.
DateTime? parseFrenchWhen(String text, DateTime now) {
  final t = text.trim().toLowerCase();
  final inMatch = RegExp(r'^dans\s+(\d+)\s*(min|minutes?|h|heures?)$').firstMatch(t);
  if (inMatch != null) {
    final n = int.parse(inMatch.group(1)!);
    final minutes = inMatch.group(2)!.startsWith('m') ? n : n * 60;
    return now.add(Duration(minutes: minutes));
  }
  final m = RegExp(
    r'^(?:(aujourd.hui|demain|apr[eè]s-demain)|(\d{1,2})/(\d{1,2})(?:/(\d{4}))?)?\s*(?:à\s*)?(\d{1,2})\s*(?:h|:)\s*(\d{2})?$',
  ).firstMatch(t);
  if (m == null) return null;
  final hour = int.parse(m.group(5)!);
  final minute = int.tryParse(m.group(6) ?? '') ?? 0;
  if (hour > 23 || minute > 59) return null;
  final word = m.group(1);
  if (m.group(2) != null) {
    final day = int.parse(m.group(2)!);
    final month = int.parse(m.group(3)!);
    var year = int.tryParse(m.group(4) ?? '') ?? now.year;
    var when = DateTime(year, month, day, hour, minute);
    if (m.group(4) == null && when.isBefore(now)) when = DateTime(++year, month, day, hour, minute);
    if (when.month != month) return null;
    return when;
  }
  final shift = switch (word) {
    'demain' => 1,
    final w? when w.startsWith('apr') => 2,
    _ => 0,
  };
  var when = DateTime(now.year, now.month, now.day + shift, hour, minute);
  if (word == null && !when.isAfter(now)) when = when.add(const Duration(days: 1));
  return when;
}
