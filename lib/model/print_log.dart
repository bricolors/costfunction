// lib/model/print_log.dart

import 'package:cloud_firestore/cloud_firestore.dart';
import 'print_recipe.dart';

class PrintLog {
  final String photoId; // Firestore/Storage의 pid
  final String? storeId;
  final String? deviceId;
  final DateTime timestamp;
  final PrintRecipe recipe;
  
  // 성공 여부 및 재출력 여부
  final bool success;
  final bool isReprint;
  
  // 조도 환경 정보 (Otsu 계산 시 사용된 avgLum)
  final double avgLum;
  final int calculatedThreshold;
  
  // 지능형 분석 정보 (Adaptive 모드 전용)
  final String? zone;
  final double? globalMean;
  final double? backgroundMean;
  final double? stdDev;
  final double? highlightRatio;
  final bool? isBackgroundCorrectionApplied;
  final bool? isHighlightSuppressionApplied;
  final bool? isLocalContrastBoostApplied;


  PrintLog({
    required this.photoId,
    this.storeId,
    this.deviceId,
    required this.timestamp,
    required this.recipe,
    this.success = true,
    this.isReprint = false,
    required this.avgLum,
    required this.calculatedThreshold,
    this.zone,
    this.globalMean,
    this.backgroundMean,
    this.stdDev,
    this.highlightRatio,
    this.isBackgroundCorrectionApplied,
    this.isHighlightSuppressionApplied,
    this.isLocalContrastBoostApplied,
  });


  Map<String, dynamic> toMap() {
    return {
      'photoId': photoId,
      'storeId': storeId,
      'deviceId': deviceId,
      'timestamp': FieldValue.serverTimestamp(), // Firestore 서버 시간 사용
      'recipe': recipe.toMap(),
      'success': success,
      'isReprint': isReprint,
      'avgLum': avgLum,
      'calculatedThreshold': calculatedThreshold,
      'clientTimestamp': timestamp.toIso8601String(),
      'zone': zone,
      'globalMean': globalMean,
      'backgroundMean': backgroundMean,
      'stdDev': stdDev,
      'highlightRatio': highlightRatio,
      'isBackgroundCorrectionApplied': isBackgroundCorrectionApplied,
      'isHighlightSuppressionApplied': isHighlightSuppressionApplied,
      'isLocalContrastBoostApplied': isLocalContrastBoostApplied,
    };

  }
}
