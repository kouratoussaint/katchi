# Modèle de sécurité : proposition

**Statut : proposition du 24/12/2026, à valider avant tout code réseau.** Couvre l'identité, l'association et la vérification des clés (Lot 03), et le cadre du transfert (Lot 04).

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
- L'annonce contient la version du protocole, le nom et le type d'appareil. Pas d'empreinte : elle permettrait de suivre un appareil d'un réseau à l'autre.
- Un appareil n'est affiché « Disponible » qu'après une connexion TLS réussie, jamais sur la seule foi de l'annonce.
- Si le réseau filtre mDNS : QR Code, ou saisie de l'adresse et du port.

## 3. Connexion chiffrée

- TCP avec TLS 1.3 obligatoire ; les versions antérieures sont refusées.
- Aucun certificat n'est accepté par défaut : l'empreinte doit être celle du QR Code, celle d'un appareil connu, ou être confirmée par le code à comparer.
- Celui qui se connecte prouve son identité en signant un message qui contient les deux empreintes et deux nombres aléatoires. Une preuve interceptée ne peut donc servir ni ailleurs ni plus tard.

Cette signature remplace le certificat client de TLS : la pile TLS de Dart rejette un certificat client autosigné qu'elle ne connaît pas encore, ce qui empêche une première association.

## 4. Association de deux appareils

### Par QR Code

L'appareil qui reçoit affiche un QR Code contenant : version, adresses et port locaux, empreinte de son certificat, secret aléatoire de 128 bits. L'autre le scanne, vérifie l'empreinte et prouve qu'il connaît le secret.

Le QR Code expire après 2 minutes, ne sert qu'une fois, et devient invalide après 5 essais faux.

### Par code à comparer

Pour deux ordinateurs, ou sans caméra : les deux écrans affichent le même code à 6 chiffres, et chaque personne confirme qu'il est identique. Le code dépend des deux certificats ; un intermédiaire ferait apparaître deux codes différents. Il aurait une chance sur un million par tentative.

L'appareil qui reçoit s'engage sur son nombre aléatoire avant de voir celui de l'autre (empreinte envoyée d'abord, valeur ensuite). Sans cela, un intermédiaire pourrait chercher un code identique par essais successifs.

### Durée

L'association dure jusqu'à la fermeture de l'application. La mémorisation (« appareil de confiance ») arrive au Lot 05.

## 5. Accord et transfert (Lot 04)

- Chaque envoi demande un accord, même depuis un appareil de confiance.
- Après l'accord, le destinataire crée un jeton aléatoire de 256 bits, valable pour ce transfert et cet appareil seulement, et qui expire après 10 minutes d'inactivité.
- Chaque fichier est vérifié par SHA-256 avant d'être déclaré reçu.

## Essai réalisé

Prototype jetable, hors du dépôt, avec Dart 3.14.4 sous Linux, sur une seule machine. Il valide le principe, pas le comportement sur de vrais appareils.

| Situation | Résultat |
|---|---|
| QR Code correct ; appareil connu | Acceptés |
| QR Code réutilisé, expiré, ou secret faux | Refusés |
| Appareil inconnu | Refusé |
| Intermédiaire, avec QR Code puis avec un appareil connu | Refusé |
| Code à comparer, sans intermédiaire | Même code des deux côtés |
| Code à comparer, intermédiaire actif, 300 essais | Codes toujours différents |
| Client limité à TLS 1.2 | Refusé |

Dans le prototype, le secret était invalidé dès le premier essai faux. La limite de 5 proposée ici évite qu'un tiers annule un QR Code avec un seul message.

## Paquets proposés

Relevés sur pub.dev le 24/12/2026. Leur compilation sur les quatre cibles reste à prouver.

| Besoin | Paquet | Licence | Remarque |
|---|---|---|---|
| Certificat et signature | `basic_utils` 5.8.2, `pointycastle` 4.0.0 | MIT | Dernières versions en février 2025, à surveiller |
| Stockage de la clé | `flutter_secure_storage` 11.2.0 | BSD-3 | Sur macOS, demande la capacité Keychain Sharing |
| mDNS | `bonsoir` 7.1.6 | MIT | Interfaces natives des quatre systèmes |
| Afficher un QR Code | `pretty_qr_code` 3.6.0 | MIT | Dart pur |
| Lire un QR Code | `flutter_zxing` 4.2.0 | MIT | Lecture locale, sur téléphone |

`mobile_scanner`, plus répandu, est écarté : sur Android il utilise Google ML Kit, qui envoie à Google des données de diagnostic et d'usage. C'est contraire à la promesse « sans Internet ».

## Autorisations

| Système | Nécessaire | Quand |
|---|---|---|
| Android | `INTERNET` (nom technique, même pour le réseau local), caméra | Caméra : au moment de scanner |
| Android, dès que l'application vise la version 17 (SDK 37) | `ACCESS_LOCAL_NETWORK` | Activation de la réception ou recherche |
| iOS | Réseau local, service `_katchi._tcp` déclaré, caméra | Première recherche, scan |
| macOS 15 et plus | Réseau local ; droits réseau client et serveur | Première recherche |
| Windows | Pare-feu Windows | Première réception |

Flutter 3.50.4 vise le SDK Android 36 : `ACCESS_LOCAL_NETWORK` n'est pas à demander maintenant, mais l'écran d'autorisation est prêt.

Références : [Android, réseau local](https://developer.android.com/privacy-and-security/local-network-permission), [Apple TN3179](https://developer.apple.com/documentation/technotes/tn3179-understanding-local-network-privacy), [données de ML Kit](https://developers.google.com/ml-kit/android-data-disclosure).

## Limites à connaître

- Le nom de l'appareil est visible par tout le réseau pendant la réception.
- Certains Wi-Fi publics isolent les appareils entre eux : aucun transfert n'y est possible, même par QR Code. Un point d'accès personnel contourne ce blocage.
- Installer l'application sur un iPhone demande une signature Apple. Sur Mac, elle est nécessaire pour un stockage fiable de la clé et de l'autorisation réseau.
