# Passation — projet Noxo

Document de reprise pour une session Claude Code locale (PC Windows).
Tout ce qui a été décidé jusqu'ici est ici ; le code est sur `main`.

## 1. Préférences de l'utilisateur (à respecter)

- Répondre en français, strictement à ce qui est demandé, sans étapes non
  sollicitées, sans récap final ni disclaimer, réponses courtes.
- Ne pas créer de fichier/document/artifact sans demande explicite.
- **Prévenir avant** toute demande qui dépasserait ~10 % de la session.
- « oui » / « ok » = ne pas développer.

## 2. Vision

Un **assistant de vie** nommé **Noxo**, un hibou :

- résumé de la journée, agenda, gestion financière, tâches ;
- intégré à **Home Assistant** (HA), mais **disponible en permanence, même
  hors ligne**, sur **PC Windows** et **téléphone Android** (vraies apps, pas
  de PWA) ;
- finances via **Actual Budget** (+ liaison bancaire à étudier : GoCardless
  fermé aux nouveaux comptes, voir Enable Banking selon version d'Actual,
  sinon import OFX/CSV) ;
- plus tard : **robot physique** (hibou détachable sur une **perche** qui
  héberge le serveur HA et sert de station de recharge), et dans un « avenir
  fou » un **drone** d'intérieur qui le suit.

### Identité

- Nom : **Noxo** (veille nocturne, veille techno, « déconnexion du cloud » :
  tout tourne en local). Devise possible : « Noxo veille. Tes données dorment
  chez toi. » Mot d'éveil vocal : « Hey Noxo ».
- Style retenu : **A — mignon & arrondi** (façon peluche : plumage brun
  `#8B6B4F`, ventre crème, grands yeux ambrés, joues roses, aigrettes
  arrondies). Le design précis sera retravaillé plus tard.
- Espèce de référence : petit-duc / chevêche (compact, léger → drone).
- Plus tard : un **caractère unique qui évolue**.

## 3. Fonctionnalités à garder en tête (liste validée)

★ = prioritaire (MVP assistant)

- **Journée** : ★ brief du matin (agenda, météo, tâches, finances, alertes ;
  rédigé par l'IA de HA, version simple hors ligne) ; ★ vue « Aujourd'hui »
  (timeline, trajets, heure de départ) ; bilan du soir.
- **Agenda & tâches** : ★ agenda unifié via HA, hors ligne ; ★ tâches et
  rappels (récurrence, rappel géolocalisé via zones HA) ; liste de courses
  synchro HA ; saisie rapide en langage naturel.
- **Finances (Actual)** : ★ soldes et « reste à dépenser » par enveloppe ;
  ★ saisie de dépense hors ligne synchronisée ensuite ; ★ alertes (enveloppe
  presque vide, grosse dépense, solde bas) ; échéancier et solde prévisionnel ;
  détection d'abonnements/hausses ; graphiques.
- **Maison (HA)** : état maison dans le brief (alarme, portes, énergie,
  poubelles), raccourcis scènes, coût énergie lié au budget.
- **IA** : chat (« je peux me permettre un resto ? »), voix, suggestions.
- **Transversal** : ★ notifications PC + téléphone ; ★ synchro multi-appareils
  via HA (gestion des conflits) ; verrouillage biométrique + chiffrement
  local ; widgets.

## 4. Plateformes et choix techniques

- **Flutter** (un seul code Windows + Android ; plus tard écran des yeux du
  robot). Animations : dessin en code pour l'instant, **Rive** envisagé.
- **Windows** : compagnon de bureau façon « screenmate » (petit personnage qui
  vit sur le bureau et interagit avec les fenêtres).
- **Android** : bulle flottante au-dessus des apps, widgets, notification
  permanente, synchro en arrière-plan ; distribution par **APK direct** (pas
  de Play Store). Penser à exclure Noxo de l'optimisation batterie.
- Données : stockage local d'abord (hors ligne), synchro avec HA quand
  joignable (API HA + jeton longue durée). Accès extérieur à HA : Nabu Casa
  ou VPN (Tailscale) — non encore précisé.
- **Mode sage / espiègle** : simple réglage pour l'instant.

## 5. État actuel du code (étape 1 : compagnon de bureau Windows)

Dépôt : `antoine28boel/nox`, branche `main`. Le build GitHub Actions
(`.github/workflows/build-windows.yml`) passe : analyse, 10 tests, build
Windows, artefact `noxo-windows` (zip contenant `noxo.exe` + DLL + `data/`).

| Fichier | Rôle |
|---|---|
| `lib/main.dart` | Fenêtre transparente (window_manager 0.5 + flutter_acrylic), icône de notification (tray_manager 0.5), réglages (shared_preferences), lancement au démarrage |
| `lib/noxo/brain.dart` | Comportement pur Dart : états `perched/flying/falling/dragged`, perchage, vol en arc, chute, lancer, sommeil, plein écran, modes |
| `lib/noxo/desktop.dart` | Interface abstraite du bureau (coordonnées en pixels physiques) |
| `lib/win/win_desktop.dart` | Implémentation Win32 (FFI, package `win32` 5.x) |
| `lib/noxo/owl_painter.dart` | Dessin de Noxo style A (coordonnées du croquis SVG, pieds en (200,408), échelle 0.4) |
| `lib/noxo/pose.dart` | Paramètres de pose par image |
| `lib/noxo/noxo_view.dart` | Ticker : met à jour le cerveau, déplace la fenêtre, gère le clic-traversant |
| `windows/runner/main.cpp` | Fenêtre « Noxo » 200×180, `WS_EX_TOOLWINDOW | WS_EX_NOACTIVATE` |
| `test/brain_test.dart` | 10 tests du comportement avec un faux bureau |

Comportements livrés : perchage sur la barre de titre de la fenêtre active
(hors boutons), suivi quand la fenêtre bouge, envol si secouée, chute si
fermée/réduite/agrandie/recouverte, atterrissage sur la barre des tâches,
regard qui suit la souris, clignements, respiration, caresse (yeux ^ ^),
glisser-lancer, sommeil après inactivité (2 min sage / 4 min espiègle),
masqué en plein écran, menu : modes, rappeler, démarrage auto, quitter.

**Mode travail (île)** : état `docked` ; Noxo vole en haut au centre de
l'écran et devient une pilule sombre façon « dynamic island » avec seulement
ses yeux (suivent la souris, clignent, dorment). Clic = il est « appelé »
(l'île s'agrandit, `brain.listening`) : c'est là que se branchera le panneau
assistant. Réglage persistant (`work` dans shared_preferences).
Transition « plongeon » (fente → Noxo s'y engouffre → île + yeux). L'île se
glisse le long du haut ou du bas de l'écran (`nest_x`, `nest_bottom`) et se
rétracte en trait quand la souris approche (survol 0,5 s pour la rappeler).

### Jamais testé sur un vrai Windows — à vérifier en premier

1. **Transparence** : pas de rectangle noir/blanc autour de Noxo.
2. **Clic-traversant** : `setIgnoreMouseEvents` de window_manager ajoute
   `WS_EX_LAYERED | WS_EX_TRANSPARENT` ; vérifier que Noxo **reste visible**
   quand la souris n'est pas sur lui. Sinon : poser `WS_EX_LAYERED` +
   `SetLayeredWindowAttributes(hwnd, 0, 255, LWA_ALPHA)` une fois au
   démarrage et ne basculer que `WS_EX_TRANSPARENT`.
3. Brève apparition au démarrage (fenêtre montrée avant la config) : si
   gênant, cacher la fenêtre au lancement (`flutter_window.cpp`).
4. Menu de l'icône avec `WS_EX_NOACTIVATE` : vérifier qu'il se ferme bien.
5. Multi-écrans / mise à l'échelle différente par écran.
6. Consommation CPU (ticker 60 fps en continu ; réduire quand il dort).
7. Les « z » du sommeil utilisent une police (OK sous Windows).

## 6. Prochaines étapes prévues

- **Étape 2 — mode espiègle** : chasse au curseur (le hibou fond sur la
  « souris »), plume laissée sur le bureau, picorer une icône, pousser
  légèrement une fenêtre ; tout désactivable.
- Puis : notifications apportées dans le bec, rappels (tape à la vitre, fait
  les cent pas), réaction à la météo/budget, panneau au double-clic (brief,
  agenda, budget, chat).
- Ensuite : app Android (bulle), synchro HA, Actual Budget.

### Infos encore à demander à l'utilisateur (pour la partie HA)

1. Installation HA (HAOS, Docker…) et HACS ?
2. Entités agenda (`calendar.xxx`) et météo.
3. Intégration IA dans HA (Anthropic, OpenAI, Ollama…) ?
4. Service de notification (`notify.mobile_app_xxx`).
5. Version d'Actual Budget et où il tourne.

## 7. Démarrer en local (Windows)

Prérequis : Flutter stable (le CI utilise 3.47.9) et Visual Studio 2022 avec
la charge « Développement Desktop en C++ ».

```bash
git clone https://github.com/antoine28boel/nox.git
cd nox
flutter pub get
flutter test
flutter run -d windows
```

Commits : terminer les messages par les lignes d'attribution habituelles de
Claude Code ; pousser sur `main` (le CI produit l'artefact).

## 8. Compilation : uniquement sur demande

L'utilisateur ne veut plus de build à chaque push. Le workflow ne se lance que
sur un push de la branche `release` ou via « Run workflow » (Actions). Quand
il demande une compilation : `git push origin main:release` (après avoir
poussé `main`). Chaque build publie une release `build-N` proposée par Noxo.

## 9. Assistant IA (à venir)

État : Noxo n'a encore ni IA ni contrôle du PC ni recherche web. Tout est
faisable : Win32 déjà en place (`win32`/FFI), IA locale via **Ollama**
(API `localhost:11434`, hors ligne ; petit modèle 3B–7B sur portable sans GPU
dédié), recherche via **SearXNG** auto-hébergé ou IA de HA. Point d'entrée :
le panneau de l'île quand Noxo est appelé (`brain.listening`).

### Fonctionnalités

- **Dialogue** : chat dans le panneau de l'île ; voix (« Hey Noxo »,
  Whisper pour l'écoute, Piper pour la parole) ; questions sur l'écran
  (fenêtre active ou capture analysée).
- **Contrôle du PC** : lancer/fermer apps, ouvrir fichiers et sites ;
  gérer les fenêtres (disposition, bureaux virtuels, mode concentration) ;
  volume, luminosité, veille, Wi-Fi ; macros (clics, saisie) ; organisation
  des fichiers (ranger les téléchargements, renommer, retrouver).
- **Recherche et info** : recherche web avec synthèse et sources ; résumé
  de page, PDF, mail ; recherche dans ses propres documents (indexation
  locale, RAG) ; veille (prix, sujet, site) avec alerte.
- **Productivité** : rédaction, reformulation, traduction ; presse-papiers
  intelligent (historique, transformation) ; notes et tâches en langage
  naturel ; minuteurs, pomodoro.
- **Mémoire** : préférences, habitudes, faits sur l'utilisateur, en local,
  consultables et effaçables ; contexte de la journée.
- **Proactivité** : suggestions selon le contexte (réunion proche, enveloppe
  basse, batterie) ; routines matin et soir.

### Intégration

```
Entrées : voix / chat / clic île / événements (HA, agenda, système)
              ↓
      Orchestrateur (Dart, dans Noxo)
              ↓
   LLM local (Ollama) avec "tool calling"
              ↓
   Outils : pc.* | web.* | fichiers.* | ha.* | actual.* | memoire.*
              ↓
   Sorties : panneau, voix, notification, comportement du hibou
```

- **Orchestrateur** : reçoit la demande, ajoute le contexte (heure, fenêtre
  active, mémoire), envoie au LLM, exécute les outils demandés, renvoie le
  résultat au modèle jusqu'à la réponse finale.
- **Outils** : fonctions Dart décrites au modèle (nom, paramètres,
  description). `pc.*` → Win32, `ha.*` → `lib/assistant/ha_client.dart`,
  `web.*` → SearXNG.
- **Permissions** : lecture libre ; action réversible libre ou à confirmer ;
  action destructive (supprimer, envoyer, payer) → confirmation obligatoire
  dans l'île.
- **Mémoire** : SQLite + embeddings (via Ollama ou petit modèle dédié).
- **Hibou = interface** : l'état de l'IA pilote `brain` (réfléchit : tête
  penchée ; cherche : vole vers le navigateur ; agit : picore la fenêtre
  visée ; attend une confirmation : regarde le curseur).
- **Hors ligne** : le cœur tourne en local ; web et HA distant sont des
  outils en plus, désactivés sans réseau.
- **Android** : même orchestrateur Dart ; `pc.*` remplacé par des outils
  Android ; le LLM peut tourner sur le PC ou le serveur HA via le réseau.

## 10. Noxo TV (écran d'accueil de la TV)

Branche `feat/tv-launcher`. TV de l'utilisateur : **TCL sous Google TV**.
Jellyfin et Home Assistant tournent déjà chez lui.

- Code : `lib/tv/` (point d'entrée `main_tv.dart`), réutilise
  `owl_painter.dart`, `pose.dart`, `assistant/` (HA, brief, aujourd'hui).
  `tiles.dart` est en Dart pur (testé dans `test/tv_tiles_test.dart`).
- Android : seuls `AndroidManifest.xml` (accueil HOME + LEANBACK_LAUNCHER),
  `MainActivity.kt` (canal `noxo/tv` : lister/lancer les apps, ouvrir une
  URL, paramètres) et `res/drawable/tv_banner.xml` sont versionnés ; le reste
  est généré par `flutter create --platforms=android --org fr.noxo .`
  (`.gitignore` en conséquence). Id d'app : `fr.noxo.noxo`.
- CI : `.github/workflows/build-tv.yml` → artefact `noxo-tv`, et sur
  `release` / Run workflow une pré-release `tv-N` (pré-release pour ne pas
  masquer les mises à jour Windows, qui lisent `releases/latest`).
- Signature : secret `NOXO_TV_KEYSTORE` (keystore base64, alias
  `androiddebugkey`, mot de passe `android`), sinon clé jetable et la TV
  refusera la mise à jour (désinstaller d'abord).
- Installation : `tools/install-tv.ps1 -Tv <ip>` (ADB). Remplacer l'accueil :
  `adb shell pm disable-user --user 0 com.google.android.apps.tv.launcherx`.
- Préférences (shared_preferences) : `ha_url`, `ha_token`, `today_cache`,
  `brief` (mêmes clés que Windows), `tv_favorites`, `tv_ha_chosen`,
  `tv_ha_cache`, `tv_browser`.
- Jamais testé sur la vraie TV : focus à la télécommande, sortie de veille,
  saisie du jeton (clavier TV ou appli Google TV du téléphone).
- Idées suivantes : mise à jour de l'APK par Noxo lui-même, voix
  (« Hey Noxo » via le micro de la télécommande), widgets HA (température,
  caméra), économiseur d'écran avec Noxo endormi.
