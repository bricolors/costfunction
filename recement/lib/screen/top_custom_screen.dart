// lib/screen/top_custom_screen.dart
// 역할/개요:
//  - 출력물(프린트) "상단" 섹션 커스터마이징 화면.
//  - 텍스트/이미지/미사용 선택 + 정렬 + 로고크기 설정.
//  - ✅ 이번 버전은 "이미지 파일을 앱 폴더로 복사하지 않고",
//    갤러리에서 선택한 이미지의 "경로(picked.path)"만 저장한다.
//
// 신입개발자 설명 포인트:
//  - 왜 경로만 저장? → 가장 단순하고, 파일명 충돌/캐시 문제를 피하기 쉬움.
//  - 단점은? → 경로가 가리키는 파일이 OS/앱/사용자에 의해 사라지면 깨질 수 있음.
//  - 저장은 왜 savePrintTopToPrefs()? → 다른 화면이 전체 저장(saveToPrefs)으로 덮어쓰는 사고를 막기 위해 "부분 저장"을 사용.

import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:camera/camera.dart';

import '../model/printer_config.dart';
import '../screen/bottom_custom_screen.dart';

class TopCustomScreen extends StatefulWidget {
  final List<CameraDescription> cameras;

  const TopCustomScreen({super.key, required this.cameras});

  @override
  State<TopCustomScreen> createState() => _TopCustomScreenState();
}

class _TopCustomScreenState extends State<TopCustomScreen> {
  late PrintConfig _config;
  bool _isLoading = true;

  final TextEditingController _textController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadConfig();
  }

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  /// 역할: 저장된 설정을 로드해서 UI 초기값으로 반영
  Future<void> _loadConfig() async {
    _config = await PrintConfig.loadFromPrefs();
    _textController.text = _config.printTopText ?? '';
    if (!mounted) return;
    setState(() => _isLoading = false);
  }

  /// ✅ 역할: 갤러리 이미지 선택 → "경로"만 저장
  Future<void> _pickImage() async {
    try {
      final picker = ImagePicker();
      final XFile? picked = await picker.pickImage(source: ImageSource.gallery);
      if (picked == null) return; // 사용자가 취소

      // ✅ 경로 저장 방식: picked.path 그대로 저장
      _config.printTopImagePath = picked.path;

      // UX: 이미지를 선택하면 타입을 image로 자동 변경
      _config.printTopType = AttachmentType.image;

      await _config.savePrintTopToPrefs(); // ✅ 상단(printTop)만 저장

      if (!mounted) return;
      setState(() {}); // 미리보기 갱신

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('상단 이미지 경로 저장 완료: ${picked.path}')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('이미지 선택 실패: $e')),
      );
    }
  }

  /// 역할: 상단 이미지 선택 해제(경로 제거)
  Future<void> _clearTopImage() async {
    _config.printTopImagePath = null;

    // UX: 이미지 타입인데 제거하면 none으로 내려주는 게 자연스러움(선택)
    if (_config.printTopType == AttachmentType.image) {
      _config.printTopType = AttachmentType.none;
    }

    await _config.savePrintTopToPrefs();
    if (!mounted) return;
    setState(() {});
  }

  Widget _buildAttachmentSelector() {
    return Column(
      children: [
        RadioListTile<AttachmentType>(
          title: const Text('텍스트 사용'),
          value: AttachmentType.text,
          groupValue: _config.printTopType,
          onChanged: (value) async {
            if (value == null) return;
            setState(() => _config.printTopType = value);
            await _config.savePrintTopToPrefs();
          },
        ),
        RadioListTile<AttachmentType>(
          title: const Text('이미지 사용'),
          value: AttachmentType.image,
          groupValue: _config.printTopType,
          onChanged: (value) async {
            if (value == null) return;
            setState(() => _config.printTopType = value);
            await _config.savePrintTopToPrefs();
          },
        ),
        RadioListTile<AttachmentType>(
          title: const Text('출력 안함'),
          value: AttachmentType.none,
          groupValue: _config.printTopType,
          onChanged: (value) async {
            if (value == null) return;
            setState(() => _config.printTopType = value);
            await _config.savePrintTopToPrefs();
          },
        ),
      ],
    );
  }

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

  Widget _buildAlignmentSelector() {
    return DropdownButton<AlignmentOption>(
      value: _config.printTopAlign,
      onChanged: (value) async {
        if (value == null) return;
        setState(() => _config.printTopAlign = value);
        await _config.savePrintTopToPrefs();
      },
      items: AlignmentOption.values
          .map((a) => DropdownMenuItem(value: a, child: Text(_alignmentLabel(a))))
          .toList(),
    );
  }

  String _logoSizeLabel(LogoSizeOption size) {
    switch (size) {
      case LogoSizeOption.small:
        return '작게';
      case LogoSizeOption.medium:
        return '보통';
      case LogoSizeOption.large:
        return '크게';
    }
  }

  Widget _buildLogoSizeSelector() {
    return DropdownButton<LogoSizeOption>(
      value: _config.printTopLogoSize,
      onChanged: (value) async {
        if (value == null) return;
        setState(() => _config.printTopLogoSize = value);
        await _config.savePrintTopToPrefs();
      },
      items: LogoSizeOption.values
          .map((s) => DropdownMenuItem(value: s, child: Text(_logoSizeLabel(s))))
          .toList(),
    );
  }

  /// 역할: 다음(하단 설정)으로 이동
  Future<void> _goToBottomScreen() async {
    // 텍스트 타입이면 텍스트 저장
    if (_config.printTopType == AttachmentType.text) {
      _config.printTopText = _textController.text;
      await _config.savePrintTopToPrefs();
    } else {
      // 타입이 텍스트가 아니면 찌꺼기 제거(선택)
      _config.printTopText = null;
      await _config.savePrintTopToPrefs();
    }

    // 이미지 타입이면 파일 존재 확인
    if (_config.printTopType == AttachmentType.image) {
      final p = (_config.printTopImagePath ?? '').trim();
      if (p.isEmpty || !File(p).existsSync()) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('이미지 경로가 유효하지 않습니다. 다시 선택해주세요.')),
        );
        return;
      }
    }

    if (!mounted) return;
    await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => BottomCustomScreen(cameras: widget.cameras)),
    );

    // 하단 다녀오면 혹시 값이 바뀌었을 수 있으니 다시 로드(안전)
    await _loadConfig();
  }

  Widget _buildTopImagePreview() {
    final path = (_config.printTopImagePath ?? '').trim();

    if (path.isEmpty) {
      return const Text('선택된 상단 이미지가 없습니다.', style: TextStyle(color: Colors.grey));
    }

    final file = File(path);
    if (!file.existsSync()) {
      return const Text('상단 이미지 파일이 존재하지 않습니다(삭제/이동되었을 수 있어요).',
          style: TextStyle(color: Colors.red));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('현재 상단 이미지 미리보기'),
        const SizedBox(height: 8),
        Image.file(file, height: 120, fit: BoxFit.contain,
            errorBuilder: (_, __, ___) => const Text('이미지 로드 실패')),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: Text(path,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, color: Colors.black54)),
            ),
            TextButton.icon(
              onPressed: _clearTopImage,
              icon: const Icon(Icons.clear),
              label: const Text('제거'),
            ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return Scaffold(
      appBar: AppBar(title: const Text('상단 커스터마이징(출력물)')),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('출력 형태 선택'),
            _buildAttachmentSelector(),
            const SizedBox(height: 20),

            const Text('정렬 / 크기 선택'),
            Row(
              children: [
                Expanded(child: _buildAlignmentSelector()),
                const SizedBox(width: 16),
                _buildLogoSizeSelector(),
              ],
            ),
            const SizedBox(height: 20),

            if (_config.printTopType == AttachmentType.text)
              TextField(
                controller: _textController,
                decoration: const InputDecoration(labelText: '텍스트 입력'),
              ),

            if (_config.printTopType == AttachmentType.image) ...[
              ElevatedButton(onPressed: _pickImage, child: const Text('이미지 선택')),
              const SizedBox(height: 12),
              _buildTopImagePreview(),
            ],

            const Spacer(),

            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _goToBottomScreen,
                child: const Text('다음(하단 설정)'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}