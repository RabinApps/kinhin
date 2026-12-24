import 'dart:async';

/// The clock of a poll: looks again and again, often while someone is watching and seldom while nobody is.
///
/// The next wait starts when a look ends, so a slow daemon never gets two looks at once from here.
///
/// Timers stand still while the machine sleeps, so the wait goes in steps of [_step]. A clock that is far ahead after one
/// means that the machine slept, and then it looks at once: what the app knows is old, and the daemon may be gone.
final class Poller {
  /// Creates a poll that runs [_look], which must not throw.
  Poller(
    this._look, {
    this.watchedInterval = const Duration(seconds: 3),
    this.idleInterval = const Duration(seconds: 12),
    this.now = DateTime.now,
  });

  static const _step = Duration(seconds: 3);

  /// How far the clock must be ahead. A busy app also runs its timers a little late.
  static const _sleep = Duration(seconds: 5);

  final Future<void> Function() _look;

  /// The clock of the wall.
  final DateTime Function() now;

  /// The wait between looks while [watched].
  final Duration watchedInterval;

  /// The wait between looks while not [watched].
  final Duration idleInterval;

  Timer? _timer;
  bool _running = false;
  bool _looking = false;
  bool _lookAgain = false;
  bool _watched = true;

  /// Whether something on screen shows what the poll brings.
  bool get watched => _watched;

  /// Looks at once when someone starts to watch: what is on screen is old by then.
  set watched(bool value) {
    if (value == _watched) return;
    _watched = value;
    if (!_running) return;
    if (value) {
      _tick();
    } else if (!_looking) {
      _wait();
    }
  }

  /// Looks now, and then keeps looking until [stop].
  void start() {
    if (_running) return;
    _running = true;
    _tick();
  }

  /// Ends the poll. A look under way still finishes.
  void stop() {
    _running = false;
    _timer?.cancel();
  }

  void _tick() {
    _timer?.cancel();
    if (_looking) {
      _lookAgain = true;
      return;
    }
    unawaited(_lookOnce());
  }

  Future<void> _lookOnce() async {
    _looking = true;
    do {
      _lookAgain = false;
      await _look();
    } while (_lookAgain && _running);
    _looking = false;
    if (_running) _wait();
  }

  void _wait([Duration? time]) {
    final left = time ?? (_watched ? watchedInterval : idleInterval);
    final step = left < _step ? left : _step;
    final before = now();
    _timer?.cancel();
    _timer = Timer(step, () {
      final hasSlept = now().difference(before) > step + _sleep;
      left > step && !hasSlept ? _wait(left - step) : _tick();
    });
  }
}
