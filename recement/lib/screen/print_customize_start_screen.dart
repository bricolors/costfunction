// lib/screen/print_customize_start_screen.dart
// 역할/개요:
//  - "출력물(프린트) 커스터마이징"의 시작 화면
//  - 실제 설정은 TopCustomScreen / BottomCustomScreen에서 하고,
//    이 화면은 “흐름(네비게이션)”만 담당한다.

import 'package:flutter/material.dart'; // 역할: UI 구성(Material 위젯)
import 'package:camera/camera.dart'; // 역할: 카메라 리스트 타입(다음 화면들에 전달)

import 'top_custom_screen.dart'; // 역할: 출력물 상단 커스텀 화면으로 진입

class PrintCustomizeStartScreen extends StatelessWidget {
  // 역할: 카메라 리스트(다음 화면으로 넘기기 위해 받음)
  final List<CameraDescription> cameras;

  const PrintCustomizeStartScreen({super.key, required this.cameras});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('출력물 커스터마이징')),
      body: Padding(
        padding: const EdgeInsets.all(20), // 역할: 화면 가장자리 여백
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 12),

            const Text(
              '출력물(영수증) 상단/하단에\n'
              '• 없음/텍스트/이미지\n'
              '• 정렬(좌/중/우)\n'
              '• 로고 크기(S/M/L)\n'
              '를 설정할 수 있습니다.',
              style: TextStyle(fontSize: 16),
            ),

            const SizedBox(height: 24),

            ElevatedButton(
              onPressed: () {
                // 역할: 출력물 상단 설정부터 시작
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => TopCustomScreen(cameras: cameras),
                  ),
                );
              },
              child: const Text('설정 시작하기 (상단)'),
            ),

            const SizedBox(height: 12),

            TextButton(
              onPressed: () => Navigator.pop(context), // 역할: 시작 화면 닫기
              child: const Text('닫기'),
            ),
          ],
        ),
      ),
    );
  }
}