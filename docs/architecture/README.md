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
| `lib/network/transport` | Trames sur la connexion TLS | Lots 03 et 04 |
| `lib/transfer` | Moteur et liste des fichiers | Lot 04, reprise au Lot 05 |
| `lib/security` | Identité et preuves | Lot 03 |
| `lib/storage` | Fichiers choisis et reçus | Lot 04, métadonnées au Lot 05 |

## Règle « ne rien simuler »

`availableFeaturesProvider` liste les fonctions réellement livrées. Il y manque l'historique et les appareils de confiance (Lot 05). Tant qu'une fonction n'y figure pas, son écran affiche qu'elle n'est pas disponible. Des tests vérifient qu'aucune donnée des maquettes n'apparaît dans l'application.

## Dépendances

| Paquet | Raison |
|---|---|
| `material_ui` | Composants d'interface officiels, séparés du SDK Flutter |
| `flutter_riverpod` | Gestion d'état, choix du dossier technique |
| `go_router` | Navigation, choix du dossier technique |
| `flutter_lints` | Règles d'analyse (développement) |

Les versions sont verrouillées par `pubspec.lock`. Les paquets réseau et de sécurité sont décrits dans [le modèle de sécurité](../protocol/securite.md). SQLite sera ajouté avec l'historique, après le même examen.

### Fichiers (Lot 04), examinés le 25/12/2026

| Paquet | Usage | Licence |
|---|---|---|
| `file_selector` 1.1.0 | Sélecteurs iOS, macOS et Windows | BSD-3 |
| `saf_util` 3.3.0 | Sélecteurs Android, sans copie des fichiers | BSD-3 |
| `desktop_drop` 0.8.0 | Glisser-déposer sur ordinateur | Apache-2.0 |
| `path_provider` 2.1.7, `url_launcher` 6.3.3 | Dossier de réception et son ouverture | BSD-3 |
| `wakelock_plus` 1.8.2 | Pas de mise en veille pendant un transfert | BSD-3 |
| `device_info_plus` 13.3.0 | Nom réel de l'appareil | BSD-3 |
| `ffi` | Espace libre sur Windows et Android | BSD-3 |

`saf_stream` 4.1.0 a été écarté : sa lecture en flux n'attend pas le réseau et chargerait un gros fichier entier en mémoire. `android/.../FilesChannel.kt` le remplace, et écrit dans Téléchargements par MediaStore, sans autorisation de stockage.

## Moteur graphique sur macOS

Impeller est désactivé sur macOS (`FLTEnableImpeller` dans `macos/Runner/Info.plist`) : le moteur de Flutter 3.50.4 peut s'arrêter quand la fenêtre change vite de taille ([flutter/flutter#185394](https://github.com/flutter/flutter/issues/185394)). À rétablir quand une version stable contiendra le correctif [#192522](https://github.com/flutter/flutter/pull/192522).
