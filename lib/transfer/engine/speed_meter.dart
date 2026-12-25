/// Vitesse mesurée sur les dernières secondes, à partir d'octets confirmés.
class SpeedMeter {
  static const _window = Duration(seconds: 4);
  static const _minimum = Duration(seconds: 1);

  final _samples = <(Duration, int)>[];

  void add(Duration at, int bytes) {
    _samples.add((at, bytes));
    while (_samples.length > 2 && at - _samples[1].$1 >= _window) {
      _samples.removeAt(0);
    }
  }

  /// Nul tant que la mesure est trop courte pour être fiable.
  double? get bytesPerSecond {
    if (_samples.length < 2) return null;
    final (start, first) = _samples.first;
    final (end, last) = _samples.last;
    final elapsed = end - start;
    if (elapsed < _minimum) return null;
    return (last - first) *
        Duration.microsecondsPerSecond /
        elapsed.inMicroseconds;
  }

  /// Nul si la vitesse est inconnue ou nulle.
  Duration? remaining(int bytes) {
    final speed = bytesPerSecond;
    if (speed == null || speed <= 0) return null;
    return Duration(seconds: (bytes / speed).ceil());
  }
}
