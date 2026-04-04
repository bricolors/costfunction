// lib/model/device_config.dart
// 역할: 매장/기기/앱 인스턴스 식별자(sid/did/aid)를 안전하게 저장/로드하는 헬퍼
//      - 표준 키만 "쓰기" 사용:  sid=storeId, did=deviceId, aid=appInstanceId
//      - 과거 빌드에서 사용했던 레거시 키는 "읽기 폴백"만 제공: device.sid / device.did / aid
//      - did ← aid 오염(예: 'aid:xxxxx'가 deviceId에 저장되는 문제) 원천 차단
//      - (옵션) Firestore에 DID를 예약하여 중복 방지 (운영 정책에 따라 사용)
//
// 사용 가이드(중요):
//   1) 로그인 화면에서는 절대로 did를 저장하지 말 것 (aid만 저장)
//   2) DID는 전용 프로비저닝 화면(/provision_did)에서만 setDid() 호출로 저장
//   3) 앱 어디서든 sid/did/aid가 필요할 때는 DeviceConfig.load()로 읽기

import 'package:shared_preferences/shared_preferences.dart';
import 'package:cloud_firestore/cloud_firestore.dart'; // 역할: DID 예약(옵션)

class DeviceConfig {
  // ───────────────────────── 필드 ─────────────────────────
  final String sid; // ex) "egg-cafe"      : 매장/스토어 ID
  final String did; // ex) "01"            : 기기 ID(사람이 관리, 짧은 토큰)
  final String aid; // ex) "aid:xxxx" 등   : 앱 인스턴스 식별(ANDROID_ID/FID/로컬)

  DeviceConfig({required this.sid, required this.did, required this.aid});

  // ──────────────────── SharedPreferences 키 ────────────────────
  // 표준 키(쓰기/읽기 모두 이 키로 통일)
  static const _kSid = 'storeId';
  static const _kDid = 'deviceId';
  static const _kAid = 'appInstanceId';

  // 레거시 키(읽기-폴백용. 절대로 여기에 쓰지 않음!)
  static const _kSidLegacy = 'device.sid';
  static const _kDidLegacy = 'device.did';
  static const _kAidLegacy = 'aid';

  // ───────────────────── 내부 유틸(검증/정규화) ─────────────────────
  // 역할: DID에 들어가면 안 되는 패턴(aid/fid/loc 접두어)을 감지
  static bool _looksLikeAid(String v) {
    final t = v.trim().toLowerCase();
    return t.startsWith('aid:') || t.startsWith('fid:') || t.startsWith('loc:');
  }

  // 역할: 간단한 키 포맷 검증(숫자/영문/언더스코어/하이픈, 1~64자)
  static final RegExp _okKey = RegExp(r'^[A-Za-z0-9_\-]{1,64}$');

  // ───────────────────── 읽기(표준+레거시 폴백) ─────────────────────
  /// 역할: 현재 저장된 sid/did/aid를 조합해서 단일 객체로 반환
  /// 주의: 레거시 키는 읽기 폴백만 제공. 저장은 표준 키에만 한다.
  static Future<DeviceConfig> load() async {
    final p = await SharedPreferences.getInstance();

    final sid = (p.getString(_kSid) ?? p.getString(_kSidLegacy) ?? '').trim();
    final did = (p.getString(_kDid) ?? p.getString(_kDidLegacy) ?? '').trim();
    final aid = (p.getString(_kAid) ?? p.getString(_kAidLegacy) ?? '').trim();

    return DeviceConfig(sid: sid, did: did, aid: aid);
  }

  // ───────────────────── 일괄 저장(필요 시만 사용) ─────────────────────
  /// 역할: sid/did/(선택)aid를 한 번에 저장 (표준 키만 사용)
  /// 주의: 운영에서는 보통 setSid/setDid/setAid 개별 호출을 권장
  static Future<void> save({
    required String sid,
    required String did,
    String? aid,
  }) async {
    final p = await SharedPreferences.getInstance();

    // 형식 검증(간단한 방어)
    if (!_okKey.hasMatch(sid.trim())) {
      throw ArgumentError('storeId 형식이 올바르지 않습니다. [A-Za-z0-9_-], 1~64자');
    }
    if (!_okKey.hasMatch(did.trim())) {
      throw ArgumentError('deviceId 형식이 올바르지 않습니다. [A-Za-z0-9_-], 1~64자');
    }
    // did ← aid 동일값 방지
    if (aid != null && aid.trim().isNotEmpty && did.trim() == aid.trim()) {
      throw ArgumentError('deviceId에 appInstanceId(aid)와 동일한 값을 저장할 수 없습니다.');
    }
    // did에 aid/fid/loc 접두어 방지
    if (_looksLikeAid(did)) {
      throw ArgumentError('deviceId에는 aid/fid/loc 접두어 값을 저장할 수 없습니다.');
    }

    await p.setString(_kSid, sid.trim());
    await p.setString(_kDid, did.trim());
    if (aid != null && aid.trim().isNotEmpty) {
      await p.setString(_kAid, aid.trim());
    }
  }

  // ───────────────────── 개별 저장자(권장 경로) ─────────────────────
  /// 역할: sid만 저장(표준 키)
  static Future<void> setSid(String sid) async {
    final p = await SharedPreferences.getInstance();
    if (!_okKey.hasMatch(sid.trim())) {
      throw ArgumentError('storeId 형식이 올바르지 않습니다.');
    }
    await p.setString(_kSid, sid.trim());
  }

  /// 역할: did만 저장(표준 키)
  /// - appInstanceId와 같은 값 금지
  /// - aid/fid/loc 접두어 패턴 금지(오염 방지)
  static Future<void> setDid(String did) async {
    final p = await SharedPreferences.getInstance();
    final did0 = did.trim();
    final aid = (p.getString(_kAid) ?? '').trim();

    if (!_okKey.hasMatch(did0)) {
      throw ArgumentError('deviceId 형식이 올바르지 않습니다.');
    }
    if (_looksLikeAid(did0)) {
      throw ArgumentError('deviceId에는 aid/fid/loc 접두어 값을 저장할 수 없습니다.');
    }
    if (aid.isNotEmpty && aid == did0) {
      throw ArgumentError('deviceId가 appInstanceId(aid)와 동일할 수 없습니다.');
    }
    await p.setString(_kDid, did0);
  }

  /// 역할: aid만 저장(표준 키)
  /// - deviceId와 같은 값 금지(논리적 혼동 방지)
  static Future<void> setAid(String aid) async {
    final p = await SharedPreferences.getInstance();
    final aid0 = aid.trim();
    final did = (p.getString(_kDid) ?? '').trim();

    if (aid0.isNotEmpty && did.isNotEmpty && aid0 == did) {
      throw ArgumentError('appInstanceId(aid)가 deviceId와 동일할 수 없습니다.');
    }
    await p.setString(_kAid, aid0);
  }

  // ───────────────────── 초기화(재프로비저닝용) ─────────────────────
  /// 역할: sid/did만 지워 재프로비저닝. aid는 기본 유지(장치 식별 유지 목적).
  static Future<void> clear() async {
    final p = await SharedPreferences.getInstance();
    await p.remove(_kSid);
    await p.remove(_kDid);
    // 보통 aid는 유지. 필요 시 아래 주석 해제
    // await p.remove(_kAid);
  }

  // ───────────────────── 편의 속성 ─────────────────────
  /// 역할: "sid-did" 형태의 정규화된 ID (로그/문서 경로 등에서 활용)
  String get canonical => '$sid-$did';
}

// ─────────────────────────────────────────────────────────────
// (옵션) DID 중복 예약 — Firestore 문서로 한 번만 점유하는 패턴
// 경로: devices/{sid-did}
// 권장 규칙 예시(Firestore Rules):
/*
rules_version = '2';
service cloud.firestore {
  match /databases/{db}/documents {
    match /devices/{id} {
      allow read: if request.auth != null; // 필요 정책에 맞게
      // 최초 생성만 허용. 이미 있으면 덮어쓰기 금지(단, 운영 정책 따라 변경 가능)
      allow create: if !exists(/databases/$(db)/documents/devices/$(request.resource.id));
      allow update, delete: if false;
    }
  }
}
*/
// ─────────────────────────────────────────────────────────────
Future<void> reserveDidInFirestore(String sid, String did) async {
  // 역할: 동일 sid-did가 active로 존재하면 예외. 없으면 점유 문서를 생성/갱신.
  final id = '$sid-$did';
  final ref = FirebaseFirestore.instance.doc('devices/$id');

  await FirebaseFirestore.instance.runTransaction((tx) async {
    final snap = await tx.get(ref);
    if (snap.exists && (snap.data()?['status'] ?? 'active') == 'active') {
      throw '이미 사용 중인 DID입니다.';
    }
    tx.set(ref, {
      'sid': sid,
      'did': did,
      'status': 'active', // 역할: 점유 상태
      'installedAt': FieldValue.serverTimestamp(),
      'lastSeen': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true)); // 역할: 재시도 시에도 멱등성 보장
  });
}
