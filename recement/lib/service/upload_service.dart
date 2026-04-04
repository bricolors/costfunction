// lib/services/upload_service.dart
import 'dart:io';
import 'dart:typed_data';
import 'package:intl/intl.dart';
import 'package:firebase_storage/firebase_storage.dart';
import '../model/device_config.dart';

String generatePid() {
  final t = DateTime.now().microsecondsSinceEpoch; // 충돌↓
  final r = (t % 1000).toString().padLeft(3, '0'); // 3자리 가벼운 난수
  return '$t$r';
}

String _today() => DateFormat('yyyy-MM-dd').format(DateTime.now());

Reference _refFor(String sid, String pid) {
  final date = _today();
  return FirebaseStorage.instance.ref('photos/$sid/$date/$pid.jpg');
}

String buildWebUrl({
  required String sid,
  required String did,
  required String pid,
  required String downloadUrl,
}) {
  final enc = Uri.encodeComponent(downloadUrl);
  return 'https://receipt-photo.web.app/photo.html'
      '?sid=$sid&did=$did&pid=$pid&url=$enc';
}

// 바이트 업로드 (카메라 프레임을 메모리로 다룰 때)
Future<({String pid, String downloadUrl, String webUrl})> uploadJpegBytes(
  Uint8List bytes,
) async {
  final dev = await DeviceConfig.load(); // sid/did 확보
  final sid = dev!.sid, did = dev.did;
  final pid = generatePid();
  final ref = _refFor(sid, pid);

  await ref.putData(
    bytes,
    SettableMetadata(
      contentType: 'image/jpeg',
      customMetadata: {'sid': sid, 'did': did, 'pid': pid},
    ),
  );
  final dl = await ref.getDownloadURL();
  return (
    pid: pid,
    downloadUrl: dl,
    webUrl: buildWebUrl(sid: sid, did: did, pid: pid, downloadUrl: dl),
  );
}

// 파일 업로드 (카메라가 파일 경로를 줄 때)
Future<({String pid, String downloadUrl, String webUrl})> uploadJpegFile(
  File file,
) async {
  final dev = await DeviceConfig.load();
  final sid = dev!.sid, did = dev.did;
  final pid = generatePid();
  final ref = _refFor(sid, pid);

  await ref.putFile(
    file,
    SettableMetadata(
      contentType: 'image/jpeg',
      customMetadata: {'sid': sid, 'did': did, 'pid': pid},
    ),
  );
  final dl = await ref.getDownloadURL();
  return (
    pid: pid,
    downloadUrl: dl,
    webUrl: buildWebUrl(sid: sid, did: did, pid: pid, downloadUrl: dl),
  );
}
