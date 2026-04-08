// lib/screen/settings_screen.dart
// 역할: 설정 화면(이번만 배포용으로 "완전 잠금" 처리)
// - 원래 설정(QR 토글/출력물 커스텀/촬영화면 커스텀)은 홈으로 모두 이동시켰기 때문에
//   여기서는 사용자가 실수로 들어와도 아무것도 못 바꾸도록 안내 화면만 표시함(2중 안전장치)

import 'package:flutter/material.dart'; // 역할: UI 구성(Material 위젯)

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey[850], // 역할: 홈 화면과 톤을 맞춰 일관된 키오스크 UI 느낌 유지
      appBar: AppBar(
        title: const Text('설정(잠김)'), // 역할: 사용자가 "설정 화면이 잠겨있다"는 걸 즉시 알 수 있게 표기
      ),
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(16), // 역할: 화면 가장자리 여백 확보
            child: Container(
              width: double.infinity, // 역할: 카드 폭을 화면에 꽉 차게
              padding: const EdgeInsets.all(18), // 역할: 카드 내부 여백
              decoration: BoxDecoration(
                color: Colors.white, // 역할: 안내 카드 배경은 흰색(가독성 확보)
                borderRadius: BorderRadius.circular(18), // 역할: 둥근 모서리(홈 카드와 일관)
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min, // 역할: 내용만큼만 높이를 차지하여 중앙에 예쁘게 배치
                children: [
                  const Icon(
                    Icons.lock_outline, // 역할: "잠김" 아이콘으로 의미 직관화
                    size: 52,
                  ),
                  const SizedBox(height: 12), // 역할: 요소 간 간격

                  const Text(
                    '설정은 이번 배포에서 잠겨있습니다.', // 역할: 핵심 안내 문구
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),

                  const Text(
                    'QR 출력 토글, 출력물/촬영화면 커스터마이징은\n홈 화면에서만 조작할 수 있습니다.',
                    // 역할: 사용자가 “그럼 어디서 바꿔요?”를 바로 해결하도록 안내
                    textAlign: TextAlign.center,
                  ),

                  const SizedBox(height: 18),

                  SizedBox(
                    width: double.infinity, // 역할: 버튼을 카드 폭에 맞춰 크게 만들어 키오스크 터치 편의 제공
                    height: 52,
                    child: ElevatedButton(
                      onPressed: () {
                        // 역할: 설정 화면에서 홈으로 돌아가기
                        // - pop으로 돌아갈 수 있으면 pop
                        // - 만약 스택이 꼬여있으면 홈 라우트로 이동
                        if (Navigator.of(context).canPop()) {
                          Navigator.pop(context);
                        } else {
                          Navigator.pushReplacementNamed(context, '/printer');
                        }
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.black, // 역할: 흰 카드 위에 대비가 잘 되도록 검정 버튼
                        foregroundColor: Colors.white, // 역할: 버튼 글자색 흰색
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14), // 역할: 둥근 버튼
                        ),
                      ),
                      child: const Text(
                        '홈으로 돌아가기', // 역할: 사용자의 다음 행동을 명확히 제시
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),

                  const SizedBox(height: 10),

                  const Text(
                    '관리자 필요 시 개발자에게 문의하세요.',
                    // 역할: 키오스크 환경에서 운영자 안내 문구
                    style: TextStyle(fontSize: 12, color: Colors.black54),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
