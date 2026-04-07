import 'package:flutter/services.dart';

class AndroidKioskService {
  // MainActivity.kt에서 설정한 채널 이름과 일치해야 합니다.
  static const MethodChannel _channel = MethodChannel('com.example.client/kiosk');

  // [NEW] 중복 호출 방지 플래그 (파란색 앱 고정됨 팝업 계속 뜨는 현상 방지)
  static bool _isKioskActive = false;

  /// 안드로이드 Lock Task 모드를 시작하여 앱을 최상단에 고정합니다.
  /// 이 기능은 '홈 런처' 설정과 병행할 때 완벽한 키오스크 기능을 제공합니다.
  static Future<void> startKioskMode() async {
    if (_isKioskActive) return; // 이미 켜져 있다면 또 호출해서 팝업을 띄우지 않음

    try {
      await _channel.invokeMethod('startKioskMode');
      _isKioskActive = true;
    } on PlatformException catch (e) {
      print("Failed to start kiosk mode: '${e.message}'.");
    }
  }

  /// 앱 고정을 해제합니다. (관리자 인증 후 호출)
  /// 고정 해제 시 휴대폰의 일반적인 네비게이션바 조작이 가능해집니다.
  static Future<void> stopKioskMode() async {
    try {
      await _channel.invokeMethod('stopKioskMode');
      _isKioskActive = false;
    } on PlatformException catch (e) {
      print("Failed to stop kiosk mode: '${e.message}'.");
    }
  }
}
