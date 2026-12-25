# KATCHI

**Le transfert de fichiers sans frontières**, par FasoSoft.

Application gratuite de transfert local de fichiers entre appareils proches, pour Android, iOS, Windows et macOS. Sans Internet, sans compte et sans publicité.

> **État : Lot 04.** Les appareils s'associent et s'échangent fichiers et dossiers sur le réseau local, par une connexion chiffrée. La pause, la reprise, l'historique et les appareils de confiance ne sont pas encore livrés ; l'interface l'indique.

## Lancer le projet

Flutter 3.50.4 (Dart 3.14.4).

```bash
flutter pub get
flutter run
```

## Vérifier

```bash
dart format --output=none --set-exit-if-changed lib test catalogue integration_test
flutter analyze
flutter test
```

GitHub Actions refait ces contrôles à chaque envoi, puis compile les quatre plateformes. Les résultats sont dans l'onglet **Actions**.

## Documentation

- [Architecture et dépendances](docs/architecture/README.md)
- [Interface et identité visuelle](docs/ui_ux/README.md)
- [Protocole et sécurité](docs/protocol/README.md)
- [Livraisons et état des plateformes](docs/releases/README.md)

## Droits

© 2026 FasoSoft. Aucune licence d'utilisation n'est accordée pour l'instant. Poppins et Inter sont distribuées sous licence SIL OFL 1.1 (`assets/fonts`).
