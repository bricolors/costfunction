// lib/screen/preview_bottom_custom_screen.dart
//
// 역할/개요:
// - "촬영화면 커스터마이징" 흐름에서 하단 영역 설정을 담당하는 화면입니다.
// - 사용자는 이 화면에서 촬영화면 하단에
//   1) 텍스트를 넣을지
//   2) 이미지를 넣을지
//   3) 아무것도 출력하지 않을지
//   를 선택할 수 있습니다.
// - 또한 하단 요소의 정렬(왼쪽/가운데/오른쪽)도 설정할 수 있습니다.
//
// 이 화면이 중요한 이유:
// - 지금 원하는 UX 흐름이 "상단 → 하단 → 색상"이기 때문입니다.
// - 따라서 이 화면은 촬영화면 하단 설정을 끝낸 뒤,
//   바로 색상 설정 화면(PreviewColorCustomScreen)으로 넘어가는 중간 단계 역할을 합니다.
//
// 저장 방식에서 중요한 포인트:
// - 이 화면은 previewBottom 관련 값만 바꾸는 화면입니다.
// - 따라서 전체 저장(saveToPrefs)을 호출하지 않고,
//   반드시 부분 저장 메서드(savePreviewBottomToPrefs)를 호출해야 안전합니다.
// - 그래야 다른 화면에서 바꿔 둔 상단/출력물/QR 설정값을 덮어쓰지 않습니다.
//
// 신입개발자 포인트:
// - "한 화면 = 한 역할" 구조는 유지보수할 때 훨씬 좋습니다.
// - 이 화면은 previewBottom만 책임지고, 색상은 다음 화면으로 넘깁니다.
// - 지금 단계에서 역할을 섞지 않는 것이 가장 중요합니다.

import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../model/printer_config.dart';
import 'preview_color_custom_screen.dart';

class PreviewBottomCustomScreen extends StatefulWidget {
  /// 역할:
  /// - 다음 화면(색상 설정 화면)이나 카메라 화면으로 이동할 때
  ///   카메라 목록을 다시 넘겨주기 위해 보관하는 값입니다.
  final List<CameraDescription> cameras;

  const PreviewBottomCustomScreen({super.key, required this.cameras});

  @override
  State<PreviewBottomCustomScreen> createState() =>
      _PreviewBottomCustomScreenState();
}

class _PreviewBottomCustomScreenState extends State<PreviewBottomCustomScreen> {
  /// 역할:
  /// - SharedPreferences에서 불러온 전체 설정 객체입니다.
  /// - 이 화면에서는 그중 previewBottom 관련 값만 수정합니다.
  late PrintConfig _config;

  /// 역할:
  /// - 설정을 아직 읽어오는 중인지 여부를 나타냅니다.
  /// - true면 로딩 표시,
  /// - false가 되면 실제 설정 UI를 보여줍니다.
  bool _isLoading = true;

  /// 역할:
  /// - 사용자가 "텍스트 사용"을 선택했을 때 입력하는 하단 문구를 관리합니다.
  final TextEditingController _textController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadConfig();
  }

  @override
  void dispose() {
    // 역할:
    // - TextEditingController는 StatefulWidget에서 직접 생성했으므로
    //   화면이 사라질 때 메모리 정리를 위해 dispose()를 호출해야 합니다.
    _textController.dispose();
    super.dispose();
  }

  /// 역할:
  /// - SharedPreferences에 저장된 현재 설정을 읽어와
  ///   화면 상태(_config)에 반영합니다.
  ///
  /// 왜 필요한가?
  /// - 사용자가 예전에 저장한 하단 설정이 있다면,
  ///   다시 들어왔을 때 그 값이 그대로 보여야 UX가 자연스럽습니다.
  Future<void> _loadConfig() async {
    _config = await PrintConfig.loadFromPrefs();

    // 역할:
    // - 저장되어 있던 preview 하단 텍스트가 있으면 입력창에 미리 채워줍니다.
    _textController.text = _config.previewBottomText ?? '';

    setState(() {
      _isLoading = false;
    });
  }

  /// 역할:
  /// - 앱 전용 커스텀 이미지 저장 폴더를 반환합니다.
  /// - 촬영화면 하단에 사용할 이미지를 갤러리에서 고른 뒤,
  ///   앱이 계속 재사용할 수 있도록 고정 경로에 저장합니다.
  ///
  /// 왜 이렇게 하는가?
  /// - 갤러리에서 고른 원본 경로는 환경에 따라 달라질 수 있습니다.
  /// - 그래서 앱에서 항상 같은 경로로 접근 가능한 위치에 복사해 두는 것이 안정적입니다.
  Future<Directory> _getCustomImageDir() async {
    final baseDir = Directory('/storage/emulated/0/Pictures/MyApp/custom');
    final customDir = Directory(baseDir.path);

    if (!await customDir.exists()) {
      await customDir.create(recursive: true);
    }

    return customDir;
  }

  /// 역할:
  /// - 바이트 배열 형태의 이미지를 앱 전용 폴더에 파일로 저장합니다.
  ///
  /// fileName 예시:
  /// - preview_bottom_test.png
  ///
  /// bytes:
  /// - image_picker로 읽어온 실제 이미지 데이터
  Future<File> _saveImageToCustomDir(String fileName, List<int> bytes) async {
    final dir = await _getCustomImageDir();
    final file = File('${dir.path}/$fileName');
    return await file.writeAsBytes(bytes, flush: true);
  }

  /// 역할:
  /// - 갤러리에서 이미지를 고른 뒤,
  ///   촬영화면 하단용 이미지로 저장하고 경로를 _config에 반영합니다.
  ///
  /// 동작 순서:
  /// 1) 갤러리 열기
  /// 2) 사용자가 이미지 선택
  /// 3) 앱 전용 폴더에 저장
  /// 4) 저장된 파일 경로를 previewBottomImagePath에 넣기
  Future<void> _pickImage() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(source: ImageSource.gallery);

    if (picked == null) return;

    final imgBytes = await picked.readAsBytes();
    final savedFile = await _saveImageToCustomDir(
      'preview_bottom_test.png',
      imgBytes,
    );

    setState(() {
      _config.previewBottomImagePath = savedFile.path;
    });
  }

  /// 역할:
  /// - 현재 화면에서 입력/선택한 값을 _config에 반영합니다.
  ///
  /// 왜 분리했는가?
  /// - 저장 직전마다 텍스트 입력값을 _config에 넣는 로직이 반복될 수 있어서,
  ///   한 곳으로 모아두면 코드가 읽기 쉬워지고 실수도 줄어듭니다.
  void _applyFormValuesToConfig() {
    // 역할:
    // - "텍스트 사용"인 경우에만 입력창 값을 실제 설정값에 반영합니다.
    if (_config.previewBottomType == AttachmentType.text) {
      _config.previewBottomText = _textController.text.trim();
    } else {
      // 역할:
      // - 텍스트 모드가 아니라면 이전에 남아 있던 문자열이
      //   잘못 저장되지 않도록 null 처리합니다.
      _config.previewBottomText = null;
    }

    // 역할:
    // - 이미지 모드가 아니라면 이전 이미지 경로가 남아 있더라도
    //   현재 모드와 충돌하지 않게 그대로 둬도 되지만,
    //   저장 의미를 더 명확히 하려면 필요 시 null 처리할 수 있습니다.
    // - 지금은 "다시 이미지 모드로 바꿨을 때 마지막 선택 이미지 재사용"이 가능하도록
    //   일부러 null 처리하지 않습니다.
  }

  /// 역할:
  /// - previewBottom 관련 값만 부분 저장한 뒤,
  ///   다음 단계인 색상 설정 화면으로 이동합니다.
  ///
  /// 왜 전체 저장을 안 하는가?
  /// - 이 화면은 previewBottom만 수정하는 화면이기 때문입니다.
  /// - saveToPrefs()를 호출하면 오래된 다른 값으로 상단/출력물 설정이
  ///   덮어써질 위험이 있으므로 savePreviewBottomToPrefs()만 호출합니다.
  Future<void> _goToNextStep() async {
    _applyFormValuesToConfig();

    // 역할:
    // - 현재 화면에서 수정한 "촬영화면 하단 설정"만 저장합니다.
    await _config.savePreviewBottomToPrefs();

    if (!mounted) return;

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PreviewColorCustomScreen(cameras: widget.cameras),
      ),
    );
  }

  /// 역할:
  /// - 사용자가 텍스트/이미지/출력안함 중 하나를 선택하는 UI를 만듭니다.
  ///
  /// 현재는 RadioListTile을 사용했습니다.
  /// 이유:
  /// - 한 번에 하나만 선택해야 하는 옵션이라 Radio 계열이 직관적입니다.
  Widget _buildAttachmentSelector() {
    return Column(
      children: [
        RadioListTile<AttachmentType>(
          title: const Text('텍스트 사용'),
          value: AttachmentType.text,
          groupValue: _config.previewBottomType,
          onChanged: (value) {
            if (value == null) return;

            setState(() {
              _config.previewBottomType = value;
            });
          },
        ),
        RadioListTile<AttachmentType>(
          title: const Text('이미지 사용'),
          value: AttachmentType.image,
          groupValue: _config.previewBottomType,
          onChanged: (value) {
            if (value == null) return;

            setState(() {
              _config.previewBottomType = value;
            });
          },
        ),
        RadioListTile<AttachmentType>(
          title: const Text('출력 안함'),
          value: AttachmentType.none,
          groupValue: _config.previewBottomType,
          onChanged: (value) {
            if (value == null) return;

            setState(() {
              _config.previewBottomType = value;
            });
          },
        ),
      ],
    );
  }

  /// 역할:
  /// - 정렬 방향(왼쪽/가운데/오른쪽)을 고르는 드롭다운 UI입니다.
  ///
  /// 왜 드롭다운으로 했는가?
  /// - 정렬 옵션은 3개뿐이고,
  /// - 수직 공간을 과하게 차지하지 않으면서도 현재 선택값을 깔끔하게 보여주기 좋기 때문입니다.
  Widget _buildAlignmentSelector() {
    return DropdownButton<AlignmentOption>(
      value: _config.previewBottomAlign,
      isExpanded: true,
      onChanged: (value) {
        if (value == null) return;

        setState(() {
          _config.previewBottomAlign = value;
        });
      },
      items: AlignmentOption.values.map((align) {
        return DropdownMenuItem<AlignmentOption>(
          value: align,
          child: Text(_alignmentLabel(align)),
        );
      }).toList(),
    );
  }

  /// 역할:
  /// - enum 값을 사용자에게 보여줄 한글 문자열로 바꿔줍니다.
  String _alignmentLabel(AlignmentOption align) {
    switch (align) {
      case AlignmentOption.left:
        return '왼쪽 정렬';
      case AlignmentOption.center:
        return '가운데 정렬';
      case AlignmentOption.right:
        return '오른쪽 정렬';
    }
  }

  /// 역할:
  /// - 현재 선택된 하단 설정을 간단하게 미리 보여주는 카드입니다.
  ///
  /// 왜 필요한가?
  /// - 사용자는 "텍스트를 넣었을 때 / 이미지를 넣었을 때 / 출력 안 할 때"
  ///   결과가 어떻게 될지 즉시 확인하고 싶어합니다.
  /// - 실제 카메라 화면 전체를 그대로 재현할 필요는 없지만,
  ///   하단 영역이 어떤 상태인지 감을 잡을 수 있게 도와줍니다.
  Widget _buildPreviewCard() {
    Widget previewContent;

    switch (_config.previewBottomType) {
      case AttachmentType.text:
        previewContent = Text(
          _textController.text.trim().isEmpty ? '하단 텍스트 미리보기' : _textController.text.trim(),
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
          textAlign: _toTextAlign(_config.previewBottomAlign),
        );
        break;

      case AttachmentType.image:
        if ((_config.previewBottomImagePath ?? '').trim().isNotEmpty &&
            File(_config.previewBottomImagePath!).existsSync()) {
          previewContent = Image.file(
            File(_config.previewBottomImagePath!),
            height: 60,
            fit: BoxFit.contain,
          );
        } else {
          previewContent = const Text(
            '선택된 이미지가 없습니다.',
            style: TextStyle(fontSize: 16, color: Colors.black54),
          );
        }
        break;

      case AttachmentType.none:
        previewContent = const Text(
          '하단 출력 안함',
          style: TextStyle(fontSize: 16, color: Colors.black54),
        );
        break;
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.grey.shade100,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.black12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            '하단 미리보기',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 16),
          Container(
            height: 120,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.black12),
            ),
            alignment: _toBoxAlignment(_config.previewBottomAlign),
            child: previewContent,
          ),
        ],
      ),
    );
  }

  /// 역할:
  /// - AlignmentOption을 TextAlign으로 변환합니다.
  /// - 텍스트 정렬 표시에 사용합니다.
  TextAlign _toTextAlign(AlignmentOption align) {
    switch (align) {
      case AlignmentOption.left:
        return TextAlign.left;
      case AlignmentOption.center:
        return TextAlign.center;
      case AlignmentOption.right:
        return TextAlign.right;
    }
  }

  /// 역할:
  /// - AlignmentOption을 박스 내부 정렬(Alignment)로 변환합니다.
  /// - 이미지/텍스트 미리보기 정렬에 사용합니다.
  Alignment _toBoxAlignment(AlignmentOption align) {
    switch (align) {
      case AlignmentOption.left:
        return Alignment.centerLeft;
      case AlignmentOption.center:
        return Alignment.center;
      case AlignmentOption.right:
        return Alignment.centerRight;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      // 역할:
      // - SharedPreferences에서 설정을 읽는 동안 잠깐 로딩 표시를 보여줍니다.
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('촬영화면 하단 설정'),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20.0),

          // 역할:
          // - 설정 항목이 길어질 수 있으므로 스크롤 가능하게 감쌉니다.
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '촬영화면 하단에 들어갈 요소를 설정합니다.',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  '이 단계가 끝나면 다음으로 색상 설정 화면으로 이동합니다.',
                  style: TextStyle(fontSize: 14, color: Colors.black54),
                ),
                const SizedBox(height: 24),

                const Text(
                  '출력 형태 선택',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                _buildAttachmentSelector(),
                const SizedBox(height: 20),

                const Text(
                  '정렬 선택',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                _buildAlignmentSelector(),
                const SizedBox(height: 20),

                if (_config.previewBottomType == AttachmentType.text) ...[
                  TextField(
                    controller: _textController,
                    decoration: const InputDecoration(
                      labelText: '하단 텍스트 입력',
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (_) {
                      // 역할:
                      // - 사용자가 입력할 때마다 미리보기가 즉시 반영되도록 setState 호출
                      setState(() {});
                    },
                  ),
                  const SizedBox(height: 20),
                ],

                if (_config.previewBottomType == AttachmentType.image) ...[
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton(
                      onPressed: _pickImage,
                      child: const Text('하단 이미지 선택'),
                    ),
                  ),
                  const SizedBox(height: 12),

                  if ((_config.previewBottomImagePath ?? '').trim().isNotEmpty)
                    Text(
                      '선택된 이미지: ${_config.previewBottomImagePath}',
                      style: const TextStyle(
                        fontSize: 13,
                        color: Colors.black54,
                      ),
                    ),
                  const SizedBox(height: 20),
                ],

                _buildPreviewCard(),
                const SizedBox(height: 32),

                SizedBox(
                  width: double.infinity,
                  height: 54,
                  child: ElevatedButton(
                    onPressed: _goToNextStep,
                    child: const Text(
                      '다음',
                      style: TextStyle(fontSize: 18),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}