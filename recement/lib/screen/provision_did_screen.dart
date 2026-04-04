// lib/screen/provision_did_screen.dart
// 역할: 사람이 DID를 지정 → (옵션) Firestore 예약 → 로컬 저장 → 다음 화면 이동

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../model/device_config.dart'; // reserveDidInFirestore 포함

class ProvisionDidScreen extends StatefulWidget {
  final String sid; // 로그인 단계에서 전달된 매장ID
  const ProvisionDidScreen({super.key, required this.sid});

  @override
  State<ProvisionDidScreen> createState() => _ProvisionDidScreenState();
}

class _ProvisionDidScreenState extends State<ProvisionDidScreen> {
  final _ctrl = TextEditingController(text: "01"); // 기본 제안값
  bool _saving = false;
  String? _error;

  /// 역할: 입력값 검증(영문/숫자/_/- 1~4자)
  bool _isValidDid(String v) =>
      RegExp(r'^[A-Za-z0-9_-]{1,4}$').hasMatch(v.trim());

  Future<void> _save() async {
    // sid가 비어 들어오는 예외(핫리로드/직접 진입) 방지
    if ((widget.sid).trim().isEmpty) {
      setState(() => _error = '매장 ID(sid)가 없습니다. 로그인부터 다시 진행해주세요.');
      return;
    }

    final did = _ctrl.text.trim();
    if (!_isValidDid(did)) {
      setState(() => _error = "영문/숫자/언더스코어/하이픈 1~4자");
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      // (옵션) 중복 예약 — 실패해도 치명적이지 않게 처리
      try {
        await reserveDidInFirestore(widget.sid, did);
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('예약 실패(무시하고 진행): $e')));
      }

      // 로컬 저장 (⚠️ DeviceConfig는 did ↔ aid 혼선 방지 가드 내장)
      await DeviceConfig.setSid(widget.sid);
      await DeviceConfig.setDid(did);

      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('기기 등록 완료')));

      // 다음 화면으로(프린터 설정/메인 화면 등)
      Navigator.of(
        context,
      ).pushNamedAndRemoveUntil('/printer', (route) => false);
    } catch (e) {
      setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('기기 ID 등록')),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('매장: ${widget.sid}', style: const TextStyle(fontSize: 18)),
            const SizedBox(height: 16),
            TextField(
              controller: _ctrl,
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9_-]')),
                LengthLimitingTextInputFormatter(4),
              ],
              onSubmitted: (_) => _saving ? null : _save(), // 엔터로 저장
              decoration: InputDecoration(
                labelText: '기기 ID (예: 01, 02, kiosk-1)',
                errorText: _error,
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            Align(
              alignment: Alignment.centerRight,
              child: ElevatedButton(
                onPressed: _saving ? null : _save,
                child:
                    _saving
                        ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                        : const Text('저장'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
