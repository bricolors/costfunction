import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:recement/main.dart';
import 'package:recement/screen/printer_screen.dart';

void main() {
  testWidgets('Kiosk Flow Navigation and Timer Test', (WidgetTester tester) async {
    // 0. Mock 초기화 (SharedPreferences 등)
    SharedPreferences.setMockInitialValues({});
    cameras = []; 

    // 1. 앱 실행
    await tester.pumpWidget(const MyApp(isLoggedIn: true));
    
    // 설정값 로드 및 화면 전환 대기
    await tester.pumpAndSettle();

    // 2. PrinterScreen이 렌더링되는지 확인
    expect(find.byType(PrinterScreen), findsOneWidget);
    expect(find.text('🎯 키오스크 모드 시작 (축제용)'), findsOneWidget);

    // 3. 직접 키오스크 랜딩으로 이동하여 플로우 테스트 시작
    final state = tester.state<NavigatorState>(find.byType(Navigator));
    state.pushNamed('/kiosk_landing');
    await tester.pump(const Duration(seconds: 1));

    // 4. [랜딩 화면] 확인
    expect(find.text('RECENT PHOTO KIOSK'), findsOneWidget);
    expect(find.text('터치하여 시작하기'), findsOneWidget);
    await tester.tap(find.text('터치하여 시작하기'));
    await tester.pump(const Duration(seconds: 1));

    // 5. [결제 화면] 확인
    expect(find.text('결제하기'), findsOneWidget);
    await tester.tap(find.text('결제 완료 (테스트용)'));
    await tester.pump(const Duration(seconds: 1));

    // 6. [확인 중 화면] UI 확인 및 타이머 대기
    expect(find.text('결제를 확인하고 있습니다'), findsOneWidget);
    
    // 타이머 3초 대기 시뮬레이션
    for (int i = 0; i < 5; i++) {
      await tester.pump(const Duration(seconds: 1));
    }

    // 7. [준비 완료 화면] 확인
    expect(find.text('결제가 완료되었습니다!'), findsOneWidget);
    expect(find.text('촬영 시작하기'), findsOneWidget);
  });
}
