// lib/screen/preview_color_custom_screen.dart
//
// 역할/개요:
// - 촬영화면 커스터마이징 흐름의 마지막 단계인 "색상 설정" 화면입니다.
// - 사용자는 이 화면에서 아래 3가지 색상을 각각 설정할 수 있습니다.
//   1) 촬영화면 전체 배경색
//   2) 촬영 버튼 배경색
//   3) 촬영 버튼 글자색
//
// 이번 수정 목표:
// - 지금 화면이 전체적으로 조금 크게 보이기 때문에,
//   실제 참고 사진처럼 "조금 더 타이트하고 컴팩트한 비율"로 맞춥니다.
// - 특히 아래 요소들을 줄입니다.
//   * 헤더 높이
//   * 카드 패딩
//   * 카드 제목 글자 크기
//   * 프리뷰 안쪽 요소 높이
//   * 하단 버튼 높이
//   * 오른쪽 설정 패널 내부 여백
//
// 중요한 UI 구조:
// - 항상 2열 구조를 유지합니다.
//   * 왼쪽 1열: 촬영화면 프리뷰
//   * 오른쪽 2열: 색상 설정 패널
// - 오른쪽 설정 패널만 스크롤되도록 유지합니다.
//
// 신입개발자 포인트:
// - "크기만 줄이는 수정"처럼 보여도,
//   화면 전체에서 패딩 / radius / text size / component height 를 같이 줄여야
//   비율이 자연스럽게 보입니다.
// - 텍스트만 줄이면 비어 보이고,
//   박스만 줄이면 눌리는 느낌이 나므로 전체 톤을 같이 줄이는 것이 중요합니다.

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';

import '../model/printer_config.dart';

class PreviewColorCustomScreen extends StatefulWidget {
  /// 역할:
  /// - 저장 완료 후 CameraScreen으로 돌아갈 때 다시 전달할 카메라 목록입니다.
  final List<CameraDescription> cameras;

  const PreviewColorCustomScreen({
    super.key,
    required this.cameras,
  });

  @override
  State<PreviewColorCustomScreen> createState() =>
      _PreviewColorCustomScreenState();
}

class _PreviewColorCustomScreenState extends State<PreviewColorCustomScreen> {
  /// 역할:
  /// - SharedPreferences에서 불러온 전체 설정 객체입니다.
  /// - 이 화면에서는 색상 관련 값만 수정합니다.
  late PrintConfig _config;

  /// 역할:
  /// - 설정 로딩 중인지 여부입니다.
  bool _isLoading = true;

  // ===========================================================================
  // 드롭다운 열림/닫힘 상태
  // ===========================================================================

  bool _isBackgroundExpanded = true;
  bool _isButtonBgExpanded = false;
  bool _isButtonTextExpanded = false;

  // ===========================================================================
  // 현재 편집 중인 색상 상태
  // ===========================================================================

  late Color _editingBackgroundColor;
  late Color _editingButtonBgColor;
  late Color _editingButtonTextColor;

  @override
  void initState() {
    super.initState();
    _loadConfig();
  }

  /// 역할:
  /// - 저장되어 있던 설정을 읽어와 현재 화면 편집 상태에 반영합니다.
  Future<void> _loadConfig() async {
    _config = await PrintConfig.loadFromPrefs();

    _editingBackgroundColor = Color(_config.cameraBackgroundColor);
    _editingButtonBgColor = Color(_config.captureButtonColor);
    _editingButtonTextColor = Color(_config.captureButtonTextColor);

    setState(() {
      _isLoading = false;
    });
  }

  // ===========================================================================
  // 저장 / 뒤로가기
  // ===========================================================================

  /// 역할:
  /// - 색상 관련 값만 부분 저장합니다.
  /// - 이 화면은 색상만 수정하는 화면이므로 전체 저장이 아니라 부분 저장이 안전합니다.
  Future<void> _saveAndFinish() async {
    await _config.savePreviewColorsToPrefs();

    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('촬영화면 색상 설정이 저장되었습니다.'),
      ),
    );

    Navigator.pushNamedAndRemoveUntil(
      context,
      '/camera',
      (route) => false,
    );
  }

  /// 역할:
  /// - 현재 화면만 닫고 이전 단계로 돌아갑니다.
  void _goBack() {
    Navigator.pop(context);
  }

  // ===========================================================================
  // 섹션 토글
  // ===========================================================================

  /// 역할:
  /// - 섹션 하나를 열고 닫습니다.
  /// - 하나를 열면 나머지는 닫아서 오른쪽 패널 길이가 과하게 커지지 않게 합니다.
  void _toggleSection(_ColorSectionType type) {
    setState(() {
      if (type == _ColorSectionType.background) {
        _isBackgroundExpanded = !_isBackgroundExpanded;
        if (_isBackgroundExpanded) {
          _isButtonBgExpanded = false;
          _isButtonTextExpanded = false;
        }
      } else if (type == _ColorSectionType.buttonBackground) {
        _isButtonBgExpanded = !_isButtonBgExpanded;
        if (_isButtonBgExpanded) {
          _isBackgroundExpanded = false;
          _isButtonTextExpanded = false;
        }
      } else {
        _isButtonTextExpanded = !_isButtonTextExpanded;
        if (_isButtonTextExpanded) {
          _isBackgroundExpanded = false;
          _isButtonBgExpanded = false;
        }
      }
    });
  }

  // ===========================================================================
  // 색상 변경
  // ===========================================================================

  /// 역할:
  /// - 촬영화면 전체 배경색을 변경합니다.
  /// - 프레임 배경 톤도 같이 맞춰주기 위해 cameraFrameColor도 함께 바꿉니다.
  void _setBackgroundColor(Color color) {
    setState(() {
      _editingBackgroundColor = color;
      _config.cameraBackgroundColor = color.value;
      _config.cameraFrameColor = color.value;
    });
  }

  /// 역할:
  /// - 촬영 버튼 배경색을 변경합니다.
  void _setButtonBackgroundColor(Color color) {
    setState(() {
      _editingButtonBgColor = color;
      _config.captureButtonColor = color.value;
    });
  }

  /// 역할:
  /// - 촬영 버튼 글자색을 변경합니다.
  void _setButtonTextColor(Color color) {
    setState(() {
      _editingButtonTextColor = color;
      _config.captureButtonTextColor = color.value;
    });
  }

  // ===========================================================================
  // 공통 UI 유틸
  // ===========================================================================

  /// 역할:
  /// - 버튼 라벨이 비었으면 기본 문구를 반환합니다.
  String _safeButtonLabel() {
    final label = _config.captureButtonLabel.trim();
    return label.isEmpty ? 'Get Photo!' : label;
  }

  /// 역할:
  /// - 배경색에 따라 대비가 잘 나오는 글자색을 자동 선택합니다.
  Color _bestContrastColor(Color background) {
    final brightness = ThemeData.estimateBrightnessForColor(background);
    return brightness == Brightness.dark ? Colors.white : Colors.black;
  }

  /// 역할:
  /// - 현재 선택된 색상을 길쭉한 막대로 보여줍니다.
  Widget _buildCurrentColorBar(Color color) {
    return Container(
      width: double.infinity,
      height: 24,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.black12),
      ),
    );
  }

  // ===========================================================================
  // RGB 슬라이더
  // ===========================================================================

  /// 역할:
  /// - RGB 채널 하나를 조절하는 공통 슬라이더 UI입니다.
  Widget _buildRgbSlider({
    required String channelName,
    required int value,
    required Color activeColor,
    required ValueChanged<double> onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          SizedBox(
            width: 46,
            child: Text(
              channelName,
              style: const TextStyle(
                fontSize: 11,
                color: Colors.black54,
              ),
            ),
          ),
          Expanded(
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 3,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
              ),
              child: Slider(
                value: value.toDouble(),
                min: 0,
                max: 255,
                activeColor: activeColor,
                inactiveColor: Colors.grey.shade300,
                onChanged: onChanged,
              ),
            ),
          ),
          Container(
            width: 56,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.black12),
            ),
            child: Text(
              '$value',
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // 색상 편집기
  // ===========================================================================

  /// 역할:
  /// - 색상 하나를 편집하는 UI입니다.
  /// - 프리셋 색상 버튼 + RGB 슬라이더 조합입니다.
  Widget _buildColorEditor({
    required Color currentColor,
    required ValueChanged<Color> onColorChanged,
  }) {
    final presetColors = <Color>[
      Colors.black,
      Colors.white,
      Colors.grey,
      Colors.red,
      Colors.orange,
      Colors.yellow,
      Colors.green,
      Colors.blue,
      Colors.purple,
      Colors.pink,
      Colors.brown,
      Colors.teal,
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: presetColors.map((color) {
            final isSelected = color.value == currentColor.value;

            return GestureDetector(
              onTap: () => onColorChanged(color),
              child: Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: color,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: isSelected ? Colors.black : Colors.black26,
                    width: isSelected ? 2.5 : 1.2,
                  ),
                  boxShadow: const [
                    BoxShadow(
                      blurRadius: 3,
                      offset: Offset(0, 1),
                      color: Colors.black12,
                    ),
                  ],
                ),
                child: isSelected
                    ? Icon(
                        Icons.check,
                        color: _bestContrastColor(color),
                        size: 18,
                      )
                    : null,
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 14),
        _buildRgbSlider(
          channelName: 'Red',
          value: currentColor.red,
          activeColor: Colors.redAccent,
          onChanged: (value) {
            onColorChanged(currentColor.withRed(value.round()));
          },
        ),
        _buildRgbSlider(
          channelName: 'Green',
          value: currentColor.green,
          activeColor: Colors.green,
          onChanged: (value) {
            onColorChanged(currentColor.withGreen(value.round()));
          },
        ),
        _buildRgbSlider(
          channelName: 'Blue',
          value: currentColor.blue,
          activeColor: Colors.blue,
          onChanged: (value) {
            onColorChanged(currentColor.withBlue(value.round()));
          },
        ),
      ],
    );
  }

  // ===========================================================================
  // 드롭다운 카드
  // ===========================================================================

  /// 역할:
  /// - 접기/펼치기 가능한 설정 카드 하나를 그립니다.
  /// - 지금 수정의 핵심은 제목/여백/아이콘 크기를 줄여서
  ///   참고 사진처럼 조금 더 촘촘한 비율을 만드는 것입니다.
  Widget _buildExpandableColorCard({
    required String title,
    required bool isExpanded,
    required Color currentColor,
    required VoidCallback onTapHeader,
    required Widget editor,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFF2F2F2),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            onTap: onTapHeader,
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        height: 1.2,
                      ),
                    ),
                  ),
                  Icon(
                    isExpanded
                        ? Icons.keyboard_arrow_up
                        : Icons.keyboard_arrow_down,
                    size: 24,
                    color: Colors.black87,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          const Text(
            '현재 설정색상',
            style: TextStyle(
              fontSize: 11,
              color: Colors.black54,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          _buildCurrentColorBar(currentColor),
          if (isExpanded) ...[
            const SizedBox(height: 14),
            const Divider(height: 1),
            const SizedBox(height: 14),
            editor,
          ],
        ],
      ),
    );
  }

  // ===========================================================================
  // 왼쪽 프리뷰 패널
  // ===========================================================================

  /// 역할:
  /// - 왼쪽 프리뷰 영역을 그립니다.
  /// - 사진처럼 보이도록 전체 패딩/텍스트/버튼 높이를 줄였습니다.
  Widget _buildPreviewPanel() {
    final backgroundColor = Color(_config.cameraBackgroundColor);
    final buttonBackgroundColor = Color(_config.captureButtonColor);
    final buttonTextColor = Color(_config.captureButtonTextColor);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFF2F2F2),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '촬영화면 프리뷰',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 14),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: backgroundColor,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.black12),
            ),
            child: Column(
              children: [
                Container(
                  height: 30,
                  width: double.infinity,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: const Text(
                    '프레임 커스텀 가능 영역',
                    style: TextStyle(
                      fontSize: 10,
                      color: Colors.black54,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                AspectRatio(
                  aspectRatio: 1,
                  child: Container(
                    decoration: BoxDecoration(
                      color: Colors.black12,
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: Colors.white24),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      '카메라 프리뷰 영역',
                      style: TextStyle(
                        fontSize: 14,
                        color: _bestContrastColor(backgroundColor).withOpacity(
                          0.82,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Container(
                  height: 38,
                  width: double.infinity,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: const Text(
                    '프레임 커스텀 가능 영역',
                    style: TextStyle(
                      fontSize: 10,
                      color: Colors.black54,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  height: 84,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: buttonBackgroundColor,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    _safeButtonLabel(),
                    style: TextStyle(
                      color: buttonTextColor,
                      fontSize: 20,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // 오른쪽 설정 패널 내용
  // ===========================================================================

  /// 역할:
  /// - 오른쪽 컬럼 안에 들어갈 설정 카드들만 묶어서 반환합니다.
  Widget _buildSettingsPanelContent() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildExpandableColorCard(
          title: '촬영화면 배경 색상',
          isExpanded: _isBackgroundExpanded,
          currentColor: _editingBackgroundColor,
          onTapHeader: () => _toggleSection(_ColorSectionType.background),
          editor: _buildColorEditor(
            currentColor: _editingBackgroundColor,
            onColorChanged: _setBackgroundColor,
          ),
        ),
        const SizedBox(height: 12),
        _buildExpandableColorCard(
          title: '버튼 배경 색상',
          isExpanded: _isButtonBgExpanded,
          currentColor: _editingButtonBgColor,
          onTapHeader: () =>
              _toggleSection(_ColorSectionType.buttonBackground),
          editor: _buildColorEditor(
            currentColor: _editingButtonBgColor,
            onColorChanged: _setButtonBackgroundColor,
          ),
        ),
        const SizedBox(height: 12),
        _buildExpandableColorCard(
          title: '버튼 글자 색상',
          isExpanded: _isButtonTextExpanded,
          currentColor: _editingButtonTextColor,
          onTapHeader: () => _toggleSection(_ColorSectionType.buttonText),
          editor: _buildColorEditor(
            currentColor: _editingButtonTextColor,
            onColorChanged: _setButtonTextColor,
          ),
        ),
      ],
    );
  }

  // ===========================================================================
  // 상단 헤더
  // ===========================================================================

  /// 역할:
  /// - 상단 제목/뒤로가기 헤더를 그립니다.
  /// - 사진처럼 헤더 높이를 낮추고 글자를 조금 작게 했습니다.
  Widget _buildHeader() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      decoration: BoxDecoration(
        color: const Color(0xFFF6F6F6),
        borderRadius: BorderRadius.circular(18),
        boxShadow: const [
          BoxShadow(
            blurRadius: 10,
            offset: Offset(0, 4),
            color: Colors.black12,
          ),
        ],
      ),
      child: Row(
        children: [
          IconButton(
            onPressed: _goBack,
            icon: const Icon(
              Icons.arrow_back,
              size: 28,
              color: Colors.black,
            ),
          ),
          const Expanded(
            child: Center(
              child: Text(
                '화면 색상 설정',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
          const SizedBox(width: 40),
        ],
      ),
    );
  }

  // ===========================================================================
  // 하단 버튼 영역
  // ===========================================================================

  /// 역할:
  /// - 하단 액션 버튼 2개를 2열로 배치합니다.
  /// - 버튼 높이도 사진처럼 조금 낮췄습니다.
  Widget _buildBottomActions() {
    return Row(
      children: [
        Expanded(
          child: SizedBox(
            height: 74,
            child: ElevatedButton(
              onPressed: _goBack,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFF6F6F6),
                foregroundColor: Colors.black,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                ),
              ),
              child: const Text(
                '뒤로',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: SizedBox(
            height: 74,
            child: ElevatedButton(
              onPressed: _saveAndFinish,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFF6F6F6),
                foregroundColor: Colors.black,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                ),
              ),
              child: const Text(
                '저장 완료',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  // ===========================================================================
  // build
  // ===========================================================================

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(
        body: Center(
          child: CircularProgressIndicator(),
        ),
      );
    }

    return Scaffold(
      backgroundColor: const Color(0xFF2F2F2F),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            return Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  _buildHeader(),
                  const SizedBox(height: 16),
                  Expanded(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          flex: 58,
                          child: _buildPreviewPanel(),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          flex: 42,
                          child: Container(
                            decoration: BoxDecoration(
                              color: const Color(0xFFF2F2F2),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(20),
                              child: Scrollbar(
                                thumbVisibility: true,
                                child: SingleChildScrollView(
                                  padding: const EdgeInsets.fromLTRB(
                                    16,
                                    16,
                                    16,
                                    20,
                                  ),
                                  child: _buildSettingsPanelContent(),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  _buildBottomActions(),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

/// 역할:
/// - 어떤 설정 섹션을 여닫는지 구분하기 위한 내부 enum 입니다.
enum _ColorSectionType {
  background,
  buttonBackground,
  buttonText,
}