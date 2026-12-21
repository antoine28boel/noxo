import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noxo/assistant/today_panel.dart';
import 'package:noxo/life/life_controller.dart';
import 'package:noxo/life/tasks.dart';

void main() {
  testWidgets('the panel shows its tabs and switches between them', (tester) async {
    tester.view.physicalSize = kPanelSize;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TodayPanel(
            now: DateTime(2026, 11, 15, 9),
            data: null,
            configured: true,
            haUrl: 'https://ha.test',
            onRefresh: () {},
            onClose: () {},
            onSaveSettings: (_, _) async => null,
            onSaveVikunja: (_, _) async => null,
            onSpotifyLogin: (_) async => null,
            onSpotifyLogout: () {},
          ),
        ),
      ),
    );
    for (final label in ['Suivi', 'Musique', 'Maison', 'Agenda', 'Tâches', 'Projets', 'Budget']) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.textContaining('relié à Vikunja'), findsOneWidget);
    await tester.tap(find.text('Maison'));
    await tester.pumpAndSettle();
    expect(find.textContaining('relié à Home Assistant'), findsOneWidget);
    await tester.tap(find.text('Musique'));
    await tester.pumpAndSettle();
    expect(find.textContaining('ni à Spotify'), findsOneWidget);
    await tester.tap(find.text('Budget'));
    await tester.pumpAndSettle();
    expect(find.textContaining('relié à Actual Budget'), findsOneWidget);
  });

  testWidgets('Noxo\'s tasks and projects, with reminders on top', (tester) async {
    final now = DateTime(2026, 12, 21, 20);
    final store = LifeStore();
    final p = store.addProject('Rénover la salle de bain', now, deadline: DateTime(2026, 12, 23));
    store.addTask('Demander trois devis aux artisans du coin', now, projectId: p.id);
    store.addTask('Appeler le garage', now, day: now, minutes: 9 * 60);
    store.addTask('Sport', now, day: now, minutes: 18 * 60, repeat: Recurrence.weekly([1, 4]));
    store.addTask('Lire', now);
    final life = LifeController(store: store, save: (_) async {}, clock: () => now);

    tester.view.physicalSize = kPanelSize;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TodayPanel(
            now: now,
            data: null,
            configured: false,
            haUrl: '',
            life: life,
            showEvening: true,
            startInTasks: true,
            onRefresh: () {},
            onClose: () {},
            onSaveSettings: (_, _) async => null,
            onSaveVikunja: (_, _) async => null,
            onSpotifyLogin: (_) async => null,
            onSpotifyLogout: () {},
          ),
        ),
      ),
    );
    expect(find.text("C'EST L'HEURE · 09:00"), findsOneWidget);
    expect(find.text("C'EST L'HEURE · 18:00"), findsOneWidget);
    expect(find.text('BILAN DU SOIR'), findsOneWidget);

    await tester.tap(find.text('Fait').first);
    await tester.pump();
    expect(find.text("C'EST L'HEURE · 09:00"), findsNothing);
    await tester.tap(find.text('Vu'));
    await tester.pump();
    expect(find.textContaining("C'EST L'HEURE"), findsNothing);

    await tester.enterText(find.byType(TextField).first, 'Pain demain 8h');
    await tester.pump();
    expect(find.text('Compris : demain, à 08:00'), findsOneWidget);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(store.upcoming(now).map((t) => t.title), contains('Pain'));

    await tester.tap(find.text('Projets'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rénover la salle de bain'));
    await tester.pump();
    expect(find.text('Demander trois devis aux artisans du coin'), findsOneWidget);
  });
}
