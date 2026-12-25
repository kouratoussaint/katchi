# Livraisons et état des plateformes

## 0.6.0 : refonte de l'interface, en validation

- Nouveaux écrans, textes simples, animations, sons et écran sombre, avec Tchi pour guide.
- Photos, vidéos et musique du téléphone à choisir directement dans KATCHI sur Android.
- Ouvrir « Recevoir » suffit pour recevoir ; le code affiché se renouvelle seul.
- Scanner le code d'un proche depuis « Envoyer » envoie aussitôt la sélection.
- Un code de secours de dix caractères remplace l'adresse et le port. Ceux de la 0.5.0 restent acceptés.
- Le choix de retenir l'appareil se fait en répondant au code à comparer.
- Protocole inchangé depuis la 0.4.0.
- À prévoir pour le Play Store : déclarer l'accès aux photos, aux vidéos et à la musique, et le justifier.

## 0.5.0 : Lot 06, en validation

- Point d'accès créé par un téléphone Android, et rejoint par QR Code depuis un autre.
- Guide « Sans Wi-Fi commun » pour chaque système.
- Recherche par Bluetooth, facultative.
- Sur Android, un transfert continue écran éteint ou dans une autre application.
- Confirmation avant de quitter pendant un transfert, sur ordinateur.
- Compatible avec la 0.4.0.

## 0.4.0 : Lot 05, en validation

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
