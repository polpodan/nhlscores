# NHL Scores

**[English](#english) · [Français](#français)**

---

## English

NHL Scores keeps live NHL scores in a bar docked to the edge of your screen, on **KDE Plasma and
COSMIC under Wayland**. The interface is written in Qt 6 / QML and the NHL engine in Python. Responses
are kept in an SQLite cache, so the last data stays available offline.

### Features

The look follows NHL.com: black header, clean score cards, bold numbers, team colours as accents, and a
dark or light theme.

- **Bar**: horizontal (top or bottom of the screen) or vertical (left or right). Its length goes from
  30 % to 100 % of the screen edge and its thickness from 24 to 144 px. You can also set the space
  each game takes. The content adapts: one or two lines per game, or logos only in a narrow column.
  Favourite teams’ games come first each day, on a lighter background (darker in light mode).
  Only three buttons: ‹ and › change the day, ☰ opens the menu.
- **Display styles**: the bar’s original look, or one inspired by RDS, NHL.com, ESPN or Sportsnet, each in
  dark and light mode (Settings → Bar). The original and NHL.com styles show a whistle while play is
  stopped.
- **Information windows** open next to the bar: below, above, to the right or to the left of it,
  depending on its edge. Drag their free corner or edges to resize them; each one remembers its size.
- **Reserve the bar’s space** (option): windows cannot cover the bar and maximized windows stop at
  its edge.
- **Gamecenter**: score by period with shots, goals by period (portrait, assists, shot type, NHL.com
  video), penalties, three stars, team stats, box scores, season series and a preview before the game.
- **Goal alerts**: a sound per team, a desktop notification with logo and scorer, a “🚨 GOAL!” banner
  and a flashing card, for favourite teams or for every team.
- **Standings**: league, wild card, divisions or conferences, all with full statistics (goals, home, away, last 10, shootouts, streak); tap a column to sort.
- **Stats and Records**: the same buttons on both tabs: season or playoffs, skaters or goalies,
  rookies or active players only, category and position. Records cover one franchise or the whole NHL.
- **Playoffs**: official bracket by conference, or a projection from the current standings.
- **Teams**: team page, Stanley Cups, recent results, next game, roster, monthly schedule, full
  schedule, stats by season and franchise records.
- **Players**: search, player card with portrait, last five games, season, career and history.
- **Languages**: English, French, Spanish, German and Portuguese (Settings → Language, or the system
  language). Team and arena names come from the NHL, which only translates some of them.
- **Colours**: the colour of the game status (live, upcoming, final) is chosen from swatches.
- Automatic refresh (faster during games), day change at midnight, and everything saved locally.

The data comes from the public NHL APIs (`api-web.nhle.com`, `api.nhle.com/stats`, `records.nhl.com` and the NHL search
service).

### Requirements

- A **Wayland** session: KDE Plasma or COSMIC.
- Python 3.11 or newer, PySide6 / Qt 6.8 or newer, Qt Wayland, Qt SVG and **LayerShellQt**.
- Optional: Qt Multimedia for goal sounds, `notify-send` (libnotify) for goal notifications.

### Installation on Arch Linux, CachyOS, Manjaro…

The `PKGBUILD` builds a package from this folder; there is nothing to download.

```sh
git clone https://github.com/polpodan/nhlscrores.git
cd nhlscrores         # the folder that contains PKGBUILD
makepkg -si
```

`makepkg` installs the missing dependencies (`pyside6`, `qt6-wayland`, `qt6-svg`, `layer-shell-qt`…),
builds the package, then installs it with `pacman`. To also get goal sounds and notifications:

```sh
sudo pacman -S --needed qt6-multimedia libnotify
```

**NHL Scores** then appears in the application menu (Utilities). You can also run `nhlscores` in a
terminal.

**On first launch**, the application downloads the team logos (current and former teams) from the NHL
website into `~/.local/share/dany/nhlscores/logos/`, and installs the NHL shield as its icon in
`~/.local/share/icons/`. Neither the source code nor the package contains these logos. Until the
first launch, the menu shows a generic icon.

To update after changing the code, raise `pkgrel` (or `pkgver`) in `PKGBUILD` and run `makepkg -si`
again. To uninstall:

```sh
sudo pacman -R nhlscores
```

Your settings (`~/.config/dany/nhlscores.conf`), the data cache and the logos
(`~/.local/share/dany/nhlscores/`), the image cache (`~/.cache/dany/nhlscores/`) and the icon
(`~/.local/share/icons/hicolor/scalable/apps/org.dany.nhlscores.svg`) are kept. Delete them by hand if
you no longer need them.

### Installation on other distributions

Install PySide6, Qt Wayland, Qt SVG and LayerShellQt with your distribution’s packages, then:

```sh
python -m venv --system-site-packages .venv
.venv/bin/pip install .
.venv/bin/nhlscores
```

`--system-site-packages` lets the program use the distribution’s PySide6, which matches its Qt and
LayerShellQt. For the menu entry, copy the file from `packaging/` (the icon is installed on first
launch):

```sh
install -Dm644 packaging/org.dany.nhlscores.desktop ~/.local/share/applications/org.dany.nhlscores.desktop
```

In the copied `.desktop` file, replace `Exec=nhlscores` with the full path to `.venv/bin/nhlscores`.

### Starting with the session

- **KDE Plasma**: System Settings → Autostart → Add… → Add Application… → NHL Scores.
- **COSMIC** or any desktop: copy the menu entry into the autostart folder:

```sh
mkdir -p ~/.config/autostart
cp /usr/share/applications/org.dany.nhlscores.desktop ~/.config/autostart/
```

### Development

```sh
python -m venv --system-site-packages .venv
.venv/bin/pip install -e .
.venv/bin/nhlscores          # or: python -m nhlscores
```

French is the source language. Each interface text is marked with `qsTr()` (QML) or `tr()` (Python)
and translated in `nhlscores/i18n/<language>.json`. `python tools/i18n_check.py` reports missing
translations and placeholders (`%1`, `%2`…) that do not match.

License: GPL-3.0 or later (see `LICENSE`).

The goal sounds in `nhlscores/sounds/` were created for this project with an AI tool. They are
inspired by each team’s goal horn but are not the original recordings.

The team logos and the NHL shield belong to the NHL and its teams. They are not distributed with this
project: the application downloads them from the NHL website on first launch. This project is not
affiliated with the NHL.

---

## Français

NHL Scores garde les résultats de la LNH en direct dans un bandeau collé au bord de l’écran, sur
**KDE Plasma et COSMIC sous Wayland**. L’interface est écrite en Qt 6 / QML et le moteur NHL en Python.
Les réponses sont conservées dans un cache SQLite : les dernières données restent disponibles hors
ligne.

### Fonctions

L’apparence reprend NHL.com : en-tête noir, cartes de score sobres, chiffres en gras, couleurs
d’équipe en accent, thème sombre ou clair.

- **Bandeau** : horizontal (en haut ou en bas de l’écran) ou vertical (à gauche ou à droite). Sa
  longueur va de 30 % à 100 % du bord de l’écran et son épaisseur de 24 à 144 px. La place prise par
  chaque match se règle aussi. Le contenu s’adapte : une ou deux lignes par match, ou logos seuls dans
  une colonne étroite. Les matchs des équipes favorites passent en premier chaque jour, sur un fond
  plus clair (plus foncé en thème clair). Trois boutons seulement : ‹ et › changent de jour, ☰ ouvre le
  menu.
- **Styles d’affichage** : l’apparence originale du bandeau, ou une inspirée de RDS, NHL.com, ESPN ou
  Sportsnet, chacune en mode sombre et clair (Réglages → Bandeau). Les styles original et NHL.com
  affichent un sifflet pendant les arrêts de jeu.
- **Fenêtres d’information** : elles s’ouvrent à côté du bandeau, dessous, dessus, à droite ou à gauche
  selon son bord. On les redimensionne en tirant leur coin ou leurs bords libres ; chacune retient sa
  taille.
- **Réserver l’espace du bandeau** (option) : les fenêtres ne peuvent pas recouvrir le bandeau et les
  fenêtres agrandies s’arrêtent à son bord.
- **Gamecenter** : pointage par période avec tirs, buts par période (portrait, aides, type de tir,
  vidéo NHL.com), pénalités, trois étoiles, statistiques d’équipe, feuilles de match, confrontations
  de la saison et aperçu avant le match.
- **Alertes de but** : son par équipe, notification du bureau avec logo et marqueur, bannière
  « 🚨 BUT! » et clignotement de la carte, pour les équipes favorites ou pour toutes les équipes.
- **Classement** : ligue, quatrièmes places (wild card), divisions ou conférences, toujours avec les statistiques complètes (buts, domicile, extérieur, 10 derniers, tirs de barrage, série) ; toucher une colonne pour trier.
- **Stats et Records** : les mêmes boutons dans les deux onglets : saison ou séries, patineurs ou
  gardiens, recrues ou joueurs actifs seulement, catégorie et position. Les records couvrent une
  franchise ou toute la LNH.
- **Séries éliminatoires** : tableau officiel par conférence, ou projection d’après le classement.
- **Équipes** : fiche, coupes Stanley, derniers résultats, prochain match, effectif, calendrier
  mensuel, calendrier complet, statistiques par saison et records de franchise.
- **Joueurs** : recherche, fiche avec portrait, cinq derniers matchs, saison, carrière et historique.
- **Langues** : français, anglais, espagnol, allemand et portugais (Réglages → Langue, ou la langue du
  système). Les noms d’équipes et d’arénas viennent de la LNH, qui ne les traduit qu’en partie.
- **Couleurs** : la couleur de l’état des matchs (en direct, à venir, terminé) se choisit parmi des
  pastilles.
- Actualisation automatique (plus rapide pendant les matchs), changement de jour à minuit, et tout est
  sauvegardé localement.

Les données viennent des API publiques de la LNH (`api-web.nhle.com`, `api.nhle.com/stats`, `records.nhl.com` et le
service de recherche de la LNH).

### Prérequis

- Une session **Wayland** : KDE Plasma ou COSMIC.
- Python 3.11 ou plus récent, PySide6 / Qt 6.8 ou plus récent, Qt Wayland, Qt SVG et **LayerShellQt**.
- Facultatif : Qt Multimedia pour les sons de but, `notify-send` (libnotify) pour les notifications.

### Installation sur Arch Linux, CachyOS, Manjaro…

Le `PKGBUILD` construit un paquet à partir de ce dossier ; il n’y a rien à télécharger.

```sh
git clone https://github.com/polpodan/nhlscrores.git
cd nhlscrores         # le dossier qui contient PKGBUILD
makepkg -si
```

`makepkg` installe les dépendances manquantes (`pyside6`, `qt6-wayland`, `qt6-svg`,
`layer-shell-qt`…), construit le paquet, puis l’installe avec `pacman`. Pour avoir aussi les sons et
les notifications de but :

```sh
sudo pacman -S --needed qt6-multimedia libnotify
```

**NHL Scores** apparaît ensuite dans le menu des applications (Utilitaires). On peut aussi lancer
`nhlscores` dans un terminal.

**Au premier lancement**, l’application télécharge les logos des équipes (actuelles et anciennes)
depuis le site de la LNH dans `~/.local/share/dany/nhlscores/logos/`, et installe le bouclier de la LNH
comme icône dans `~/.local/share/icons/`. Ni le code source ni le paquet ne contiennent ces logos.
Avant le premier lancement, le menu affiche une icône générique.

Pour mettre à jour après une modification du code, augmente `pkgrel` (ou `pkgver`) dans `PKGBUILD` et
relance `makepkg -si`. Pour désinstaller :

```sh
sudo pacman -R nhlscores
```

Les réglages (`~/.config/dany/nhlscores.conf`), le cache des données et les logos
(`~/.local/share/dany/nhlscores/`), le cache des images (`~/.cache/dany/nhlscores/`) et l’icône
(`~/.local/share/icons/hicolor/scalable/apps/org.dany.nhlscores.svg`) sont conservés. Supprime-les à
la main si tu n’en as plus besoin.

### Installation sur d’autres distributions

Installe PySide6, Qt Wayland, Qt SVG et LayerShellQt avec les paquets de ta distribution, puis :

```sh
python -m venv --system-site-packages .venv
.venv/bin/pip install .
.venv/bin/nhlscores
```

`--system-site-packages` permet d’utiliser le PySide6 de la distribution, qui correspond à son Qt et à
son LayerShellQt. Pour l’entrée de menu, copie le fichier de `packaging/` (l’icône s’installe au
premier lancement) :

```sh
install -Dm644 packaging/org.dany.nhlscores.desktop ~/.local/share/applications/org.dany.nhlscores.desktop
```

Dans le fichier `.desktop` copié, remplace `Exec=nhlscores` par le chemin complet de
`.venv/bin/nhlscores`.

### Lancement à l’ouverture de session

- **KDE Plasma** : Configuration du système → Démarrage automatique → Ajouter… → Ajouter une
  application… → NHL Scores.
- **COSMIC** ou tout autre bureau : copie l’entrée de menu dans le dossier de démarrage automatique :

```sh
mkdir -p ~/.config/autostart
cp /usr/share/applications/org.dany.nhlscores.desktop ~/.config/autostart/
```

### Développement

```sh
python -m venv --system-site-packages .venv
.venv/bin/pip install -e .
.venv/bin/nhlscores          # ou : python -m nhlscores
```

Le français est la langue source. Chaque texte de l’interface est marqué `qsTr()` (QML) ou `tr()`
(Python) et traduit dans `nhlscores/i18n/<langue>.json`. `python tools/i18n_check.py` signale les
traductions manquantes et les variables (`%1`, `%2`…) qui ne correspondent pas.

Licence : GPL-3.0 ou ultérieure (voir `LICENSE`).

Les sons de but de `nhlscores/sounds/` ont été créés pour ce projet avec un outil d’IA. Ils
s’inspirent de la corne de but de chaque équipe, mais ne sont pas les enregistrements originaux.

Les logos des équipes et le bouclier de la LNH appartiennent à la LNH et à ses équipes. Ils ne sont
pas distribués avec ce projet : l’application les télécharge depuis le site de la LNH au premier
lancement. Ce projet n’est pas affilié à la LNH.
