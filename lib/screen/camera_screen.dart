// lib/screen/camera_screen.dart
// 역할/개요:
//  - 태블릿 카메라 화면(UI) + 촬영 → (옵션)업로드 → 디더링 → (가능하면)프린트까지 처리.
//  - 촬영화면 UI 커스터마이징(상단/하단 텍스트/이미지/없음 + 정렬 + 크기)은
//    ✅ PrintConfig의 previewTop/previewBottom 설정값을 사용합니다.
//  - ✅ 촬영화면 색상 커스터마이징도 PrintConfig 값으로 반영합니다.
//    * cameraBackgroundColor
//    * captureButtonColor
//    * captureButtonTextColor
//    * frameTextColor
//  - ✅ 템플릿(template1/2/3) 분기 제거: 지금은 “세로형 UI(스샷 형태)”로 고정 적용.
//
// 이번 최종 목표(요청사항 반영):
//  1) ✅ Bottom overflow 제거
//     - SafeArea가 실제로 차지하는 top/bottom 영역을 계산에 반영해서 overflow를 방지합니다.
//  2) ✅ 프리뷰에 보이는 "정사각 크롭"과 출력물 사진이 1:1로 일치
//     - 촬영 원본에서 중앙 정사각만 잘라 저장/업로드/디더링/프린트에 공통 사용합니다.
//  3) ✅ 세로모드에서 프리뷰가 가로로 늘어나던 문제 해결
//     - aspectRatio를 세로 레이아웃에 맞게 뒤집어서 사용합니다.
//  4) ✅ 프리뷰가 찌그러져 보이던 문제 해결
//     - FittedBox(BoxFit.cover)로 비율 유지 + 중앙 크롭 처리합니다.
//
// 신입개발자 포인트(중요):
//  - PrintConfig에는 설정값만 저장하고,
//    실제 화면에서 몇 px로 보여줄지는 camera_screen.dart에서 계산합니다.
//  - 이 파일은 "설정값을 실제 카메라 UI로 그려주는 역할"을 맡습니다.
//  - 색상 설정 화면에서 저장한 값은 여기서 읽어서 실제 배경색/버튼색/글자색에 반영됩니다.
//  - build() 안에서 매번 loadFromPrefs()를 호출하면 화면이 계속 다시 그려질 수 있으므로,
//    initState()에서 Future를 한 번 만들어 재사용합니다.

import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui; // 역할: 텍스트를 캔버스에 그려 비트맵으로 만들기 위해 사용

import 'package:camera/camera.dart';
import 'package:esc_pos_utils_plus/esc_pos_utils_plus.dart' as esc;
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_thermal_printer/flutter_thermal_printer.dart';
import 'package:flutter_thermal_printer/utils/printer.dart';
import 'package:image/image.dart' as img; // 역할: 이미지 리사이즈/트리밍/디더링 처리
import 'package:qr_flutter/qr_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:media_store_plus/media_store_plus.dart';
import 'package:path_provider/path_provider.dart';

import '../model/device_config.dart';
import '../model/printer_config.dart';
import '../model/print_recipe.dart';
import '../model/print_log.dart';
import '../service/image_processor_service.dart';
import '../service/printer_service.dart';
import '../service/fortune_service.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/services.dart' show rootBundle;

// -----------------------------------------------------------------------------
// [NEW] 성능 최적화를 위한 최상위(Top-level) Isolate 작업물
// 왜 쓰나요? img.decodeImage와 픽셀 단위 여백 제거(trim) 작업은 매우 무거워서
// 메인 스레드에서 돌리면 UI가 약 1~2초간 멈춥니다(속도 저하 원인).
// 이를 백그라운드 스레드(Isolate)에서 돌려 랙 없이 하단 연산을 수행합니다.
// -----------------------------------------------------------------------------

Map<String, dynamic> _fortuneProcessorPayload(Uint8List bytes, int frameWidth, int threshold) {
  return {'bytes': bytes, 'frameWidth': frameWidth, 'threshold': threshold};
}

img.Image? _processFortuneInIsolate(Map<String, dynamic> params) {
  final Uint8List bytes = params['bytes'];
  final int frameWidth = params['frameWidth'];
  final int threshold = params['threshold'];

  final img.Image? decoded = img.decodeImage(bytes);
  if (decoded == null) return null;

  // 1) 리사이즈
  final double scale = frameWidth / decoded.width;
  final int targetH = (decoded.height * scale).round();
  final img.Image resized = img.copyResize(
    decoded,
    width: frameWidth,
    height: targetH,
    interpolation: img.Interpolation.average,
  );

  // 2) [핵심] 투명 배경인 경우를 대비해 흰색 배경 캔버스 생성 및 합성
  final img.Image flattened = img.Image(width: resized.width, height: resized.height, numChannels: 3);
  img.fill(flattened, color: img.ColorRgba8(255, 255, 255, 255)); // 완전 흰색 배경
  img.compositeImage(flattened, resized); // 원본(투명 PNG 등)을 흰색 위에 덮어씀

  // 3) 그레이스케일 변환 및 이진화
  final img.Image gray = img.grayscale(flattened);
  final int w = gray.width;
  final int h = gray.height;

  final img.Image result = img.Image(width: w, height: h, numChannels: 3);

  for (int y = 0; y < h; y++) {
    for (int x = 0; x < w; x++) {
      final pixel = gray.getPixel(x, y);
      // R, G, B가 동일하므로 R값만 확인
      final val = pixel.r < threshold ? 0 : 255;
      final p = result.getPixel(x, y);
      p..r = val..g = val..b = val;
    }
  }

  return result;
}

class UploadResult {
  // 역할: raw/preview 2종 업로드 결과를 한 번에 담는 객체입니다.
  // 왜 2개를 같이 들고 있나요?
  // - 이제 서버에는 원본(raw.jpg)과 프레임 합체본(preview.jpg)을 같이 저장합니다.
  // - 웹에서는 preview를 기본 다운로드 대상으로 쓰고,
  //   필요하면 raw 원본도 별도로 내려받을 수 있게 확장하기 쉽습니다.
  final String pid; // 역할: 사진 고유 ID(= raw/preview를 묶는 부모 키)
  final String rawPath; // 역할: Storage 내 원본 이미지 경로
  final String previewPath; // 역할: Storage 내 프레임 합체본 경로
  final String rawDownloadUrl; // 역할: 원본 공개 다운로드 URL
  final String previewDownloadUrl; // 역할: 프레임 합체본 공개 다운로드 URL
  final String qrUrl; // 역할: 웹 photo.html 링크(sid/did/pid 기반)

  UploadResult({
    required this.pid,
    required this.rawPath,
    required this.previewPath,
    required this.rawDownloadUrl,
    required this.previewDownloadUrl,
    required this.qrUrl,
  });
}


class CameraScreen extends StatefulWidget {
  final List<CameraDescription> cameras;

  const CameraScreen({
    super.key,
    required this.cameras,
  });

  @override
  State<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends State<CameraScreen> {
  late CameraController _cameraController; // 역할: 카메라 제어 컨트롤러
  late Future<void> _cameraInitFuture; // 역할: 카메라 초기화 Future

  final FlutterThermalPrinter _printerPlugin =
      FlutterThermalPrinter.instance; // 역할: 프린터 플러그인 인스턴스
  Printer? _printer; // 역할: 현재 연결된 프린터 (없으면 null)

  late PrintConfig config; // 역할: 최신 설정값 저장
  bool _configReady = false; // 역할: PrintConfig 로드 완료 여부(= late 초기화 가드)

  // 역할:
  // - build()에서 매번 PrintConfig.loadFromPrefs() 호출하면 FutureBuilder가 리셋될 수 있으므로,
  //   initState에서 1번 만들고 build에서는 재사용합니다.
  late Future<PrintConfig> _uiConfigFuture;

  bool _isProcessing = false; // 역할: 촬영/출력 중 중복 클릭 방지
  int? _countdown; // 역할: 3→2→1 카운트다운 숫자 표시

  FortuneResult? _fortuneResult; // [NEW] 이번 세션의 시험운세 결과 (성적+이미지경로)

  // --- [NEW] 출력 속도 최적화를 위한 캐싱 변수 ---
  esc.CapabilityProfile? _cachedProfile; // 역할: 매번 로드하지 않도록 프로필 캐싱
  img.Image? _cachedTopBar;     // 역할: 상단 텍스트/이미지 바 이미지 캐싱
  img.Image? _cachedBottomBar;
  Uint8List? _cachedFortuneBytes; // [속도최적화] 운세 PNG 바이트 캐싱 (이중 로딩 방지)
  final ImageProcessorService _imageProcessor = ImageProcessorService();
  final PrinterService _printerService = PrinterService();
  final MediaStore _mediaStore = MediaStore(); // [ADD] MediaStorePlus 인스턴스

  @override
  void initState() {
    super.initState();

    _loadConfig();
    _initCamera();
    _recoverPrinter();
    _prepareResources();
    FortuneService.init(); // [NEW] 운세 이미지 리스트 빌드 (비동기지만 내부 가드 있음)

    // [ADD] MediaStore 초기화 (0.1.3 버전 필수)
    MediaStore.ensureInitialized();

    // 역할:
    // - 촬영화면 UI용 설정은 여기서 한 번 Future를 만들어 재사용합니다.
    // - 색상 설정 화면 저장 후 CameraScreen을 새로 push 하므로 최신값도 다시 반영됩니다.
    _uiConfigFuture = PrintConfig.loadFromPrefs();
  }

  @override
  void dispose() {
    _cameraController.dispose();
    super.dispose();
  }

  // ===========================================================================
  // [NEW] 출력 속도 최적화: 리소스 사전 로드
  // ===========================================================================

  /// 역할:
  /// - 앱 시작 시 혹은 설정 변경 후 카메라 화면 진입 시 
  ///   프린터 프로필과 상/하단 바 이미지를 메모리에 미리 생성해둡니다.
  /// - 이렇게 하면 실제 촬영 후 인쇄 시 파일 I/O 및 렌더링 시간을 0으로 만듭니다.
  Future<void> _prepareResources() async {
    try {
      final sw = Stopwatch()..start();
      
      // 1) 프린터 프로필 사전 로드 (약 300~500ms 소요 작업)
      _cachedProfile ??= await esc.CapabilityProfile.load();

      // 2) 설정값 로드 대기
      final p = await _uiConfigFuture;

      // 3) 상/하단 인쇄용 바(Bar) 이미지 미리 렌더링
      _cachedTopBar = await _buildPrintBarImage(
        type: p.printTopType,
        align: p.printTopAlign,
        logoSize: p.printTopLogoSize,
        text: p.printTopText,
        imagePath: p.printTopImagePath,
        isTop: true,
      );

      _cachedBottomBar = await _buildPrintBarImage(
        type: p.printBottomType,
        align: p.printBottomAlign,
        logoSize: p.printBottomLogoSize,
        text: p.printBottomText,
        imagePath: p.printBottomImagePath,
        isTop: false,
      );

      sw.stop();
      debugPrint('✅ [Optimize] Resources ready: ${sw.elapsedMilliseconds}ms');
    } catch (e) {
      debugPrint('⚠️ [Optimize] Resource pre-loading failed: $e');
    }
  }

  // ===========================================================================
  // 공통 Dialog: QR 생성/로딩/타이머
  // ===========================================================================

  Future<void> _showQrFlowDialog({
    required ValueNotifier<String?> qrUrlNotifier,
    required ValueNotifier<String?> errorNotifier,
  }) async {
    if (!mounted) return;

    Timer? autoCloseTimer;
    Timer? tickTimer;
    final secondsLeft = ValueNotifier<int>(10);
    bool timerArmed = false;

    void startOrResetTimers(BuildContext ctx) {
      autoCloseTimer?.cancel();
      tickTimer?.cancel();
      secondsLeft.value = 10;

      autoCloseTimer = Timer(const Duration(seconds: 10), () {
        if (Navigator.of(ctx).canPop()) {
          Navigator.of(ctx).pop();
        }
      });

      tickTimer = Timer.periodic(const Duration(seconds: 1), (t) {
        if (secondsLeft.value <= 1) {
          t.cancel();
        } else {
          secondsLeft.value = secondsLeft.value - 1;
        }
      });
    }

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            if (qrUrlNotifier.value != null) {
              startOrResetTimers(ctx);
            }
          },
          child: Dialog(
            backgroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
            ),
            insetPadding: const EdgeInsets.symmetric(
              horizontal: 180,
              vertical: 40,
            ),
            child: Container(
              padding: const EdgeInsets.fromLTRB(24, 18, 24, 24),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(24),
                      boxShadow: const [
                        BoxShadow(
                          blurRadius: 30,
                          color: Colors.white,
                        ),
                      ],
                      border: Border.all(
                        color: Colors.white,
                        width: 10,
                      ),
                    ),
                    child: ValueListenableBuilder<String?>(
                      valueListenable: errorNotifier,
                      builder: (_, err, __) {
                        if (err != null) {
                          return Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.error_outline,
                                size: 96,
                              ),
                              const SizedBox(height: 12),
                              Text(
                                '업로드 실패\n$err',
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: 16),
                              TextButton(
                                onPressed: () => Navigator.pop(ctx),
                                child: const Text('닫기'),
                              ),
                            ],
                          );
                        }

                        return ValueListenableBuilder<String?>(
                          valueListenable: qrUrlNotifier,
                          builder: (_, url, __) {
                            if (url == null) {
                              return Column(
                                mainAxisSize: MainAxisSize.min,
                                children: const [
                                  SizedBox(
                                    width: 220,
                                    height: 220,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 16,
                                    ),
                                  ),
                                  SizedBox(height: 18),
                                  Text(
                                    'QR코드를 생성하는 중이에요!',
                                    style: TextStyle(fontSize: 22),
                                  ),
                                ],
                              );
                            }

                            if (!timerArmed) {
                              timerArmed = true;
                              startOrResetTimers(ctx);
                            }

                            return Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                SizedBox(
                                  width: 300,
                                  height: 300,
                                  child: QrImageView(
                                    data: url,
                                    gapless: false,
                                  ),
                                ),
                                const SizedBox(height: 12),
                                ValueListenableBuilder<int>(
                                  valueListenable: secondsLeft,
                                  builder: (_, sec, __) {
                                    return Text(
                                      '자동으로 닫혀요: $sec초',
                                      style: const TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    );
                                  },
                                ),
                                const SizedBox(height: 8),
                                const Text(
                                  '화면을 터치하면 10초로 초기화됩니다.',
                                  style: TextStyle(
                                    fontSize: 14,
                                    color: Colors.black54,
                                  ),
                                ),
                                const SizedBox(height: 16),
                                ElevatedButton(
                                  onPressed: () => Navigator.pop(ctx),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.black,
                                    foregroundColor: Colors.white,
                                    shape: const StadiumBorder(),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 36,
                                      vertical: 12,
                                    ),
                                  ),
                                  child: const Text(
                                    '확인',
                                    style: TextStyle(fontSize: 20),
                                  ),
                                ),
                              ],
                            );
                          },
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
              ),
            ),
          ),
        );
      },
    );

    autoCloseTimer?.cancel();
    tickTimer?.cancel();
    secondsLeft.dispose();
  }

  // ===========================================================================
  // Upload / QR 헬퍼
  // ===========================================================================

  String _sanitizeId(String v) {
    final String t = v.trim();
    final String noQuotes = t.replaceAll(RegExp("^['\"]+|['\"]+\$"), '');
    return noQuotes.trim();
  }

  String _buildQrUrl({
    required String sid,
    required String did,
    required String pid,
    required String dateToken,
  }) {
    final uri = Uri(
      scheme: 'https',
      host: 'receipt-photo-staging.web.app',
      path: 'photo.html',
      queryParameters: {
        'sid': _sanitizeId(sid),
        'did': _sanitizeId(did),
        'date': _sanitizeId(dateToken),
        'pid': _sanitizeId(pid),
      },
    );
    return uri.toString();
  }



  String _buildStorageDateToken(DateTime now) {
    String two(int x) => x.toString().padLeft(2, '0');
    return '${now.year}${two(now.month)}${two(now.day)}';
  }

  img.ColorRgba8 _imgColorFromArgbInt(int argb) {
    final int a = (argb >> 24) & 0xFF;
    final int r = (argb >> 16) & 0xFF;
    final int g = (argb >> 8) & 0xFF;
    final int b = argb & 0xFF;

    return img.ColorRgba8(r, g, b, a);
  }

  int _alignedContentX({
    required AlignmentOption align,
    required int frameWidth,
    required int contentWidth,
    required int sideMargin,
  }) {
    switch (align) {
      case AlignmentOption.left:
        return sideMargin;
      case AlignmentOption.center:
        return ((frameWidth - contentWidth) / 2).round();
      case AlignmentOption.right:
        return frameWidth - contentWidth - sideMargin;
    }
  }

  Future<img.Image?> _buildPreviewBarRaster({
    required int frameWidth,
    required int barHeight,
    required AttachmentType type,
    required AlignmentOption align,
    required LogoSizeOption size,
    required String? text,
    required String? imagePath,
    required int textColorArgb,
  }) async {
    if (type == AttachmentType.none) {
      return null;
    }

    final int sideMargin = (frameWidth * 0.04).round().clamp(16, 80).toInt();
    final int maxContentWidth = (frameWidth - sideMargin * 2).clamp(1, frameWidth).toInt();
    final int maxContentHeight =
        _maxHeightForPreviewSize(size, frameWidth.toDouble()).round().clamp(1, barHeight).toInt();

    img.Image? contentImage;

    if (type == AttachmentType.text) {
      final String safeText = (text ?? '').trim();
      if (safeText.isEmpty) {
        return null;
      }

      contentImage = await _renderTextAsImage(
        text: safeText,
        align: align,
        maxWidth: maxContentWidth,
        maxLines: 1,
        ellipsis: '…',
        fontSize: _fontSizeForPreviewBar(maxContentHeight.toDouble()),
        fontWeight: FontWeight.w400,
        textColor: Color(textColorArgb),
        transparentBackground: true,
      );
    } else if (type == AttachmentType.image) {
      final String safePath = (imagePath ?? '').trim();
      if (safePath.isEmpty) {
        return null;
      }

      final file = File(safePath);
      if (!file.existsSync()) {
        return null;
      }

      contentImage = img.decodeImage(await file.readAsBytes());
      if (contentImage == null) {
        return null;
      }
    }

    if (contentImage == null) {
      return null;
    }

    if (contentImage.width > maxContentWidth || contentImage.height > maxContentHeight) {
      final double scaleX = maxContentWidth / contentImage.width;
      final double scaleY = maxContentHeight / contentImage.height;
      final double scale = math.min(scaleX, scaleY);

      contentImage = img.copyResize(
        contentImage,
        width: math.max(1, (contentImage.width * scale).round()).toInt(),
        height: math.max(1, (contentImage.height * scale).round()).toInt(),
      );
    }

    final bar = img.Image(
      width: frameWidth,
      height: barHeight,
      numChannels: 4,
    );
    img.fill(bar, color: img.ColorRgba8(0, 0, 0, 0));

    final int maxDstX = math.max(0, frameWidth - contentImage.width).toInt();
    final int maxDstY = math.max(0, barHeight - contentImage.height).toInt();

    final int dstX = _alignedContentX(
      align: align,
      frameWidth: frameWidth,
      contentWidth: contentImage.width,
      sideMargin: sideMargin,
    ).clamp(0, maxDstX).toInt();
    final int dstY = ((barHeight - contentImage.height) / 2)
        .round()
        .clamp(0, maxDstY)
        .toInt();

    img.compositeImage(
      bar,
      contentImage,
      dstX: dstX,
      dstY: dstY,
    );

    return bar;
  }

  Future<Uint8List> _buildPreviewCompositeJpeg({
    required img.Image squareImage,
    required PrintConfig uiConfig,
    int outputSquareSize = 1080,
    int quality = 90,
  }) async {
    // 역할:
    // - 웹 다운로드용 preview.jpg 사이즈를 결정합니다.
    // - 축제/신규 태블릿 해상도 품질을 위해 하한선을 1080으로 상향 조정합니다.
    final int safeSquareSize = outputSquareSize.clamp(1080, 2160).toInt();
    final int sidePadding = (safeSquareSize * 0.035).round().clamp(24, 72).toInt();
    final int gap = (safeSquareSize * 0.046).round().clamp(16, 60).toInt();
    final int topBarHeight = (safeSquareSize * 0.16).round().clamp(110, 230).toInt();
    final int bottomBarHeight = (safeSquareSize * 0.18).round().clamp(120, 260).toInt();

    final img.Image resizedSquare = img.copyResize(
      squareImage,
      width: safeSquareSize,
      height: safeSquareSize,
      interpolation: img.Interpolation.average,
    );

    final img.Image? topBar = await _buildPreviewBarRaster(
      frameWidth: safeSquareSize,
      barHeight: topBarHeight,
      type: uiConfig.previewTopType,
      align: uiConfig.previewTopAlign,
      size: uiConfig.previewTopLogoSize,
      text: uiConfig.previewTopText,
      imagePath: uiConfig.previewTopImagePath,
      textColorArgb: uiConfig.frameTextColor,
    );

    final img.Image? bottomBar = await _buildPreviewBarRaster(
      frameWidth: safeSquareSize,
      barHeight: bottomBarHeight,
      type: uiConfig.previewBottomType,
      align: uiConfig.previewBottomAlign,
      size: uiConfig.previewBottomLogoSize,
      text: uiConfig.previewBottomText,
      imagePath: uiConfig.previewBottomImagePath,
      textColorArgb: uiConfig.frameTextColor,
    );

    img.Image? processedFortune;
    if (uiConfig.useFortuneMode && _fortuneResult != null) {
      try {
        final ByteData data = await rootBundle.load(_fortuneResult!.imagePath);
        final Uint8List bytes = data.buffer.asUint8List();
        img.Image? fortuneImg = img.decodeImage(bytes);

        if (fortuneImg != null) {
          img.Image resizedFortune = img.copyResize(
            fortuneImg,
            width: safeSquareSize,
            interpolation: img.Interpolation.average,
          );
          
          processedFortune = img.Image(width: safeSquareSize, height: resizedFortune.height, numChannels: 4);
          img.fill(processedFortune, color: img.ColorRgba8(255, 255, 255, 255));
          img.compositeImage(processedFortune, resizedFortune);
        }
      } catch (e) {
        debugPrint('⚠️ 시험운세 이미지 로드 실패(Preview): $e');
      }
    }

    final int bottomSectionHeight = processedFortune != null ? processedFortune.height : (bottomBar?.height ?? 0);
    final int canvasWidth = safeSquareSize + sidePadding * 2;
    // 여백 수정: topBar와 사진 사이에 +3px (원래 쓰던 gap 유지하되 요청된 3px도 더함)
    final int topGap = gap + 3;
    final int canvasHeight = topBarHeight + topGap + safeSquareSize + gap + bottomSectionHeight;

    final img.Image canvas = img.Image(
      width: canvasWidth,
      height: canvasHeight,
      numChannels: 4,
    );
    img.fill(canvas, color: _imgColorFromArgbInt(uiConfig.cameraBackgroundColor));

    if (topBar != null) {
      img.compositeImage(
        canvas,
        topBar,
        dstX: sidePadding,
        dstY: 0,
      );
    }

    // 메인 사진 합성
    img.compositeImage(
      canvas,
      resizedSquare,
      dstX: sidePadding,
      dstY: topBarHeight + topGap,
    );

    if (processedFortune != null) {
      img.compositeImage(
        canvas,
        processedFortune,
        dstX: sidePadding,
        dstY: topBarHeight + topGap + safeSquareSize + gap,
      );
    } else if (bottomBar != null) {
      img.compositeImage(
        canvas,
        bottomBar,
        dstX: sidePadding,
        dstY: topBarHeight + topGap + safeSquareSize + gap,
      );
    }

    return _encodeJpeg(canvas, quality: quality);
  }

  Future<UploadResult?> _uploadPhotoBundle({
    required Uint8List rawJpegBytes,
    required Uint8List previewJpegBytes,
    required String sid,
    required String did,
    String? fixedPid,
  }) async {
    final sw = Stopwatch()..start();

    try {
      final String pid =
          fixedPid ?? DateTime.now().millisecondsSinceEpoch.toString();

      final now = DateTime.now();
      final String yyyymmdd = _buildStorageDateToken(now);

      final String safeSid = _sanitizeId(sid);
      final String safeDid = _sanitizeId(did);
      final String safePid = _sanitizeId(pid);

      // 역할:
      // - 서버 저장 구조를 "사진 1건(pid) 묶음" 방식으로 바꿉니다.
      // - 같은 사진의 원본과 프레임 합체본을 같은 폴더에 넣어두면
      //   웹/백오피스/삭제/복구 처리 시 훨씬 다루기 쉽습니다.
      final String baseDir = 'photos/$safeSid/$safeDid/$yyyymmdd/$safePid';
      final String rawPath = '$baseDir/raw.jpg';
      final String previewPath = '$baseDir/preview.jpg';

      final storage = FirebaseStorage.instance;
      storage.setMaxUploadRetryTime(const Duration(seconds: 20));
      storage.setMaxOperationRetryTime(const Duration(seconds: 25));

      debugPrint('🪣 bucket = ${storage.bucket}');
      debugPrint('📁 rawPath     = $rawPath');
      debugPrint('📁 previewPath = $previewPath');
      debugPrint('📦 raw size    = ${rawJpegBytes.length} bytes');
      debugPrint('📦 preview size= ${previewJpegBytes.length} bytes');

      final rawRef = storage.ref(rawPath);
      final previewRef = storage.ref(previewPath);

      SettableMetadata makeMeta(String variant) {
        return SettableMetadata(
          contentType: 'image/jpeg',
          customMetadata: {
            'sid': safeSid,
            'did': safeDid,
            'pid': safePid,
            'variant': variant,
          },
          cacheControl: 'public,max-age=31536000',
        );
      }

      final List<TaskSnapshot> snapshots = await Future.wait([
        rawRef
            .putData(rawJpegBytes, makeMeta('raw'))
            .timeout(const Duration(seconds: 30)),
        previewRef
            .putData(previewJpegBytes, makeMeta('preview'))
            .timeout(const Duration(seconds: 30)),
      ]);

      for (final snapshot in snapshots) {
        if (snapshot.state != TaskState.success) {
          throw FirebaseException(
            plugin: 'firebase_storage',
            code: 'upload-failed',
            message: 'TaskState=${snapshot.state}',
          );
        }
      }

      final List<String> downloadUrls = await Future.wait([
        rawRef.getDownloadURL().timeout(const Duration(seconds: 10)),
        previewRef.getDownloadURL().timeout(const Duration(seconds: 10)),
      ]);

      final qrUrl = _buildQrUrl(
        sid: safeSid,
        did: safeDid,
        pid: safePid,
        dateToken: yyyymmdd,
      );

      sw.stop();
      debugPrint('✅ [UPLOAD BUNDLE OK] ${sw.elapsedMilliseconds}ms');

      return UploadResult(
        pid: safePid,
        rawPath: rawPath,
        previewPath: previewPath,
        rawDownloadUrl: downloadUrls[0],
        previewDownloadUrl: downloadUrls[1],
        qrUrl: qrUrl,
      );
    } catch (e) {
      sw.stop();
      debugPrint('🔥 [UPLOAD BUNDLE FAIL] after ${sw.elapsedMilliseconds}ms: $e');

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('업로드 실패: $e')),
        );
      }

      return null;
    }
  }

  // ===========================================================================
  // 설정/카메라/프린터 초기화
  // ===========================================================================

  void _loadConfig() async {
    final loaded = await PrintConfig.loadFromPrefs();

    if (!mounted) return;

    setState(() {
      config = loaded;
      _configReady = true;
    });
  }

  void _initCamera() {
    final frontCamera = widget.cameras.firstWhere(
      (c) => c.lensDirection == CameraLensDirection.front,
      orElse: () => widget.cameras.first,
    );

    _cameraController = CameraController(
      frontCamera,
      ResolutionPreset.veryHigh, // [원복] USB 오작동 방지를 위해 기존의 안정적인 화질 유지
      enableAudio: false,
    );

    _cameraInitFuture = _cameraController.initialize();
  }

  void _recoverPrinter() async {
    // ✅ 개선: 스트림을 먼저 리스닝한 후 스캔을 시작해야 초기 기기가 누락되지 않음
    _printerPlugin.devicesStream.listen((List<Printer> devices) {
      if (devices.isEmpty) return;

      if (!mounted) return;
      setState(() {
        // [수정] 이미 연결된 프린터가 있다면, 목록에 그 프린터가 있는 한 함부로 바꾸지 않습니다.
        if (_printer != null && _printer!.isConnected == true) {
          final exists = devices.any((p) => p.name == _printer!.name);
          if (exists) {
            debugPrint('✅ [Printer] Keep current connected printer: ${_printer?.name}');
            return;
          }
        }

        // 연결된 기기를 우선 찾고, 없으면 첫 번째 기기를 fallback으로 둡니다.
        final Printer? connectedOne = devices.cast<Printer?>().firstWhere(
          (p) => p?.isConnected == true,
          orElse: () => null,
        );

        if (connectedOne != null) {
          _printer = connectedOne;
          debugPrint('✅ [Printer] Stream updated (Connected): ${_printer?.name}');
        } else {
          _printer = devices.first;
          debugPrint('⚠️ [Printer] Stream updated (Fallback to first): ${_printer?.name}');
        }
      });
    });

    await _printerPlugin.getPrinters(
      connectionTypes: [ConnectionType.USB],
    );
  }
    // ===========================================================================
  // 이미지 회전/저장/디더링 + 프리뷰/출력 동일 크롭
  // ===========================================================================

  img.Image _applyPreviewRotation(
    img.Image baked, {
    required bool isFront,
  }) {
    // 역할:
    // - 카메라 기기별 방향 이슈가 생기면 여기에서 회전/좌우반전 정책을 조정할 수 있습니다.
    // - 현재는 0도 유지 + 전면 미러링 없음으로 두었습니다.
    const int kRotateAngle = 0;
    const bool kMirrorFront = false;

    img.Image rotated = baked;

    if (kRotateAngle != 0) {
      rotated = img.copyRotate(
        baked,
        angle: kRotateAngle,
      );
    }

    if (isFront && kMirrorFront) {
      rotated = img.flipHorizontal(rotated);
    }

    return rotated;
  }

  /// 역할:
  /// - 원본 이미지에서 중앙 정사각 영역만 잘라냅니다.
  /// - 예: 1200x1600 이면 가운데 1200x1200만 남깁니다.
  img.Image _cropCenterSquare(img.Image src) {
    final int side = min(src.width, src.height);
    final int x = ((src.width - side) / 2).round();
    final int y = ((src.height - side) / 2).round();

    return img.copyCrop(
      src,
      x: x,
      y: y,
      width: side,
      height: side,
    );
  }

  /// [NEW] 사진첩(갤러리)에 고해상도 이미지를 저장합니다.
  /// Pictures/ExamFortune 폴더에 저장되어 유저가 나중에 확인할 수 있게 합니다.
  Future<void> _saveLocally({
    required Uint8List jpegBytes,
    required String prefix,
    required String photoId,
  }) async {
    try {
      // 1. 임시 파일 생성
      final tempDir = await getTemporaryDirectory();
      final tempFile = File('${tempDir.path}/${prefix}_$photoId.jpg');
      await tempFile.writeAsBytes(jpegBytes);

      // 2. MediaStore를 사용하여 공용 스토리지(Pictures/ExamFortune)에 저장
      // Android 10 이상에서도 권한 문제 없이 갤러리에 즉시 반영됩니다.
      await _mediaStore.saveFile(
        tempFilePath: tempFile.path,
        dirType: DirType.photo,
        dirName: DirName.pictures,
        relativePath: "ExamFortune",
      );

      debugPrint('✅ 로컬 갤러리 저장 완료: ${prefix}_$photoId.jpg');
    } catch (e) {
      debugPrint('⚠️ 로컬 갤러리 저장 실패: $e');
    }
  }

  /// [NEW] 갤러리 보관용 고화질 합성 이미지(Strip)를 생성합니다.
  /// 프린터용(디더링)이 아닌, 컬러/그레이스케일 원본을 사용하여 '시험운세' 타이틀을 입힙니다.
  Future<img.Image> _buildHighQualityComposite({
    required img.Image photo,
    required PrintConfig config,
  }) async {
    const int frameWidth = 576; // 출력용 동일 너비 (속도 최적화: 1200→576 축소)
    
    // 1. 상단 로고/텍스트 렌더링
    final img.Image topBar = await _renderTextAsImage(
      text: "Exam Fortune", // 전통 로고 대신 영문 타이틀
      align: AlignmentOption.center,
      maxWidth: frameWidth,
      fontSize: 100,
      fontWeight: FontWeight.w700,
      textColor: const Color(0xFF000000),
      transparentBackground: false,
    );

    // 2. 하단 '시험운세' 텍스트 렌더링
    final img.Image bottomBar = await _renderTextAsImage(
      text: "試 驗 運 勢 (시험운세)",
      align: AlignmentOption.center,
      maxWidth: frameWidth,
      fontSize: 80,
      fontWeight: FontWeight.w600,
      textColor: const Color(0xFF000000),
      transparentBackground: false,
    );

    // 3. 사진 리사이즈
    final img.Image resizedPhoto = img.copyResize(photo, width: frameWidth);

    img.Image? processedFortune;
    if (config.useFortuneMode && _fortuneResult != null) {
      try {
        final ByteData data = await rootBundle.load(_fortuneResult!.imagePath);
        final Uint8List bytes = data.buffer.asUint8List();
        _cachedFortuneBytes = bytes; // [속도최적화] 프린트용으로 캐싱
        img.Image? fortuneImg = img.decodeImage(bytes);

        if (fortuneImg != null) {
          img.Image resizedFortune = img.copyResize(
            fortuneImg,
            width: frameWidth,
            interpolation: img.Interpolation.average,
          );
          
          processedFortune = img.Image(width: frameWidth, height: resizedFortune.height, numChannels: 3);
          img.fill(processedFortune, color: img.ColorRgba8(255, 255, 255, 255));
          img.compositeImage(processedFortune, resizedFortune);
        }
      } catch (e) {
        debugPrint('⚠️ 시험운세 이미지 로드 실패(HQ): $e');
      }
    }

    final int bottomH = (processedFortune != null) ? processedFortune.height : bottomBar.height;

    // 4. 합치기
    final int topMargin = 3; // 사용자 요청 3픽셀
    final int totalHeight = topBar.height + topMargin + resizedPhoto.height + bottomH + 100; // 여백 추가
    final img.Image composite = img.Image(width: frameWidth, height: totalHeight, numChannels: 3);
    
    // 확실하게 흰색 배경으로 채우기
    for (final p in composite) {
      p.r = 255;
      p.g = 255;
      p.b = 255;
    }

    int currentY = 50;
    img.compositeImage(composite, topBar, dstY: currentY);
    currentY += topBar.height;
    currentY += topMargin;
    
    img.compositeImage(composite, resizedPhoto, dstY: currentY);
    const int bottomMargin = 50;
    currentY += bottomMargin;

    if (processedFortune != null) {
      img.compositeImage(composite, processedFortune, dstY: currentY);
    } else {
      img.compositeImage(composite, bottomBar, dstY: currentY);
    }

    return composite;
  }

  img.Image _decodeUpright(Uint8List jpegBytes) {
    final im = img.decodeImage(jpegBytes);
    if (im == null) {
      throw Exception('이미지 디코딩 실패');
    }

    return img.bakeOrientation(im);
  }

  Uint8List _encodeJpeg(img.Image im, {int quality = 95}) {
    return Uint8List.fromList(
      img.encodeJpg(im, quality: quality),
    );
  }

  // ===========================================================================
  // 디더링 알고리즘: Atkinson vs Floyd-Steinberg
  // ===========================================================================

  /// 역할: 이미지 데이터에 디더링을 적용합니다. (이중 디코딩 제거됨)
    // 역할: 이미지 데이터에 디더링을 적용합니다. 
    // ImageProcessorService로 로직을 이관했습니다. 
  /// 역할: 선택된 레시피와 디더링 타입을 조합하여 최종 이미지 처리를 수행합니다.
  Future<ProcessedResult> _applyDitheringWithRecipe(img.Image square) async {
    // 최종 확정된 JJN 표준 레시피를 사용합니다.
    final PrintRecipe recipe = PrintRecipe.standard();
    return _imageProcessor.process(square, recipe);
  }





  // ===========================================================================
  // 카메라 프리뷰를 "정사각"으로 보여주되 찌그러지지 않게 처리
  // ===========================================================================

  Widget _buildSquareCameraPreview(
    double frameSize, {
    required bool isPortraitLayout,
  }) {
    final double rawAspect = _cameraController.value.aspectRatio;

    if (rawAspect <= 0) {
      return SizedBox(
        width: frameSize,
        height: frameSize,
        child: CameraPreview(_cameraController),
      );
    }

    // 역할:
    // - 카메라 aspectRatio는 가로 기준인 경우가 많기 때문에,
    //   세로 레이아웃에서는 1/aspect로 뒤집어서 사용해야 실제 화면과 맞습니다.
    final double effectiveAspect =
        isPortraitLayout ? (1 / rawAspect) : rawAspect;

    return SizedBox(
      width: frameSize,
      height: frameSize,
      child: ClipRect(
        child: FittedBox(
          fit: BoxFit.cover,
          alignment: Alignment.center,
          child: SizedBox(
            width: frameSize,
            height: frameSize / effectiveAspect,
            child: CameraPreview(_cameraController),
          ),
        ),
      ),
    );
  }



  // ===========================================================================
  // 텍스트 → 이미지 렌더링 유틸
  // ===========================================================================

  Future<img.Image> _renderTextAsImage({
    required String text,
    required AlignmentOption align,
    int maxWidth = 546,
    double fontSize = 24.0,
    FontWeight fontWeight = FontWeight.w600,
    Color textColor = const Color(0xFF000000),
    bool transparentBackground = false,
    int? maxLines,
    String? ellipsis,
  }) async {
    final ui.ParagraphStyle pStyle = ui.ParagraphStyle(
      textAlign: () {
        switch (align) {
          case AlignmentOption.left:
            return ui.TextAlign.left;
          case AlignmentOption.center:
            return ui.TextAlign.center;
          case AlignmentOption.right:
            return ui.TextAlign.right;
        }
      }(),
      maxLines: maxLines,
      ellipsis: ellipsis,
      textDirection: ui.TextDirection.ltr,
    );

    final ui.TextStyle tStyle = ui.TextStyle(
      color: ui.Color(textColor.value),
      fontSize: fontSize,
      fontWeight: fontWeight,
    );

    final ui.ParagraphBuilder builder = ui.ParagraphBuilder(pStyle)
      ..pushStyle(tStyle)
      ..addText(text);

    final ui.Paragraph paragraph = builder.build();
    paragraph.layout(
      ui.ParagraphConstraints(width: maxWidth.toDouble()),
    );

    final int imgW = maxWidth;
    final int imgH = paragraph.height.ceil().clamp(1, 20000);

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);

    final bgPaint = Paint()
      ..color =
          transparentBackground
              ? const Color(0x00000000)
              : const Color(0xFFFFFFFF);

    canvas.drawRect(
      Rect.fromLTWH(0, 0, imgW.toDouble(), imgH.toDouble()),
      bgPaint,
    );
    canvas.drawParagraph(paragraph, const Offset(0, 0));

    final picture = recorder.endRecording();
    final uiImage = await picture.toImage(imgW, imgH);
    final byteData = await uiImage.toByteData(
      format: ui.ImageByteFormat.png,
    );

    final pngBytes = byteData!.buffer.asUint8List();
    final decoded = img.decodePng(pngBytes);

    if (decoded == null) {
      throw Exception('텍스트 이미지 디코딩 실패');
    }

    return decoded;
  }





  int _maxLogoHeightForSize(LogoSizeOption size) {
    switch (size) {
      case LogoSizeOption.small:
        return 40;
      case LogoSizeOption.medium:
        return 80;
      case LogoSizeOption.large:
        return 120;
    }
  }

  // ===========================================================================
  // 전체 이미지 통합 및 회전(하단로고 + 사진 + 상단로고)을 위한 이미지 생성
  // ===========================================================================


  Future<({img.Image main, img.Image? fortune})> _buildSplitPrintImages({
    required ProcessedResult ditheredResult,
  }) async {
    final img.Image ditheredPhoto = ditheredResult.image;
    final int frameWidth = 576;
    
    // 1. [Optimize] 미리 캐싱된 상/하단 바 이미지를 사용합니다.
    img.Image? topBar = _cachedTopBar;
    img.Image? bottomBar = _cachedBottomBar;
    img.Image? fortuneBar;
    
    if (config.useFortuneMode && _fortuneResult != null) {
      try {
        Uint8List bytes;
        if (_cachedFortuneBytes != null) {
          bytes = _cachedFortuneBytes!;
        } else {
          final ByteData data = await rootBundle.load(_fortuneResult!.imagePath);
          bytes = data.buffer.asUint8List();
        }
        final payload = _fortuneProcessorPayload(bytes, frameWidth, 200);
        fortuneBar = await compute(_processFortuneInIsolate, payload);
      } catch (e) {
        debugPrint('⚠️ [Fortune] 분리 생성 실패: $e');
      }
    }

    // --- 파트 1: 상단 로고 + 사진 ---
    final int topHeight = topBar?.height ?? 0;
    final int topMargin = topBar != null ? 16 : 0;
    final int mainTotalHeight = topHeight + topMargin + ditheredPhoto.height + 20; // 컷팅 전 약간의 여유

    final img.Image mainPart = img.Image(width: frameWidth, height: mainTotalHeight, numChannels: 3);
    for (final p in mainPart) { p.r = 255; p.g = 255; p.b = 255; }

    const int manualShiftX = 25;
    int currentY = 0;

    if (topBar != null) {
      final int topBarX = (((frameWidth - topBar.width) / 2) + manualShiftX).round();
      img.compositeImage(mainPart, topBar, dstX: topBarX, dstY: currentY);
      currentY += topHeight;
      currentY += topMargin;
    }

    final int photoX = ((frameWidth - ditheredPhoto.width) / 2).round().clamp(0, frameWidth);
    img.compositeImage(mainPart, ditheredPhoto, dstX: photoX, dstY: currentY);

    // --- 파트 2: 운세 또는 하단 바 ---
    img.Image? fortunePart;
    final img.Image? targetBottom = (fortuneBar != null) ? fortuneBar : bottomBar;

    if (targetBottom != null) {
      final int bottomTotalHeight = targetBottom.height + 40; // 컷팅 전후 여백
      fortunePart = img.Image(width: frameWidth, height: bottomTotalHeight, numChannels: 3);
      for (final p in fortunePart) { p.r = 255; p.g = 255; p.b = 255; }

      final int fbX = (((frameWidth - targetBottom.width) / 2) + manualShiftX).round();
      img.compositeImage(fortunePart, targetBottom, dstX: fbX, dstY: 20); // 중앙 배치 느낌
    }

    return (
      main: img.copyRotate(mainPart, angle: 180),
      fortune: fortunePart != null ? img.copyRotate(fortunePart, angle: 180) : null,
    );
  }

  Future<img.Image?> _buildPrintBarImage({
    required AttachmentType type,
    required AlignmentOption align,
    required LogoSizeOption logoSize,
    required String? text,
    required String? imagePath,
    required bool isTop,
  }) async {
    if (type == AttachmentType.none) {
      return null;
    }

    final int frameWidth = 576; // 도화지 너비는 유지
    img.Image? contentImage;

    if (type == AttachmentType.text) {
      final String t = (text ?? '').trim();
      if (t.isEmpty) return null;

      contentImage = await _renderTextAsImage(
        text: t,
        align: align,
        maxWidth: frameWidth,
        fontSize: 48,
        fontWeight: FontWeight.w700,
        textColor: const Color(0xFF000000), // 검정 글씨
        transparentBackground: true,
      );
    } else if (type == AttachmentType.image) {
      String? path = imagePath?.trim();
      if (path == null || path.isEmpty) {
        try {
          final p = await SharedPreferences.getInstance();
          path = isTop
              ? (p.getString('printTopImagePath') ?? p.getString('print_top_image_path') ?? '')
              : (p.getString('printBottomImagePath') ?? p.getString('print_bottom_image_path') ?? '');
          path = path.trim();
        } catch (_) {}
      }
      if (path != null && path.isNotEmpty) {
        final file = File(path);
        if (file.existsSync()) {
          final decoded = img.decodeImage(await file.readAsBytes());
          if (decoded != null) {
            final int maxLogoHeight = _maxLogoHeightForSize(logoSize);
            final double sx = decoded.width > frameWidth ? frameWidth / decoded.width : 1.0;
            final double sy = decoded.height > maxLogoHeight ? maxLogoHeight / decoded.height : 1.0;
            final double scale = math.min(1.0, math.min(sx, sy));

            if (scale < 1.0) {
              final int w = (decoded.width * scale).round().clamp(1, frameWidth);
              final int h = (decoded.height * scale).round().clamp(1, maxLogoHeight);
              contentImage = img.copyResize(decoded, width: w, height: h);
            } else {
              contentImage = decoded;
            }
          }
        }
      }
    }

    if (contentImage == null) return null;

    // 여백(공백) 제거
    final int topPadding = 0;
    final int bottomPadding = 0;

    final bar = img.Image(
      width: frameWidth, // 다시 576px 전체 너비 사용
      height: contentImage.height + topPadding + bottomPadding,
      numChannels: 4,
    );
    img.fill(bar, color: img.ColorRgba8(255, 255, 255, 255)); // 흰 배경

    final int maxDstX = math.max(0, frameWidth - contentImage.width).toInt();
    final int dstX = _alignedContentX(
      align: align,
      frameWidth: frameWidth,
      contentWidth: contentImage.width,
      sideMargin: 0,
    ).clamp(0, maxDstX).toInt();

    final int dstY = topPadding;

    img.compositeImage(
      bar,
      contentImage,
      dstX: dstX,
      dstY: dstY,
    );
    
    return bar;
  }
    // ===========================================================================
  // 촬영 → (옵션) 업로드 → 디더링 → (가능하면) 프린트
  // ===========================================================================

  Future<void> _captureAndPrint() async {
    final sw = Stopwatch()..start();
    if (!_configReady) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('설정 로딩 중입니다. 잠시만 기다려주세요.'),
        ),
      );
      return;
    }

    //   방금 저장된 QR 여부나 출력물 설정이 반영된 상태로 동작할 수 있습니다.
    config = await PrintConfig.loadFromPrefs();

    // [NEW] 시험운세 모드인 경우 1회 추첨 결과를 세션용으로 고정
    if (config.useFortuneMode) {
      _fortuneResult = FortuneService.draw();
      debugPrint('🎲 [Fortune] Grade: ${_fortuneResult!.grade}, Path: ${_fortuneResult!.imagePath}');
    } else {
      _fortuneResult = null;
    }

    try {
      await _cameraInitFuture;

      // 1) 촬영
      final picture = await _cameraController.takePicture();
      final Uint8List jpeg = await File(picture.path).readAsBytes();
      sw.stop();
      debugPrint('⏱️ [Step 1] Camera TakePicture: ${sw.elapsedMilliseconds}ms');
      sw.reset();
      sw.start();

      // 2) EXIF 정리 + 회전 보정
      final baked = _decodeUpright(jpeg);
      final bool isFront =
          _cameraController.description.lensDirection ==
          CameraLensDirection.front;
      final img.Image rotatedIm = _applyPreviewRotation(
        baked,
        isFront: isFront,
      );

      // 3) 중앙 정사각 크롭
      final img.Image squareIm = _cropCenterSquare(rotatedIm);
      final Uint8List squareJpeg = _encodeJpeg(squareIm);

      debugPrint(
        '📐 CAPTURE raw=${rotatedIm.width}x${rotatedIm.height}  square=${squareIm.width}x${squareIm.height}',
      );

      // 4) 로컬 저장(Raw 및 고화질 합성본)
      final String pid = DateTime.now().millisecondsSinceEpoch.toString();
      
      // 4-1. 원본 저장 (RAW)
      await _saveLocally(
        jpegBytes: squareJpeg,
        prefix: "EF_RAW",
        photoId: pid,
      );

      // 4-2. 고화질 합성 스트립 생성 및 저장 (STRIP)
      final hqComposite = await _buildHighQualityComposite(
        photo: squareIm,
        config: config,
      );
      final Uint8List hqJpeg = Uint8List.fromList(img.encodeJpg(hqComposite, quality: 80));
      await _saveLocally(
        jpegBytes: hqJpeg,
        prefix: "EF_STRIP",
        photoId: pid,
      );

      // 역할:
      // - 이제 업로드는 raw.jpg + preview.jpg 2개를 같이 저장합니다.
      // - 단, 속도 저하를 줄이기 위해 preview 합성과 업로드를 먼저 시작만 해두고,
      //   그 사이에 디더링/프린트 작업을 겹쳐서 진행합니다.
      // - QR 기능이 꺼진 축제 버전에서는 이 모든 과정을 아예 건너뛰어 속도를 극대화합니다.
      UploadResult? result;
      Future<UploadResult?>? uploadFuture;
      String? qrUrlForPrint;

      if (config.showQr) {
        final dev = await DeviceConfig.load();
        final String sid = dev.sid.isEmpty ? 'unknown' : dev.sid;
        final String did = dev.did.isEmpty ? 'unknown' : dev.did;
        final String dateToken = _buildStorageDateToken(DateTime.now());
        
        if (sid == 'unknown' || did == 'unknown') {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                '매장/기기 정보가 없어 QR 업로드를 진행할 수 없습니다.\n설정 화면에서 storeId/deviceId를 저장 후 다시 시도하세요.',
              ),
            ),
          );
          return;
        }

        qrUrlForPrint = _buildQrUrl(
          sid: sid,
          did: did,
          pid: pid,
          dateToken: dateToken,
        );

        final Future<Uint8List> previewJpegFuture = _buildPreviewCompositeJpeg(
          squareImage: squareIm,
          uiConfig: config,
        );

        uploadFuture = () async {
          final Uint8List previewJpeg = await previewJpegFuture;
          return _uploadPhotoBundle(
            rawJpegBytes: squareJpeg,
            previewJpegBytes: previewJpeg,
            sid: sid,
            did: did,
            fixedPid: pid,
          );
        }();
      }
      sw.stop();
      debugPrint('⏱️ [Step 2] Processing/Initial Save: ${sw.elapsedMilliseconds}ms');

      // 5) 프린터 인쇄 (안정적인 기존 방식 + 캐싱된 이미지 사용)
      final swDither = Stopwatch()..start();
      final ditheredResult = await _applyDitheringWithRecipe(squareIm);
      debugPrint('⏱️ [Step 3] Dithering (Final Production): ${swDither.elapsedMilliseconds}ms');

      final swPrint = Stopwatch()..start();
      final splitImages = await _buildSplitPrintImages(
        ditheredResult: ditheredResult,
      );

      bool printSuccess = false;
      if (_printer != null) {
        try {
          // [추가] 인쇄 직전 연결 상태 마지막 확인 및 필요시 짧은 대기
          if (_printer!.isConnected != true) {
            debugPrint('⚠️ [Printer] Not connected, attempting quick scan...');
            await _printerPlugin.getPrinters(connectionTypes: [ConnectionType.USB]);
            await Future.delayed(const Duration(milliseconds: 500));
          }

          debugPrint('🖨️ [Printer] 데이터 전송 중... (Target: ${_printer?.name})');
          await _printerService.printUnifiedImage(
            printer: _printer!,
            image: splitImages.main,
            fortuneImage: splitImages.fortune,
            showQr: config.showQr,
            qrUrl: qrUrlForPrint,
          );
          printSuccess = true;
          debugPrint('✅ [Printer] 전송 완료');
        } catch (e) {
          debugPrint('⚠️ [Printer] 출력 에러: $e');
        }
      } else {
        debugPrint('⚠️ [Printer] 연결된 프린터 객체가 없습니다.');
      }

      // 로그 기록
      try {
        final dev = await DeviceConfig.load();
        final log = PrintLog(
          photoId: pid,
          storeId: dev.sid,
          deviceId: dev.did,
          timestamp: DateTime.now(),
          recipe: (await _uiConfigFuture).showQr ? PrintRecipe.pro(ditheredResult.avgLum) : PrintRecipe.legacy(ditheredResult.avgLum),
          avgLum: ditheredResult.avgLum,
          calculatedThreshold: ditheredResult.threshold,
          zone: ditheredResult.zone,
          globalMean: ditheredResult.globalMean,
          backgroundMean: ditheredResult.backgroundMean,
          stdDev: ditheredResult.stdDev,
          highlightRatio: ditheredResult.highlightRatio,
          isBackgroundCorrectionApplied: ditheredResult.isBackgroundCorrectionApplied,
          isHighlightSuppressionApplied: ditheredResult.isHighlightSuppressionApplied,
          isLocalContrastBoostApplied: ditheredResult.isLocalContrastBoostApplied,
        );
        await FirebaseFirestore.instance.collection('print_logs').add(log.toMap());
      } catch (_) {}

      swPrint.stop();
      debugPrint('⏱️ [Step 4] Build & Send PrintData: ${swPrint.elapsedMilliseconds}ms');

      if (printSuccess) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('인쇄 완료')),
        );
      }

      // (수정) 여기서 바로 랜딩으로 넘어가지 않고, QR팝업이나 업로드가 모두 끝난 '가장 마지막'으로 이동했습니다.

      // 6) 업로드 완료 대기(프린트와 병렬로 겹쳐서 체감 시간을 줄임)
      if (uploadFuture != null) {
        final swUpload = Stopwatch()..start();
        result = await uploadFuture;
        swUpload.stop();
        debugPrint('⏱️ [Step 5] Background Upload Wait: ${swUpload.elapsedMilliseconds}ms');
        if (result == null) {
          return;
        }
      }

      // 7) QR 팝업(옵션)
      if (config.showQr && result != null) {
        final qrUrlNotifier = ValueNotifier<String?>(result.qrUrl);
        final errorNotifier = ValueNotifier<String?>(null);

        await _showQrFlowDialog(
          qrUrlNotifier: qrUrlNotifier,
          errorNotifier: errorNotifier,
        );

        qrUrlNotifier.dispose();
        errorNotifier.dispose();
      }

      // [핵심 해결] 프리뷰/QR/업로드가 모두 끝났거나, QR모드가 아니라서 생략된 경우
      // 마지막에 여유를 두고 랜딩 화면으로 복귀합니다. (프린터 전송 지연 방지)
      await Future.delayed(const Duration(milliseconds: 2500));
      if (mounted) {
        Navigator.of(context).pushNamedAndRemoveUntil(
          '/kiosk_landing',
          (route) => false,
        );
      }

    } catch (e) {
      debugPrint('촬영/처리 실패: $e');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('촬영/처리 실패: $e')),
      );

      await Future.delayed(const Duration(milliseconds: 1500));
      if (mounted) {
        Navigator.of(context).pushNamedAndRemoveUntil(
          '/kiosk_landing',
          (route) => false,
        );
      }
    }
  }

  // ===========================================================================
  // 카운트다운 후 촬영 시작
  // ===========================================================================

  Future<void> _startCountdownAndCapture() async {
    if (_isProcessing) return;

    setState(() {
      _isProcessing = true;
    });

    try {
      for (int i = 3; i >= 1; i--) {
        if (!mounted) return;

        setState(() {
          _countdown = i;
        });

        await Future.delayed(const Duration(seconds: 1));
      }

      if (!mounted) return;

      setState(() {
        _countdown = null;
      });

      await _captureAndPrint();
    } finally {
      if (!mounted) return;

      setState(() {
        _isProcessing = false;
      });
    }
  }

  // ===========================================================================
  // 촬영화면(프리뷰) 커스터마이징: 크기(S/M/L) → 실제 높이(px) 계산
  // ===========================================================================

  double _maxHeightForPreviewSize(
    LogoSizeOption size,
    double frameWidth,
  ) {
    switch (size) {
      case LogoSizeOption.small:
        return frameWidth * 0.10;
      case LogoSizeOption.medium:
        return frameWidth * 0.16;
      case LogoSizeOption.large:
        return frameWidth * 0.22;
    }
  }

  double _fontSizeForPreviewBar(double maxHeight) {
    return (maxHeight * 0.55).clamp(16.0, 56.0);
  }

  // ===========================================================================
  // 상/하단 프리뷰 바 렌더링
  // ===========================================================================

  Widget _buildPreviewBar({
    required double frameWidth,
    required double barHeight,
    required AttachmentType type,
    required AlignmentOption align,
    required LogoSizeOption size,
    required String? text,
    required String? imagePath,
    required Color textColor,
  }) {
    Alignment toAlignment(AlignmentOption a) {
      switch (a) {
        case AlignmentOption.left:
          return Alignment.centerLeft;
        case AlignmentOption.center:
          return Alignment.center;
        case AlignmentOption.right:
          return Alignment.centerRight;
      }
    }

    final double maxContentH = _maxHeightForPreviewSize(size, frameWidth);
    final double fontSize = _fontSizeForPreviewBar(maxContentH);

    Widget content() {
      if (type == AttachmentType.none) {
        return const SizedBox.shrink();
      }

      if (type == AttachmentType.text) {
        final String t = (text ?? '').trim();

        if (t.isEmpty) {
          return const SizedBox.shrink();
        }

        return ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxContentH),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: toAlignment(align),
            child: Text(
              t,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: fontSize,
                fontWeight: FontWeight.w300,
                color: textColor,
              ),
            ),
          ),
        );
      }

      if (type == AttachmentType.image) {
        final String path = (imagePath ?? '').trim();

        if (path.isEmpty) {
          return const SizedBox.shrink();
        }

        final file = File(path);

        if (!file.existsSync()) {
          return const SizedBox.shrink();
        }

        return ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxContentH),
          child: Image.file(
            file,
            fit: BoxFit.contain,
          ),
        );
      }

      return const SizedBox.shrink();
    }

    return SizedBox(
      width: frameWidth,
      height: barHeight,
      child: Align(
        alignment: toAlignment(align),
        child: content(),
      ),
    );
  }

  // ===========================================================================
  // 세로형 촬영 UI (스샷 형태) + overflow 방지 + 색상 적용
  // ===========================================================================

  Widget _overlayPortraitUi(PrintConfig uiConfig) {
    return LayoutBuilder(
      builder: (context, constraints) {
        // 역할:
        // - 현재 레이아웃이 세로 기준인지 판단합니다.
        final bool isPortraitLayout =
            constraints.maxHeight >= constraints.maxWidth;

        // 역할:
        // - SafeArea가 실제로 차지하는 top/bottom padding을 직접 계산해서
        //   usable height 기준으로 레이아웃을 구성해야 overflow를 막을 수 있습니다.
        final media = MediaQuery.of(context);
        final double safeTop = media.padding.top;
        final double safeBottom = media.padding.bottom;

        final double screenW = constraints.maxWidth;
        final double screenH = constraints.maxHeight;

        final double usableH = screenH - safeTop - safeBottom;

        const double horizontalPadding = 16.0;

        // 역할:
        // - 상/하단 바, 버튼 높이를 화면 비율 기반으로 유연하게 계산합니다.
        final double topBarH = min(90.0, usableH * 0.14);
        final double bottomBarH = min(110.0, usableH * 0.16);
        final double buttonH = min(120.0, usableH * 0.20);

        final double maxFrameW =
            (screenW - horizontalPadding * 2).clamp(0, screenW);

        final double fixedH =
            8 + topBarH + 8 + 10 + bottomBarH + buttonH + 16;

        final double maxFrameH = (usableH - fixedH - 8).clamp(0, usableH);

        // 역할:
        // - 프리뷰는 정사각형으로 유지합니다.
        final double frameSize = min(maxFrameW, maxFrameH);

        // ===========================================================================
        // ✅ 여기서 PrintConfig 색상값을 실제 UI Color로 변환해서 사용합니다.
        // ===========================================================================
        final Color bgColor = Color(uiConfig.cameraBackgroundColor);
        final Color buttonBgColor = Color(uiConfig.captureButtonColor);
        final Color buttonTextColor = Color(uiConfig.captureButtonTextColor);
        final Color textColor = Color(uiConfig.frameTextColor);

        final String buttonLabel =
            uiConfig.captureButtonLabel.trim().isEmpty
                ? 'Get Photo!'
                : uiConfig.captureButtonLabel.trim();

        return ColoredBox(
          color: bgColor,
          child: Padding(
            padding: EdgeInsets.only(
              top: safeTop,
              bottom: safeBottom,
            ),
            child: Stack(
              children: [
                Column(
                  children: [
                    const SizedBox(height: 8),

                    // 상단 프리뷰 바
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: horizontalPadding,
                      ),
                      child: _buildPreviewBar(
                        frameWidth: frameSize,
                        barHeight: topBarH,
                        type: uiConfig.previewTopType,
                        align: uiConfig.previewTopAlign,
                        size: uiConfig.previewTopLogoSize,
                        text: uiConfig.previewTopText,
                        imagePath: uiConfig.previewTopImagePath,
                        textColor: textColor,
                      ),
                    ),

                    const SizedBox(height: 8),

                    // 카메라 프리뷰
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: horizontalPadding,
                      ),
                      child: _buildSquareCameraPreview(
                        frameSize,
                        isPortraitLayout: isPortraitLayout,
                      ),
                    ),

                    const SizedBox(height: 10),

                    // 하단 프리뷰 바
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: horizontalPadding,
                      ),
                      child: _buildPreviewBar(
                        frameWidth: frameSize,
                        barHeight: bottomBarH,
                        type: uiConfig.previewBottomType,
                        align: uiConfig.previewBottomAlign,
                        size: uiConfig.previewBottomLogoSize,
                        text: uiConfig.previewBottomText,
                        imagePath: uiConfig.previewBottomImagePath,
                        textColor: textColor,
                      ),
                    ),

                    const Spacer(),

                    // 촬영 버튼 및 실험실 토글
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: horizontalPadding,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: SizedBox(
                              height: buttonH,
                              child: ElevatedButton(
                                onPressed:
                                    _isProcessing ? null : _startCountdownAndCapture,
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: buttonBgColor,
                                  foregroundColor: buttonTextColor,
                                  disabledBackgroundColor: buttonBgColor.withOpacity(
                                    0.65,
                                  ),
                                  disabledForegroundColor: buttonTextColor.withOpacity(
                                    0.8,
                                  ),
                                  elevation: 0,
                                  shadowColor: Colors.transparent,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(18),
                                  ),
                                ),
                                child:
                                    _isProcessing
                                        ? SizedBox(
                                          width: 30,
                                          height: 30,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 3,
                                            valueColor:
                                                AlwaysStoppedAnimation<Color>(
                                                  buttonTextColor,
                                                ),
                                          ),
                                        )
                                        : Text(
                                          buttonLabel,
                                          style: TextStyle(
                                            color: buttonTextColor,
                                            fontSize: min(44, buttonH * 0.38),
                                            fontWeight: FontWeight.w300,
                                          ),
                                        ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 16),

                  ],
                ),

                // 카운트다운 오버레이
                if (_countdown != null)
                  Positioned.fill(
                    child: Container(
                      color: Colors.black.withOpacity(0.2),
                      alignment: Alignment.center,
                      child: Text(
                        '$_countdown',
                        style: const TextStyle(
                          fontSize: 120,
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          shadows: [
                            Shadow(
                              blurRadius: 10,
                              color: Colors.black,
                              offset: Offset(2, 2),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),

              ],
            ),
          ),
        );
      },
    );
  }

  // ===========================================================================
  // build
  // ===========================================================================

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false, // 촬영 중 뒤로가기 방지
      child: Scaffold(
        // 역할:
        // - 실제 배경은 _overlayPortraitUi 안의 ColoredBox가 맡고 있으므로
        //   Scaffold 자체는 별도 색 지정 없이 사용합니다.
        body: FutureBuilder<void>(
          future: _cameraInitFuture,
          builder: (context, camSnap) {
            if (camSnap.connectionState != ConnectionState.done) {
              if (camSnap.hasError) {
                return Center(
                  child: Text(
                    '카메라 오류: ${camSnap.error}',
                    style: const TextStyle(color: Colors.red),
                  ),
                );
              }

              return const Center(
                child: CircularProgressIndicator(),
              );
            }

            return FutureBuilder<PrintConfig>(
              future: _uiConfigFuture,
              builder: (context, cfgSnap) {
                if (cfgSnap.connectionState != ConnectionState.done) {
                  return const Center(
                    child: CircularProgressIndicator(),
                  );
                }

                if (cfgSnap.hasError) {
                  return Center(
                    child: Text(
                      '설정 로드 오류: ${cfgSnap.error}',
                      style: const TextStyle(color: Colors.red),
                    ),
                  );
                }

                if (!cfgSnap.hasData) {
                  return const Center(
                    child: CircularProgressIndicator(),
                  );
                }

                return _overlayPortraitUi(cfgSnap.data!);
              },
            );
          },
        ),
      ),
    );
  }

}