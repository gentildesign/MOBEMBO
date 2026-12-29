# Mobembo

*Mobembo* veut dire « voyage » en lingala. C'est un simulateur de navigation sur le fleuve Congo, entre Kinshasa et Brazzaville, développé avec **ML Engine**.

La carte couvre 8 × 6 km du Pool Malebo. Les rives, les îles, les routes et 34 000 bâtiments viennent de relevés réels.

## Ouvrir et modifier le projet

1. Compilez ou récupérez ML Engine 4.8.
2. Au gestionnaire de projets, choisissez **Importer**, puis le fichier `project.godot` de ce dossier.
3. Au premier lancement, l'importation des textures et des modèles prend une à deux minutes.
4. Ouvrez `world.tscn` : la ville, l'eau, le ciel et les débarcadères s'affichent dans l'éditeur. Sélectionnez un débarcadère et appuyez sur **F** dans la vue 3D pour vous y rendre.
5. **F5** lance le jeu.

| Pour changer | Où |
| --- | --- |
| Un bateau (vitesse, poussée, tirant d'eau, places, prix) | `data/boats/*.tres`, dans l'inspecteur |
| Un poisson | `data/fish/*.tres` |
| Une marchandise | `data/goods/*.tres` |
| Une mission ou une course | `data/missions/*.tres`. Dupliquez un fichier : la mission apparaît à son débarcadère |
| Un débarcadère | `world.tscn`, nœud `Landings`. Déplacez-le, puis cliquez sur **Build again** : il retrouve la rive |
| L'heure, la météo, la durée du jour | `world.tscn`, nœud `Sky` |
| La couleur de l'eau | `world.tscn`, nœud `Water` |
| Le nombre de bateaux et de pêcheurs | `main.tscn`, nœud `Traffic` |
| Les touches | Projet > Paramètres du projet > Contrôles |

## Commandes

Les touches sont données pour un clavier QWERTY. Sur AZERTY, les mêmes emplacements servent : Z Q S D.

| Action | Clavier | Manette |
| --- | --- | --- |
| Gaz avant, arrière | W / S | Gâchettes |
| Barre | A / D | Stick gauche |
| Moteur | E | B |
| Accoster, aller à terre | F | A |
| Filet (tenir, puis relâcher) | N | Croix haut |
| Ligne | L | Croix bas |
| Haler, ferrer | Espace | X |
| Carte | M | Select |
| Vue du pilote | C | Y |
| Corne, lampe | H, K | Croix gauche, droite |
| Pause | Échap | Start |

## Organisation

```
main.tscn, src/main.gd    enchaînement des écrans et lien entre les systèmes
src/river/                fleuve : profondeur, courant, vagues, sillages, itinéraires
src/world/                terrain, ville, végétation, ciel, débarcadères, trafic
src/boats/                physique, caméra, moteur, pilotes automatiques
src/missions/             contrats et courses
src/activities/           pêche
src/economy/              marchandises
src/core/                 argent, progression, sauvegarde, qualité graphique
src/ui/                   menu, tableau de bord, carte, débarcadère
src/audio/                ambiances et voix
data/                     données réglables et carte
tools/                    scripts Python qui ont fabriqué la carte, les modèles et les sons
tests/                    essais automatiques
```

## Essais

```bash
MLENGINE=/chemin/vers/mlengine tools/test.sh
```

Les essais font naviguer chaque bateau, remplissent une mission entière, pêchent, commercent, courent et laissent vivre le trafic cinq minutes.

## Exporter pour Windows

Dans Projet > Exporter, le préréglage **Windows** attend le modèle d'exportation compilé avec ML Engine à `../ml-engine/bin/godot.windows.template_release.x86_64.exe`. Changez ce chemin s'il est ailleurs chez vous.

## Limites connues

- Les profondeurs sont **estimées** : aucun sondage public ne couvre le Pool. Ne vous en servez pas pour naviguer.
- La hauteur de beaucoup de bâtiments est déduite de leur surface.
- Les dialogues en lingala et les noms de poissons doivent être relus par une personne dont c'est la langue.
- Le multijoueur n'existe pas encore : les courses se font contre des pilotes automatiques.

Sources et licences : [CREDITS.md](CREDITS.md).
