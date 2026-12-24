import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../desktop/login_item.dart';
import '../../state/app_log.dart';

/// Whether the system opens the app at login. The system's list is the only truth: this shows it, and keeps nothing.
final class LoginSwitch extends ChangeNotifier {
  /// Creates the switch of [_item] and reads it. Without an item the app cannot be on the list.
  LoginSwitch(this._item, {this._log}) {
    unawaited(look());
  }

  final LoginItem? _item;
  final AppLog? _log;
  LoginItemState _state = LoginItemState.off;
  int _changes = 0;
  Future<LoginItemFailure?> _lastChange = Future.value();
  bool _disposed = false;

  /// Whether this copy of the app can be on the list.
  bool get isSupported => _item?.isSupported ?? false;

  /// Whether the app is on the list. During a change, what was asked for.
  bool get isOn => _state != LoginItemState.off;

  /// Whether the app is on the list, but the user must still allow it in the system's settings.
  bool get needsApproval => _state == LoginItemState.needsApproval;

  /// Reads the list again: the user can also change it in the system's settings.
  Future<void> look() async {
    if (!isSupported) return;
    final state = await _item!.state();
    // A change that began since then reads it when it ends.
    if (_changes == 0) _show(state);
  }

  /// Puts the app on the list or takes it off, after the changes before it. Answers what went wrong.
  Future<LoginItemFailure?> turn({required bool on}) {
    _changes++;
    _show(LoginItemState.from(on));
    return _lastChange = _lastChange.then((_) => _perform(on: on));
  }

  Future<LoginItemFailure?> _perform({required bool on}) async {
    LoginItemFailure? failure;
    try {
      await _item!.turn(on: on);
      _log?.info('app', 'launch-at-login: ${on ? 'registered' : 'removed'} main-app login item');
    } on LoginItemFailure catch (error) {
      failure = error;
      error is LoginItemNeedsApproval
          ? _log?.warn('app', 'launch-at-login: registered; waiting for approval in System Settings')
          : _log?.error('app', 'launch-at-login ${on ? 'register' : 'unregister'} failed: $error');
    }
    _changes--;
    await look();
    return failure;
  }

  void _show(LoginItemState state) {
    if (_disposed || state == _state) return;
    _state = state;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
