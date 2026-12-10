class PhotoTemplate {
  const PhotoTemplate({
    required this.name,
    required this.widthCm,
    required this.heightCm,
    required this.dpi,
    required this.headHeightFraction,
    required this.eyeLineFraction,
    required this.centerXFraction,
    this.replaceBackground = false,
    this.backgroundColor = 0xFFFFFFFF,
    this.outputFormat = 'jpg',
  });

  final String name;
  final double widthCm;
  final double heightCm;
  final int dpi;
  final double headHeightFraction;
  final double eyeLineFraction;
  final double centerXFraction;
  final bool replaceBackground;
  final int backgroundColor;
  final String outputFormat;

  int get pixelWidth => (widthCm / 2.54 * dpi).round();
  int get pixelHeight => (heightCm / 2.54 * dpi).round();

  PhotoTemplate copyWith({
    String? name,
    double? widthCm,
    double? heightCm,
    int? dpi,
    double? headHeightFraction,
    double? eyeLineFraction,
    double? centerXFraction,
    bool? replaceBackground,
    int? backgroundColor,
    String? outputFormat,
  }) => PhotoTemplate(
    name: name ?? this.name,
    widthCm: widthCm ?? this.widthCm,
    heightCm: heightCm ?? this.heightCm,
    dpi: dpi ?? this.dpi,
    headHeightFraction: headHeightFraction ?? this.headHeightFraction,
    eyeLineFraction: eyeLineFraction ?? this.eyeLineFraction,
    centerXFraction: centerXFraction ?? this.centerXFraction,
    replaceBackground: replaceBackground ?? this.replaceBackground,
    backgroundColor: backgroundColor ?? this.backgroundColor,
    outputFormat: outputFormat ?? this.outputFormat,
  );

  Map<String, Object?> toJson() => {
    'name': name, 'widthCm': widthCm, 'heightCm': heightCm, 'dpi': dpi,
    'headHeightFraction': headHeightFraction,
    'eyeLineFraction': eyeLineFraction,
    'centerXFraction': centerXFraction,
    'replaceBackground': replaceBackground,
    'backgroundColor': backgroundColor,
    'outputFormat': outputFormat,
  };

  factory PhotoTemplate.fromJson(Map<String, Object?> json) => PhotoTemplate(
    name: json['name'] as String? ?? 'Template',
    widthCm: (json['widthCm'] as num?)?.toDouble() ?? 3,
    heightCm: (json['heightCm'] as num?)?.toDouble() ?? 4,
    dpi: (json['dpi'] as num?)?.toInt() ?? 300,
    headHeightFraction: (json['headHeightFraction'] as num?)?.toDouble() ?? 0.56,
    eyeLineFraction: (json['eyeLineFraction'] as num?)?.toDouble() ?? 0.36,
    centerXFraction: (json['centerXFraction'] as num?)?.toDouble() ?? 0.5,
    replaceBackground: json['replaceBackground'] as bool? ?? false,
    backgroundColor: (json['backgroundColor'] as num?)?.toInt() ?? 0xFFFFFFFF,
    outputFormat: json['outputFormat'] as String? ?? 'jpg',
  );

  static const presets = <PhotoTemplate>[
    PhotoTemplate(name: '2 × 3 cm', widthCm: 2, heightCm: 3, dpi: 300,
      headHeightFraction: 0.56, eyeLineFraction: 0.36, centerXFraction: 0.5),
    PhotoTemplate(name: '3 × 4 cm', widthCm: 3, heightCm: 4, dpi: 300,
      headHeightFraction: 0.56, eyeLineFraction: 0.36, centerXFraction: 0.5),
    PhotoTemplate(name: '4 × 6 cm', widthCm: 4, heightCm: 6, dpi: 300,
      headHeightFraction: 0.56, eyeLineFraction: 0.36, centerXFraction: 0.5),
  ];
}
