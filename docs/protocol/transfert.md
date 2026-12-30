# Transfert de fichiers, protocole version 3

Fait suite au [modèle de sécurité](securite.md). « KTP » reste un nom de travail. Une seule session à la fois par appareil.

## Trames

Toutes les données passent par la connexion TLS 1.3. Chaque trame commence par cinq octets : le genre (1 = message JSON, 2 = données), puis la longueur sur quatre octets, poids fort en premier.

| | Avant authentification | Après |
|---|---|---|
| Message JSON | 16 Kio au plus | 64 Kio au plus |
| Données | Refusées | 4 Mio au plus |

Chaque connexion vit dans son propre isolat, à l'écart de l'affichage : voir `lib/network/transport/secure_worker.dart`. Le format des trames n'a pas changé.

L'expéditeur envoie des blocs de 1 Mio. Mesure du 25/12/2026, les deux côtés sur la même machine à deux cœurs, 2,5 Go : 60 Mo/s en blocs de 256 Kio, 65 en 1 Mio, 58 en 4 Mio. La mémoire reste stable quelle que soit la taille du fichier. Pour mesurer de nouveau : `tool/mesure_transfert.dart`.

## Déroulé

L'expéditeur (E) se connecte au destinataire (D), dont l'empreinte est déjà connue. Il prouve son identité par la signature décrite dans le modèle de sécurité, en mode `transfer`. D refuse tout appareil non associé.

| Sens | Message | Contenu |
|---|---|---|
| D → E | `ready` | D attend une proposition (`offer`) ou une reprise (`resume`) |
| E → D | `offer` | Nombre d'entrées et taille totale. `again` : jeton de l'envoi arrêté que celui-ci termine |
| E → D | `files` | Pages de `[chemin, taille]`. Taille -1 : dossier vide |
| E → D | `offer-end` | Fin de la liste |
| D → E | `accept` | Jeton aléatoire de 256 bits, après l'accord de la personne. `from` : première entrée à envoyer, lors d'un nouvel essai |
| E → D | `start` | Le même jeton |
| E → D | `file`, données, `end` | Pour chaque fichier : numéro et position de départ, contenu, SHA-256 du fichier entier |
| Les deux | `pause`, `play` | Voir plus bas |
| D → E | `progress` | Octets réellement écrits, cinq fois par seconde au plus et au moins toutes les cinq secondes. `kept` : entrées complètes et rangées |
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

## Nouvel essai après un arrêt (0.10.0)

Annulation, coupure de plus de 10 minutes, disque plein, fichier abîmé : les fichiers complets et vérifiés restent en place, seul celui qui était en route est effacé.

1. `cancel` et `error` portent aussi `kept`. L'expéditeur affiche ainsi combien de fichiers sont vraiment arrivés.
2. « Réessayer » envoie la même liste avec `again`. D redemande l'accord, en disant combien il reste.
3. D compare la liste, entrée par entrée, à ce qu'il avait rangé (chemin et taille), et contrôle que chaque élément principal est toujours là. Il s'arrête à la première différence et répond par `from`.
4. Un dossier commencé est complété au même endroit.

Limites : D garde cela en mémoire. S'il ferme KATCHI entre-temps, tout repart, à côté de l'existant (« nom (2) »). Une version avant 0.10 ignore `again`, ne donne pas `kept` et efface tout, comme avant. Un fichier modifié sans changer de taille entre les deux essais n'est pas renvoyé.

## Règles du destinataire

- La liste reçue fait foi : numéro, ordre et taille de chaque fichier doivent correspondre.
- Les chemins viennent de l'extérieur. Chemin absolu, `..` ou caractère de contrôle : la proposition est refusée. Les caractères et noms interdits par Windows sont remplacés sur tous les systèmes.
- Au plus 20 000 entrées et 32 niveaux de dossiers.
- Rien n'est écrasé : un nom déjà pris devient `nom (2).ext`.
- L'espace libre est contrôlé avant le premier octet sur Android et Windows. Les systèmes Apple libèrent de la place à la demande : un disque plein y est signalé pendant l'écriture.
- Fichier par fichier : chacun reste provisoire jusqu'à sa vérification, puis devient visible. Une application en morceaux attend le dernier : incomplète, elle ne sert à rien et s'efface.
- Un programme reçu sur ordinateur ne se lance jamais depuis KATCHI : seul son dossier s'ouvre.

## Emplacement des fichiers reçus

| Système | Dossier |
|---|---|
| Android 10 et plus | Téléchargements/KATCHI |
| Android 7 à 9 | Dossier de l'application |
| iOS | Fichiers, Sur mon iPhone, KATCHI |
| macOS, Windows | Téléchargements/KATCHI |

## Groupes (0.13.0)

Un partage de groupe est une suite d'envois ordinaires, un par membre, chacun avec son accord et sa reprise. La proposition porte en plus `group`, l'identifiant du groupe : le destinataire en affiche le nom s'il le connaît et si l'expéditeur en fait partie. L'attente de la réponse passe de 2 à 10 minutes.

Un membre absent, occupé ou perdu de vue est retenté toutes les 10 secondes, tant que le partage est ouvert. Avant chaque envoi, l'expéditeur lui transmet la dernière liste du groupe.

Les sessions de groupe utilisent la même poignée de main, en mode `groupe` : `entrer`, `inviter`, ou `point` pour comparer les listes.

## Délais

- Accord : 2 minutes.
- Signe de vie toutes les 5 secondes ; 20 secondes de silence : connexion considérée perdue.
- Session en pause ou interrompue : 10 minutes, puis le jeton expire.

## Limites connues

- iOS : pas encore de sélection de dossier, et le système copie chaque fichier choisi avant de le donner à KATCHI.
- Android 10 : un dossier vide n'est pas créé.
- Les raccourcis (liens symboliques) d'un dossier ne sont pas envoyés.
- Sur iPhone, un transfert s'interrompt après environ 30 secondes en arrière-plan, puis reprend au retour. Voir [connectivité](../architecture/connectivite.md).
