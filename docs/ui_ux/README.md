# Interface et identité visuelle

Référence : dossier technique KATCHI v1 et pack de références visuelles v1.

## Décisions validées

- Accueil mobile : « Envoyer » et « Recevoir » côte à côte.
- Texte bleu nuit sur l'orange : contraste de 6,8:1, contre 2,4:1 en blanc.
- Barre inférieure mobile : Accueil, Envoyer, Recevoir, Transferts, Réglages.
- Icône d'application : symbole du logo sur fond blanc.
- Le logo PNG fourni est conservé comme source.
- Couleur d'erreur : #C81E1E, rouge des planches (#FE080B, #E60809) assombri pour rester lisible (5,7:1 sur blanc, 4,9:1 sur son fond teinté).
- Barre latérale dès 840 px de large, avec « Appareils » en plus.

## Fenêtre d'ordinateur

`lib/app/window_scale.dart` met toute l'interface à l'échelle de la fenêtre, de 80 % à 170 %. L'interface dispose toujours d'au moins 1120 x 740 : ce qui tient à cette taille tient à toutes les autres. Le contenu occupe toute la largeur, comme sur les planches. `test/widget/window_test.dart` ouvre chaque état dans six tailles et refuse tout défilement.

## États des écrans

Chaque écran lit son état dans un fournisseur Riverpod. Dans l'application livrée, ces fournisseurs sont vides ; les lots 03 à 05 y brancheront les vraies données. Une action non fournie laisse sa commande désactivée ou masquée.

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
