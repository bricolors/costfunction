// lib/screen/kiosk_flow_screens.dart
// 역할: 축제용 임시 결제 및 대기 플로우 화면들

import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../model/payment_session.dart';

// 0. 기반 상태 정의 (Models moved to lib/model/payment_session.dart)
// -----------------------------------------------------------------------------

// -----------------------------------------------------------------------------
// 1. 메인 대기 화면 (Landing)
// -----------------------------------------------------------------------------
class KioskLandingScreen extends StatelessWidget {
  final List<CameraDescription> cameras;
  const KioskLandingScreen({super.key, required this.cameras});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: InkWell(
        onTap: () => Navigator.pushNamed(context, '/kiosk_payment', arguments: cameras),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Spacer(),
            const Center(
              child: Text(
                'RECENT PHOTO KIOSK',
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 2.0,
                ),
              ),
            ),
            const SizedBox(height: 48),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 20),
              decoration: BoxDecoration(
                color: Colors.black,
                borderRadius: BorderRadius.circular(50),
              ),
              child: const Text(
                '터치하여 시작하기',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            const SizedBox(height: 24),
            const Text(
              '사진 촬영 1회 500원\n결제 후 촬영이 시작됩니다',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 18,
                color: Colors.black54,
                height: 1.5,
              ),
            ),
            const Spacer(),
          ],
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// 2. QR 결제 유도 화면 (Payment)
// -----------------------------------------------------------------------------
class KioskPaymentScreen extends StatefulWidget {
  final List<CameraDescription> cameras;
  const KioskPaymentScreen({super.key, required this.cameras});

  @override
  State<KioskPaymentScreen> createState() => _KioskPaymentScreenState();
}

class _KioskPaymentScreenState extends State<KioskPaymentScreen> {
  int _secondsRemaining = 180;
  Timer? _timer;
  String _accountInfo = "카카오뱅크 3333-01-2345678 홍길동";
  String _qrData = "카카오뱅크 3333-01-2345678 홍길동";
  bool _isLoading = false;
  String? _errorMessage;

  StreamSubscription<QuerySnapshot>? _sessionSubscription;
  bool isPaid = false;
  String? initialLatestDocId;
  DateTime? initialSessionTime; // 결제 화면 진입 시점 기록
  bool isFirstSnapshot = true;

  @override
  void initState() {
    super.initState();
    initialSessionTime = DateTime.now(); // 진입 시각 저장
    _startListeningToNotifications();
    _startTimer();
  }

  void _startListeningToNotifications() {
    isPaid = false;
    isFirstSnapshot = true;

    _sessionSubscription = FirebaseFirestore.instance
        .collection('bank_notifications')
        .orderBy('timestamp', descending: true)
        .limit(1)
        .snapshots()
        .listen((snapshot) {
      if (snapshot.docs.isEmpty) {
        isFirstSnapshot = false;
        return;
      }

      final latestDoc = snapshot.docs.first;
      final notiData = latestDoc.data();
      final isProcessed = notiData['processed'] == true;
      final docId = latestDoc.id;

      // 1. 처음 리스너가 연결되었을 때
      if (isFirstSnapshot) {
        isFirstSnapshot = false;
        initialLatestDocId = docId;
        
        // [중요] 처음 연결했을 때 이미 있는 문서라도 processed가 false라면 
        // 아직 처리가 안 된 것이므로 즉시 결제 처리로 넘어감
        if (!isProcessed) {
          debugPrint('초기 스냅샷에서 처리되지 않은 결제 발견 (ID: $docId)');
        } else {
          debugPrint('초기 최신 알림 ID (이미 처리됨): $initialLatestDocId (건너뜀)');
          return;
        }
      }

      // 2. 이후 새로 들어온 알림 또는 위에서 통과된 처리 안 된 알림
      if (!isPaid && !isProcessed) {
        // 타임스탬프 체크 (Timestamp 또는 int 모두 대응 가능하도록 안전하게 변환)
        final rawTimestamp = notiData['timestamp'];
        DateTime? docTimestamp;
        if (rawTimestamp is Timestamp) {
          docTimestamp = rawTimestamp.toDate();
        } else if (rawTimestamp is int) {
          // 밀리초나 초 단위 숫자일 경우 대응
          docTimestamp = DateTime.fromMillisecondsSinceEpoch(
            rawTimestamp > 10000000000 ? rawTimestamp : rawTimestamp * 1000,
          );
        }

        /* 
        // 위에서 이미 체크함
        if (isProcessed) {
          debugPrint('이미 처리된 결제건입니다. (ID: $docId)');
          return;
        }
        */

        // 2) 혹시 시점이 너무 과거라면 스킵 (세션 시작 전 60초 ~ 현재 사이여야 함)
        if (docTimestamp != null && initialSessionTime != null) {
          if (docTimestamp.isBefore(initialSessionTime!.subtract(const Duration(seconds: 60)))) {
            debugPrint('너무 오래된 알림입니다. 무시합니다. (ID: $docId)');
            return;
          }
        }


        debugPrint('🎉 새 입금 알림 감지됨: ${notiData['text']}');
        
        // 즉시 중복 방지를 위해 processed = true 업데이트 (필드가 없어도 생성됨)
        latestDoc.reference.update({'processed': true});

        setState(() {
          isPaid = true;
        });
        _sessionSubscription?.cancel();
        
        if (mounted) {
          // 자동 감지 시에는 '확인 중' 화면을 거치지 않고 즉시 카메라 화면으로 이동 (지체 방지)
          debugPrint('🚀 자동 결제 확인 성공! 즉시 카메라 화면으로 이동합니다.');
          Navigator.pushReplacementNamed(
            context,
            '/camera',
            arguments: widget.cameras,
          );
        }
      }
    }, onError: (e) {
      debugPrint('Firestore Listen error: $e');
    });
  }

  void _startTimer() {
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_secondsRemaining > 0) {
        setState(() {
          _secondsRemaining--;
        });
      } else {
        _timer?.cancel();
        // 타임아웃 처리 (만료 화면으로 전환하거나 알림 표시)
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _sessionSubscription?.cancel();
    super.dispose();
  }

  String _formatTime(int seconds) {
    final int min = seconds ~/ 60;
    final int sec = seconds % 60;
    return '$min:${sec.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final bool isExpired = _secondsRemaining == 0;

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: const Text('결제하기', style: TextStyle(fontWeight: FontWeight.bold)),
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: Colors.black))
          : Center(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (_errorMessage != null)
                      Padding(
                        padding: const EdgeInsets.all(8.0),
                        child: Text(_errorMessage!, style: const TextStyle(color: Colors.orange, fontSize: 12)),
                      ),
              if (isExpired) ...[
                const Icon(Icons.timer_off_outlined, size: 80, color: Colors.redAccent),
                const SizedBox(height: 24),
                const Text(
                  '결제 시간이 만료되었습니다',
                  style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.redAccent),
                ),
                const SizedBox(height: 16),
                const Text('처음부터 다시 시도해 주세요.', style: TextStyle(fontSize: 16, color: Colors.black54)),
                const SizedBox(height: 48),
                ElevatedButton(
                  onPressed: () => Navigator.pop(context),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.black,
                    padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 16),
                  ),
                  child: const Text('돌아가기', style: TextStyle(color: Colors.white, fontSize: 18)),
                ),
              ] else ...[
                const Text(
                  '아래 QR 코드를 스캔하여\n500원을 입금해 주세요',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, height: 1.4),
                ),
                const SizedBox(height: 32),
                // 실제 QR 코드 생성
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    border: Border.all(color: Colors.black12),
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.05),
                        blurRadius: 20,
                        offset: const Offset(0, 10),
                      ),
                    ],
                  ),
                  child: QrImageView(
                    data: _qrData,
                    version: QrVersions.auto,
                    size: 240.0,
                    gapless: false,
                    errorStateBuilder: (cxt, err) {
                      return const Center(child: Text("QR 생성 오류"));
                    },
                  ),
                ),
                const SizedBox(height: 24),
                // 카운트다운 타이머 UI
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.access_time, size: 20, color: Colors.redAccent),
                    const SizedBox(width: 8),
                    Text(
                      '남은 시간: ${_formatTime(_secondsRemaining)}',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Colors.redAccent,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 48),
                Text(
                  '입금 계좌: $_accountInfo',
                  style: const TextStyle(fontSize: 14, color: Colors.black54),
                ),
                const SizedBox(height: 24),
                ElevatedButton(
                  onPressed: () {
                    // 수동 완료 버튼 클릭 시 확인 화면으로 이동
                    // 만약 리스너 연결 전이라 ID가 없다면 null 상태로 넘기되 확인 화면에서 처리
                    Navigator.pushReplacementNamed(
                      context,
                      '/kiosk_payment_confirm',
                      arguments: {
                        'cameras': widget.cameras,
                        'initialLatestDocId': initialLatestDocId,
                        'initialSessionTime': initialSessionTime ?? DateTime.now(),
                        'alreadyPaid': false,
                      },
                    );
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.black,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 48, vertical: 16),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    elevation: 0,
                  ),
                  child: const Text('입금을 완료했습니다', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                ),
                const SizedBox(height: 16),
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('취소하고 돌아가기', style: TextStyle(color: Colors.grey, fontSize: 16)),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// 3. 결제 확인 대기 화면 (Confirm) - 임시 3초 타이머
// -----------------------------------------------------------------------------
class KioskPaymentConfirmScreen extends StatefulWidget {
  final List<CameraDescription> cameras;
  const KioskPaymentConfirmScreen({super.key, required this.cameras});

  @override
  State<KioskPaymentConfirmScreen> createState() => _KioskPaymentConfirmScreenState();
}

class _KioskPaymentConfirmScreenState extends State<KioskPaymentConfirmScreen> {
  PaymentStatus _status = PaymentStatus.waiting;
  Timer? _simTimer;

  @override
  void initState() {
    super.initState();
    Future.microtask(() async {
      final args = ModalRoute.of(context)?.settings.arguments as Map<String, dynamic>?;
      final alreadyPaid = args?['alreadyPaid'] == true;
      final initialId = args?['initialLatestDocId'] as String?;
      // 데이터가 혹시라도 null로 오면 현재 시각 사용
      final sessionTime = args?['initialSessionTime'] as DateTime? ?? DateTime.now();

      if (alreadyPaid) {
        _handlePaymentSuccess();
      } else {
        // 수동 클릭 시 실제 결제 여부 "직접" 확인 (폴링 시작)
        _performActualPaymentCheck(initialId, sessionTime);
      }
    });
  }

  @override
  void dispose() {
    _simTimer?.cancel();
    super.dispose();
  }

  /// 시뮬레이션 대신 실제 Firestore 데이터를 조회하여 확인
  Future<void> _performActualPaymentCheck(String? initialId, DateTime? sessionTime) async {
    debugPrint('실제 결제 여부 확인 중... (Initial ID: $initialId, Session Time: $sessionTime)');
    
    int retryCount = 0;
    const maxRetries = 10;

    while (retryCount < maxRetries && mounted) {
      try {
        final snapshot = await FirebaseFirestore.instance
            .collection('bank_notifications')
            .orderBy('timestamp', descending: true)
            .limit(1)
            .get();

        if (snapshot.docs.isNotEmpty) {
          final doc = snapshot.docs.first;
          final docId = doc.id;
          final data = doc.data();
          final isProcessed = data['processed'] == true;
          
          final rawTimestamp = data['timestamp'];
          DateTime? docTimestamp;
          if (rawTimestamp is Timestamp) {
            docTimestamp = rawTimestamp.toDate();
          } else if (rawTimestamp is int) {
            docTimestamp = DateTime.fromMillisecondsSinceEpoch(
              rawTimestamp > 10000000000 ? rawTimestamp : rawTimestamp * 1000,
            );
          }
          // 보낸 시점의 ID와 다르면서 + 아직 처리되지 않은 새 문서인 경우
          // [보강]: 만약 initialId가 null이라면 (서버 연결 지연), 현재 보이는 게 processed가 아니기만 하면 인정
          bool isValidNew = (initialId == null) 
              ? !isProcessed 
              : (docId != initialId && !isProcessed);
          
          // 추가 검증: 시점 체크 (세션 시작 전 60초 ~ 현재 사이의 데이터만 인정, 충분한 버퍼)
          if (isValidNew && docTimestamp != null && sessionTime != null) {
            if (docTimestamp.isBefore(sessionTime.subtract(const Duration(seconds: 60)))) {
              isValidNew = false;
            }
          }

          if (isValidNew) {
            debugPrint('✅ 유효한 새 입금 내역 발견 (ID: $docId), processed 업데이트 진행');
            await doc.reference.update({'processed': true});
            _handlePaymentSuccess();
            return;
          }
        }
      } catch (e) {
        debugPrint('Firestore 확인 중 오류 발생: $e');
      }

      await Future.delayed(const Duration(seconds: 3));
      retryCount++;
    }

    // 시간 초과 시 안내
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('입금 내역을 찾을 수 없습니다. 다시 시도해 주세요.')),
      );
      Navigator.pop(context); // 다시 결제 화면으로
    }
  }

  void _handlePaymentSuccess() {
    setState(() {
      _status = PaymentStatus.paid;
    });

    // 결제 완료 후 1.5초 뒤 다음 화면으로 자동 이동
    Timer(const Duration(milliseconds: 1500), () {
      if (mounted) {
        final args = ModalRoute.of(context)?.settings.arguments as Map<String, dynamic>?;
        final cameras = args?['cameras'] as List<CameraDescription>?;
        Navigator.pushReplacementNamed(context, '/kiosk_ready', arguments: cameras);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (_status == PaymentStatus.waiting) ...[
              const SizedBox(
                width: 60,
                height: 60,
                child: CircularProgressIndicator(
                  color: Colors.black,
                  strokeWidth: 6,
                ),
              ),
              const SizedBox(height: 40),
              const Text(
                '계좌 이체 내역을 확인하고 있습니다',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              const Text(
                '잠시만 기다려주세요...',
                style: TextStyle(color: Colors.black54, fontSize: 16),
              ),
            ] else if (_status == PaymentStatus.paid) ...[
              const Icon(Icons.check_circle, color: Colors.green, size: 100),
              const SizedBox(height: 32),
              const Text(
                '입금이 확인되었습니다!',
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              const Text(
                '잠시 후 촬영 준비 화면으로 이동합니다.',
                style: TextStyle(color: Colors.black54, fontSize: 16),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// 4. 촬영 준비 완료 화면 (Ready)
// -----------------------------------------------------------------------------
class KioskReadyScreen extends StatefulWidget {
  final List<CameraDescription> cameras;
  const KioskReadyScreen({super.key, required this.cameras});

  @override
  State<KioskReadyScreen> createState() => _KioskReadyScreenState();
}

class _KioskReadyScreenState extends State<KioskReadyScreen> {
  int _countdown = 3;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _startAutoTransition();
  }

  void _startAutoTransition() {
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_countdown > 1) {
        setState(() {
          _countdown--;
        });
      } else {
        _timer?.cancel();
        if (mounted) {
          Navigator.pushReplacementNamed(context, '/camera', arguments: widget.cameras);
        }
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.check_circle, color: Colors.green, size: 100),
            const SizedBox(height: 24),
            const Text(
              '결제가 완료되었습니다!',
              style: TextStyle(fontSize: 32, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            Text(
              '잠시 후 촬영이 시작됩니다...\n($_countdown초)',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 22, color: Colors.black87, height: 1.5),
            ),
            const SizedBox(height: 80),
            const CircularProgressIndicator(color: Colors.black26),
          ],
        ),
      ),
    );
  }
}
