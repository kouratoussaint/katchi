# Interface et identité visuelle

Références : dossier technique KATCHI v1, pack de références visuelles v1, puis « Concept A, Dynamique et moderne » (pack UI/UX v2) pour la mise en forme.

## Décisions validées

- Accueil mobile : « Envoyer » et « Recevoir » côte à côte.
- Sous les raccourcis de l'accueil : « Appareils à proximité » et « Chercher », à la place des derniers partages (demandé le 25/12/2026).
- Texte **blanc** sur l'orange (décidé le 30/12/2026, à la place du bleu nuit). L'orange y descend jusqu'à #E56A00 et le texte fait au moins 18 px : contraste de 3:1, minimum admis pour un grand texte.
- Barre inférieure mobile : Accueil, Envoyer, Recevoir, Transferts, Réglages.
- Icône d'application : symbole du logo sur fond blanc.
- Le logo PNG fourni est conservé comme source.
- Couleur d'erreur : #C81E1E, rouge des planches (#FE080B, #E60809) assombri pour rester lisible (5,7:1 sur blanc, 4,9:1 sur son fond teinté).
- Barre inférieure et boutons « Envoyer » et « Recevoir » : inchangés dans la refonte de la 0.6.0.
- Barre latérale dès 840 px de large, avec « Appareils » en plus.

## Refonte de la 0.6.0

Maquette « KATCHI avec Tchi », validée le 25/12/2026. Logo, nom, signature, couleurs et polices restent ceux du pack.

- **Tchi**, pigeon messager, guide et réagit à chaque moment. Il n'y a pas de réglage pour le masquer. Ses 14 attitudes sont des images animées tirées d'un modèle 3D fait pour KATCHI (`assets/tchi/`), avec une image fixe pour les personnes qui réduisent les animations.
- **Couleurs qui parlent** : ce qui part est bleu, ce qui arrive est orange (`KatchiPalette`).
- **Avancement** : une barre où Tchi avance de l'expéditeur vers le destinataire. Grise en pause, Tchi dort dessus.
- **Mots simples** : l'écran ne parle ni d'adresse, ni de port, ni de chiffrement. Seule exception, le nom exact d'un réglage du système que la personne doit retrouver.
- **Écran sombre** et **sons**, réglables. Les sons sont courts, se taisent en mode silencieux et ne coupent pas la musique.
- **Sacoche** : tous les types se choisissent ensemble, puis sont rangés par type avant de choisir à qui les envoyer.
- **Fichiers** : sur Android, photos, vidéos et musique s'affichent dans KATCHI, après accord, catégorie par catégorie. Un refus laisse le sélecteur du système. Ailleurs, le sélecteur du système.
- Un fichier annoncé par l'autre appareil n'est jamais ouvert : les vignettes viennent de fichiers choisis ici ou, à la fin d'une réception, de fichiers acceptés, vérifiés et rangés. Les autres aperçus (PDF, vidéo, pochette, document) sont préparés par le système, deux à la fois, dans `lib/storage/previews.dart`. Une image de plus de 40 Mo ou de 120 millions de points garde son icône.
- **Nom des appareils** : la personne d'abord, le modèle en dessous (« Marie », « iPhone »). Un nom écrit autrement reste entier.

## Concept A, 0.14.0

Décisions du 30/12/2026, sur les planches du pack v2 :

- Pas de « Bonjour » avec un prénom : l'accueil dit seulement « Envoyez et recevez vos fichiers en toute simplicité ».
- Tchi reste sur tous les écrans, listes et historique compris, même là où la planche n'en montre pas.
- Le logo et l'icône d'application actuels sont gardés, pas ceux du pack.
- La recherche porte sur les fichiers ajoutés (Mac, Windows) et sur toute la galerie (Android).
- Les attitudes de la planche qui n'existent pas en 3D (loupe, tablette) sont remplacées par deux attitudes existantes.
- **Icônes** : celles de la planche, redessinées en tracés par `tool/generer_icones.py` (police `KatchiIcones`). Photos, vidéos, applications et documents en bleu, musique en rose, dossiers en orange, PDF en rouge ; téléphone vert, ordinateur bleu. Le PDF porte les lettres « PDF », pas le signe d'Adobe. Une icône absente de la planche vient de Material, dans le même trait.
- Mise en forme : fond en léger dégradé, cartes blanches ombrées (`Surface`), étiquettes d'état (`StatusChip`), vagues orange sur l'accueil et la réception.
- Raccourcis du clavier (Commande sur Mac, Ctrl sur Windows) : 1 à 6 pour les sections, O pour choisir des fichiers, F pour chercher, virgule pour les réglages.

## Fenêtre d'ordinateur

`lib/app/window_scale.dart` met toute l'interface à l'échelle de la fenêtre, de 80 % à 170 %. L'interface dispose toujours d'au moins 1120 x 740 : ce qui tient à cette taille tient à toutes les autres. Le contenu occupe toute la largeur, comme sur les planches. `test/widget/window_test.dart` ouvre chaque état dans six tailles et refuse tout défilement.

## États des écrans

Chaque écran lit son état dans un fournisseur Riverpod. Une action non fournie laisse sa commande désactivée ou masquée.

`catalogue/` présente tous les états avec des données d'exemple, sous un bandeau « DONNÉES D'EXEMPLE ». Il se lance à part, n'entre pas dans l'application livrée, et un test le vérifie :

```bash
flutter run -t catalogue/main.dart
```

## Accessibilité

Vérifié par les tests, pour chaque état : contraste des textes, zones tactiles d'au moins 48 px, libellés pour lecteur d'écran. L'affichage est contrôlé sur six formats, dont un petit téléphone avec texte agrandi à 160 %. Sur ordinateur, tout est accessible au clavier avec un repère visible.

L'essai avec TalkBack, VoiceOver et le Narrateur sur de vrais appareils reste à faire.

## Logo

`assets/branding/katchi_logo_officiel.png` est le fichier fourni, inchangé. `tool/generate_brand_assets.py` en découpe trois versions (symbole, nom, logo avec signature) et place le symbole sur fond blanc pour les icônes. Rien n'est redessiné ni recoloré.

## À valider ou à fournir

- Cloche et recherche : présentes sur une planche, absentes du dossier, non reprises.
