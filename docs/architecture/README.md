# Architecture

Un seul projet Flutter pour les quatre plateformes. Identifiant : `com.fasosoft.katchi`.

| Dossier | Rôle | État |
|---|---|---|
| `lib/app` | Démarrage, routes, barre inférieure et barre latérale | Lot 01 |
| `lib/core` | Informations de l'application, fonctions disponibles | Lot 01 |
| `lib/design_system` | Couleurs, typographies, composants | Lot 01 |
| `lib/features` | Écrans et leurs états, par fonction | Lot 02 |
| `catalogue` | Revue visuelle avec données d'exemple, hors application | Lot 02 |
| `lib/network/discovery` | Découverte locale | Lot 03 |
| `lib/network/transport` | Connexion sécurisée | Lot 04 |
| `lib/transfer` | Moteur et protocole | Lots 04 et 05 |
| `lib/security` | Identité, sessions, intégrité | Lots 03 et 04 |
| `lib/storage` | Métadonnées locales | Lot 05 |

## Règle « ne rien simuler »

`availableFeaturesProvider` liste les fonctions réellement livrées. Il est vide aux Lots 01 et 02. Tant qu'une fonction n'y figure pas, son écran affiche qu'elle n'est pas disponible. Des tests vérifient qu'aucune donnée des maquettes n'apparaît dans l'application.

## Dépendances

| Paquet | Raison |
|---|---|
| `material_ui` | Composants d'interface officiels, séparés du SDK Flutter |
| `flutter_riverpod` | Gestion d'état, choix du dossier technique |
| `go_router` | Navigation, choix du dossier technique |
| `flutter_lints` | Règles d'analyse (développement) |

Les versions sont verrouillées par `pubspec.lock`. SQLite, la découverte réseau et la sélection de fichiers seront ajoutés avec les lots qui les utilisent, après examen de leur maintenance, de leur licence et de leur compatibilité.
