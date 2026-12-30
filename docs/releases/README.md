# Livraisons et état des plateformes

## 0.16.1 : installateur Windows, en validation

- **Windows : un installateur** (`KATCHI-Windows.exe`), en français ou en anglais, sans droits d'administrateur. Il met à jour par-dessus et se désinstalle depuis les réglages de Windows. Les composants Visual C++ de Microsoft sont fournis avec KATCHI, qui pouvait ne pas s'ouvrir sur un PC sans eux. Non signé : Windows affiche un avertissement au premier lancement. Vérifié en ligne à chaque version : installation, ouverture, mise à jour, désinstallation.
- Groupes : un départ fait pendant une mise à jour, ou un second départ du même groupe, est maintenant toujours annoncé aux autres.
- Rien d'autre ne change par rapport à la 0.16.0.

## 0.16.0 : envoi plus rapide, en validation

- **Chiffrement à l'écart de l'écran.** Dart chiffre par paquets de 8 Kio, avec un aller-retour par paquet dans la boucle de l'isolat. Sur celui de l'affichage, un émulateur Android plafonnait à 5 Mo/s. Chaque connexion a maintenant son isolat, et seules des trames entières en sortent (`lib/network/transport/secure_worker.dart`). Le chiffrement lui-même ne change pas : TLS 1.3, mêmes contrôles d'identité.
- **Blocs préparés d'avance** : deux à l'envoi, trois à la réception.
- **Contrôle des fichiers par le système** (SHA-256) sur Android, Mac, iPhone et Windows.
- **Wi-Fi de KATCHI en 5 GHz** quand le téléphone le permet. Si l'autre appareil ne le voit pas, un bouton de « Besoin d'aide ? » le recrée en 2,4 GHz.
- Compatible avec les versions précédentes, qui restent plus lentes : le gain complet demande la 0.16.0 des deux côtés.

Mesure du 30/12/2026, vraie application en version finale, ancien et nouveau moteur en alternance sur le même émulateur Android, neuf passages chacun, médianes (branche `essai/duel`) : envoi complet 12,3 puis 24,9 Mo/s, réception complète 8,2 puis 23,8 Mo/s. Essais réels en ligne sous Windows : 9 puis 24 Mo/s. Premier point de comparaison réel, avant correction : 7,5 Mo/s d'un Galaxy S22 Ultra vers un Mac, en 5 GHz.

## 0.15.0 : aperçu des fichiers, validé le 30/12/2026

- Un fichier montre son contenu à la place d'une icône : première page d'un PDF, image d'une vidéo, pochette d'une musique, première page ou diapositive d'un document. L'icône du type reste à côté du nom, et remplace l'aperçu quand il n'existe pas.
- Dans Envoyer, la sacoche, le suivi d'un envoi, la fin d'une réception et le détail d'un partage reçu. Un fichier seulement **proposé** garde son icône : rien n'est ouvert avant l'accord.
- C'est le système qui prépare l'aperçu, sur l'appareil. Android : PDF, vidéo, pochette. Mac et iPhone : tout ce que le système sait montrer. Windows : ce que l'Explorateur sait montrer, donc variable d'un PC à l'autre.
- Word, Excel et PowerPoint sur Android et Windows : seulement si le document contient son propre aperçu.
- Rien ne change dans les échanges entre appareils : compatible avec la 0.13.0 et la 0.14.0.

## 0.14.0 : nouvelle présentation, validé le 30/12/2026

- Tous les écrans suivent le « Concept A » : cartes blanches, dégradés, étiquettes d'état, vagues orange ; clair et sombre, ordinateur et téléphone. Le détail est dans `docs/ui_ux/README.md`.
- **Envoyer** : recherche par nom, affichage en vignettes ou en liste, résumé de la sélection en bas.
- **Transferts** : filtres Tous, Reçus, Envoyés, En cours. Pendant un partage, on peut consulter la liste puis revenir au suivi.
- **Réglages** : pages Appareils retenus, Confidentialité et À propos.
- **Ordinateur** : raccourcis du clavier.
- Compatible avec la 0.13.0 : rien ne change dans les échanges entre appareils.

## 0.13.0 : partage de groupe et réception hors de l'écran, validé le 30/12/2026

- **Groupes** : on crée un groupe, on fait scanner son code (tout le monde en même temps s'il le faut), ou on ajoute un appareil visible, qui accepte. Un groupe est gardé, et compte 20 appareils au plus. N'importe quel membre peut partager avec tous.
- Chaque membre voit la demande, accepte ou refuse. L'expéditeur suit chacun en direct et peut relancer. Les absents et les occupés sont servis à leur tour, tant que le partage reste ouvert. Une demande de groupe attend 10 minutes, au lieu de 2.
- Le créateur retire quelqu'un ou supprime le groupe ; un membre peut le quitter.
- **Android** : si la personne recevait, KATCHI reste à l'écoute hors de l'écran, avec une notification et un bouton « Arrêter ». Réglable. Balayer KATCHI des applications récentes l'arrête. Sur iPhone, KATCHI doit rester ouvert.
- La notification d'une demande propose « Accepter » (Android, Mac).
- Première ouverture : KATCHI demande le prénom, si le nom de l'appareil ne le contient pas.
- Écran sombre : automatique au départ, comme le reste de l'appareil.
- Finitions : message d'échec partiel plus court, appareils près des cercles sur ordinateur, boutons alignés sur la liste, interrupteurs éteints plus visibles.
- Les partages un à un restent compatibles avec la 0.12.0. Un groupe demande la 0.13.0 sur tous ses appareils ; une version plus ancienne qui scanne son code propose de mettre à jour.
- À confirmer sur de vrais appareils : combien de téléphones tiennent ensemble sur le Wi-Fi créé par un téléphone. Android en limite souvent le nombre à huit environ. Une box ou un routeur n'a pas cette limite.

## 0.12.0 : appareils de confiance, validé le 29/12/2026

- Un appareil retenu peut devenir « de confiance » : ses fichiers arrivent sans demander. Réglage dans Réglages et Appareils, ou case à cocher sur la demande.
- KATCHI est alors prêt à recevoir dès son ouverture. Sur téléphone, il doit rester ouvert ; sur ordinateur, la fenêtre peut être fermée.
- La recherche de Wi-Fi proches s'arrête quand la fenêtre est cachée.

## 0.11.1 : application Android plus légère, validé le 29/12/2026

- Un seul fichier pour les téléphones récents et anciens, sans la version pour émulateurs, avec le code compressé.
- Logos embarqués dans un format plus léger, points identiques ; logo complet inutilisé retiré.
- La compilation échoue si le fichier dépasse 40 Mo ou contient un autre processeur (`tool/verifier_apk.py`).

## 0.11.0 : le Wi-Fi du téléphone, visible sur l'ordinateur, validé le 29/12/2026

- Android 10 et plus : le Wi-Fi créé par KATCHI s'appelle `DIRECT-KA-KATCHI-4821-Prénom`, avec un mot de passe court déduit de son numéro (`katchi4821`). Ce numéro reste le même pour un téléphone. Si le Wi-Fi est éteint, Android propose de l'allumer.
- Mac et Windows : KATCHI voit ce Wi-Fi dans Accueil, Envoyer, Recevoir et Appareils, et le rejoint d'un clic. Le système demande l'accord « position » la première fois (Mac, Windows 11 24H2). Refusé, KATCHI donne le nom et le mot de passe à choisir à la main.
- Nom et mot de passe affichés sur Recevoir. « Créer un Wi-Fi » est un bouton de Recevoir et d'Envoyer ; l'aide passe derrière « ? ».
- Du téléphone vers l'ordinateur aussi : créer le Wi-Fi depuis Envoyer, puis « Se connecter » sur l'ordinateur.
- À confirmer sur de vrais appareils : la connexion du Mac et du PC. Les machines d'essai n'ont pas de carte Wi-Fi.

## 0.10.1 : corrections de la revue d'interface, validé le 29/12/2026

- Recevoir : nom lisible en écran sombre, marge autour des noms longs, « Arrêter » plus discret, et Tchi au lieu de cercles vides quand le code n'est pas encore là.
- Appareils : la personne d'abord, le modèle en dessous. Deux téléphones du même modèle se distinguent.
- Très grands caractères et petits téléphones : plus de mot coupé ni de consigne cachée sous les boutons ; le code à scanner cède de la place.
- Fin d'une réception : aperçu de ce qui est arrivé, à toucher pour l'ouvrir.
- « Personnes retenues » devient « Appareils retenus ».
- Protocole inchangé : compatible avec la 0.10.0.

## 0.10.0 : rien de perdu, et le menu « Partager », validé le 29/12/2026

- Un partage arrêté garde les fichiers complets. « Réessayer » n'envoie que le reste. Il faut la 0.10 des deux côtés ; avec une version plus ancienne, le partage marche comme avant.
- Android : KATCHI dans le menu « Partager » des autres applications (photos, vidéos, musiques, documents, un ou plusieurs). Les textes seuls attendront.
- Mac : « Ouvrir avec » du Finder, et dépôt sur l'icône du Dock.
- Un fichier reçu s'ouvre d'un appui dans le détail du partage, et se renvoie à quelqu'un d'autre.
- Petits téléphones : appareils proches visibles à l'accueil, boutons de Recevoir et d'Envoyer toujours visibles, noms qui ne couvrent plus la sacoche.
- L'onglet choisi reste visible, « Voir ma sacoche » remplace « Envoyer 3 éléments », l'erreur de code s'affiche en rouge, et l'aide décrit le Wi-Fi créé tout seul.

iPhone et Windows n'ont pas encore de menu « Partager » : iPhone demande un compte développeur Apple.

## 0.9.0 : Wi-Fi créé tout seul et appareils à proximité, validé le 29/12/2026

- Sur Android 8 et plus, toucher Recevoir sans aucun réseau crée le Wi-Fi KATCHI et montre le code à scanner. « Arrêter » l'éteint. Un simple redémarrage ou une coupure passagère n'en crée pas.
- Côté envoi, sans réseau, KATCHI propose tout de suite de scanner le code.
- Accueil : les appareils prêts à recevoir remplacent les derniers partages, qui restent dans Transferts. « Chercher » relance la recherche. Toucher un appareil prépare l'envoi à son nom.
- Recevoir et la recherche repartent seuls dès qu'un réseau apparaît.
- Corrigé : sur les téléphones à puce Unisoc, le réseau mobile pouvait passer pour un Wi-Fi.
- Compatible avec la 0.8.0.

## 0.8.0 : sacoche, détail des partages, code à taper et barre du Mac, validé le 29/12/2026

- Envoyer s'ouvre sur « Tout » : photos, vidéos, musiques et documents se choisissent ensemble. « Votre sacoche » les range ensuite par type, avant de choisir à qui les envoyer.
- Détail de chaque partage, dès la fin ou depuis la liste : avec qui, quand, durée, vitesse, et pour chaque fichier son nom, sa taille et son heure d'arrivée. Les partages d'avant la 0.8.0 n'ont pas cette liste.
- Première connexion : l'appareil qui demande affiche un code, et la personne le tape sur l'appareil qui reçoit la demande.
- Mac : icône dans la barre du haut, avec Envoyer, Recevoir, Transferts, dossier et Réglages. Fermer la fenêtre laisse KATCHI ouverte ; « Quitter KATCHI » la ferme. Réglable.
- Une première connexion demande la 0.8.0 des deux côtés. Les appareils déjà retenus et le scan du code continuent avec la 0.4.0 et plus.

## 0.7.1 : bouton retour, validé le 29/12/2026

- Le bouton ou le geste retour d'Android rouvre l'écran précédent : la sous-page se ferme, puis la section d'avant revient telle qu'elle était.
- Sur l'accueil, un premier appui affiche « Appuyez encore sur Retour pour quitter », un second quitte.
- Pendant un partage, KATCHI demande avant de quitter.
- Corrigé : sur Android 16, le système pouvait fermer l'application sans la prévenir.

## 0.7.0 : envoi d'applications, validé le 29/12/2026

- Sur Android, onglet « Applis » : les applications installées par la personne, avec leur icône. Celles du système n'y sont pas.
- Une application faite de plusieurs morceaux part entière, et arrive dans son propre dossier.
- À l'arrivée sur Android, KATCHI propose de l'installer ou de la mettre à jour. Android demande toujours lui-même confirmation.
- Les applications reçues restent disponibles dans Transferts, « Applications reçues ».
- Vers un iPhone ou un ordinateur, KATCHI prévient qu'elles ne s'y installent pas.
- Sur ordinateur, l'onglet sert à choisir des fichiers d'installation. L'iPhone ne laisse pas partager ses applications.
- Seul le programme est envoyé : ni compte, ni données, ni fichiers complémentaires de jeu.
- Protocole inchangé depuis la 0.4.0.
- À prévoir pour le Play Store : déclarer `REQUEST_INSTALL_PACKAGES`. Le partage de fichiers fait partie des usages admis, à condition que la fiche le présente comme une fonction principale.

## 0.6.0 : refonte de l'interface, validé le 29/12/2026

- Nouveaux écrans, textes simples, animations, sons et écran sombre, avec Tchi pour guide.
- Photos, vidéos et musique du téléphone à choisir directement dans KATCHI sur Android.
- Ouvrir « Recevoir » suffit pour recevoir ; le code affiché se renouvelle seul.
- Scanner le code d'un proche depuis « Envoyer » envoie aussitôt la sélection.
- Un code de secours de dix caractères remplace l'adresse et le port. Ceux de la 0.5.0 restent acceptés.
- Le choix de retenir l'appareil se fait en répondant au code à comparer.
- Protocole inchangé depuis la 0.4.0.
- À prévoir pour le Play Store : déclarer l'accès aux photos, aux vidéos et à la musique, et le justifier.

## 0.5.0 : Lot 06, validé le 29/12/2026

- Point d'accès créé par un téléphone Android, et rejoint par QR Code depuis un autre.
- Guide « Sans Wi-Fi commun » pour chaque système.
- Recherche par Bluetooth, facultative.
- Sur Android, un transfert continue écran éteint ou dans une autre application.
- Confirmation avant de quitter pendant un transfert, sur ordinateur.
- Compatible avec la 0.4.0.

## 0.4.0 : Lot 05, validé le 29/12/2026

- Pause et reprise depuis les deux appareils.
- Après une coupure, le transfert reprend seul là où il s'était arrêté, pendant 10 minutes.
- Appareils de confiance : plus besoin de refaire l'association. L'accord reste demandé à chaque envoi.
- Historique local des 500 derniers transferts, effaçable.
- Notifications quand KATCHI n'est pas au premier plan.
- Les deux appareils doivent avoir la même version : le protocole a changé.

## 0.3.1 : nom des appareils

- Le nom affiché est celui du téléphone ou de l'ordinateur, sinon son modèle. Android donnait auparavant toujours « localhost », remplacé par un numéro.
- Compatible avec la 0.3.0.

## 0.3.0 : Lot 04, validé le 25/12/2026 sur Android et macOS, dans les deux sens

- Envoi et réception de fichiers et de dossiers, avec accord à chaque envoi, progression, vitesse, temps restant et annulation.
- SHA-256 de chaque fichier contrôlé avant de l'enregistrer.
- Glisser-déposer sur ordinateur.
- Les deux appareils doivent avoir la même version : le protocole a changé.
- Autorisation d'accès au stockage retirée sur Android.

## 0.2.1 : fenêtre d'ordinateur

- L'interface entière grandit et rétrécit avec la fenêtre.
- La taille de départ (1120 x 740) montre tous les écrans sans défilement, hors longues listes.

## 0.2.0 : Lot 03, validé le 25/12/2026 sur Android et macOS

- Identité de l'appareil, recherche mDNS, association par QR Code ou par code à comparer, saisie d'adresse, nom modifiable.
- Correction du plantage de la version macOS au redimensionnement.
- Aucun fichier ne peut encore être envoyé ni reçu.

## Lot 02, validé le 24/12/2026

Interface complète : tous les états des écrans, choix du destinataire, confirmations, accessibilité, formats mobile, tablette et ordinateur. Aucune fonction réseau ni sélection de fichier.

## 0.1.0 : Lot 01, validé le 24/12/2026

Projet, thème, navigation, dix écrans squelettes, tests et compilation automatique.

Une compilation réussie ne vaut pas validation sur un appareil.

| Plateforme | Compilation | Essai sur appareil |
|---|---|---|
| Android | Réussie le 24/12/2026 | Non testé |
| iOS (sans signature) | Réussie le 24/12/2026 | Non testé |
| Windows | Réussie le 24/12/2026 | Non testé |
| macOS (Intel et ARM) | Réussie le 24/12/2026 | Non testé |
