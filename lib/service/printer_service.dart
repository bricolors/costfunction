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
    img.Image? topBarOverride,
    img.Image? fortuneImage, // [NEW] 분리된 하단 운세 이미지
  }) async {
    _cachedProfile ??= await esc.CapabilityProfile.load();
    
    final generator = esc.Generator(
      esc.PaperSize.mm80,
      _cachedProfile!,
    );

    // --- 1번 파트: QR + 시연헤더 + 메인 사진 ---
    List<int> bytes1 = <int>[];
    bytes1.addAll(_escLeftMarginCmd(0));

    if (topBarOverride != null) {
      bytes1.addAll(_escAlignCmd(AlignmentOption.center));
      bytes1.addAll(generator.imageRaster(topBarOverride));
      bytes1.addAll(generator.feed(1));
    }

    if (showQr && qrUrl != null) {
      bytes1.addAll(_escAlignCmd(AlignmentOption.center));
      bytes1.addAll(generator.qrcode(qrUrl));
      bytes1.addAll(generator.feed(1));
    }

    bytes1.addAll(_escAlignCmd(AlignmentOption.center));
    bytes1.addAll(generator.imageRaster(image));
    bytes1.addAll(generator.feed(1));
    bytes1.addAll(generator.cut()); // 사진 인쇄 후 1차 커팅

    await _printerPlugin.printData(printer, bytes1);

    // --- 2번 파트: 운세 결과 (있는 경우에만 따로 출력) ---
    if (fortuneImage != null) {
      // 짧은 대기 (프린터 전송 버퍼 고려)
      await Future.delayed(const Duration(milliseconds: 300));

      List<int> bytes2 = <int>[];
      bytes2.addAll(_escLeftMarginCmd(0));
      bytes2.addAll(_escAlignCmd(AlignmentOption.center));
      bytes2.addAll(generator.imageRaster(fortuneImage));
      bytes2.addAll(generator.feed(2));
      bytes2.addAll(generator.cut()); // 운세 인쇄 후 2차 커팅

      await _printerPlugin.printData(printer, bytes2);
    }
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
