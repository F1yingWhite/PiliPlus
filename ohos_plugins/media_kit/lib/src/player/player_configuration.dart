import 'package:media_kit/src/models/player_log.dart';

/// Configuration options supplied when creating a `Player`.
class PlayerConfiguration {
  final int bufferSize;
  final bool osc;
  final bool vid;
  final bool vo;
  final String? title;
  final void Function()? ready;
  final bool muted;
  final bool async;
  final bool pitch;
  final MPVLogLevel logLevel;
  final List<String> protocolWhitelist;
  final Map<String, String> options;

  const PlayerConfiguration({
    this.bufferSize = 32 * 1024 * 1024,
    this.osc = false,
    this.vid = true,
    this.vo = true,
    this.title,
    this.ready,
    this.muted = false,
    this.async = true,
    this.pitch = false,
    this.logLevel = MPVLogLevel.error,
    this.protocolWhitelist = const <String>[
      'udp',
      'rtp',
      'tcp',
      'tls',
      'data',
      'file',
      'http',
      'https',
      'crypto',
    ],
    this.options = const <String, String>{},
  });
}
