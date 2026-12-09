import 'dart:async';

import 'package:flutter/services.dart';

import 'player_service.dart';

/// Mediální klávesy, tlačítka na sluchátkách a panel médií ve Windows
/// (System Media Transport Controls). Nativní část je ve
/// windows/runner/media_controls.cpp.
class WindowsMediaControls {
  WindowsMediaControls(this.p, {required this.onPlayWhenIdle});

  final PlayerService p;

  /// Spustí něco k přehrání, když je fronta prázdná (klávesa Play).
  final Future<void> Function() onPlayWhenIdle;

  static const _channel = MethodChannel('musicore/media_controls');
  final _subs = <StreamSubscription<dynamic>>[];
  DateTime _lastSent = DateTime.fromMillisecondsSinceEpoch(0);
  bool _hadTrack = false;

  void start() {
    _channel.setMethodCallHandler(_onCall);
    p.addListener(_send);
    _subs.add(p.player.stream.duration.listen((_) => _send()));
    _subs.add(p.player.stream.position.listen((_) {
      // Pozice pro posuvník v panelu médií, stačí jednou za pár sekund.
      if (DateTime.now().difference(_lastSent) > const Duration(seconds: 5)) {
        _send();
      }
    }));
  }

  Future<dynamic> _onCall(MethodCall call) async {
    switch (call.method) {
      case 'button':
        switch (call.arguments as String?) {
          case 'play':
            if (p.current == null) {
              await onPlayWhenIdle();
            } else {
              await p.player.play();
            }
          case 'pause':
          case 'stop':
            await p.player.pause();
          case 'next':
            await p.next();
          case 'previous':
            await p.previous();
          case 'fastForward':
            await p.seek(p.player.state.position + const Duration(seconds: 10));
          case 'rewind':
            final back = p.player.state.position - const Duration(seconds: 10);
            await p.seek(back < Duration.zero ? Duration.zero : back);
        }
      case 'seek':
        final ms = call.arguments as int? ?? 0;
        await p.seek(Duration(milliseconds: ms));
        _send();
    }
    return null;
  }

  void _send() {
    final t = p.current;
    _lastSent = DateTime.now();
    if (t == null) {
      if (_hadTrack) {
        _hadTrack = false;
        _invoke('clear');
      }
      return;
    }
    _hadTrack = true;
    final dur = p.player.state.duration > Duration.zero
        ? p.player.state.duration
        : (t.duration ?? Duration.zero);
    _invoke('update', {
      'title': t.title,
      'artist': t.artist,
      'album': t.album,
      'artUri': t.sourceId == null
          ? ''
          : 'https://i.ytimg.com/vi/${t.sourceId}/hqdefault.jpg',
      'playing': p.playing,
      'hasPrevious': true,
      'hasNext': p.index + 1 < p.queue.length || p.radio,
      'positionMs': p.player.state.position.inMilliseconds,
      'durationMs': dur.inMilliseconds,
    });
  }

  void _invoke(String method, [Object? args]) {
    _channel.invokeMethod<Object?>(method, args).catchError((Object _) => null);
  }

  void dispose() {
    p.removeListener(_send);
    for (final s in _subs) {
      s.cancel();
    }
    _channel.setMethodCallHandler(null);
  }
}
