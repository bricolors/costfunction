// lib/screen/login_screen.dart
// 역할: 라이선스 키 검증 → 매장ID(sid) 저장 → 앱 인스턴스ID(aid) 저장
//      !!! 여기서 deviceId(did)는 절대 저장하지 않음 !!!
//      did는 /provision_did 화면에서만 설정(DeviceConfig.setDid)

import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';

// 안정적인 앱/기기 식별(설치/디바이스 계열)
import 'package:android_id/android_id.dart';
import 'package:firebase_app_installations/firebase_app_installations.dart';

import '../model/device_config.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final TextEditingController _licenseKeyController = TextEditingController();
  bool _loading = false;

  /// 가능한 안정적인 앱 인스턴스 ID 생성
  /// 우선순위: ANDROID_ID → Firebase Installations ID → 로컬 생성값
  Future<String> _getStableAppInstanceId() async {
    // 1) ANDROID_ID
    try {
      final id = await const AndroidId().getId();
      if (id != null && id.isNotEmpty) return 'aid:$id';
    } catch (_) {}
    // 2) Firebase Installations ID
    try {
      final fid = await FirebaseInstallations.instance.getId();
      if (fid.isNotEmpty) return 'fid:$fid';
    } catch (_) {}
    // 3) 로컬 폴백
    final p = await SharedPreferences.getInstance();
    final cached = p.getString('installId');
    if (cached != null && cached.isNotEmpty) return cached;
    final gen = 'loc:${DateTime.now().microsecondsSinceEpoch}';
    await p.setString('installId', gen);
    return gen;
  }

  Future<void> _verifyLicenseKey() async {
    setState(() => _loading = true);
    final key = _licenseKeyController.text.trim();

    try {
      // [상세 로그 추가] 현재 연결된 Firebase 프로젝트 ID 확인
      final projectId = FirebaseFirestore.instance.app.options.projectId;
      debugPrint('🔍 Firestore 조회 시도: Project=[$projectId], Path=[licenses/$key]');

      // 1) 라이선스 문서 조회
      final snap =
          await FirebaseFirestore.instance
              .collection('licenses')
              .doc(key)
              .get();

      if (!snap.exists) {
        debugPrint('❌ 문서 없음: [licenses/$key] 가 $projectId 프로젝트에 존재하지 않습니다.');
        _showError("❌ 유효하지 않은 라이선스 키입니다. (로그 확인)");
        return;
      }

      final data = snap.data()!;
      final sid = (data['sid'] as String?)?.trim();
      if (sid == null || sid.isEmpty) {
        _showError("⚠️ 라이선스 문서에 sid가 설정되어 있지 않습니다.");
        return;
      }

      // 2) 이 앱 인스턴스를 라이선스에 바인딩(최초 로그인 기기 고정 정책)
      final appInstId = await _getStableAppInstanceId();
      final bound = (data['boundDeviceId'] as String?)?.trim();
      if (bound == null || bound.isEmpty) {
        await snap.reference.update({
          'boundDeviceId': appInstId,
          'activated': true,
          'activatedAt': FieldValue.serverTimestamp(),
        });
      } else if (bound != appInstId) {
        _showError("⚠️ 이 라이선스 키는 다른 기기에서 이미 사용 중입니다.");
        return;
      }

      // 3) 저장: sid, aid (⚠️ did 저장 금지!)
      await DeviceConfig.setSid(sid);
      await DeviceConfig.setAid(appInstId);

      // (선택) 부가 플래그 저장
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('isLoggedIn', true);
      await prefs.setString('storeId', sid);
      await prefs.setString('appInstanceId', appInstId);
      await prefs.setString('licenseKey', key);

      // 4) did 존재 여부 확인 후 라우팅
      final dev = await DeviceConfig.load();
      if (!mounted) return;

      if (dev.did.isNotEmpty) {
        // 이미 DID가 있으면 프린터/메인 화면으로
        Navigator.of(
          context,
        ).pushNamedAndRemoveUntil('/printer', (route) => false);
      } else {
        // DID가 아직 없으면 프로비저닝 화면으로 (sid 전달)
        Navigator.of(context).pushNamedAndRemoveUntil(
          '/provision_did',
          (route) => false,
          arguments: sid,
        );
      }
    } catch (e) {
      _showError("오류: $e");
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// ✅ [NEW] 라이선스 인증 비상 우회 (Firestore 장애 대응)
  Future<void> _showBypassDialog() async {
    final controller = TextEditingController();
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('라이선스 비상 우회'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(hintText: '비밀번호를 입력하세요'),
          obscureText: true,
          keyboardType: TextInputType.number,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('취소')),
          ElevatedButton(
            onPressed: () async {
              if (controller.text == '0306') {
                Navigator.pop(ctx);
                debugPrint('🚨 [EMERGENCY] 라이선스 인증을 수동으로 우회합니다.');
                
                final prefs = await SharedPreferences.getInstance();
                await prefs.setBool('isLoggedIn', true);
                if (mounted) {
                  Navigator.of(context).pushNamedAndRemoveUntil('/printer', (route) => false);
                }
              } else {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('비밀번호가 올바르지 않습니다.')),
                );
              }
            },
            child: const Text('확인'),
          ),
        ],
      ),
    );
  }

  void _showError(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("라이선스 인증")),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            GestureDetector(
              onLongPress: _showBypassDialog,
              child: const Text("라이선스 키 입력", style: TextStyle(fontSize: 24)),
            ),
            const SizedBox(height: 24),
            TextField(
              controller: _licenseKeyController,
              decoration: const InputDecoration(
                labelText: "라이선스 키",
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: _loading ? null : _verifyLicenseKey,
              child:
                  _loading
                      ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                      : const Text("인증하기"),
            ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _licenseKeyController.dispose();
    super.dispose();
  }
}
