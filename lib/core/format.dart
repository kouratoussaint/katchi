/// Textes français pour les tailles, vitesses, durées et dates.
library;

import 'models/transfer.dart';

const _nbsp = '\u00A0';

/// Unités décimales (1 Go = 1 000 000 000 octets), comme Android, iOS et macOS.
String formatBytes(num bytes) {
  const units = ['octets', 'ko', 'Mo', 'Go', 'To'];
  var value = bytes.toDouble();
  var unit = 0;
  while (unit < units.length - 1 && _rounded(value, unit) >= 1000) {
    value /= 1000;
    unit++;
  }
  if (unit == 0) {
    return '${value.round()}$_nbsp${value.round() < 2 ? 'octet' : 'octets'}';
  }
  final digits = _digits(value, unit);
  var text = value.toStringAsFixed(digits);
  if (digits > 0) text = text.replaceFirst(RegExp(r'\.?0+$'), '');
  return '${text.replaceFirst('.', ',')}$_nbsp${units[unit]}';
}

int _digits(double value, int unit) => switch (unit) {
  0 => 0,
  >= 3 => 2,
  _ => value < 100 ? 1 : 0,
};

double _rounded(double value, int unit) =>
    double.parse(value.toStringAsFixed(_digits(value, unit)));

String formatSpeed(double bytesPerSecond) => '${formatBytes(bytesPerSecond)}/s';

String formatPercent(double ratio) => '${(ratio * 100).floor()}$_nbsp%';

String formatDuration(Duration duration) {
  final seconds = duration.inSeconds;
  if (seconds < 60) return '$seconds${_nbsp}s';
  if (seconds < 3600) {
    final rest = seconds % 60;
    final minutes = '${seconds ~/ 60}${_nbsp}min';
    return rest == 0 ? minutes : '$minutes $rest${_nbsp}s';
  }
  final minutes = duration.inMinutes % 60;
  final hours = '${duration.inHours}${_nbsp}h';
  return minutes == 0 ? hours : '$hours $minutes${_nbsp}min';
}

String formatFileCount(int count) =>
    count < 2 ? '$count fichier' : '$count fichiers';

String formatTime(DateTime date) =>
    '${date.hour.toString().padLeft(2, '0')}:'
    '${date.minute.toString().padLeft(2, '0')}';

const _months = [
  'janvier',
  'février',
  'mars',
  'avril',
  'mai',
  'juin',
  'juillet',
  'août',
  'septembre',
  'octobre',
  'novembre',
  'décembre',
];

String formatDay(DateTime date, {required DateTime now}) {
  final day = DateTime.utc(date.year, date.month, date.day);
  final today = DateTime.utc(now.year, now.month, now.day);
  return switch (today.difference(day).inDays) {
    0 => 'Aujourd’hui',
    1 => 'Hier',
    _ =>
      '${date.day == 1 ? '1er' : date.day} '
          '${_months[date.month - 1]} ${date.year}',
  };
}

/// « 94 fichiers sur 100 », pour un partage arrêté avant la fin.
String keptCount(TransferRecord record) =>
    '${formatFileCount(record.keptFiles)} sur ${record.fileCount}';
