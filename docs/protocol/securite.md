# Modèle de sécurité

**Statut : validé le 25/12/2026.** Les sections 1 à 4 sont implémentées (Lot 03), la section 5 aussi (Lots 04 et 05, détails dans [transfert.md](transfert.md)).

## Ce que le modèle doit garantir

1. Personne sur le même Wi-Fi ne peut lire ni modifier les fichiers.
2. Personne ne peut se faire passer pour un appareil déjà associé.
3. Aucun fichier n'arrive sans l'accord du destinataire.
4. Rien ne passe par Internet.

Hors de portée : un appareil déjà piraté, ou une personne qui tient en main un appareil déverrouillé.

## 1. Identité d'un appareil

- Au premier lancement, l'application crée une clé ECDSA P-256 et un certificat autosigné.
- L'identité est l'empreinte SHA-256 de ce certificat. Le nom affiché (« Mon PC ») est modifiable et ne prouve rien.
- La clé privée reste sur l'appareil, dans le stockage sécurisé du système, et est exclue des sauvegardes. Réinstaller l'application crée une nouvelle identité.

## 2. Découverte

- Service mDNS `_katchi._tcp`, annoncé seulement quand la réception est activée et l'application ouverte.
- L'annonce contient la version du protocole, le nom, le type d'appareil, ses adresses locales et son port. Pas d'empreinte : elle permettrait de suivre un appareil d'un réseau à l'autre.
- Un appareil n'est affiché « Disponible » qu'après une connexion TLS réussie, jamais sur la seule foi de l'annonce.
- Bluetooth, si la personne l'active : mêmes informations que l'annonce mDNS, avec la même méfiance.
- Si le réseau filtre mDNS : QR Code, ou code de secours. Ce code contient l'adresse et le port, sans secret : le code à six chiffres est ensuite tapé comme d'habitude.

- Wi-Fi créé par KATCHI : son nom contient un numéro tiré de l'empreinte et le début du nom de l'appareil, et son mot de passe se déduit du numéro. Tout le monde peut donc le rejoindre, comme le Wi-Fi d'un café. Il ne donne pas accès à Internet, n'existe que pendant l'usage, et ne protège rien à lui seul : les garanties ci-dessus viennent de la connexion chiffrée et de l'accord du destinataire. Le numéro, stable, permettrait de reconnaître un téléphone d'un lieu à l'autre pendant que ce Wi-Fi est allumé.

## 3. Connexion chiffrée

- TCP avec TLS 1.3 obligatoire ; les versions antérieures sont refusées.
- Aucun certificat n'est accepté par défaut : l'empreinte doit être celle du QR Code, celle d'un appareil connu, ou être confirmée par le code à taper.
- Celui qui se connecte prouve son identité en signant un message qui contient les deux empreintes et deux nombres aléatoires. Une preuve interceptée ne peut donc servir ni ailleurs ni plus tard.

Cette signature remplace le certificat client de TLS : la pile TLS de Dart rejette un certificat client autosigné qu'elle ne connaît pas encore, ce qui empêche une première association.

## 4. Association de deux appareils

### Par QR Code

L'appareil qui reçoit affiche un QR Code contenant : version, adresses et port locaux, empreinte de son certificat, secret aléatoire de 128 bits. S'il a créé un point d'accès, le QR Code en contient aussi le nom et le mot de passe. L'autre le scanne, vérifie l'empreinte et prouve qu'il connaît le secret.

Le QR Code expire après 2 minutes, ne sert qu'une fois, et devient invalide après 5 essais faux.

### Par code à taper

L'appareil qui demande la connexion affiche un code à 6 chiffres, tiré au hasard. La personne le tape sur l'appareil qui reçoit la demande, où il n'est jamais affiché. Jusqu'à la 0.7, les deux écrans montraient le même code et chacun confirmait : il suffisait de répondre oui sans regarder.

Le code n'est jamais envoyé. Les deux appareils se prouvent qu'ils le connaissent, un bit après l'autre, en vingt tours : chacun s'engage sur son bit (HMAC-SHA256 avec un nombre aléatoire neuf), puis les engagements sont ouverts. Chaque engagement dépend aussi des deux certificats, des deux nombres aléatoires de la connexion et du rôle de celui qui le fait. C'est le principe de la « Passkey Entry » du Bluetooth.

- Un intermédiaire doit deviner chaque bit avant de le voir. À la première erreur, tout s'arrête et il n'a appris qu'un bit d'un code qui ne servira plus. Il a environ une chance sur un million par essai.
- La vérification protège les deux appareils : celui qui affiche le code n'accepte pas un simple « oui ».
- Une erreur de frappe fait afficher un nouveau code. Trois erreurs, un refus ou deux minutes d'attente mettent fin à la demande.
- L'ancienne méthode est refusée, pour qu'un attaquant ne puisse pas la demander à la place.

L'appareil qui reçoit s'engage toujours sur son nombre aléatoire avant de voir celui de l'autre.

### Durée

L'association dure jusqu'à la fermeture de l'application, sauf si la personne choisit de retenir l'appareil. L'empreinte vérifiée est alors conservée sur l'appareil, avec son nom et sa dernière adresse. Chaque appareil décide pour lui-même : il faut faire ce choix des deux côtés. La confiance se retire dans Réglages, avec effet immédiat. Retenir un appareil évite l'association, pas l'accord.

## 5. Accord et transfert (Lot 04)

- Chaque envoi demande un accord, même depuis un appareil retenu, sauf si la personne l'a déclaré « de confiance » sur l'appareil qui reçoit.
- Appareil de confiance : choix fait appareil par appareil, éteint au départ, confirmé, et retiré à tout moment. Il s'appuie sur l'empreinte vérifiée par le code, pas sur le nom. L'expéditeur ne peut ni le demander ni savoir qu'il existe. Une application reçue ainsi n'est jamais installée seule, et la réception peut être arrêtée en route.
- Avec au moins un appareil de confiance, KATCHI se rend visible et prêt à recevoir dès son ouverture. Il ne crée jamais de Wi-Fi de lui-même.
- Risque accepté : une personne qui tient l'appareil de confiance déverrouillé peut remplir le disque de l'autre.
- Après l'accord, le destinataire crée un jeton aléatoire de 256 bits, valable pour ce transfert et cet appareil seulement, et qui expire après 10 minutes d'inactivité.
- Chaque fichier est vérifié par SHA-256 avant d'être déclaré reçu.

## 6. Groupes (0.13.0)

- **Liste signée.** Un groupe est une liste d'empreintes, signée par son créateur avec la clé de son appareil. N'importe quel membre la transmet aux autres, personne d'autre ne peut la modifier. Son numéro augmente à chaque changement : une vieille liste ne remplace jamais une plus récente.
- **Entrer.** Le code affiché par le créateur contient un secret de 16 octets. L'appareil prouve qu'il le connaît, sur une connexion chiffrée où l'identité du créateur est déjà vérifiée. Contrairement au code de Recevoir, il sert à plusieurs personnes : il ne vaut que pendant 10 minutes, seulement tant qu'il est à l'écran, et se bloque après 20 essais faux. Qui voit l'écran peut donc entrer ; le créateur voit chaque arrivée et peut retirer quelqu'un.
- **Être ajouté.** Seul un appareil déjà relié peut proposer un groupe, et la personne accepte.
- **Ce que donne un groupe.** Ses membres peuvent s'envoyer une demande sans code, car leur empreinte vient du créateur. Chaque réception demande toujours l'accord de la personne. Être du même groupe ne rend pas un appareil « de confiance ».
- **Sortir.** Seul le créateur peut retirer quelqu'un ou supprimer le groupe, et cette parole n'est acceptée que sur une connexion avec lui. Un appareil retiré garde l'ancienne liste, donc les noms des membres, jusqu'à ce qu'il revoie le créateur.
- Deux membres échangent, dès qu'ils se voient, les listes qui manquent à l'autre et l'adresse des membres visibles. Un appareil étranger au groupe n'apprend rien.

## Vérifications

`test/network` ouvre de vraies connexions TLS locales et vérifie : QR Code réutilisé, expiré ou au secret faux ; invalidation au cinquième essai ; signature d'une autre clé ; intermédiaire qui relaie ou qui se fait passer pour chaque appareil ; refus de chaque côté ; données invalides ; TLS 1.2 ; adresses Internet.

`integration_test/reseau_test.dart` vérifie sur une vraie machine le stockage sécurisé, l'association par la carte réseau et mDNS. GitHub Actions le lance sur Android, Windows et macOS. La recherche mDNS n'y est pas vérifiable sur macOS : ces Mac virtuels ne la permettent pas, même à un programme Apple minimal. Les deux rôles y tournent sur la même machine : l'essai entre deux appareils se fait à la main.

## Paquets

Compilés sur les quatre cibles.

| Besoin | Paquet | Licence | Remarque |
|---|---|---|---|
| Certificat et signature | `basic_utils` 5.8.2, `crypto` | MIT, BSD-3 | Dernière version de `basic_utils` en février 2025, à surveiller |
| Stockage de la clé | `flutter_secure_storage` 11.2.0 | BSD-3 | Sur macOS, trousseau de session : fonctionne sans signature Apple |
| mDNS | `bonsoir` 7.1.6 | MIT | Interfaces natives des quatre systèmes |
| Afficher un QR Code | `pretty_qr_code` 3.6.0 | MIT | Dart pur |
| Lire un QR Code | `flutter_zxing` 4.2.0 | MIT | Lecture locale, sur téléphone |

`mobile_scanner`, plus répandu, est écarté : sur Android il utilise Google ML Kit, qui envoie à Google des données de diagnostic et d'usage. C'est contraire à la promesse « sans Internet ».

## Autorisations

| Système | Nécessaire | Quand |
|---|---|---|
| Android | `INTERNET` (nom technique, même pour le réseau local), caméra | Caméra : au moment de scanner |
| Android, dès que l'application vise la version 17 (SDK 37) | `ACCESS_LOCAL_NETWORK` | Activation de la réception ou recherche |
| Android | Appareils Wi-Fi à proximité (position avant Android 13) | Création d'un point d'accès |
| Android, iOS, macOS | Bluetooth | Activation dans Réglages |
| iOS | Réseau local, service `_katchi._tcp` déclaré, caméra | Première recherche, scan |
| macOS 15 et plus | Réseau local ; droits réseau client et serveur | Première recherche |
| Android | Service visible « appareil connecté » | Hors de l'écran, si la personne recevait |
| Windows | Pare-feu Windows | Première réception |
| Android 13 et plus, iOS, macOS | Notifications ; un refus ne bloque rien | Première réception ou premier envoi |

Flutter 3.50.4 vise le SDK Android 36 : `ACCESS_LOCAL_NETWORK` n'est pas à demander maintenant, mais l'écran d'autorisation est prêt.

Références : [Android, réseau local](https://developer.android.com/privacy-and-security/local-network-permission), [Apple TN3179](https://developer.apple.com/documentation/technotes/tn3179-understanding-local-network-privacy), [données de ML Kit](https://developers.google.com/ml-kit/android-data-disclosure).

## Limites à connaître

- Sur macOS et iOS, le système ne dit pas s'il attend une réponse ou si l'accès au réseau local est refusé. KATCHI affiche alors la demande d'autorisation et reprend seul après accord.
- Sans signature Apple stable, macOS peut redemander l'accès au trousseau ou au réseau à chaque nouvelle version d'essai.
- Si le trousseau est indisponible, l'identité ne dure que le temps de l'ouverture. Elle n'est jamais écrite ailleurs.
- Le nom de l'appareil est visible par tout le réseau pendant la réception. C'est celui des réglages du système, par exemple « MacBook de Awa » ; il se change dans Réglages.
- Certains Wi-Fi publics isolent les appareils entre eux : aucun transfert n'y est possible, même par QR Code. Un point d'accès personnel contourne ce blocage.
- Installer l'application sur un iPhone demande une signature Apple. Sur Mac, elle évite de répéter les autorisations.

## Applications reçues

KATCHI n'installe rien seul. La personne touche « Installer », donne une fois son accord dans les réglages d'Android, puis Android pose sa propre question et contrôle la signature. Le nom et l'icône affichés sont lus dans l'application elle-même, pas dans le nom du fichier. Android refuse une mise à jour signée par quelqu'un d'autre.

Pour lister les applications à envoyer, KATCHI ne demande à voir que celles qui s'ouvrent depuis l'écran d'accueil. Cette liste ne quitte pas le téléphone.

## Liste des partages

Depuis la 0.8.0, le nom, la taille et l'heure de chaque fichier partagé sont gardés sur l'appareil, pour le détail des partages : 500 partages, 2000 éléments chacun. « Effacer la liste » supprime aussi ces noms. Rien n'est envoyé ailleurs, et les notifications ne citent toujours aucun fichier.
