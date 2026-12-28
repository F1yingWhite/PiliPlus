/// Audio stream format parameters.
class AudioParams {
  final String? format;
  final int? sampleRate;
  final String? channels;
  final int? channelCount;
  final String? hrChannels;

  const AudioParams({
    this.format,
    this.sampleRate,
    this.channels,
    this.channelCount,
    this.hrChannels,
  });

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AudioParams &&
        other.format == format &&
        other.sampleRate == sampleRate &&
        other.channels == channels &&
        other.channelCount == channelCount &&
        other.hrChannels == hrChannels;
  }

  @override
  int get hashCode =>
      Object.hash(format, sampleRate, channels, channelCount, hrChannels);

  @override
  String toString() =>
      'AudioParams(format: $format, sampleRate: $sampleRate, channels: $channels, channelCount: $channelCount, hrChannels: $hrChannels)';
}
