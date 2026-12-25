# Transfert de fichiers, protocole version 3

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
| D → E | `ready` | D attend une proposition (`offer`) ou une reprise (`resume`) |
| E → D | `offer` | Nombre d'entrées et taille totale |
| E → D | `files` | Pages de `[chemin, taille]`. Taille -1 : dossier vide |
| E → D | `offer-end` | Fin de la liste |
| D → E | `accept` | Jeton aléatoire de 256 bits, après l'accord de la personne |
| E → D | `start` | Le même jeton |
| E → D | `file`, données, `end` | Pour chaque fichier : numéro et position de départ, contenu, SHA-256 du fichier entier |
| Les deux | `pause`, `play` | Voir plus bas |
| D → E | `progress` | Octets réellement écrits, cinq fois par seconde au plus et au moins toutes les cinq secondes |
| E → D | `done` | Tout est envoyé |
| D → E | `received` | Tout est vérifié et enregistré |

`wait` signale une source lente, par exemple un document en ligne. `refuse`, `cancel` et `error` peuvent arriver à tout moment et mettent fin à la session. L'expéditeur n'annonce « terminé » qu'après `received`. La progression qu'il affiche est celle du destinataire, pas celle de ses propres tampons.

## Pause

Chaque côté peut demander une pause ou la fin d'une pause. L'expéditeur seul décide et renvoie l'état obtenu, `pause` ou `play` : deux demandes croisées ne peuvent donc pas laisser les deux écrans en désaccord. Une pause de plus de 10 minutes met fin à la session.

## Reprise après une coupure

1. Chaque côté remarque la perte : connexion fermée, ou 20 secondes sans aucun signe de vie.
2. D garde les fichiers provisoires, sa position et l'empreinte en cours. E tente de se reconnecter toutes les 1 à 5 secondes, pendant 10 minutes.
3. E prouve de nouveau son identité, puis envoie `resume` avec le jeton de la session. D contrôle l'appareil et le jeton, puis répond `resumed` avec le numéro du fichier et l'octet où continuer.
4. E envoie la suite seulement. Il recalcule à part l'empreinte du fichier entier : un fichier modifié pendant la coupure est donc refusé.

Si D avait déjà tout enregistré, il répond `received`. Une nouvelle proposition du même appareil remplace une session interrompue.

Le port d'écoute est propre à chaque appareil et ne change pas d'une ouverture à l'autre, sauf s'il est déjà pris. L'expéditeur retrouve ainsi le destinataire sans nouvelle recherche.

**Envoi complet à refaire** si l'un des deux appareils ferme KATCHI, si la coupure dure plus de 10 minutes, ou si elle survient avant l'accord. Les fichiers provisoires sont alors effacés, au plus tard à la réception suivante.

## Règles du destinataire

- La liste reçue fait foi : numéro, ordre et taille de chaque fichier doivent correspondre.
- Les chemins viennent de l'extérieur. Chemin absolu, `..` ou caractère de contrôle : la proposition est refusée. Les caractères et noms interdits par Windows sont remplacés sur tous les systèmes.
- Au plus 20 000 entrées et 32 niveaux de dossiers.
- Rien n'est écrasé : un nom déjà pris devient `nom (2).ext`.
- L'espace libre est contrôlé avant le premier octet sur Android et Windows. Les systèmes Apple libèrent de la place à la demande : un disque plein y est signalé pendant l'écriture.
- Tout ou rien : les fichiers restent provisoires jusqu'à la vérification du dernier. Une annulation, une coupure sans reprise ou une empreinte fausse supprime le lot entier.

## Emplacement des fichiers reçus

| Système | Dossier |
|---|---|
| Android 10 et plus | Téléchargements/KATCHI |
| Android 7 à 9 | Dossier de l'application |
| iOS | Fichiers, Sur mon iPhone, KATCHI |
| macOS, Windows | Téléchargements/KATCHI |

## Délais

- Accord : 2 minutes.
- Signe de vie toutes les 5 secondes ; 20 secondes de silence : connexion considérée perdue.
- Session en pause ou interrompue : 10 minutes, puis le jeton expire.

## Limites connues

- iOS : pas encore de sélection de dossier, et le système copie chaque fichier choisi avant de le donner à KATCHI.
- Android 10 : un dossier vide n'est pas créé.
- Les raccourcis (liens symboliques) d'un dossier ne sont pas envoyés.
- Sur iPhone, un transfert s'interrompt après environ 30 secondes en arrière-plan, puis reprend au retour. Voir [connectivité](../architecture/connectivite.md).
