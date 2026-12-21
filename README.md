# Noxo

Noxo est un petit hibou qui vit sur le bureau Windows : il se perche sur les
fenêtres, vole de l'une à l'autre, suit la souris du regard et s'endort quand
tu t'absentes. À terme, il deviendra l'assistant de vie (brief du jour,
agenda, budget Actual) relié à Home Assistant.

## Installer

1. Onglet **Actions** du dépôt → dernier run **Build Windows** réussi (pour la TV : voir **Noxo TV** plus bas).
2. Télécharger l'artefact **noxo-windows** et le dézipper.
3. Lancer `noxo.exe`.

Noxo apparaît en haut de l'écran et va se poser. Son icône est près de
l'horloge (clic gauche ou droit) :

- **Mode sage** / **Mode espiègle**
- **Nichoir (mode travail)** — aussi par **clic droit sur Noxo** (et clic
  droit sur l'île pour l'en sortir) : Noxo s'installe en haut au centre de
  l'écran, dans une petite île noire où l'on ne voit que ses yeux. Un clic
  sur l'île l'appelle (elle s'agrandit, il écoute) ; un second clic le renvoie.
  L'île se **déplace en la faisant glisser** le long du haut de l'écran ou
  du bas (au-dessus de la barre des tâches) ; Noxo retient sa place. Quand la
  souris approche, elle **se rétracte en un fin trait** et laisse passer les
  clics ; survoler le trait une demi-seconde la fait revenir.
- **Ouvrir Noxo** (ou double-clic sur Noxo, clic sur l'île) : panneau
  Discuter · Suivi · Musique · Maison · Agenda · Tâches · Projets · Budget
- **Rappeler Noxo** : le fait revenir près de la souris (quitte le mode travail)
- **Lancer au démarrage de Windows**
- **Quitter**

## Ce qu'il sait faire

- Se percher sur la barre de titre de la fenêtre active (jamais sur les
  boutons réduire / agrandir / fermer).
- Être emporté quand la fenêtre bouge ; s'envoler si on la secoue.
- Tomber puis s'envoler quand sa fenêtre est fermée, réduite, agrandie ou
  recouverte ; se poser sur la barre des tâches.
- Suivre le curseur du regard, cligner des yeux, respirer.
- Se laisser attraper et lancer à la souris.
- Fermer les yeux de plaisir quand on le caresse (curseur sur sa tête).
- S'endormir après 2 min (sage) ou 4 min (espiègle) d'inactivité.
- Disparaître pendant un jeu ou une vidéo en plein écran.
- Ne jamais voler le focus clavier ; les clics passent à travers lui,
  sauf sur son corps.

| | Sage | Espiègle |
|---|---|---|
| Change de place | toutes les 45 s à 2 min | toutes les 8 à 25 s |
| Suit la fenêtre active | non | oui, le plus souvent |

## Tâches et projets

Stockés sur le PC, sans Home Assistant, utilisables hors ligne.

- **Saisie en phrase** : « Appeler le garage demain 9h », « Sport chaque
  lundi et jeudi 18h30 », « Loyer le 5 de chaque mois », « Rappeler Paul dans
  2 heures », « Devis #maison vendredi » (`#` = projet). Noxo affiche ce qu'il
  a compris avant l'ajout.
- **Tâches** : en retard, aujourd'hui, à venir, un jour ; récurrence (jour,
  semaine, jours choisis, mois) ; une occurrence manquée ne s'accumule pas.
- **Projets** : étapes ordonnées, avancement en %, prochaine étape,
  échéance ; Noxo signale une échéance proche ou un projet qui stagne
  (7 jours sans avancer).
- **Notes** : « idée : … », « question : … », « ressource : … » ; un
  `#projet` inconnu est créé ; idées et questions intactes depuis 14 jours
  reviennent dans « À revoir ». Statut de projet : en cours, à venir, en pause.
- **Rappels** : à l'heure dite, Noxo vole vers la fenêtre active, tape à la
  vitre, fait les cent pas et montre le rappel dans son menu (point ambré sur
  l'île en mode travail) ; notification Windows (Fait / Dans 10 min) et, si
  réglé, sur le téléphone via Home Assistant.
- **Célébration** quand une tâche est cochée.
- **Brief du matin** avec les tâches du jour et les alertes projets (même
  sans Home Assistant) ; **bilan du soir** dès 19 h : fait, reste (bouton
  « Glisser le reste à demain »), avancée des projets, demain.

## Développement

```bash
flutter pub get
flutter test          # comportement de Noxo (sans Windows)
flutter run -d windows
```

- `lib/noxo/brain.dart` : comportement (états, vol, perchage, sommeil).
- `lib/noxo/owl_painter.dart` : dessin de Noxo (style A).
- `lib/win/win_desktop.dart` : accès aux fenêtres Windows (Win32).
- `lib/main.dart` : fenêtre transparente, icône de notification, réglages.
- `lib/tv/` : Noxo TV, l'écran d'accueil de la TV (voir plus bas).

## Noxo TV (Google TV / Android TV)

Noxo devient l'écran d'accueil de la TV : Noxo et son mot du jour à gauche,
et à droite des rangées de tuiles pilotées à la télécommande :

- **Favoris** : apps (Jellyfin, YouTube…) et sites (Cinepulse…), plus
  Home Assistant et les réglages ;
- **Maison** : scènes et scripts de Home Assistant, lancés d'un clic ;
- **Aujourd'hui** : agenda et tâches (comme sur Windows) ;
- **Applications** : toutes les apps de la TV, sans pub ni recommandations.

Noxo suit du regard la tuile sélectionnée et s'endort si on oublie la
télécommande. Tout se règle dans la tuile **Réglages** (adresse et jeton
Home Assistant, favoris, actions affichées, navigateur pour les sites).

Compilation : workflow **Build TV** (`.github/workflows/build-tv.yml`),
sur un push de `release` ou d'une branche `feat/tv-*`, ou via « Run
workflow ». Installation depuis le PC (ADB, débogage activé sur la TV) :

```powershell
.\tools\install-tv.ps1 -Tv 192.168.1.50
```

Pour que Noxo remplace l'accueil Google TV, désactiver le launcher d'origine
(réversible avec `pm enable`) :

```powershell
adb shell pm disable-user --user 0 com.google.android.apps.tv.launcherx
```
