// lib/model/printer_config.dart
// 역할/개요:
//  - 앱 전체에서 사용하는 "커스터마이징 설정" 모델입니다.
//  - SharedPreferences에 설정을 저장하고 다시 불러오는 책임을 가집니다.
//  - 출력물 상/하단, 촬영화면 상/하단, QR 사용 여부, 촬영화면 색상 등을 한 곳에서 관리합니다.
//
// 이번 정리에서 중요한 포인트:
//  1) 색상 관련 필드는 이미 아래 3개가 있었으므로, 이걸 그대로 사용합니다.
//     - cameraBackgroundColor
//     - captureButtonColor
//     - captureButtonTextColor
//  2) 이전에 말했던 ...Value 형태 필드는 "새로 추가하지 않습니다".
//     이유:
//     - 지금 파일에는 이미 같은 의미의 int 색상 필드가 존재합니다.
//     - 같은 역할의 필드를 2세트로 운영하면 저장/로드 시 혼선이 생깁니다.
//  3) 화면별 저장은 반드시 "부분 저장" 메서드를 사용하는 것이 안전합니다.
//     - 예: preview 하단만 수정했으면 savePreviewBottomToPrefs()만 호출
//     - 예: QR 토글만 수정했으면 saveShowQrToPrefs()만 호출
//     - 예: 색상만 수정했으면 savePreviewColorsToPrefs()만 호출
//
// 신입개발자 포인트:
//  - saveToPrefs(): 전체 저장. 편하지만 오래된 객체가 들고 있는 값으로 다른 설정을 덮어쓸 수 있어 주의가 필요합니다.
//  - saveXXXToPrefs(): 특정 영역만 저장. 화면별로 필요한 값만 저장하므로 훨씬 안전합니다.

import 'package:shared_preferences/shared_preferences.dart';

/// 역할:
/// - 출력물/촬영화면에 넣을 요소 종류를 구분합니다.
/// - none  : 아무것도 넣지 않음
/// - image : 이미지 파일 표시
/// - text  : 텍스트 표시
enum AttachmentType { none, image, text }

/// 역할:
/// - 텍스트/이미지 정렬 방향을 저장합니다.
/// - left / center / right 세 가지를 사용합니다.
enum AlignmentOption { left, center, right }

/// 역할:
/// - 출력물/촬영화면에 들어가는 로고/이미지 크기를 단순한 3단계로 관리합니다.
/// - small / medium / large
enum LogoSizeOption { small, medium, large }

class PrintConfig {
  // ===========================================================================
  // 공통(앱 전반) 설정
  // ===========================================================================

  bool showQr; // 역할: QR 출력/업로드 기능 ON/OFF
  String kakaoQrLink; // ✅ 역할: 카카오뱅크 입금 유도 고정 링크
  String bankName; // [NEW] 은행명 (예: 카카오뱅크)
  String accountNumber; // [NEW] 계좌번호
  String accountHolder; // [NEW] 예금주
  int paymentAmount; // [NEW] 촬영 금액 (단위: 원)

  String previewTemplate; // 역할: (레거시) 촬영화면 템플릿 이름
  String printTemplate; // 역할: (레거시) 출력물 템플릿 이름

  bool useFortuneMode; // [NEW] 시험운세 모드 사용 여부 (On/Off)

  // ===========================================================================
  // 카메라 화면(UI) 커스터마이징 필드
  // ===========================================================================
  //
  // 주의:
  // - 아래 색상값들은 모두 "Color.value 형태의 int"로 저장됩니다.
  // - 예: 0xFFFFFFFF(흰색), 0xFF000000(검정)
  // - SharedPreferences는 Color 객체를 직접 저장하지 못하므로 int로 저장하는 것이 정석입니다.

  int cameraBackgroundColor; // 역할: 촬영화면 전체 배경색(ARGB int)
  int cameraFrameColor; // 역할: 촬영화면 프레임/주변 UI용 색상(ARGB int)
  int captureButtonColor; // 역할: 촬영 버튼 배경색(ARGB int)
  int captureButtonTextColor; // 역할: 촬영 버튼 글자색(ARGB int)
  int frameTextColor; // 역할: 상/하단 안내/커스텀 텍스트 색(ARGB int)

  String captureButtonLabel; // 역할: 촬영 버튼 라벨(예: Get Photo!)
  String? frameTopText; // 역할: (레거시) 프레임 상단 안내문
  String? frameBottomText; // 역할: (레거시) 프레임 하단 안내문
  AlignmentOption frameTopAlign; // 역할: (레거시) 상단 안내문 정렬
  AlignmentOption frameBottomAlign; // 역할: (레거시) 하단 안내문 정렬

  // ===========================================================================
  // 출력물(인쇄) 상단/하단 커스터마이징
  // ===========================================================================

  AttachmentType printTopType;
  AlignmentOption printTopAlign;
  LogoSizeOption printTopLogoSize;
  String? printTopText;
  String? printTopImagePath;

  AttachmentType printBottomType;
  AlignmentOption printBottomAlign;
  LogoSizeOption printBottomLogoSize;
  String? printBottomText;
  String? printBottomImagePath;

  // ===========================================================================
  // 촬영화면(프리뷰) 상단/하단 커스터마이징
  // ===========================================================================

  AttachmentType previewTopType;
  AlignmentOption previewTopAlign;
  LogoSizeOption previewTopLogoSize;
  String? previewTopText;
  String? previewTopImagePath;

  AttachmentType previewBottomType;
  AlignmentOption previewBottomAlign;
  LogoSizeOption previewBottomLogoSize;
  String? previewBottomText;
  String? previewBottomImagePath;

  PrintConfig({
    required this.showQr,
    required this.kakaoQrLink,
    required this.bankName,
    required this.accountNumber,
    required this.accountHolder,
    required this.paymentAmount,
    required this.previewTemplate,
    required this.printTemplate,

    // camera UI
    required this.cameraBackgroundColor,
    required this.cameraFrameColor,
    required this.captureButtonColor,
    required this.captureButtonTextColor,
    required this.frameTextColor,
    required this.captureButtonLabel,
    this.frameTopText,
    this.frameBottomText,
    required this.frameTopAlign,
    required this.frameBottomAlign,

    // print top/bottom
    required this.printTopType,
    required this.printTopAlign,
    required this.printTopLogoSize,
    this.printTopText,
    this.printTopImagePath,
    required this.printBottomType,
    required this.printBottomAlign,
    required this.printBottomLogoSize,
    this.printBottomText,
    this.printBottomImagePath,

    // preview top/bottom
    required this.previewTopType,
    required this.previewTopAlign,
    required this.previewTopLogoSize,
    this.previewTopText,
    this.previewTopImagePath,
    required this.previewBottomType,
    required this.previewBottomAlign,
    required this.previewBottomLogoSize,
    this.previewBottomText,
    this.previewBottomImagePath,
    required this.useFortuneMode,
  });

  // ===========================================================================
  // 내부 유틸: enum index 안전 파싱 + 타입 꼬임 방어
  // ===========================================================================

  /// 역할:
  /// - SharedPreferences에서 enum index를 읽을 때 안전하게 범위를 검사합니다.
  /// - 값이 null이거나, int가 아니거나, 범위를 벗어나면 fallbackIndex를 대신 사용합니다.
  ///
  /// 왜 필요한가?
  /// - 앱 업데이트 과정에서 저장된 값이 꼬이거나,
  /// - 테스트 중 잘못된 값이 들어가면 enum 접근에서 런타임 에러가 날 수 있기 때문입니다.
  static int _safeEnumIndex(dynamic raw, int max, int fallbackIndex) {
    if (raw is int && raw >= 0 && raw < max) return raw;
    return fallbackIndex;
  }

  /// 역할:
  /// - SharedPreferences에 잘못된 타입으로 저장된 값을 정리합니다.
  /// - 예를 들어 원래 String이어야 하는데 int가 들어가 있으면
  ///   이후 로딩 중 예외나 잘못된 동작이 생길 수 있으므로 미리 제거합니다.
  ///
  /// 왜 중요한가?
  /// - 배포 후 필드 구조가 조금씩 바뀌면 예전 데이터가 남아 있을 수 있습니다.
  /// - 이 방어 코드가 있으면 앱이 훨씬 안정적으로 동작합니다.
  static Future<void> _cleanupWrongTypes(SharedPreferences prefs) async {
    final stringKeys = <String>[
      'previewTemplate',
      'printTemplate',
      'captureButtonLabel',
      'frameTopText',
      'frameBottomText',
      'printTopText',
      'printTopImagePath',
      'printBottomText',
      'printBottomImagePath',
      'previewTopText',
      'previewTopImagePath',
      'previewBottomText',
      'previewBottomImagePath',
      'kakaoQrLink',
      'bankName',
      'accountNumber',
      'accountHolder',
    ];

    for (final key in stringKeys) {
      if (prefs.containsKey(key) && prefs.get(key) is! String) {
        await prefs.remove(key);
      }
    }

    if (prefs.containsKey('showQr') && prefs.get('showQr') is! bool) {
      await prefs.remove('showQr');
    }

    if (prefs.containsKey('paymentAmount') && prefs.get('paymentAmount') is! int) {
      await prefs.remove('paymentAmount');
    }

    final intKeys = <String>[
      'cameraBackgroundColor',
      'cameraFrameColor',
      'captureButtonColor',
      'captureButtonTextColor',
      'frameTextColor',
      'frameTopAlign',
      'frameBottomAlign',
      'printTopType',
      'printTopAlign',
      'printTopLogoSize',
      'printBottomType',
      'printBottomAlign',
      'printBottomLogoSize',
      'previewTopType',
      'previewTopAlign',
      'previewTopLogoSize',
      'previewBottomType',
      'previewBottomAlign',
      'previewBottomLogoSize',
    ];

    for (final key in intKeys) {
      if (prefs.containsKey(key) && prefs.get(key) is! int) {
        await prefs.remove(key);
      }
    }
  }

  // ===========================================================================
  // load / save
  // ===========================================================================

  /// 역할:
  /// - SharedPreferences에 저장된 값을 읽어서 PrintConfig 객체를 복원합니다.
  /// - 저장값이 없으면 안전한 기본값을 사용합니다.
  static Future<PrintConfig> loadFromPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    await _cleanupWrongTypes(prefs);

    final showQr = prefs.getBool('showQr') ?? true;
    final kakaoQrLink = prefs.getString('kakaoQrLink') ?? '';
    final bankName = prefs.getString('bankName') ?? '카카오뱅크';
    final accountNumber = prefs.getString('accountNumber') ?? '3333-37-063-0919';
    final accountHolder = prefs.getString('accountHolder') ?? '이재훈';
    final paymentAmount = prefs.getInt('paymentAmount') ?? 500;

    final previewTemplate = prefs.getString('previewTemplate') ?? 'template1';
    final printTemplate = prefs.getString('printTemplate') ?? 'template1';

    final useFortuneMode = prefs.getBool('useFortuneMode') ?? false;

    // 역할:
    // - 촬영화면 색상 기본값입니다.
    // - 현재 기본값은 "흰 배경 + 검정 버튼 + 흰 글자" 흐름으로 두었습니다.
    // - 필요하면 여기서 기본 톤을 바꾸면 됩니다.
    final cameraBackgroundColor =
        prefs.getInt('cameraBackgroundColor') ?? 0xFFFFFFFF;
    final cameraFrameColor = prefs.getInt('cameraFrameColor') ?? 0xFFFFFFFF;
    final captureButtonColor =
        prefs.getInt('captureButtonColor') ?? 0xFF000000;
    final captureButtonTextColor =
        prefs.getInt('captureButtonTextColor') ?? 0xFFFFFFFF;
    final frameTextColor = prefs.getInt('frameTextColor') ?? 0xFF000000;

    final captureButtonLabel =
        prefs.getString('captureButtonLabel') ?? 'Get Photo!';

    final frameTopText = prefs.getString('frameTopText');
    final frameBottomText = prefs.getString('frameBottomText');

    final frameTopAlign = AlignmentOption.values[_safeEnumIndex(
      prefs.getInt('frameTopAlign'),
      AlignmentOption.values.length,
      AlignmentOption.center.index,
    )];

    final frameBottomAlign = AlignmentOption.values[_safeEnumIndex(
      prefs.getInt('frameBottomAlign'),
      AlignmentOption.values.length,
      AlignmentOption.center.index,
    )];

    final printTopType = AttachmentType.values[_safeEnumIndex(
      prefs.getInt('printTopType'),
      AttachmentType.values.length,
      AttachmentType.none.index,
    )];
    final printTopAlign = AlignmentOption.values[_safeEnumIndex(
      prefs.getInt('printTopAlign'),
      AlignmentOption.values.length,
      AlignmentOption.center.index,
    )];
    final printTopLogoSize = LogoSizeOption.values[_safeEnumIndex(
      prefs.getInt('printTopLogoSize'),
      LogoSizeOption.values.length,
      LogoSizeOption.medium.index,
    )];

    final printBottomType = AttachmentType.values[_safeEnumIndex(
      prefs.getInt('printBottomType'),
      AttachmentType.values.length,
      AttachmentType.none.index,
    )];
    final printBottomAlign = AlignmentOption.values[_safeEnumIndex(
      prefs.getInt('printBottomAlign'),
      AlignmentOption.values.length,
      AlignmentOption.center.index,
    )];
    final printBottomLogoSize = LogoSizeOption.values[_safeEnumIndex(
      prefs.getInt('printBottomLogoSize'),
      LogoSizeOption.values.length,
      LogoSizeOption.medium.index,
    )];

    final previewTopType = AttachmentType.values[_safeEnumIndex(
      prefs.getInt('previewTopType'),
      AttachmentType.values.length,
      AttachmentType.none.index,
    )];
    final previewTopAlign = AlignmentOption.values[_safeEnumIndex(
      prefs.getInt('previewTopAlign'),
      AlignmentOption.values.length,
      AlignmentOption.center.index,
    )];
    final previewTopLogoSize = LogoSizeOption.values[_safeEnumIndex(
      prefs.getInt('previewTopLogoSize'),
      LogoSizeOption.values.length,
      LogoSizeOption.medium.index,
    )];

    final previewBottomType = AttachmentType.values[_safeEnumIndex(
      prefs.getInt('previewBottomType'),
      AttachmentType.values.length,
      AttachmentType.none.index,
    )];
    final previewBottomAlign = AlignmentOption.values[_safeEnumIndex(
      prefs.getInt('previewBottomAlign'),
      AlignmentOption.values.length,
      AlignmentOption.center.index,
    )];
    final previewBottomLogoSize = LogoSizeOption.values[_safeEnumIndex(
      prefs.getInt('previewBottomLogoSize'),
      LogoSizeOption.values.length,
      LogoSizeOption.medium.index,
    )];

    return PrintConfig(
      showQr: showQr,
      kakaoQrLink: kakaoQrLink,
      bankName: bankName,
      accountNumber: accountNumber,
      accountHolder: accountHolder,
      paymentAmount: paymentAmount,
      previewTemplate: previewTemplate,
      printTemplate: printTemplate,

      // camera UI
      cameraBackgroundColor: cameraBackgroundColor,
      cameraFrameColor: cameraFrameColor,
      captureButtonColor: captureButtonColor,
      captureButtonTextColor: captureButtonTextColor,
      frameTextColor: frameTextColor,
      captureButtonLabel: captureButtonLabel,
      frameTopText: frameTopText,
      frameBottomText: frameBottomText,
      frameTopAlign: frameTopAlign,
      frameBottomAlign: frameBottomAlign,

      // print
      printTopType: printTopType,
      printTopAlign: printTopAlign,
      printTopLogoSize: printTopLogoSize,
      printTopText: prefs.getString('printTopText'),
      printTopImagePath: prefs.getString('printTopImagePath'),

      printBottomType: printBottomType,
      printBottomAlign: printBottomAlign,
      printBottomLogoSize: printBottomLogoSize,
      printBottomText: prefs.getString('printBottomText'),
      printBottomImagePath: prefs.getString('printBottomImagePath'),

      // preview
      previewTopType: previewTopType,
      previewTopAlign: previewTopAlign,
      previewTopLogoSize: previewTopLogoSize,
      previewTopText: prefs.getString('previewTopText'),
      previewTopImagePath: prefs.getString('previewTopImagePath'),

      previewBottomType: previewBottomType,
      previewBottomAlign: previewBottomAlign,
      previewBottomLogoSize: previewBottomLogoSize,
      previewBottomText: prefs.getString('previewBottomText'),
      previewBottomImagePath: prefs.getString('previewBottomImagePath'),
      useFortuneMode: useFortuneMode,
    );
  }

  /// ⚠️ 역할:
  /// - "전체 설정"을 통째로 저장합니다.
  ///
  /// 주의:
  /// - 화면 하나가 오래된 PrintConfig 객체를 들고 있는 상태에서 이 메서드를 호출하면,
  ///   다른 화면에서 최근에 바꾼 값이 다시 예전 값으로 덮어써질 수 있습니다.
  /// - 그래서 실무에서는 가능하면 아래의 "부분 저장 메서드"를 우선 사용하는 것이 안전합니다.
  Future<void> saveToPrefs() async {
    final prefs = await SharedPreferences.getInstance();

    // 공통
    await prefs.setBool('showQr', showQr);
    await prefs.setString('kakaoQrLink', kakaoQrLink);
    await prefs.setString('bankName', bankName);
    await prefs.setString('accountNumber', accountNumber);
    await prefs.setString('accountHolder', accountHolder);
    await prefs.setInt('paymentAmount', paymentAmount);

    await prefs.setString('previewTemplate', previewTemplate);
    await prefs.setString('printTemplate', printTemplate);
    await prefs.setBool('useFortuneMode', useFortuneMode);

    // camera UI
    await prefs.setInt('cameraBackgroundColor', cameraBackgroundColor);
    await prefs.setInt('cameraFrameColor', cameraFrameColor);
    await prefs.setInt('captureButtonColor', captureButtonColor);
    await prefs.setInt('captureButtonTextColor', captureButtonTextColor);
    await prefs.setInt('frameTextColor', frameTextColor);
    await prefs.setString('captureButtonLabel', captureButtonLabel);

    // 레거시 안내문
    if ((frameTopText ?? '').trim().isEmpty) {
      await prefs.remove('frameTopText');
    } else {
      await prefs.setString('frameTopText', frameTopText!.trim());
    }

    if ((frameBottomText ?? '').trim().isEmpty) {
      await prefs.remove('frameBottomText');
    } else {
      await prefs.setString('frameBottomText', frameBottomText!.trim());
    }

    await prefs.setInt('frameTopAlign', frameTopAlign.index);
    await prefs.setInt('frameBottomAlign', frameBottomAlign.index);

    // print top
    await prefs.setInt('printTopType', printTopType.index);
    await prefs.setInt('printTopAlign', printTopAlign.index);
    await prefs.setInt('printTopLogoSize', printTopLogoSize.index);

    if ((printTopText ?? '').trim().isEmpty) {
      await prefs.remove('printTopText');
    } else {
      await prefs.setString('printTopText', printTopText!.trim());
    }

    if ((printTopImagePath ?? '').trim().isEmpty) {
      await prefs.remove('printTopImagePath');
    } else {
      await prefs.setString('printTopImagePath', printTopImagePath!.trim());
    }

    // print bottom
    await prefs.setInt('printBottomType', printBottomType.index);
    await prefs.setInt('printBottomAlign', printBottomAlign.index);
    await prefs.setInt('printBottomLogoSize', printBottomLogoSize.index);

    if ((printBottomText ?? '').trim().isEmpty) {
      await prefs.remove('printBottomText');
    } else {
      await prefs.setString('printBottomText', printBottomText!.trim());
    }

    if ((printBottomImagePath ?? '').trim().isEmpty) {
      await prefs.remove('printBottomImagePath');
    } else {
      await prefs.setString('printBottomImagePath', printBottomImagePath!.trim());
    }

    // preview top
    await prefs.setInt('previewTopType', previewTopType.index);
    await prefs.setInt('previewTopAlign', previewTopAlign.index);
    await prefs.setInt('previewTopLogoSize', previewTopLogoSize.index);

    if ((previewTopText ?? '').trim().isEmpty) {
      await prefs.remove('previewTopText');
    } else {
      await prefs.setString('previewTopText', previewTopText!.trim());
    }

    if ((previewTopImagePath ?? '').trim().isEmpty) {
      await prefs.remove('previewTopImagePath');
    } else {
      await prefs.setString('previewTopImagePath', previewTopImagePath!.trim());
    }

    // preview bottom
    await prefs.setInt('previewBottomType', previewBottomType.index);
    await prefs.setInt('previewBottomAlign', previewBottomAlign.index);
    await prefs.setInt('previewBottomLogoSize', previewBottomLogoSize.index);

    if ((previewBottomText ?? '').trim().isEmpty) {
      await prefs.remove('previewBottomText');
    } else {
      await prefs.setString('previewBottomText', previewBottomText!.trim());
    }

    if ((previewBottomImagePath ?? '').trim().isEmpty) {
      await prefs.remove('previewBottomImagePath');
    } else {
      await prefs.setString(
        'previewBottomImagePath',
        previewBottomImagePath!.trim(),
      );
    }
  }

  // ===========================================================================
  // ✅ 부분 저장 API (화면별로 이걸 쓰는 것이 안전)
  // ===========================================================================

  /// ✅ 역할:
  /// - "출력물 상단(printTop*)" 관련 값만 저장합니다.
  /// - 출력물 상단 설정 화면에서 저장할 때 사용하면 안전합니다.
  Future<void> savePrintTopToPrefs() async {
    final prefs = await SharedPreferences.getInstance();

    await prefs.setInt('printTopType', printTopType.index);
    await prefs.setInt('printTopAlign', printTopAlign.index);
    await prefs.setInt('printTopLogoSize', printTopLogoSize.index);

    if ((printTopText ?? '').trim().isEmpty) {
      await prefs.remove('printTopText');
    } else {
      await prefs.setString('printTopText', printTopText!.trim());
    }

    if ((printTopImagePath ?? '').trim().isEmpty) {
      await prefs.remove('printTopImagePath');
    } else {
      await prefs.setString('printTopImagePath', printTopImagePath!.trim());
    }
  }

  /// ✅ 역할:
  /// - "출력물 하단(printBottom*)" 관련 값만 저장합니다.
  /// - 출력물 하단 설정 화면에서 저장할 때 사용하면 안전합니다.
  Future<void> savePrintBottomToPrefs() async {
    final prefs = await SharedPreferences.getInstance();

    await prefs.setInt('printBottomType', printBottomType.index);
    await prefs.setInt('printBottomAlign', printBottomAlign.index);
    await prefs.setInt('printBottomLogoSize', printBottomLogoSize.index);

    if ((printBottomText ?? '').trim().isEmpty) {
      await prefs.remove('printBottomText');
    } else {
      await prefs.setString('printBottomText', printBottomText!.trim());
    }

    if ((printBottomImagePath ?? '').trim().isEmpty) {
      await prefs.remove('printBottomImagePath');
    } else {
      await prefs.setString('printBottomImagePath', printBottomImagePath!.trim());
    }
  }

  /// ✅ 역할:
  /// - "촬영화면 상단(previewTop*)" 관련 값만 저장합니다.
  /// - preview 상단 설정 화면에서 저장할 때 사용하면 안전합니다.
  Future<void> savePreviewTopToPrefs() async {
    final prefs = await SharedPreferences.getInstance();

    await prefs.setInt('previewTopType', previewTopType.index);
    await prefs.setInt('previewTopAlign', previewTopAlign.index);
    await prefs.setInt('previewTopLogoSize', previewTopLogoSize.index);

    if ((previewTopText ?? '').trim().isEmpty) {
      await prefs.remove('previewTopText');
    } else {
      await prefs.setString('previewTopText', previewTopText!.trim());
    }

    if ((previewTopImagePath ?? '').trim().isEmpty) {
      await prefs.remove('previewTopImagePath');
    } else {
      await prefs.setString('previewTopImagePath', previewTopImagePath!.trim());
    }
  }

  /// ✅ 역할:
  /// - "촬영화면 하단(previewBottom*)" 관련 값만 저장합니다.
  /// - preview 하단 설정 화면에서 저장할 때 사용하면 안전합니다.
  Future<void> savePreviewBottomToPrefs() async {
    final prefs = await SharedPreferences.getInstance();

    await prefs.setInt('previewBottomType', previewBottomType.index);
    await prefs.setInt('previewBottomAlign', previewBottomAlign.index);
    await prefs.setInt('previewBottomLogoSize', previewBottomLogoSize.index);

    if ((previewBottomText ?? '').trim().isEmpty) {
      await prefs.remove('previewBottomText');
    } else {
      await prefs.setString('previewBottomText', previewBottomText!.trim());
    }

    if ((previewBottomImagePath ?? '').trim().isEmpty) {
      await prefs.remove('previewBottomImagePath');
    } else {
      await prefs.setString(
        'previewBottomImagePath',
        previewBottomImagePath!.trim(),
      );
    }
  }

  /// ✅ 역할:
  /// - 촬영화면 색상 3종만 따로 저장합니다.
  /// - 이번 작업에서 "색상 설정 화면"은 이 메서드를 호출하는 것이 가장 안전합니다.
  ///
  /// 왜 필요한가?
  /// - 색상 화면은 상단/하단/출력물 설정을 바꾸는 화면이 아닙니다.
  /// - 그런데 saveToPrefs()를 호출해 전체 저장을 해버리면,
  ///   이 화면이 들고 있는 오래된 다른 값이 다시 저장될 위험이 있습니다.
  /// - 따라서 색상 화면에서는 "색상 관련 값만" 저장하는 이 메서드를 쓰는 것이 정답입니다.
  Future<void> savePreviewColorsToPrefs() async {
    final prefs = await SharedPreferences.getInstance();

    await prefs.setInt('cameraBackgroundColor', cameraBackgroundColor);
    await prefs.setInt('cameraFrameColor', cameraFrameColor);
    await prefs.setInt('captureButtonColor', captureButtonColor);
    await prefs.setInt('captureButtonTextColor', captureButtonTextColor);
    await prefs.setInt('frameTextColor', frameTextColor);
    await prefs.setString('captureButtonLabel', captureButtonLabel);

    if ((frameTopText ?? '').trim().isEmpty) {
      await prefs.remove('frameTopText');
    } else {
      await prefs.setString('frameTopText', frameTopText!.trim());
    }

    if ((frameBottomText ?? '').trim().isEmpty) {
      await prefs.remove('frameBottomText');
    } else {
      await prefs.setString('frameBottomText', frameBottomText!.trim());
    }

    await prefs.setInt('frameTopAlign', frameTopAlign.index);
    await prefs.setInt('frameBottomAlign', frameBottomAlign.index);
  }

  /// ✅ 역할:
  /// - 홈 화면(PrinterScreen) 등에서 QR 토글만 바꿀 때 사용하는 부분 저장입니다.
  ///
  /// 신입개발자 포인트:
  /// - 홈 화면은 printTop/previewTop 같은 모든 값을 통째로 바꾸는 곳이 아닙니다.
  /// - 그러니 saveToPrefs()로 전체 저장하면 다른 화면에서 막 저장한 값이 다시 롤백될 수 있습니다.
  /// - QR만 바꾸는 상황에서는 showQr만 저장해야 안전합니다.
  Future<void> saveShowQrToPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('showQr', showQr);
    await prefs.setString('kakaoQrLink', kakaoQrLink);
  }

  /// ✅ 역할: 결제 계좌 정보만 따로 저장
  Future<void> savePaymentInfoToPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('bankName', bankName);
    await prefs.setString('accountNumber', accountNumber);
    await prefs.setString('accountHolder', accountHolder);
    await prefs.setInt('paymentAmount', paymentAmount);
  }

  /// ✅ 역할: 시험운세 모드 On/Off 정보만 저장
  Future<void> saveFortuneModeToPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('useFortuneMode', useFortuneMode);
  }
}