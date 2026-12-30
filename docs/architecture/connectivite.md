# Se relier et rester relié (Lot 06)

## Moyens de se trouver

| Moyen | Android | iOS | Windows | macOS |
|---|---|---|---|---|
| Même Wi-Fi (mDNS) | Oui | Oui | Oui | Oui |
| QR Code : afficher / scanner | Oui / Oui | Oui / Oui | Oui / Non | Oui / Non |
| Code de secours | Oui | Oui | Oui | Oui |
| Bluetooth, facultatif | Oui | Oui | Oui | Oui |
| Créer un Wi-Fi dans KATCHI | Android 8 et plus, au nom KATCHI dès Android 10 | Non | Non | Non |
| Rejoindre ce Wi-Fi par QR Code | Android 10 et plus | Non | Non | Non |
| Voir ce Wi-Fi et le rejoindre d'un clic | Non | Non | Oui, avec l'accord « position » dès 11 24H2 | Oui, avec l'accord « position » |

« Non » vient du système, pas d'un oubli : iOS réserve ces fonctions à des applications signées avec un droit particulier, un ordinateur ne laisse pas une application ordinaire créer un Wi-Fi. L'écran « Besoin d'aide ? » donne alors la marche à suivre dans les réglages.

## Point d'accès

- Android 10 et plus : groupe Wi-Fi Direct (`WifiP2pManager.createGroup`, `WifiGroup.kt`), seul moyen public de choisir le nom et le mot de passe. Pour les autres appareils, c'est un Wi-Fi ordinaire. Il demande que le Wi-Fi soit allumé, et n'interrompt pas la connexion en cours.
- Le nom commence par `DIRECT-KA-KATCHI-`, puis un numéro et le début du nom de l'appareil (`katchi_wifi.dart`). Android donne toujours l'adresse 192.168.49.1 au téléphone : les KATCHI de ce réseau s'essaient directement sur le port 47827, sans dépendre de mDNS, que certains téléphones ne font pas passer par ces réseaux.
- Mac : `CoreWLAN` (`WifiChannel.swift`), dans le bac à sable : le droit réseau suffit pour joindre `airportd`, vérifié sur macOS 15. Windows : `wlanapi` par FFI (`windows_wifi.dart`). La recherche se répète toutes les douze secondes, jamais pendant un partage.
- À défaut, ou avant Android 10 : `WifiManager.startLocalOnlyHotspot`, réseau sans Internet, dont Android choisit le nom et le mot de passe à chaque création. Il disparaît avec KATCHI.
- Créé tout seul quand la personne touche Recevoir sans aucun réseau, ou à la main depuis « Besoin d'aide ? ». Pas lors d'un redémarrage automatique : sur certains téléphones, il couperait le Wi-Fi habituel, qui n'a peut-être disparu que quelques secondes.
- « Arrêter » l'éteint. Un passage dans une autre application le garde, pour ceux qui l'ont rejoint.
- Le QR Code de Recevoir contient alors ce nom et ce mot de passe. Qui voit l'écran peut rejoindre le réseau, comme il pouvait déjà s'associer. Les fichiers restent protégés par TLS et par l'accord.
- Pour rejoindre, `WifiNetworkSpecifier` : Android montre le réseau et demande l'accord. Ce réseau ne sert qu'à KATCHI ; les autres applications gardent le leur.
- Avant Android 13, le système range ces fonctions sous l'autorisation « position ». KATCHI ne lit jamais la position, et ne la demande plus à partir d'Android 13.

## Recherche depuis l'accueil

Elle démarre avec l'accueil et vérifie les appareils toutes les 10 secondes tant que KATCHI est à l'écran. Chez Apple, elle attend un premier appui sur « Chercher », car le système pose alors sa question sur le réseau local. Seuls les appareils ouverts sur Recevoir apparaissent.

## Hors de l'écran (0.13.0)

- **Android** : si la réception était ouverte, ou un partage de groupe, un service visible garde KATCHI joignable. Il n'existe que hors de l'écran, garde le Wi-Fi éveillé, et s'arrête au retour, d'un appui sur « Arrêter », ou si la personne balaie KATCHI. Certaines marques arrêtent quand même les applications en arrière-plan pour économiser la batterie.
- **iPhone** : le système ferme les connexions. KATCHI doit rester ouvert.
- **Mac et Windows** : KATCHI écoute tant qu'il est ouvert ; sur Mac, même fenêtre fermée.

KATCHI ouvre la réception dès son lancement si un appareil de confiance ou un groupe peut l'appeler, sans jamais créer de Wi-Fi.

## Bluetooth

Éteint par défaut, à activer dans Réglages. L'appareil qui reçoit publie une fiche lisible : nom, type, adresses locales, port. Rien de plus que l'annonce Wi-Fi. Un appareil lu par Bluetooth n'est proposé qu'après une connexion TLS réussie. Sinon, Tchi signale qu'il est proche mais sur un autre Wi-Fi. Aucun fichier ne passe par Bluetooth.

## Pendant un transfert

| Système | Écran éteint ou autre application |
|---|---|
| Android | Service au premier plan avec notification ; processeur et Wi-Fi maintenus |
| iOS | Environ 30 secondes, puis interruption et reprise au retour |
| macOS | Ni ralentissement (App Nap) ni mise en veille |
| Windows | Mise en veille empêchée |

Certains téléphones ajoutent leurs propres économies d'énergie et peuvent arrêter quand même une application. Le transfert reprend alors seul si KATCHI n'a pas été fermé.

Sur ordinateur, fermer la fenêtre pendant un transfert demande confirmation et prévient l'autre appareil.

## Paquets, examinés le 25/12/2026

| Paquet | Usage | Licence |
|---|---|---|
| `universal_ble` 3.5.1 | Annonce et lecture Bluetooth sur les quatre systèmes | BSD-3 |

`bluetooth_low_energy` est incompatible avec les autres paquets du projet. `flutter_blue_plus` ne sait pas annoncer un appareil, et pub.dev ne reconnaît pas sa licence. Le point d'accès et le service Android tiennent en deux fichiers Kotlin (`WifiChannel.kt`, `TransferService.kt`) : les paquets existants demandent la position ou ne gèrent pas ce type de réseau.
