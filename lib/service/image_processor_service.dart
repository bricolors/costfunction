// lib/service/image_processor_service.dart

import 'dart:math';
import 'package:image/image.dart' as img;
import 'package:flutter/foundation.dart';
import '../model/print_recipe.dart';


class ImageProcessorService {
  /// 역할: 원본 이미지에서 중앙 정사각 영역만 잘라냅니다.
  img.Image cropCenterSquare(img.Image src) {
    final int side = min(src.width, src.height);
    final int x = ((src.width - side) / 2).round();
    final int y = ((src.height - side) / 2).round();

    return img.copyCrop(
      src,
      x: x,
      y: y,
      width: side,
      height: side,
    );
  }

  /// 역할: 흑백 텍스트/일러스트 이미지를 감열 프린터용으로 변환합니다.
  /// - 그레이스케일 → 단순 이진화 (디더링 불필요: 이미 흑/백 이미지)
  /// - 상하 흰 여백 자동 제거 (trim)
  Future<img.Image> processPreResized(
    img.Image src, {
    double brightness = 1.0,
    double contrast = 1.0,
    double gamma = 1.0,
    int threshold = 200,
  }) async {
    // 1. 그레이스케일 변환
    final img.Image gray = img.grayscale(src);
    final int w = gray.width;
    final int h = gray.height;

    // 2. 픽셀 버퍼 추출
    final List<int> buf = List<int>.filled(w * h, 0);
    int ptr = 0;
    for (final pixel in gray) {
      buf[ptr++] = pixel.r.toInt().clamp(0, 255);
    }

    // 3. 단순 이진화 (threshold 이하 → 검정, 초과 → 흰색)
    //    텍스트/일러스트는 이미 흑백이므로 디더링이 필요 없음
    for (int i = 0; i < w * h; i++) {
      buf[i] = buf[i] < threshold ? 0 : 255;
    }

    // 4. 상하좌우 흰 여백 자동 제거 (trim)
    int topRow = 0;
    int bottomRow = h - 1;
    int leftCol = 0;
    int rightCol = w - 1;

    for (int y = 0; y < h; y++) {
      bool hasBlack = false;
      for (int x = 0; x < w; x++) {
        if (buf[y * w + x] == 0) { hasBlack = true; break; }
      }
      if (hasBlack) { topRow = y; break; }
    }

    for (int y = h - 1; y >= 0; y--) {
      bool hasBlack = false;
      for (int x = 0; x < w; x++) {
        if (buf[y * w + x] == 0) { hasBlack = true; break; }
      }
      if (hasBlack) { bottomRow = y; break; }
    }

    for (int x = 0; x < w; x++) {
      bool hasBlack = false;
      for (int y = topRow; y <= bottomRow; y++) {
        if (buf[y * w + x] == 0) { hasBlack = true; break; }
      }
      if (hasBlack) { leftCol = x; break; }
    }

    for (int x = w - 1; x >= 0; x--) {
      bool hasBlack = false;
      for (int y = topRow; y <= bottomRow; y++) {
        if (buf[y * w + x] == 0) { hasBlack = true; break; }
      }
      if (hasBlack) { rightCol = x; break; }
    }

    // 약간의 여백(4px)만 남기기
    topRow = (topRow - 4).clamp(0, h - 1);
    bottomRow = (bottomRow + 4).clamp(0, h - 1);
    leftCol = (leftCol - 4).clamp(0, w - 1);
    rightCol = (rightCol + 4).clamp(0, w - 1);

    final int trimmedW = rightCol - leftCol + 1;
    final int trimmedH = bottomRow - topRow + 1;

    // 5. 결과 이미지 생성 (원본 너비인 frameWidth로 만들고 중앙에 배치)
    final img.Image result = img.Image(width: w, height: trimmedH, numChannels: 3);
    
    // 확실하게 흰색으로 채우기
    for (final p in result) {
      p.r = 255;
      p.g = 255;
      p.b = 255;
    }
    
    final int dstX = ((w - trimmedW) / 2).round().clamp(0, w);
    for (int y = 0; y < trimmedH; y++) {
      for (int x = 0; x < trimmedW; x++) {
        final int v = buf[(y + topRow) * w + (x + leftCol)];
        final p = result.getPixel(dstX + x, y);
        p..r = v..g = v..b = v;
      }
    }
    return result;
  }

  /// 역할: 레시피에 따라 전체 이미지 파이프라인(리사이즈 -> 보정 -> 디더링)을 실행합니다.
  Future<ProcessedResult> process(img.Image src, PrintRecipe recipe) async {
    // 1. Resize (가장 먼저 크기 조정)
    final img.Image resized = img.copyResize(
      src,
      width: recipe.targetWidth,
      height: recipe.targetWidth,
      interpolation: img.Interpolation.average,
    );

    // 2. Color Correction (컬러 상태에서 노출, 대비, 감마 보정 수행)
    final img.Image adjusted = img.adjustColor(
      resized,
      brightness: recipe.brightness,
      contrast: recipe.contrast,
      gamma: recipe.gamma,
      exposure: recipe.exposure,
    );

    // 3. Grayscale (보정된 컬러 정보를 명도로 단순화)
    final img.Image grayscale = img.grayscale(adjusted);

    // 4. 1차원 Grayscale 버퍼 추출 (Dithering 알고리즘 입력용)
    final int w = grayscale.width;
    final int h = grayscale.height;
    final List<int> pixelBuffer = List<int>.filled(w * h, 0);
    int ptr = 0;
    for (var pixel in grayscale) {
      // 이미 Grayscale 상태이므로 R, G, B 값이 동일함. R 채널을 대표값으로 사용.
      pixelBuffer[ptr++] = pixel.r.toInt().clamp(0, 255);
    }

    // 5. 기본 지표 계산
    double sumLum = 0;
    for (int val in pixelBuffer) {
      sumLum += val;
    }
    final double avgLum = sumLum / (w * h);

    // 6. 분석 및 임계값 결정
    _ImageZone zone = _ImageZone.zoneA;
    double globalMean = avgLum;
    double backgroundMean = 0;
    double stdDev = 0;
    double highlightRatio = 0;
    int finalThreshold = 128;
    bool isBC = false;
    bool isHS = false;
    bool isLB = false;

    if (recipe.strategy == PrintStrategy.antigravityAdaptive) {
      final analysis = _analyzeZoneBuffer(pixelBuffer, w, h, recipe);
      zone = analysis.zone;
      globalMean = analysis.globalMean;
      backgroundMean = analysis.backgroundMean;
      stdDev = analysis.stdDev;
      highlightRatio = analysis.highlightRatio;

      switch (zone) {
        case _ImageZone.zoneA:
          _applyBackgroundCorrection(pixelBuffer, w, h);
          isBC = true;
          finalThreshold = (_computeOtsuFromBuffer(pixelBuffer, w, h) + recipe.otsuOffset).clamp(0, 255);
          _applyAtkinsonDitheringBuffer(pixelBuffer, w, h, finalThreshold);
          break;
        case _ImageZone.zoneB:
          _applyHighlightSuppression(pixelBuffer, w, h);
          isHS = true;
          finalThreshold = (_computeOtsuFromBuffer(pixelBuffer, w, h) + recipe.otsuOffset).clamp(0, 255);
          _applyAtkinsonDitheringBuffer(pixelBuffer, w, h, finalThreshold);
          break;
        case _ImageZone.zoneC:
          _applyLocalContrastBoost(pixelBuffer, w, h);
          isLB = true;
          _applyAtkinsonDitheringWithSauvolaBuffer(
            pixelBuffer, w, h, recipe.sauvolaK, recipe.sauvolaWindowSize);
          break;
      }
    } else {
      // Manual 모드
      if (recipe.useNormalization) {
        _normalizeGrayscaleBuf(pixelBuffer, w, h);
      }

      if (recipe.fixedThreshold != null) {
        finalThreshold = recipe.fixedThreshold!.clamp(0, 255);
      } else {
        finalThreshold = (_computeOtsuFromBuffer(pixelBuffer, w, h) + recipe.otsuOffset).clamp(0, 255);
      }

      if (!recipe.useDithering) {
        for (int i = 0; i < w * h; i++) {
          pixelBuffer[i] = pixelBuffer[i] < finalThreshold ? 0 : 255;
        }
      } else {
        switch (recipe.algorithm) {
          case DitheringAlgorithm.floydSteinberg:
            _applyFloydSteinbergDitheringBuffer(pixelBuffer, w, h, finalThreshold);
            break;
          case DitheringAlgorithm.jjn:
            _applyJJNDitheringBuffer(pixelBuffer, w, h, finalThreshold);
            break;
          default:
            _applyAtkinsonDitheringBuffer(pixelBuffer, w, h, finalThreshold);
            break;
        }
      }
    }

    // 7) 결과 생성 (3-Channel RGB로 생성하여 합성 시 호환성 보장)
    final img.Image dithered = img.Image(width: w, height: h, numChannels: 3);
    for (int y = 0; y < h; y++) {
      for (int x = 0; x < w; x++) {
        final int val = pixelBuffer[y * w + x];
        final p = dithered.getPixel(x, y);
        p..r = val..g = val..b = val;
      }
    }

    return ProcessedResult(
      image: dithered,
      avgLum: avgLum,
      threshold: finalThreshold,
      zone: zone.name.toUpperCase(),
      globalMean: globalMean,
      backgroundMean: backgroundMean,
      stdDev: stdDev,
      highlightRatio: highlightRatio,
      isBackgroundCorrectionApplied: isBC,
      isHighlightSuppressionApplied: isHS,
      isLocalContrastBoostApplied: isLB,
    );

  }

  // OTSU 계산을 버퍼 기반으로 수행하는 헬퍼 추가
  int _computeOtsuFromBuffer(List<int> buf, int w, int h) {
    final List<int> hist = List.filled(256, 0);
    final int total = w * h;

    for (int i = 0; i < total; i++) {
      hist[buf[i].clamp(0, 255)]++;
    }

    double sumAll = 0;
    for (int i = 0; i < 256; i++) {
        sumAll += i * hist[i];
    }

    double sumBack = 0;
    int wBack = 0;
    double maxVariance = 0;
    int bestThreshold = 128;

    for (int t = 0; t < 256; t++) {
        wBack += hist[t];
        if (wBack == 0) continue;

        final int wFore = total - wBack;
        if (wFore == 0) break;

        sumBack += t * hist[t];
        final double meanBack = sumBack / wBack;
        final double meanFore = (sumAll - sumBack) / wFore;
        final double diff = meanBack - meanFore;
        final double variance = wBack * (double.parse(wFore.toString())) * diff * diff;

        if (variance > maxVariance) {
            maxVariance = variance;
            bestThreshold = t;
        }
    }
    return bestThreshold;
  }

  /// 새로운 지능형 분석 기능: Zone A, B, C 판별 (1D 버퍼 기반)
  _AnalysisResult _analyzeZoneBuffer(List<int> buf, int w, int h, PrintRecipe recipe) {
    // 1. 전체 밝기 지표 계산
    double sumLum = 0;
    double sumSqLum = 0;
    int highlightCount = 0;
    final int totalPixels = w * h;

    for (int i = 0; i < totalPixels; i++) {
      final double val = buf[i].toDouble();
      sumLum += val;
      sumSqLum += val * val;
      if (val > 200) highlightCount++;
    }

    final double globalMean = sumLum / totalPixels;
    final double globalVar = (sumSqLum / totalPixels) - (globalMean * globalMean);
    final double stdDev = sqrt(max(0, globalVar));
    final double highlightRatio = highlightCount / totalPixels;

    // 2. 배경(Border) 분석 (Median 기반)
    final int borderWidth = (min(w, h) * recipe.backgroundEdgePercent).round().clamp(1, min(w, h) ~/ 2);
    final List<int> borderPixels = [];

    for (int y = 0; y < h; y++) {
      for (int x = 0; x < w; x++) {
        bool isBorder = (x < borderWidth || x >= w - borderWidth || y < borderWidth || y >= h - borderWidth);
        if (isBorder) {
          borderPixels.add(buf[y * w + x]);
        }
      }
    }
    
    borderPixels.sort();
    final double backgroundMean = borderPixels.isNotEmpty 
        ? borderPixels[borderPixels.length ~/ 2].toDouble() // Median
        : globalMean;

    // 3. Zone 판별 로직
    _ImageZone selectedZone;

    if (globalMean < 70 && stdDev < 35) {
      selectedZone = _ImageZone.zoneC;
    } else if (backgroundMean > 170 && highlightRatio > 0.25) {
      selectedZone = _ImageZone.zoneB;
    } else {
      selectedZone = _ImageZone.zoneA;
    }

    debugPrint('[ImageProcessor] Analysis: '
          'M=${globalMean.toStringAsFixed(1)}, '
          'BG=${backgroundMean.toStringAsFixed(1)}, '
          'S=${stdDev.toStringAsFixed(1)}, '
          'H=${(highlightRatio * 100).toStringAsFixed(1)}%, '
          'Zone=${selectedZone.name.toUpperCase()}');

    return _AnalysisResult(
      zone: selectedZone,
      globalMean: globalMean,
      backgroundMean: backgroundMean,
      stdDev: stdDev,
      highlightRatio: highlightRatio,
    );
  }

  // --- 알고리즘 구현체 ---

  void _applyAtkinsonDitheringWithSauvolaBuffer(List<int> buf, int w, int h, double k, int windowSize) {
    final List<int> original = List.from(buf);
    final int half = windowSize ~/ 2;

    for (int y = 0; y < h; y++) {
      for (int x = 0; x < w; x++) {
        // 1. Sauvola Local Threshold 계산 (원본 이미지 기준)
        double sum = 0;
        double sumSq = 0;
        int count = 0;

        for (int wy = y - half; wy <= y + half; wy++) {
          for (int wx = x - half; wx <= x + half; wx++) {
            if (wx >= 0 && wx < w && wy >= 0 && wy < h) {
              final double val = original[wy * w + wx].toDouble();
              sum += val;
              sumSq += val * val;
              count++;
            }
          }
        }

        final double m = sum / count;
        final double s = sqrt(max(0, (sumSq / count) - (m * m)));
        final double threshold = m * (1 + k * (s / 128.0 - 1));

        // 2. Atkinson Dithering (현재 에러가 누적된 buf[idx] 사용)
        final int idx = y * w + x;
        final int old = buf[idx];
        final int newVal = old < threshold ? 0 : 255;
        final int err = old - newVal;
        final double step = err / 8.0;

        buf[idx] = newVal;

        _addErrorBuf(buf, w, h, x + 1, y,     step);
        _addErrorBuf(buf, w, h, x + 2, y,     step);
        _addErrorBuf(buf, w, h, x - 1, y + 1, step);
        _addErrorBuf(buf, w, h, x,     y + 1, step);
        _addErrorBuf(buf, w, h, x + 1, y + 1, step);
        _addErrorBuf(buf, w, h, x,     y + 2, step);
      }
    }
  }

  /// Zone A: 배경보정 (저주파 성분 제거 / 조명 균일화)
  /// 목표: 배경 불균일 완화 + 피사체 실루엣 안정화
  void _applyBackgroundCorrection(List<int> buf, int w, int h) {
    for (int i = 0; i < buf.length; i++) {
       double v = buf[i] / 255.0;
       
       // 배경이 충분히 밝은 경우(0.8 이상)는 더 하얗게 밀어버림 (배경 정리)
       if (v > 0.85) {
         v = v + (1.0 - v) * 0.5;
       } 
       
       // 전체적으로 약간의 대비 강화 (중간톤 살리기)
       v = (v - 0.5) * 1.05 + 0.5; // 1.1 -> 1.05 (암부 짓눌림 완화)
       
       buf[i] = (v * 255).round().clamp(0, 255);
    }
  }


  /// Zone B: 하이라이트 억제 및 톤 압축
  /// 목표: 흰 배경/강한 명부 때문에 얼굴 중간톤이 날아가지 않게 보호
  void _applyHighlightSuppression(List<int> buf, int w, int h) {
    for (int i = 0; i < buf.length; i++) {
      double v = buf[i] / 255.0;
      
      // High-end compression: 명부(0.7~1.0)를 강하게 압축하여 디테일 유실 방지
      if (v > 0.6) {
        v = 0.6 + (v - 0.6) * 0.4;
      }
      
      // 중간톤을 살짝 어둡게 눌러서 이목구비 볼륨 확보
      v = pow(v, 1.2).toDouble(); 
      
      buf[i] = (v * 255).round().clamp(0, 255);
    }
  }


  /// Zone C: 로컬 대비 향상
  /// 목표: 저조도/역광/정보 부족 컷에서 구조 복원
  void _applyLocalContrastBoost(List<int> buf, int w, int h) {
    for (int i = 0; i < buf.length; i++) {
      double v = buf[i] / 255.0;
      
      // 강력한 S-Curve로 대비 극대화
      // 암부는 더 어둡게, 명부는 더 밝게 하여 윤곽 추출 용이하게 함
      v = 1.0 / (1.0 + exp(-12.0 * (v - 0.45)));
      
      buf[i] = (v * 255).round().clamp(0, 255);
    }
  }


  // --- 내부 헬퍼 메서드 (1D 버퍼 연산으로 완전 교체) ---

  // --- 내부 헬퍼 메서드 (1D 버퍼 연산으로 완전 교체) ---

  void _applyAtkinsonDitheringBuffer(List<int> buf, int w, int h, int threshold) {
    for (int y = 0; y < h; y++) {
      for (int x = 0; x < w; x++) {
        final int idx = y * w + x;
        final int old = buf[idx];
        final int newVal = old < threshold ? 0 : 255;
        final int err = old - newVal;
        final double step = err / 8.0;

        buf[idx] = newVal;

        _addErrorBuf(buf, w, h, x + 1, y,     step);
        _addErrorBuf(buf, w, h, x + 2, y,     step);
        _addErrorBuf(buf, w, h, x - 1, y + 1, step);
        _addErrorBuf(buf, w, h, x,     y + 1, step);
        _addErrorBuf(buf, w, h, x + 1, y + 1, step);
        _addErrorBuf(buf, w, h, x,     y + 2, step);
      }
    }
  }

  void _applyFloydSteinbergDitheringBuffer(List<int> buf, int w, int h, int threshold) {
    for (int y = 0; y < h; y++) {
      for (int x = 0; x < w; x++) {
        final int idx = y * w + x;
        final int old = buf[idx];
        final int newVal = old < threshold ? 0 : 255;
        final int err = old - newVal;

        buf[idx] = newVal;

        _addErrorBuf(buf, w, h, x + 1, y,     err * 7 / 16);
        _addErrorBuf(buf, w, h, x - 1, y + 1, err * 3 / 16);
        _addErrorBuf(buf, w, h, x,     y + 1, err * 5 / 16);
        _addErrorBuf(buf, w, h, x + 1, y + 1, err * 1 / 16);
      }
    }
  }

  void _applyJJNDitheringBuffer(List<int> buf, int w, int h, int threshold) {
    for (int y = 0; y < h; y++) {
      for (int x = 0; x < w; x++) {
        final int idx = y * w + x;
        final int old = buf[idx];
        final int newVal = old < threshold ? 0 : 255;
        final int err = old - newVal;

        buf[idx] = newVal;
        final double step = err / 48.0;

        _addErrorBuf(buf, w, h, x + 1, y,     step * 7);
        _addErrorBuf(buf, w, h, x + 2, y,     step * 5);
        _addErrorBuf(buf, w, h, x - 2, y + 1, step * 3);
        _addErrorBuf(buf, w, h, x - 1, y + 1, step * 5);
        _addErrorBuf(buf, w, h, x,     y + 1, step * 7);
        _addErrorBuf(buf, w, h, x + 1, y + 1, step * 5);
        _addErrorBuf(buf, w, h, x + 2, y + 1, step * 3);
        _addErrorBuf(buf, w, h, x - 2, y + 2, step * 1);
        _addErrorBuf(buf, w, h, x - 1, y + 2, step * 3);
        _addErrorBuf(buf, w, h, x,     y + 2, step * 5);
        _addErrorBuf(buf, w, h, x + 1, y + 2, step * 3);
        _addErrorBuf(buf, w, h, x + 2, y + 2, step * 1);
      }
    }
  }

  void _addErrorBuf(List<int> buf, int w, int h, int x, int y, double err) {
    if (x < 0 || x >= w || y < 0 || y >= h) return;
    final int idx = y * w + x;
    final int cur = buf[idx];
    final int next = (cur + err).round().clamp(0, 255);
    buf[idx] = next;
  }

  /// 역할: 이미지의 명암 범위를 0~255로 정규화(Stretch)합니다.
  void _normalizeGrayscaleBuf(List<int> buf, int w, int h) {
    int minV = 255;
    int maxV = 0;
    for (int i = 0; i < w * h; i++) {
      final v = buf[i];
      if (v < minV) minV = v;
      if (v > maxV) maxV = v;
    }

    if (maxV == minV) return;

    for (int i = 0; i < w * h; i++) {
        buf[i] = ((buf[i] - minV) / (maxV - minV) * 255).round().clamp(0, 255);
    }
  }
}

enum _ImageZone {
  zoneA,
  zoneB,
  zoneC,
}

class ProcessedResult {
  final img.Image image;
  final double avgLum;
  final int threshold;

  // 상세 분석 결과 (디버그 로그용)
  final String zone;
  final double globalMean;
  final double backgroundMean;
  final double stdDev;
  final double highlightRatio;

  // 전처리 적용 여부 플래그
  final bool isBackgroundCorrectionApplied;
  final bool isHighlightSuppressionApplied;
  final bool isLocalContrastBoostApplied;

  ProcessedResult({
    required this.image,
    required this.avgLum,
    required this.threshold,
    this.zone = 'NONE',
    this.globalMean = 0,
    this.backgroundMean = 0,
    this.stdDev = 0,
    this.highlightRatio = 0,
    this.isBackgroundCorrectionApplied = false,
    this.isHighlightSuppressionApplied = false,
    this.isLocalContrastBoostApplied = false,
  });
}


class _AnalysisResult {
  final _ImageZone zone;
  final double globalMean;
  final double backgroundMean;
  final double stdDev;
  final double highlightRatio;

  final bool isBackgroundCorrectionApplied;
  final bool isHighlightSuppressionApplied;
  final bool isLocalContrastBoostApplied;

  _AnalysisResult({
    required this.zone,
    required this.globalMean,
    required this.backgroundMean,
    required this.stdDev,
    required this.highlightRatio,
    this.isBackgroundCorrectionApplied = false,
    this.isHighlightSuppressionApplied = false,
    this.isLocalContrastBoostApplied = false,
  });

  _AnalysisResult copyWith({
    _ImageZone? zone,
    double? globalMean,
    double? backgroundMean,
    double? stdDev,
    double? highlightRatio,
    bool? isBackgroundCorrectionApplied,
    bool? isHighlightSuppressionApplied,
    bool? isLocalContrastBoostApplied,
  }) {
    return _AnalysisResult(
      zone: zone ?? this.zone,
      globalMean: globalMean ?? this.globalMean,
      backgroundMean: backgroundMean ?? this.backgroundMean,
      stdDev: stdDev ?? this.stdDev,
      highlightRatio: highlightRatio ?? this.highlightRatio,
      isBackgroundCorrectionApplied: isBackgroundCorrectionApplied ?? this.isBackgroundCorrectionApplied,
      isHighlightSuppressionApplied: isHighlightSuppressionApplied ?? this.isHighlightSuppressionApplied,
      isLocalContrastBoostApplied: isLocalContrastBoostApplied ?? this.isLocalContrastBoostApplied,
    );
  }
}


