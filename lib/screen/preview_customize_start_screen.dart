import 'package:camera/camera.dart';
import 'package:flutter/material.dart';

import 'customize_ui_kit.dart';
import 'preview_top_custom_screen.dart';

/// lib/screen/preview_customize_start_screen.dart
/// 역할/개요:
///  - "촬영화면 커스터마이징"의 시작 화면입니다.
///  - 실제 설정은 상단/하단/색상 화면에서 하고,
///    이 화면은 "흐름 안내 + 첫 진입 버튼" 역할만 담당합니다.
class PreviewCustomizeStartScreen extends StatelessWidget {
  final List<CameraDescription> cameras;

  const PreviewCustomizeStartScreen({super.key, required this.cameras});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: CustomizeUiKit.pageBackground,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              CustomizeHeaderCard(
                title: '촬영화면 커스터마이징',
                onBack: () => Navigator.pop(context),
              ),
              const SizedBox(height: 20),
              Expanded(
                child: CustomizePanelCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: const [
                      CustomizeSectionTitle('설정 가능한 항목'),
                      SizedBox(height: 12),
                      CustomizeSectionDescription(
                        '촬영화면 상단/하단에\n'
                        '• 없음 / 텍스트 / 이미지\n'
                        '• 정렬(좌 / 중 / 우)\n'
                        '• 크기(S / M / L)\n'
                        '를 설정할 수 있습니다.\n\n'
                        '설정 순서는 상단 → 하단 → 색상입니다.',
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),
              CustomizeBottomActionRow(
                leftText: '닫기',
                leftOnPressed: () => Navigator.pop(context),
                rightText: '설정 시작',
                rightOnPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => PreviewTopCustomScreen(cameras: cameras),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
