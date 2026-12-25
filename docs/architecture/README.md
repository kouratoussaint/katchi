# Architecture

Un seul projet Flutter pour les quatre plateformes. Identifiant : `com.fasosoft.katchi`.

| Dossier | Rôle | État |
|---|---|---|
| `lib/app` | Démarrage, routes, barre inférieure et barre latérale | Lot 01 |
| `lib/core` | Informations de l'application, fonctions disponibles | Lot 01 |
| `lib/design_system` | Couleurs, typographies, composants | Lot 01 |
| `lib/features` | Écrans et leurs états, par fonction | Lot 02 |
| `catalogue` | Revue visuelle avec données d'exemple, hors application | Lot 02 |
| `lib/network/discovery` | Annonce et recherche mDNS | Lot 03 |
| `lib/network/pairing` | Association par QR Code ou code à comparer | Lot 03 |
| `lib/network/transport` | Messages sur la connexion TLS | Lot 03, fichiers au Lot 04 |
| `lib/transfer` | Moteur et protocole | Lots 04 et 05 |
| `lib/security` | Identité et preuves (Lot 03), intégrité | Lots 03 et 04 |
| `lib/storage` | Métadonnées locales | Lot 05 |

## Règle « ne rien simuler »

`availableFeaturesProvider` liste les fonctions réellement livrées. Il ne contient que la découverte depuis le Lot 03. Tant qu'une fonction n'y figure pas, son écran affiche qu'elle n'est pas disponible. Des tests vérifient qu'aucune donnée des maquettes n'apparaît dans l'application.

## Dépendances

| Paquet | Raison |
|---|---|
| `material_ui` | Composants d'interface officiels, séparés du SDK Flutter |
| `flutter_riverpod` | Gestion d'état, choix du dossier technique |
| `go_router` | Navigation, choix du dossier technique |
| `flutter_lints` | Règles d'analyse (développement) |

Les versions sont verrouillées par `pubspec.lock`. Les paquets réseau et de sécurité sont décrits dans [le modèle de sécurité](../protocol/securite.md). SQLite et la sélection de fichiers seront ajoutés avec les lots qui les utilisent, après examen de leur maintenance, de leur licence et de leur compatibilité.

## Moteur graphique sur macOS

Impeller est désactivé sur macOS (`FLTEnableImpeller` dans `macos/Runner/Info.plist`) : le moteur de Flutter 3.50.4 peut s'arrêter quand la fenêtre change vite de taille ([flutter/flutter#185394](https://github.com/flutter/flutter/issues/185394)). À rétablir quand une version stable contiendra le correctif [#192522](https://github.com/flutter/flutter/pull/192522).
