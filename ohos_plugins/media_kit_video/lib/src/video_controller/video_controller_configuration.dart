/// Configuration for creating a [VideoController].
class VideoControllerConfiguration {
  final String? vo;
  final String? hwdec;
  final int? width;
  final int? height;
  final bool enableHardwareAcceleration;
  final bool androidAttachSurfaceAfterVideoParameters;
  final double scale;

  const VideoControllerConfiguration({
    this.vo,
    this.hwdec,
    this.width,
    this.height,
    this.enableHardwareAcceleration = true,
    this.androidAttachSurfaceAfterVideoParameters = true,
    this.scale = 1.0,
  });
}
