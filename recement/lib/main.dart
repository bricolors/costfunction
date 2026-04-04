// lib/main.dart
// 역할: 앱 시작점(entry point). Firebase 초기화, AppCheck 활성화, 익명 로그인 보장,
//      카메라 목록 로드, 로그인 여부에 따른 초기 라우팅, 전체 라우트 관리까지 담당.

import 'package:flutter/material.dart'; // 역할: Flutter UI 기본 위젯/테마/MaterialApp 사용
import 'package:shared_preferences/shared_preferences.dart'; // 역할: 로컬에 로그인 여부/설정값 저장/로드

import 'package:camera/camera.dart'; // 역할: 사용 가능한 카메라 목록을 가져오고(CameraDescription) 전달
import 'package:flutter/foundation.dart'; // 역할: kDebugMode로 디버그/릴리즈 분기

import 'package:firebase_core/firebase_core.dart'; // 역할: Firebase 초기화
import 'package:firebase_auth/firebase_auth.dart'; // 역할: 익명 로그인(규칙에서 auth 요구할 수 있어 안전장치)
import 'package:firebase_app_check/firebase_app_check.dart'; // 역할: AppCheck 활성화(디버그/릴리즈 프로바이더 분기)

import 'firebase_options.dart'; // 역할: 플랫폼별 Firebase 옵션(FlutterFire CLI가 생성)

import 'screen/login_screen.dart'; // 역할: 로그인 화면
import 'screen/printer_screen.dart'; // 역할: 홈(프린터 연결) 화면
import 'screen/settings_screen.dart'; // 역할: 설정 화면(이번 배포에서는 톱니 비활성이라 접근 안 시킬 예정)
import 'screen/camera_screen.dart'; // 역할: 촬영/프린트 화면(카메라 리스트 필요)
import 'screen/print_customize_start_screen.dart'; // 역할: 출력물 커스터마이징 시작 화면
import 'screen/preview_customize_start_screen.dart'; // 역할: 촬영화면 커스터마이징 시작 화면
import 'screen/kiosk_flow_screens.dart'; // 역할: 축제 전용 키오스크 플로우 화면들

import 'screen/provision_did_screen.dart'; // 역할: did provision 화면

// 역할: 앱 전역에서 사용할 카메라 리스트(초기화 후 onGenerateRoute로 전달)
late List<CameraDescription> cameras;

/// 역할: 과거 버전에서 SharedPreferences 키가 잘못 저장된 케이스를 1회 정리/이관.
/// - deviceId/device.did에 aid(앱 인스턴스 id)가 들어간 오염을 탐지해 appInstanceId로 옮김
/// - storeId가 비어있으면 legacy 키(device.sid)에서 storeId로 이관
Future<void> migrateBadIdKeysOnce() async {
  final p =
      await SharedPreferences.getInstance(); // 역할: SharedPreferences 핸들 획득(로컬 저장소 접근)

  // 역할: 표준/레거시 키에서 did 후보 값을 읽어옴(없으면 ''로 처리 후 trim으로 공백 제거)
  final String didStd = (p.getString('deviceId') ?? '').trim();
  final String didLegacy = (p.getString('device.did') ?? '').trim();

  // 역할: appInstanceId가 표준 키이므로, 혹시 예전 키(aid)에 있으면 대체로 읽어옴
  final String aid =
      (p.getString('appInstanceId') ?? p.getString('aid') ?? '').trim();

  // 역할: did가 아니라 aid 형태로 보이는 값인지 판별(접두어 규칙 기반)
  bool looksLikeAid(String v) =>
      v.startsWith('aid:') || v.startsWith('fid:') || v.startsWith('loc:');

  // ✅ 표준 did(deviceId)가 aid 형태로 오염된 경우 처리
  if (looksLikeAid(didStd)) {
    // 역할: appInstanceId가 비어있다면 오염된 값을 appInstanceId로 옮겨 보존
    if (aid.isEmpty) {
      await p.setString('appInstanceId', didStd);
    }
    await p.remove('deviceId'); // 역할: 잘못된 위치(deviceId)에 있는 값 제거
  }

  // ✅ 레거시 did(device.did)가 aid 형태로 오염된 경우 처리
  if (looksLikeAid(didLegacy)) {
    // 역할: appInstanceId가 비어있다면 오염된 값을 appInstanceId로 옮겨 보존
    if (aid.isEmpty) {
      await p.setString('appInstanceId', didLegacy);
    }
    await p.remove('device.did'); // 역할: 잘못된 위치(device.did)에 있는 값 제거
  }

  // ✅ 레거시 sid(device.sid) → 표준 sid(storeId) 이관(표준이 비어있을 때만)
  final String sidStd = (p.getString('storeId') ?? '').trim();
  final String sidLegacy = (p.getString('device.sid') ?? '').trim();

  // 역할: storeId가 비어있고 legacy가 있으면 표준 키로 옮김
  if (sidStd.isEmpty && sidLegacy.isNotEmpty) {
    await p.setString('storeId', sidLegacy);
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized(); // 역할: main에서 async 초기화(Firebase, 카메라 등) 하기 전 Flutter 바인딩 준비

  // 역할: Firebase 기본 초기화(플랫폼별 옵션 사용)
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  // 역할: 과거 잘못 저장된 preference 키들 1회 정리
  await migrateBadIdKeysOnce();

  // 역할: AppCheck 활성화 (보류: 현재 환경에서 통신 차단 원인으로 의심됨)
  /*
  await FirebaseAppCheck.instance.activate(
    androidProvider:
        kDebugMode ? AndroidProvider.debug : AndroidProvider.playIntegrity,
  );
  */

  // 역할: Firestore/Storage 규칙이 auth를 요구할 수 있으니 익명 로그인 보장
  // (보류: DEVELOPER_ERROR 발생 원인으로 파악되어 임시 방어)
  /*
  final auth = FirebaseAuth.instance;
  if (auth.currentUser == null) {
    await auth.signInAnonymously();
  }
  */

  // 역할: 사용 가능한 실제 카메라 목록을 로드해서 전역 변수에 보관(라우팅에서 전달)
  cameras = await availableCameras();

  // 역할: 로그인 여부(라이선스 인증 완료 여부)를 로컬에서 읽어 초기 라우팅에 반영
  final prefs = await SharedPreferences.getInstance();
  final bool isLoggedIn = prefs.getBool('isLoggedIn') ?? false;

  // 역할: 앱 실행(로그인 여부를 MyApp에 전달)
  runApp(MyApp(isLoggedIn: isLoggedIn));
}

/// 역할: MaterialApp을 구성하고, 라우팅을 한 곳에서 관리하는 앱 루트 위젯
class MyApp extends StatelessWidget {
  final bool isLoggedIn;

  const MyApp({super.key, required this.isLoggedIn});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Receipt Camera', // 역할: 앱 타이틀(일부 플랫폼에서 표시)
      theme: ThemeData(useMaterial3: true), // 역할: Material3 테마 적용
      debugShowCheckedModeBanner: false, // 역할: 우측 상단 DEBUG 배너 숨김
      // 역할: 로그인 여부에 따라 첫 화면을 결정
      // - 로그인 되어 있으면 홈(/printer)
      // - 아니면 로그인(/login)
      initialRoute: isLoggedIn ? '/printer' : '/login',

      // 역할: 화면 전환을 한 군데에서 관리하면서, cameras 같은 "전역 리소스"를 안전하게 전달하기 위함
      onGenerateRoute: (settings) {
        switch (settings.name) {
          case '/login':
            // 역할: 로그인 화면
            return MaterialPageRoute(builder: (_) => const LoginScreen());

          case '/printer':
            // 역할: 홈(프린터 연결) 화면
            return MaterialPageRoute(builder: (_) => const PrinterScreen());

          case '/settings':
            // 역할: 설정 화면(이번 배포에서는 홈 톱니를 비활성화할 예정이라 사실상 진입 못 함)
            return MaterialPageRoute(builder: (_) => const SettingsScreen());

          case '/camera':
            // 역할: 촬영 화면은 카메라 리스트가 필요하므로 전달
            return MaterialPageRoute(
              builder: (_) => CameraScreen(cameras: cameras),
            );

          case '/print_customize':
            // 역할: 출력물 커스터마이징 플로우 시작
            return MaterialPageRoute(
              builder: (_) => PrintCustomizeStartScreen(cameras: cameras),
              settings: settings,
            );

          case '/preview_customize':
            // 역할: 촬영화면 커스터마이징 플로우 시작
            return MaterialPageRoute(
              builder: (_) => PreviewCustomizeStartScreen(cameras: cameras),
              settings: settings,
            );

          case '/provision_did':
            // 역할: arguments로 sid를 넘길 수 있게 처리(없으면 unknown)
            final sid = settings.arguments as String?;
            return MaterialPageRoute(
              builder: (_) => ProvisionDidScreen(sid: sid ?? 'unknown'),
            );

          case '/kiosk_landing':
            return MaterialPageRoute(
              builder: (_) => KioskLandingScreen(cameras: cameras),
            );

          case '/kiosk_payment':
            return MaterialPageRoute(
              builder: (_) => KioskPaymentScreen(cameras: cameras),
            );

          case '/kiosk_payment_confirm':
            return MaterialPageRoute(
              builder: (_) => KioskPaymentConfirmScreen(cameras: cameras),
            );

          case '/kiosk_ready':
            return MaterialPageRoute(
              builder: (_) => KioskReadyScreen(cameras: cameras),
            );

          default:
            // 역할: 정의되지 않은 라우트로 접근하면 null 반환 → Flutter가 라우트 미존재 처리
            return null;
        }
      },
    );
  }
}
