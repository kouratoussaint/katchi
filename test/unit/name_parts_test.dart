import 'package:flutter_test/flutter_test.dart';
import 'package:katchi/core/name_parts.dart';

void main() {
  test('la personne d’abord, puis le modèle', () {
    for (final (name, title, model) in [
      ('iPhone de Jo', 'Jo', 'iPhone'),
      ('Téléphone d’Awa', 'Awa', 'Téléphone'),
      ("Mac d'Élise", 'Élise', 'Mac'),
      ('MacBook Pro de Marie de Souza', 'Marie de Souza', 'MacBook Pro'),
      ('Awa’s Galaxy A14', 'Awa', 'Galaxy A14'),
      ('Mon PC', 'Mon PC', null),
      ('TECNO SPARK 20', 'TECNO SPARK 20', null),
      ('Ordinateur de bureau', 'Ordinateur de bureau', null),
      ('de Jo', 'de Jo', null),
    ]) {
      expect(splitDeviceName(name), (title: title, model: model));
    }
  });
}
