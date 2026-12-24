import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Ajoute les licences OFL de Poppins et Inter à la page des licences.
void registerFontLicenses() {
  LicenseRegistry.addLicense(() async* {
    for (final family in ['Poppins', 'Inter']) {
      final text = await rootBundle.loadString('assets/fonts/OFL-$family.txt');
      yield LicenseEntryWithLineBreaks([family], text);
    }
  });
}
