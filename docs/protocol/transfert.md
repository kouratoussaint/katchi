# Transfert de fichiers, protocole version 2

Fait suite au [modèle de sécurité](securite.md). « KTP » reste un nom de travail. Une seule session à la fois par appareil.

## Trames

Toutes les données passent par la connexion TLS 1.3. Chaque trame commence par cinq octets : le genre (1 = message JSON, 2 = données), puis la longueur sur quatre octets, poids fort en premier.

| | Avant authentification | Après |
|---|---|---|
| Message JSON | 16 Kio au plus | 64 Kio au plus |
| Données | Refusées | 4 Mio au plus |

L'expéditeur envoie des blocs de 1 Mio. Mesure du 25/12/2026, les deux côtés sur la même machine à deux cœurs, 2,5 Go : 60 Mo/s en blocs de 256 Kio, 65 en 1 Mio, 58 en 4 Mio. La mémoire reste stable quelle que soit la taille du fichier. Pour mesurer de nouveau : `tool/mesure_transfert.dart`.

## Déroulé

L'expéditeur (E) se connecte au destinataire (D), dont l'empreinte est déjà connue. Il prouve son identité par la signature décrite dans le modèle de sécurité, en mode `transfer`. D refuse tout appareil non associé.

| Sens | Message | Contenu |
|---|---|---|
| D → E | `ready` | D peut lire une proposition |
| E → D | `offer` | Nombre d'entrées et taille totale |
| E → D | `files` | Pages de `[chemin, taille]`. Taille -1 : dossier vide |
| E → D | `offer-end` | Fin de la liste |
| D → E | `accept` | Jeton aléatoire de 256 bits, après l'accord de la personne |
| E → D | `start` | Le même jeton |
| E → D | `file`, données, `end` | Pour chaque fichier : numéro, contenu, SHA-256 |
| D → E | `progress` | Octets réellement écrits, cinq fois par seconde au plus et au moins toutes les cinq secondes |
| E → D | `done` | Tout est envoyé |
| D → E | `received` | Tout est vérifié et enregistré |

`wait` signale une source lente, par exemple un document en ligne. `refuse`, `cancel` et `error` peuvent arriver à tout moment et mettent fin à la session. L'expéditeur n'annonce « terminé » qu'après `received`. La progression qu'il affiche est celle du destinataire, pas celle de ses propres tampons.

## Règles du destinataire

- La liste reçue fait foi : numéro, ordre et taille de chaque fichier doivent correspondre.
- Les chemins viennent de l'extérieur. Chemin absolu, `..` ou caractère de contrôle : la proposition est refusée. Les caractères et noms interdits par Windows sont remplacés sur tous les systèmes.
- Au plus 20 000 entrées et 32 niveaux de dossiers.
- Rien n'est écrasé : un nom déjà pris devient `nom (2).ext`.
- L'espace libre est contrôlé avant le premier octet sur Android et Windows. Les systèmes Apple libèrent de la place à la demande : un disque plein y est signalé pendant l'écriture.
- Tout ou rien : les fichiers restent provisoires jusqu'à la vérification du dernier. Une annulation, une coupure ou une empreinte fausse supprime le lot entier.

## Emplacement des fichiers reçus

| Système | Dossier |
|---|---|
| Android 10 et plus | Téléchargements/KATCHI |
| Android 7 à 9 | Dossier de l'application |
| iOS | Fichiers, Sur mon iPhone, KATCHI |
| macOS, Windows | Téléchargements/KATCHI |

## Délais

- Accord : 2 minutes.
- Aucune donnée échangée pendant 30 secondes : connexion considérée perdue. Le jeton disparaît avec elle ; cette règle est plus stricte que les 10 minutes prévues au départ, tant que la reprise n'existe pas.

## Limites connues

- iOS : pas encore de sélection de dossier, et le système copie chaque fichier choisi avant de le donner à KATCHI.
- Android 10 : un dossier vide n'est pas créé.
- Les raccourcis (liens symboliques) d'un dossier ne sont pas envoyés.
- Sur téléphone, le système peut couper un transfert si KATCHI reste en arrière-plan (Lot 06).

## Reste à faire (Lot 05)

Pause et reprise, avec conservation des blocs validés ; historique ; appareils de confiance ; notifications.
