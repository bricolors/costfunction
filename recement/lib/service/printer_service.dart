// lib/service/printer_service.dart

import 'package:esc_pos_utils_plus/esc_pos_utils_plus.dart' as esc;
import 'package:flutter_thermal_printer/flutter_thermal_printer.dart';
import 'package:flutter_thermal_printer/utils/printer.dart';
import 'package:image/image.dart' as img;
import '../model/printer_config.dart';

class PrinterService {
  final FlutterThermalPrinter _printerPlugin = FlutterThermalPrinter.instance;
  esc.CapabilityProfile? _cachedProfile;

  /// 역할: 메인 이미지(180도 회전됨)와 QR, 또는 시연용 헤더를 조합하여 인쇄합니다.
  Future<void> printUnifiedImage({
    required Printer printer,
    required img.Image image,
    String? qrUrl,
    bool showQr = false,
    img.Image? topBarOverride, // [NEW] 시연용 전용 헤더
  }) async {
    _cachedProfile ??= await esc.CapabilityProfile.load();
    
    final generator = esc.Generator(
      esc.PaperSize.mm80,
      _cachedProfile!,
    );

    final List<int> bytes = <int>[];

    // 하드웨어 여백 0으로 초기화
    bytes.addAll(_escLeftMarginCmd(0));

    // 1. 시연용 헤더가 있다면 먼저 출력
    // (이미 180도 회전이나 포맷 변환이 끝난 안전한 이미지 객체를 받았다고 가정)
    if (topBarOverride != null) {
      bytes.addAll(_escAlignCmd(AlignmentOption.center));
      bytes.addAll(generator.imageRaster(topBarOverride));
      bytes.addAll(_escAlignCmd(AlignmentOption.left));
      bytes.addAll(generator.feed(1));
    }

    // 2. QR 출력 (필요 시)
    if (showQr && qrUrl != null) {
      bytes.addAll(_escAlignCmd(AlignmentOption.center));
      bytes.addAll(generator.qrcode(qrUrl));
      bytes.addAll(_escAlignCmd(AlignmentOption.left));
      bytes.addAll(generator.feed(2));
    }

    // 3. 메인 이미지 출력 (방향은 180도 회전된 상태여야 함)
    bytes.addAll(_escAlignCmd(AlignmentOption.center));
    bytes.addAll(generator.imageRaster(image));
    bytes.addAll(_escAlignCmd(AlignmentOption.left));

    // 커팅
    bytes.addAll(generator.feed(1));
    bytes.addAll(generator.cut());

    await _printerPlugin.printData(printer, bytes);
  }

  // --- ESC/POS 로우 커맨드 유틸 ---

  List<int> _escAlignCmd(AlignmentOption align) {
    final int n =
        (align == AlignmentOption.left)
            ? 0
            : (align == AlignmentOption.center ? 1 : 2);
    return [0x1B, 0x61, n];
  }

  List<int> _escLeftMarginCmd(int dots) {
    final int nL = dots % 256;
    final int nH = dots ~/ 256;
    return [0x1D, 0x4C, nL, nH];
  }
}
