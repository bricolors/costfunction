// lib/model/print_recipe.dart

enum DitheringAlgorithm {
  atkinson,
  floydSteinberg,
  jjn,
}

enum PrintStrategy {
  manual,
  antigravityAdaptive,
}


class PrintRecipe {
  final String id;
  final String name;
  final String description;
  final double brightness;
  final double contrast;

  // 이미지 보정 파라미터
  final double gamma;
  final double exposure;
  final double blacks;
  final double whites;

  // 이진화(Binarization) 파라미터
  final int otsuOffset; // Otsu 임계값에 가감할 오프셋
  final int? fixedThreshold; // 고정 임계값 (null이면 Otsu 사용)

  // 디더링 및 정규화 설정
  final bool useDithering;
  final DitheringAlgorithm algorithm;
  final bool useNormalization; // 명암 범위 정규화 (보정 시 일관성 확보)

  // 지능형 전략 설정
  final PrintStrategy strategy;
  final double sauvolaK;
  final int sauvolaWindowSize;
  final double backgroundEdgePercent;

  // 출력 크기
  final int targetWidth;

  PrintRecipe({
    required this.id,
    required this.name,
    this.description = '',
    this.brightness = 1.0,
    this.contrast = 1.0,
    this.gamma = 1.0,
    this.exposure = 0.0,
    this.blacks = 0.0,
    this.whites = 0.0,
    this.otsuOffset = 15,
    this.fixedThreshold,
    this.useDithering = true,
    this.algorithm = DitheringAlgorithm.atkinson,
    this.useNormalization = false,
    this.targetWidth = 576,
    this.strategy = PrintStrategy.manual,
    this.sauvolaK = 0.20,
    this.sauvolaWindowSize = 25,
    this.backgroundEdgePercent = 0.07,
  });

  // --- 최종 확정 표준 알고리즘 (Set A: JJN 최적화) ---
  
  /// JJN 기반의 최적화된 표준 레시피
  /// 전체적으로 사진을 밝게 뽑기 위해 노출 상향, 임계값 조정
  factory PrintRecipe.standard() {
    return PrintRecipe(
      id: 'jjn_standard_v2',
      name: 'JJN_BRIGHT',
      description: '얼굴이 밝고 화사하게 나오도록 최적화 (노출+0.45, 대비 0.90, 임계값 140)',
      exposure: 0.45,      // 원래 0.25 -> 0.45 (강력한 밝기 부스트, 얼굴이 화사해짐)
      contrast: 0.90,      // 원래 0.92 -> 0.90 (어두운 그림자가 너무 까매지지 않게 조절)
      gamma: 0.85,         // 원래 0.90 -> 0.85 (중간톤을 밝게 끌어올려 전체적으로 환하게 만듦)
      targetWidth: 576,
      useNormalization: false,
      fixedThreshold: 140, // 원래 120 -> 140 (더 넓은 영역을 흰색으로 남김)
      algorithm: DitheringAlgorithm.jjn,
    );
  }

  // 운영용 폴백 - 모든 모드를 표준으로 통합
  factory PrintRecipe.legacy(double avgLum) => PrintRecipe.standard();
  factory PrintRecipe.pro(double avgLum) => PrintRecipe.standard();

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'brightness': brightness,
      'contrast': contrast,
      'gamma': gamma,
      'exposure': exposure,
      'blacks': blacks,
      'whites': whites,
      'otsuOffset': otsuOffset,
      'fixedThreshold': fixedThreshold,
      'useDithering': useDithering,
      'algorithm': algorithm.name,
      'useNormalization': useNormalization,
      'targetWidth': targetWidth,
      'strategy': strategy.name,
      'sauvolaK': sauvolaK,
      'sauvolaWindowSize': sauvolaWindowSize,
      'backgroundEdgePercent': backgroundEdgePercent,
    };
  }

  PrintRecipe copyWith({
    String? id,
    String? name,
    double? brightness,
    double? contrast,
    double? gamma,
    double? exposure,
    double? blacks,
    double? whites,
    int? otsuOffset,
    int? fixedThreshold,
    bool? useDithering,
    DitheringAlgorithm? algorithm,
    bool? useNormalization,
    int? targetWidth,
    PrintStrategy? strategy,
    double? sauvolaK,
    int? sauvolaWindowSize,
    double? backgroundEdgePercent,
  }) {
    return PrintRecipe(
      id: id ?? this.id,
      name: name ?? this.name,
      brightness: brightness ?? this.brightness,
      contrast: contrast ?? this.contrast,
      gamma: gamma ?? this.gamma,
      exposure: exposure ?? this.exposure,
      blacks: blacks ?? this.blacks,
      whites: whites ?? this.whites,
      otsuOffset: otsuOffset ?? this.otsuOffset,
      fixedThreshold: fixedThreshold ?? this.fixedThreshold,
      useDithering: useDithering ?? this.useDithering,
      algorithm: algorithm ?? this.algorithm,
      useNormalization: useNormalization ?? this.useNormalization,
      targetWidth: targetWidth ?? this.targetWidth,
      strategy: strategy ?? this.strategy,
      sauvolaK: sauvolaK ?? this.sauvolaK,
      sauvolaWindowSize: sauvolaWindowSize ?? this.sauvolaWindowSize,
      backgroundEdgePercent: backgroundEdgePercent ?? this.backgroundEdgePercent,
    );
  }
}
