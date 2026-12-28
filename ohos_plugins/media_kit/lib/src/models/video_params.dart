/// Video stream format and geometry parameters.
class VideoParams {
  final String? pixelformat;
  final String? hwPixelformat;
  final int? w;
  final int? h;
  final int? dw;
  final int? dh;
  final double? aspect;
  final double? par;
  final String? colormatrix;
  final String? colorlevels;
  final String? primaries;
  final String? gamma;
  final double? sigPeak;
  final String? light;
  final String? chromaLocation;
  final int? rotate;
  final String? stereoIn;
  final int? averageBpp;
  final String? alpha;

  const VideoParams({
    this.pixelformat,
    this.hwPixelformat,
    this.w,
    this.h,
    this.dw,
    this.dh,
    this.aspect,
    this.par,
    this.colormatrix,
    this.colorlevels,
    this.primaries,
    this.gamma,
    this.sigPeak,
    this.light,
    this.chromaLocation,
    this.rotate,
    this.stereoIn,
    this.averageBpp,
    this.alpha,
  });

  VideoParams copyWith({
    String? pixelformat,
    String? hwPixelformat,
    int? w,
    int? h,
    int? dw,
    int? dh,
    double? aspect,
    double? par,
    String? colormatrix,
    String? colorlevels,
    String? primaries,
    String? gamma,
    double? sigPeak,
    String? light,
    String? chromaLocation,
    int? rotate,
    String? stereoIn,
    int? averageBpp,
    String? alpha,
  }) {
    return VideoParams(
      pixelformat: pixelformat ?? this.pixelformat,
      hwPixelformat: hwPixelformat ?? this.hwPixelformat,
      w: w ?? this.w,
      h: h ?? this.h,
      dw: dw ?? this.dw,
      dh: dh ?? this.dh,
      aspect: aspect ?? this.aspect,
      par: par ?? this.par,
      colormatrix: colormatrix ?? this.colormatrix,
      colorlevels: colorlevels ?? this.colorlevels,
      primaries: primaries ?? this.primaries,
      gamma: gamma ?? this.gamma,
      sigPeak: sigPeak ?? this.sigPeak,
      light: light ?? this.light,
      chromaLocation: chromaLocation ?? this.chromaLocation,
      rotate: rotate ?? this.rotate,
      stereoIn: stereoIn ?? this.stereoIn,
      averageBpp: averageBpp ?? this.averageBpp,
      alpha: alpha ?? this.alpha,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is VideoParams &&
        other.pixelformat == pixelformat &&
        other.hwPixelformat == hwPixelformat &&
        other.w == w &&
        other.h == h &&
        other.dw == dw &&
        other.dh == dh &&
        other.aspect == aspect &&
        other.par == par &&
        other.colormatrix == colormatrix &&
        other.colorlevels == colorlevels &&
        other.primaries == primaries &&
        other.gamma == gamma &&
        other.sigPeak == sigPeak &&
        other.light == light &&
        other.chromaLocation == chromaLocation &&
        other.rotate == rotate &&
        other.stereoIn == stereoIn &&
        other.averageBpp == averageBpp &&
        other.alpha == alpha;
  }

  @override
  int get hashCode => Object.hash(
    pixelformat,
    hwPixelformat,
    w,
    h,
    dw,
    dh,
    aspect,
    par,
    colormatrix,
    colorlevels,
    primaries,
    gamma,
    sigPeak,
    light,
    chromaLocation,
    rotate,
    stereoIn,
    averageBpp,
    alpha,
  );

  @override
  String toString() =>
      'VideoParams(pixelformat: $pixelformat, hwPixelformat: $hwPixelformat, w: $w, h: $h, dw: $dw, dh: $dh, aspect: $aspect, rotate: $rotate)';
}
