import 'package:flutter/widgets.dart' show StringCharacters;

/// Sépare « iPhone de Marie » en « Marie » et « iPhone ». La personne vient en
/// premier : c'est elle qu'on cherche, et c'est la fin d'un nom qui se coupe.
///
/// Un nom écrit autrement reste entier.
({String title, String? model}) splitDeviceName(String name) {
  for (final (pattern, owner, model) in [(_french, 2, 1), (_english, 1, 2)]) {
    final match = pattern.firstMatch(name);
    if (match != null) {
      return (title: match.group(owner)!, model: match.group(model));
    }
  }
  return (title: name, model: null);
}

// La majuscule distingue « PC de Marie » de « PC de bureau ».
final _french = RegExp(r"^(\S.*?)\s+(?:de\s+|d[’'])(\p{Lu}.*)$", unicode: true);
final _english = RegExp(r"^(\S.*?)[’']s\s+(\S.*)$");

/// « Awa » et « Galaxy A14 » donnent « Galaxy A14 d’Awa ». Trop long, c'est le
/// modèle qui raccourcit : le prénom doit rester entier.
String nameWithPerson(String person, String model, int maxLength) {
  final name = person.trim();
  final first =
      '${name.characters.first.toUpperCase()}${name.characters.skip(1)}';
  final vowel = RegExp(r'^[AEIOUYHÀÂÄÉÈÊËÎÏÔÖÙÛÜ]').hasMatch(first);
  final end = vowel ? ' d’$first' : ' de $first';
  final room = maxLength - end.characters.length;
  final short = model.characters.length <= room
      ? model
      : model.characters.take(room).toString().trim();
  return '$short$end';
}
