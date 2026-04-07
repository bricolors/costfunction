import 'dart:math';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';

/// 역할: 시험운세(Test Fortune) 성적 및 이미지 추첨 서비스
class FortuneResult {
  final String grade; // 예: A+, B, F ...
  final String imagePath; // 예: assets/fortune/Aplus/a_plus_1.png

  FortuneResult({required this.grade, required this.imagePath});
}

class FortuneService {
  static final Random _random = Random();

  /// 등급별 이미지 후보군 — 하드코딩으로 확실하게 등록
  /// (AssetManifest 파싱 방식은 Flutter 빌드 버전에 따라 깨질 수 있으므로 직접 명시)
  static final Map<String, List<String>> _gradeImages = {
    'A+': [
      'assets/fortune/Aplus/a_plus_1.png',
      'assets/fortune/Aplus/a_plus_2.png',
      'assets/fortune/Aplus/a_plus_3.png',
      'assets/fortune/Aplus/a_plus_4.png',
      'assets/fortune/Aplus/a_plus_5.png',
    ],
    'A': [
      'assets/fortune/A/a_1.png',
      'assets/fortune/A/a_2.png',
      'assets/fortune/A/a_3.png',
      'assets/fortune/A/a_4.png',
    ],
    'B+': [
      'assets/fortune/Bplus/b_plus_1.png',
      'assets/fortune/Bplus/b_plus_2.png',
      'assets/fortune/Bplus/b_plus_3.png',
      'assets/fortune/Bplus/b_plus_4.png',
      'assets/fortune/Bplus/b_plus_5.png',
    ],
    'B': [
      'assets/fortune/B/b_1.png',
      'assets/fortune/B/b_2.png',
      'assets/fortune/B/b_3.png',
    ],
    'C+': [
      'assets/fortune/Cplus/c_plus_1.png',
      'assets/fortune/Cplus/c_plus_2.png',
      'assets/fortune/Cplus/c_plus_3.png',
      'assets/fortune/Cplus/c_plus_4.png',
      'assets/fortune/Cplus/c_plus_5.png',
    ],
    'C': [
      'assets/fortune/c/c_1.png',
      'assets/fortune/c/c_2.png',
      'assets/fortune/c/c_3.png',
      'assets/fortune/c/c_4.png',
      'assets/fortune/c/c_5.png',
    ],
    'D': [
      'assets/fortune/D/d_1.png',
      'assets/fortune/D/d_2.png',
      'assets/fortune/D/d_3.png',
      'assets/fortune/D/d_4.png',
    ],
    'F': [
      'assets/fortune/F/f_1.png',
      'assets/fortune/F/f_2.png',
      'assets/fortune/F/f_3.png',
    ],
  };

  /// 기획서 기반 성적 확률 테이블
  static const Map<String, double> _gradeProbabilities = {
    'A+': 20.0,
    'A': 30.0,
    'B+': 20.0,
    'B': 6.0,
    'C+': 6.0,
    'C': 6.0,
    'D': 6.0,
    'F': 6.0,
  };

  static bool _validated = false;

  /// 역할: 에셋들이 실제로 로드 가능한지 검증합니다.
  /// initState에서 await 없이 호출해도, draw()는 하드코딩 리스트를 사용하므로 안전합니다.
  static Future<void> init() async {
    if (_validated) return;
    _validated = true;

    debugPrint('🎨 [FortuneService] 하드코딩 방식 초기화. 등급별 이미지 수:');
    _gradeImages.forEach((grade, list) {
      debugPrint('  - $grade: ${list.length} images');
    });

    // 검증: 첫 번째 이미지만 로드 테스트
    for (final entry in _gradeImages.entries) {
      if (entry.value.isNotEmpty) {
        try {
          await rootBundle.load(entry.value.first);
          debugPrint('  ✅ ${entry.key}: "${entry.value.first}" 로드 OK');
        } catch (e) {
          debugPrint('  ❌ ${entry.key}: "${entry.value.first}" 로드 실패 — $e');
        }
      }
    }
  }

  /// 역할: 확률에 따라 성적과 이미지를 1회 추첨합니다.
  static FortuneResult draw() {
    // 1단계: 성적 등급 추첨 (1~100)
    final double roll = _random.nextDouble() * 100;
    double cumulative = 0;
    String selectedGrade = 'B'; 

    for (final entry in _gradeProbabilities.entries) {
      cumulative += entry.value;
      if (roll <= cumulative) {
        selectedGrade = entry.key;
        break;
      }
    }

    // 2단계: 해당 등급 내 이미지 랜덤 선택
    final List<String> images = _gradeImages[selectedGrade] ?? [];
    
    if (images.isEmpty) {
      debugPrint('⚠️ [FortuneService] $selectedGrade 이미지 리스트가 비어있음');
      return FortuneResult(
        grade: selectedGrade,
        imagePath: 'assets/fortune/B/b_1.png', // 안전한 폴백
      );
    }

    final String selectedPath = images[_random.nextInt(images.length)];

    debugPrint('🎲 [FortuneService] draw() → $selectedGrade → $selectedPath');

    return FortuneResult(
      grade: selectedGrade,
      imagePath: selectedPath,
    );
  }
}
