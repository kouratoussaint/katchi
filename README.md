# KATCHI

**Le transfert de fichiers sans frontières**, par FasoSoft.

Application gratuite de transfert local de fichiers entre appareils proches, pour Android, iOS, Windows et macOS. Sans Internet, sans compte et sans publicité.

> **État : Lot 01.** L'application contient la navigation et les écrans squelettes. Aucun transfert, aucune découverte d'appareil et aucune sélection de fichier ne fonctionne encore ; l'interface l'indique.

## Lancer le projet

Flutter 3.50.4 (Dart 3.14.4).

```bash
flutter pub get
flutter run
```

## Vérifier

```bash
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
```

GitHub Actions refait ces contrôles à chaque envoi, puis compile les quatre plateformes. Les résultats sont dans l'onglet **Actions**.

## Documentation

- [Architecture et dépendances](docs/architecture/README.md)
- [Interface et identité visuelle](docs/ui_ux/README.md)
- [Protocole : décisions à prendre](docs/protocol/README.md)
- [Livraisons et état des plateformes](docs/releases/README.md)

## Droits

© 2026 FasoSoft. Aucune licence d'utilisation n'est accordée pour l'instant. Poppins et Inter sont distribuées sous licence SIL OFL 1.1 (`assets/fonts`).
