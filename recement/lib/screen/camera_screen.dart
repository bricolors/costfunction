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
import 'package:flutter/material.dart';
import 'package:flutter_thermal_printer/flutter_thermal_printer.dart';
import 'package:flutter_thermal_printer/utils/printer.dart';
import 'package:image/image.dart' as img; // 역할: 이미지 리사이즈/트리밍/디더링 처리
import 'package:qr_flutter/qr_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../model/device_config.dart';
import '../model/printer_config.dart';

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

class _Ids {
  final String sid; // 역할: 매장 ID
  final String did; // 역할: 기기 ID
  final String aid; // 역할: 앱 인스턴스 ID

  _Ids({
    required this.sid,
    required this.did,
    required this.aid,
  });
}

// 역할:
// - 현재는 직접 사용하지 않지만, 매장/기기/앱 인스턴스 ID를 안전하게 읽기 위한 헬퍼입니다.
// - 추후 마이그레이션이나 디버깅 시 사용하기 좋도록 남겨둡니다.
Future<_Ids> _loadIdsSafely() async {
  final p = await SharedPreferences.getInstance();

  final String sidStd = (p.getString('storeId') ?? '').trim();
  final String sidLegacy = (p.getString('device.sid') ?? '').trim();
  final String sid = sidStd.isNotEmpty ? sidStd : sidLegacy;

  String did = (p.getString('deviceId') ?? '').trim();
  final String didLegacy = (p.getString('device.did') ?? '').trim();

  final String aid =
      (p.getString('appInstanceId') ?? p.getString('aid') ?? '').trim();

  bool looksLikeAid(String v) =>
      v.startsWith('aid:') || v.startsWith('fid:') || v.startsWith('loc:');

  if (looksLikeAid(did)) {
    debugPrint('⚠️ DID looks like AID pattern → ignoring deviceId="$did"');
    did = '';
  }

  if (did.isEmpty && didLegacy.isNotEmpty) {
    if (looksLikeAid(didLegacy)) {
      debugPrint(
        '⚠️ Legacy DID looks like AID pattern → ignoring device.did="$didLegacy"',
      );
    } else {
      did = didLegacy;
    }
  }

  debugPrint('IDs ▶ sid="$sid" did="$did" aid="$aid"');

  return _Ids(
    sid: sid,
    did: did,
    aid: aid,
  );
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

  int? _threshold; // 역할: 디더링 명암 임계값(디버그용)
  bool _isProcessing = false; // 역할: 촬영/출력 중 중복 클릭 방지
  int? _countdown; // 역할: 3→2→1 카운트다운 숫자 표시

  String? _previewLogoPath; // 역할: (레거시) 예전 로고 경로

  // --- [NEW] 출력 속도 최적화를 위한 캐싱 변수 ---
  esc.CapabilityProfile? _cachedProfile; // 역할: 매번 로드하지 않도록 프로필 캐싱
  img.Image? _cachedTopBar;     // 역할: 상단 텍스트/이미지 바 이미지 캐싱
  img.Image? _cachedBottomBar;  // 역할: 하단 텍스트/이미지 바 이미지 캐싱
  String _ditheringType = 'atkinson'; // 역할: 'atkinson'(열화상 최적) vs 'floyd'(그라데이션 부드러움)
  String _recipeMode = 'pro'; // [NEW] 'legacy'(기존) vs 'pro'(이목구비 최적화)

  @override
  void initState() {
    super.initState();

    _loadConfig();
    _initCamera();
    _recoverPrinter();
    _reloadPreviewLogo();
    _prepareResources();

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

  Future<void> _reloadPreviewLogo() async {
    final sp = await SharedPreferences.getInstance();

    if (!mounted) return;

    setState(() {
      _previewLogoPath = sp.getString('preview.logoPath');
    });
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
    final int gap = (safeSquareSize * 0.025).round().clamp(16, 36).toInt();
    final int topBarHeight = (safeSquareSize * 0.16).round().clamp(110, 230).toInt();
    final int bottomBarHeight = (safeSquareSize * 0.18).round().clamp(120, 260).toInt();
    final int canvasWidth = safeSquareSize + sidePadding * 2;
    final int canvasHeight =
        topBarHeight + gap + safeSquareSize + gap + bottomBarHeight;

    final img.Image resizedSquare = img.copyResize(
      squareImage,
      width: safeSquareSize,
      height: safeSquareSize,
      interpolation: img.Interpolation.average,
    );

    final img.Image canvas = img.Image(
      width: canvasWidth,
      height: canvasHeight,
      numChannels: 4,
    );
    img.fill(canvas, color: _imgColorFromArgbInt(uiConfig.cameraBackgroundColor));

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

    if (topBar != null) {
      img.compositeImage(
        canvas,
        topBar,
        dstX: sidePadding,
        dstY: 0,
      );
    }

    img.compositeImage(
      canvas,
      resizedSquare,
      dstX: sidePadding,
      dstY: topBarHeight + gap,
    );

    if (bottomBar != null) {
      img.compositeImage(
        canvas,
        bottomBar,
        dstX: sidePadding,
        dstY: topBarHeight + gap + safeSquareSize + gap,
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
      ResolutionPreset.veryHigh, // 720p(high) -> 1080p(veryHigh)로 상향 조정
      enableAudio: false,
    );

    _cameraInitFuture = _cameraController.initialize();
  }

  void _recoverPrinter() async {
    await _printerPlugin.getPrinters(
      connectionTypes: [ConnectionType.USB],
    );

    _printerPlugin.devicesStream.listen((List<Printer> devices) {
      if (devices.isEmpty) {
        debugPrint('⚠️ [Printer] No devices found in stream.');
        return;
      }

      setState(() {
        final Printer fallback = devices.first;
        _printer = devices.firstWhere(
          (p) => p.isConnected == true,
          orElse: () => fallback,
        );
        debugPrint('✅ [Printer] Success recovery: ${_printer?.name}');
      });
    });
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

  Future<void> _saveLocally(Uint8List jpegBytes) async {
    final dir = Directory('/storage/emulated/0/Pictures/MyApp');

    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }

    final file = File(
      '${dir.path}/photo_${DateTime.now().millisecondsSinceEpoch}.jpg',
    );

    await file.writeAsBytes(jpegBytes);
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
  Future<img.Image> _applyDithering(img.Image square) async {
    // 1) 576px 리사이즈 (인쇄 표준 너비에 맞춤)
    final resized = img.copyResize(
      square,
      width: 546,
      height: 546,
      interpolation: img.Interpolation.average,
    );

    // 2) 전체 이미지의 평균 밝기(Luminance) 계산하여 환경 판별
    double sumLum = 0;
    final int size = resized.width * resized.height;
    for (int y = 0; y < resized.height; y++) {
      for (int x = 0; x < resized.width; x++) {
        sumLum += img.getLuminance(resized.getPixel(x, y));
      }
    }
    final double avgLum = sumLum / size;

    // 3) 전처리: 환경에 따른 필터 자동 적용 (3-Zone) [Scale Corrected for v4.x]
    // - Contrast: 1.0(기본), 1.1(+10%), 1.5(+50%)
    // - Gamma: 1.0(기본), 2.2(밝게), 0.5(어둡게)
    // - Exposure: 0.0(기본), +0.1(밝게), -0.1(어둡게)
    double appliedGamma = 1.0;
    double appliedContrast = 1.0;
    double appliedExposure = 0.0;
    num appliedBrightness = 1.0;
    String envMode = '기본';

    if (_recipeMode == 'legacy') {
      // ---------------------------------------------------------
      // [Legacy] 기존 레시피 (사용자 제공 소스 기반)
      // ---------------------------------------------------------
      if (avgLum < 90) {
        envMode = 'Legacy-Low(1)';
        appliedBrightness = 1.01;
        appliedGamma = 0.6;
        appliedContrast = 1.0;
        appliedExposure = 1.0;
      } else if (avgLum < 140) {
        envMode = 'Legacy-Mid(2)';
        appliedBrightness = 1.0;
        appliedGamma = 0.38;
        appliedContrast = 1.07;
      } else {
        envMode = 'Legacy-Bright(3)';
        appliedBrightness = 0.97;
        appliedGamma = 0.45;
        appliedContrast = 1.1;
      }
    } else {
      // ---------------------------------------------------------
      // [Pro] 신규 레시피 (이목구비 부각 최적화)
      // ---------------------------------------------------------
      if (avgLum < 90) {
        envMode = 'Pro-Low(1)';
        appliedBrightness = 1.1; 
        appliedGamma = 1.8;      // 그림자 리프팅
        appliedContrast = 1.5;   // 선명도 강화
        appliedExposure = 0.05;
      } else if (avgLum < 140) {
        envMode = 'Pro-Mid(2)';
        appliedBrightness = 1.05;
        appliedGamma = 1.4;
        appliedContrast = 1.35;
      } else {
        envMode = 'Pro-Bright(3)';
        appliedBrightness = 1.0;
        appliedGamma = 1.1;
        appliedContrast = 1.25;
        appliedExposure = -0.05;
      }
    }

    final adjusted = img.adjustColor(
      resized,
      brightness: appliedBrightness,
      gamma: appliedGamma,
      contrast: appliedContrast,
      exposure: appliedExposure,
    );

    // 4) 그레이스케일 변환 및 Otsu 임계값 계산
    final gray = img.grayscale(adjusted);
    int otsuThreshold = _computeOtsuThreshold(gray);

    setState(() {
      _threshold = otsuThreshold;
    });

    debugPrint('🌍 Env Analysis - Avg Lum: ${avgLum.toStringAsFixed(1)} -> Mode: $envMode');
    debugPrint('📊 Otsu threshold: $otsuThreshold ($envMode)');

    if (_ditheringType == 'floyd') {
      return _applyFloydSteinbergDithering(gray, otsuThreshold);
    } else if (_ditheringType == 'jjn') {
      return _applyJJNDithering(gray, otsuThreshold);
    } else {
      return _applyAtkinsonDithering(gray, otsuThreshold);
    }
  }

  /// 역할: Atkinson 디더링 - 대비가 강하고 열화상 프린터에 최적화됨.
  Future<img.Image> _applyAtkinsonDithering(img.Image gray, int threshold) async {
    final im = gray.clone();

    for (int y = 0; y < im.height; y++) {
      for (int x = 0; x < im.width; x++) {
        final int old = img.getLuminance(im.getPixel(x, y)).toInt();
        final int newVal = old < threshold ? 0 : 255;
        final int err = old - newVal;
        final double step = err / 8.0;

        im.setPixelRgb(x, y, newVal, newVal, newVal);

        _addError(im, x + 1, y,     step);
        _addError(im, x + 2, y,     step);
        _addError(im, x - 1, y + 1, step);
        _addError(im, x,     y + 1, step);
        _addError(im, x + 1, y + 1, step);
        _addError(im, x,     y + 2, step);
      }
    }
    return im;
  }

  /// 역할: Floyd-Steinberg 디더링 - 그라데이션이 훨씬 부드러움.
  Future<img.Image> _applyFloydSteinbergDithering(img.Image gray, int threshold) async {
    final im = gray.clone();

    for (int y = 0; y < im.height; y++) {
      for (int x = 0; x < im.width; x++) {
        final int old = img.getLuminance(im.getPixel(x, y)).toInt();
        final int newVal = old < threshold ? 0 : 255;
        final int err = old - newVal;

        im.setPixelRgb(x, y, newVal, newVal, newVal);

        _addError(im, x + 1, y,     err * 7 / 16);
        _addError(im, x - 1, y + 1, err * 3 / 16);
        _addError(im, x,     y + 1, err * 5 / 16);
        _addError(im, x + 1, y + 1, err * 1 / 16);
      }
    }
    return im;
  }

  /// 역할: JJN (Jarvis, Judice, Ninke) 디더링 - 오차를 더 넓게 퍼뜨려 질감이 고급스러움.
  Future<img.Image> _applyJJNDithering(img.Image gray, int threshold) async {
    final im = gray.clone();

    for (int y = 0; y < im.height; y++) {
      for (int x = 0; x < im.width; x++) {
        final int old = img.getLuminance(im.getPixel(x, y)).toInt();
        final int newVal = old < threshold ? 0 : 255;
        final int err = old - newVal;

        im.setPixelRgb(x, y, newVal, newVal, newVal);

        final double step = err / 48.0;

        _addError(im, x + 1, y,     step * 7);
        _addError(im, x + 2, y,     step * 5);

        _addError(im, x - 2, y + 1, step * 3);
        _addError(im, x - 1, y + 1, step * 5);
        _addError(im, x,     y + 1, step * 7);
        _addError(im, x + 1, y + 1, step * 5);
        _addError(im, x + 2, y + 1, step * 3);

        _addError(im, x - 2, y + 2, step * 1);
        _addError(im, x - 1, y + 2, step * 3);
        _addError(im, x,     y + 2, step * 5);
        _addError(im, x + 1, y + 2, step * 3);
        _addError(im, x + 2, y + 2, step * 1);
      }
    }
    return im;
  }

  void _addError(img.Image im, int x, int y, double err) {
    if (x < 0 || x >= im.width || y < 0 || y >= im.height) return;
    final int cur = img.getLuminance(im.getPixel(x, y)).toInt();
    final int next = (cur + err).round().clamp(0, 255);
    im.setPixelRgb(x, y, next, next, next);
  }

  /// 역할: Otsu 알고리즘으로 이진화 최적 임계값을 반환합니다.
  int _computeOtsuThreshold(img.Image grayImage) {
    // 1) 히스토그램 작성
    final List<int> hist = List.filled(256, 0);
    final int total = grayImage.width * grayImage.height;

    for (int y = 0; y < grayImage.height; y++) {
      for (int x = 0; x < grayImage.width; x++) {
        final int lum = img.getLuminance(grayImage.getPixel(x, y)).toInt();
        hist[lum.clamp(0, 255)]++;
      }
    }

    // 2) 클래스 간 분산(Between-class variance)을 최대화하는 t 탐색
    double sumAll = 0;
    for (int i = 0; i < 256; i++) {
      sumAll += i * hist[i];
    }

    double sumBack = 0;
    int wBack = 0;
    double maxVariance = 0;
    int bestThreshold = 128;

    for (int t = 0; t < 256; t++) {
      wBack += hist[t];
      if (wBack == 0) continue;

      final int wFore = total - wBack;
      if (wFore == 0) break;

      sumBack += t * hist[t];
      final double meanBack = sumBack / wBack;
      final double meanFore = (sumAll - sumBack) / wFore;
      final double diff = meanBack - meanFore;
      final double variance = wBack * wFore * diff * diff;

      if (variance > maxVariance) {
        maxVariance = variance;
        bestThreshold = t;
      }
    }

    // 3) 열화상 특성 보정: Otsu는 "중간"을 찾지만 프린터는 밝게 치우치므로
    //    결과값을 약간 위로(+15) 조정하여 흰 부분을 더 하얗게 만듦 (배경 노이즈 제거)
    return (bestThreshold + 15).clamp(90, 210);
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



  List<int> _escAlignCmd(AlignmentOption align) {
    final int n =
        (align == AlignmentOption.left)
            ? 0
            : (align == AlignmentOption.center ? 1 : 2);

    return [0x1B, 0x61, n];
  }

  /// ESC/POS GS L: 왼쪽 여백(Left Margin) 설정 명령
  /// nL, nH 값을 이용해 dots 단위로 여백 설정
  List<int> _escLeftMarginCmd(int dots) {
    final int nL = dots % 256;
    final int nH = dots ~/ 256;
    return [0x1D, 0x4C, nL, nH];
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

  Future<img.Image> _buildUnifiedPrintImage({
    required img.Image ditheredPhoto,
  }) async {
    final int frameWidth = 576;
    
    // 1. [Optimize] 미리 캐싱된 상/하단 바 이미지를 사용합니다.
    //    만약 캐시가 없다면(설정 변경 직후 등) 즉시 생성합니다.
    img.Image? topBar = _cachedTopBar;
    if (topBar == null) {
      final p = await _uiConfigFuture;
      topBar = await _buildPrintBarImage(
        type: p.printTopType,
        align: p.printTopAlign,
        logoSize: p.printTopLogoSize,
        text: p.printTopText,
        imagePath: p.printTopImagePath,
        isTop: true,
      );
    }

    img.Image? bottomBar = _cachedBottomBar;
    if (bottomBar == null) {
      final p = await _uiConfigFuture;
      bottomBar = await _buildPrintBarImage(
        type: p.printBottomType,
        align: p.printBottomAlign,
        logoSize: p.printBottomLogoSize,
        text: p.printBottomText,
        imagePath: p.printBottomImagePath,
        isTop: false,
      );
    }

    // 3. 단일 캔버스로 합치기
    final int topHeight = topBar?.height ?? 0;
    final int bottomHeight = bottomBar?.height ?? 0;
    final int totalHeight = topHeight + ditheredPhoto.height + bottomHeight;

    final img.Image unified = img.Image(
      width: frameWidth,
      height: totalHeight,
      numChannels: 4,
    );
    // 흰색 바탕 채우기
    img.fill(unified, color: img.ColorRgba8(255, 255, 255, 255));

    int currentY = 0;
    if (topBar != null) {
      final int topDstX = 23; 
      img.compositeImage(unified, topBar, dstX: topDstX, dstY: currentY);
      currentY += topHeight;
    }

    final int photoDstX = 23;
    img.compositeImage(unified, ditheredPhoto, dstX: photoDstX, dstY: currentY);
    currentY += ditheredPhoto.height;

    if (bottomBar != null) {
      final int bottomDstX = 23;
      img.compositeImage(unified, bottomBar, dstX: bottomDstX, dstY: currentY);
    }

    return img.copyRotate(unified, angle: 180);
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

    // 역할:
    // - 촬영 직전에 최신 설정을 다시 읽어오면,
    //   방금 저장된 QR 여부나 출력물 설정이 반영된 상태로 동작할 수 있습니다.
    config = await PrintConfig.loadFromPrefs();

    final bool printerConnected =
        _printer != null && (_printer!.isConnected ?? false);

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

      // 4) 로컬 저장(raw 기준)
      await _saveLocally(squareJpeg);

      final String pid = DateTime.now().millisecondsSinceEpoch.toString();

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

      // 5) 프린터 연결된 경우에만 디더링 + 프린트
      if (printerConnected) {
        final swDither = Stopwatch()..start();
        // [Optimize] 이중 디코딩 제거 및 통합 디더링 함수 사용
        final img.Image dithered = await _applyDithering(squareIm);
        swDither.stop();
        debugPrint('⏱️ [Step 3] Dithering (${_ditheringType.toUpperCase()}): ${swDither.elapsedMilliseconds}ms');

        final swPrint = Stopwatch()..start();
        // [Optimize] 캐싱된 프로필 사용 (매번 load() 하지 않음)
        final profile = _cachedProfile ?? await esc.CapabilityProfile.load();
        _cachedProfile = profile; // 안전장치로 캐시 업데이트
        final generator = esc.Generator(
          esc.PaperSize.mm80,
          profile,
        );

        final List<int> bytes = <int>[];

        // 하드웨어 여백 0으로 초기화
        bytes.addAll(_escLeftMarginCmd(0)); 

        // QR 부분: 출력 옵션에 체크되어 있으면 먼저 QR과 중앙 정렬을 보냅니다.
        // 이때 하드웨어가 180도 뒤집혀 있으므로 "마지막"으로 나오는 것이 물리적 위(Top)가 됩니다.
        // 그러므로 QR을 먼저 출력하면 실물 종이 맨 밑에 QR이 위치하게 됩니다.
        if (config.showQr && qrUrlForPrint != null) {
          bytes.addAll(_escAlignCmd(AlignmentOption.center));
          bytes.addAll(generator.qrcode(qrUrlForPrint));
          bytes.addAll(_escAlignCmd(AlignmentOption.left));
          bytes.addAll(generator.feed(2));
          // premature cut 방지: 여기서는 cut 하지 않습니다!
        }

        // 전체 이미지를 하나로 통합 (상단, 사진, 하단 합성 후 통째로 180도 회전)
        final img.Image unifiedPrintImage = await _buildUnifiedPrintImage(
          ditheredPhoto: dithered,
        );

        // 이미지를 프린터로 전송 (전체 중앙 정렬)
        bytes.addAll(_escAlignCmd(AlignmentOption.center));
        bytes.addAll(generator.imageRaster(unifiedPrintImage));
        bytes.addAll(_escAlignCmd(AlignmentOption.left));

        // 마지막 절취
        bytes.addAll(generator.feed(1));
        bytes.addAll(generator.cut());

        await _printerPlugin.printData(_printer!, bytes);
        swPrint.stop();
        debugPrint('⏱️ [Step 4] Build & Send PrintData: ${swPrint.elapsedMilliseconds}ms');

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('인쇄 완료')),
        );

        // 역할: 인쇄 완료 후 1.5초 뒤 키오스크 대기 화면으로 자동 복귀
        // - 다음 손님이 처음 화면에서 다시 시작할 수 있도록 합니다.
        await Future.delayed(const Duration(milliseconds: 1500));
        if (mounted) {
          Navigator.of(context).pushNamedAndRemoveUntil(
            '/kiosk_landing',
            (route) => false,
          );
        }
      } else {
        // 프린터 미연결 상태에서도 별도 경고 없이 랜딩으로 복귀 (테스트 및 키오스크 원활화)
        await Future.delayed(const Duration(milliseconds: 500));
        if (mounted) {
          Navigator.of(context).pushNamedAndRemoveUntil(
            '/kiosk_landing',
            (route) => false,
          );
        }
      }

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
    } catch (e) {
      debugPrint('촬영/처리 실패: $e');

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('촬영/처리 실패: $e')),
      );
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
                // [NEW] 알고리즘 비교용 토글 (개발/축제 테스트용)
                Positioned(
                  top: 10,
                  left: horizontalPadding,
                  right: horizontalPadding,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _buildDitherTab('atkinson', '기본 앳킨슨'),
                      const SizedBox(width: 4),
                      _buildDitherTab('atkinson_fix', '앳킨슨(AUTO)'),
                      const SizedBox(width: 4),
                      _buildDitherTab('floyd', '플로이드'),
                      const SizedBox(width: 4),
                      _buildDitherTab('jjn', 'JJN'),
                    ],
                  ),
                ),

                // [NEW] 레시피 모드 토글 (기존 vs 신규)
                Positioned(
                  top: 50,
                  left: horizontalPadding,
                  right: horizontalPadding,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _buildRecipeTab('legacy', '기존 레시피'),
                      const SizedBox(width: 8),
                      _buildRecipeTab('pro', '이목구비 최적화(Pro)'),
                    ],
                  ),
                ),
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

                    // 촬영 버튼
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: horizontalPadding,
                      ),
                      child: SizedBox(
                        width: double.infinity,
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

                    const SizedBox(height: 16),

                    // [Debug] 임계값 표시 (Otsu 알고리즘 작동 확인용)
                    if (_threshold != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(
                          '조도: $_threshold / 모드: ${_recipeMode.toUpperCase()} (${_ditheringType.toUpperCase()})',
                          style: TextStyle(
                            color: buttonTextColor.withOpacity(0.5),
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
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
    return Scaffold(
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
    );
  }

  Widget _buildRecipeTab(String mode, String label) {
    final bool isSelected = _recipeMode == mode;
    return GestureDetector(
      onTap: () => setState(() => _recipeMode = mode),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? Colors.blueAccent : Colors.black87,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected ? Colors.white : Colors.white24,
            width: 2,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: Colors.white,
            fontSize: 14,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
          ),
        ),
      ),
    );
  }

  Widget _buildDitherTab(String type, String label) {
    final bool isSelected = _ditheringType == type;
    return GestureDetector(
      onTap: () => setState(() => _ditheringType = type),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected ? Colors.orange : Colors.black54,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.white24),
        ),
        child: Text(
          label,
          style: const TextStyle(color: Colors.white, fontSize: 12),
        ),
      ),
    );
  }
}