// lib/service/printer_service.dart

import 'package:esc_pos_utils_plus/esc_pos_utils_plus.dart' as esc;
import 'package:flutter_thermal_printer/flutter_thermal_printer.dart';
import 'package:flutter_thermal_printer/utils/printer.dart';
import 'package:image/image.dart' as img;
import '../model/printer_config.dart';

class PrinterService {
  final FlutterThermalPrinter _printerPlugin = FlutterThermalPrinter.instance;
  esc.CapabilityProfile? _cachedProfile;

  /// 역할: 메인 이미지와 QR, 운세를 조합하여 인쇄합니다.
  /// 안정성을 위해 [운세]와 [사진+QR]을 두 번에 나누어 전송하며 300ms의 대기 시간을 가집니다.
  Future<void> printUnifiedImage({
    required Printer printer,
    required img.Image image,
    String? qrUrl,
    bool showQr = false,
    img.Image? topBarOverride,
    img.Image? fortuneImage,
  }) async {
    _cachedProfile ??= await esc.CapabilityProfile.load();
    
    final generator = esc.Generator(
      esc.PaperSize.mm80,
      _cachedProfile!,
    );

    // --- 1. 운세 결과 (첫 번째 전송 - 출력물 하단) ---
    if (fortuneImage != null) {
      List<int> bytes1 = <int>[];
      bytes1.addAll(_escLeftMarginCmd(0));
      bytes1.addAll(_escAlignCmd(AlignmentOption.center));
      bytes1.addAll(generator.imageRaster(fortuneImage));
      // bytes1.addAll(generator.feed(1)); // 이미지가 끝나자마자 바로 커팅 시도
      bytes1.addAll(generator.cut()); 
      
      await _printerPlugin.printData(printer, bytes1);
      
      // 전송 안정성을 위한 최소한의 대기 (300ms -> 100ms로 단축)
      await Future.delayed(const Duration(milliseconds: 100));
    }

    // --- 2. 메인 사진 + QR/로고 (두 번째 전송 - 출력물 상단) ---
    List<int> bytes2 = <int>[];
    bytes2.addAll(_escLeftMarginCmd(0));

    // 혹시 몰라 상단 헤더 지원도 복구해둡니다.
    if (topBarOverride != null) {
      bytes2.addAll(_escAlignCmd(AlignmentOption.center));
      bytes2.addAll(generator.imageRaster(topBarOverride));
      bytes2.addAll(generator.feed(1));
    }

    bytes2.addAll(_escAlignCmd(AlignmentOption.center));
    bytes2.addAll(generator.imageRaster(image));

    if (showQr && qrUrl != null) {
      bytes2.addAll(generator.feed(1)); // 사진과의 간격
      bytes2.addAll(_escAlignCmd(AlignmentOption.center));
      bytes2.addAll(generator.qrcode(qrUrl));
    }

    bytes2.addAll(generator.feed(1)); 
    bytes2.addAll(generator.cut());

    await _printerPlugin.printData(printer, bytes2);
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
