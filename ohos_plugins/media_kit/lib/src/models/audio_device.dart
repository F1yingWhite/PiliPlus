/// Represents an audio output device reported by the playback engine.
class AudioDevice {
  final String name;
  final String description;

  const AudioDevice(this.name, this.description);

  factory AudioDevice.auto() => const AudioDevice('auto', '');

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AudioDevice && other.name == name;
  }

  @override
  int get hashCode => name.hashCode;

  @override
  String toString() => 'AudioDevice($name, $description)';
}
