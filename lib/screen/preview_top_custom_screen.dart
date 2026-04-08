// lib/screen/preview_top_custom_screen.dart
// 역할/개요:
//  - 촬영화면(프리뷰) 상단 커스터마이징 화면
//  - ✅ 이미지 선택 시 "경로(picked.path)"만 저장한다.
//  - 저장은 savePreviewTopToPrefs()로 "부분 저장"한다.
//  - (중요) savePreviewTopToPrefs는 반드시 "괄호()"로 호출해야 저장이 실행된다.

import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:camera/camera.dart';

import '../model/printer_config.dart';
import 'preview_bottom_custom_screen.dart';

class PreviewTopCustomScreen extends StatefulWidget {
  final List<CameraDescription> cameras;
  const PreviewTopCustomScreen({super.key, required this.cameras});

  @override
  State<PreviewTopCustomScreen> createState() => _PreviewTopCustomScreenState();
}

class _PreviewTopCustomScreenState extends State<PreviewTopCustomScreen> {
  late PrintConfig _config;
  bool _loading = true;
  final TextEditingController _textController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    _config = await PrintConfig.loadFromPrefs();
    _textController.text = _config.previewTopText ?? '';
    if (!mounted) return;
    setState(() => _loading = false);
  }

  /// ✅ 역할: 갤러리에서 이미지 선택 → 경로 저장(복사 저장 X)
  Future<void> _pickImage() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(source: ImageSource.gallery);
    if (picked == null) return;

    setState(() {
      _config.previewTopImagePath = picked.path;
      _config.previewTopType = AttachmentType.image; // UX: 자동 전환
    });
    await _config.savePreviewTopToPrefs(); // ✅ 상단(previewTop)만 저장
  }

  Future<void> _goNext() async {
    if (_config.previewTopType == AttachmentType.text) {
      _config.previewTopText = _textController.text;
    } else {
      _config.previewTopText = null;
    }

    if (_config.previewTopType != AttachmentType.image) {
      _config.previewTopImagePath = null;
    }

    await _config.savePreviewTopToPrefs(); // ✅ 괄호 필수!

    if (!mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => PreviewBottomCustomScreen(cameras: widget.cameras)),
    );
  }

  Widget _buildTypeSelector() {
    return Column(
      children: [
        RadioListTile<AttachmentType>(
          title: const Text('텍스트'),
          value: AttachmentType.text,
          groupValue: _config.previewTopType,
          onChanged: (v) => setState(() => _config.previewTopType = v!),
        ),
        RadioListTile<AttachmentType>(
          title: const Text('이미지'),
          value: AttachmentType.image,
          groupValue: _config.previewTopType,
          onChanged: (v) => setState(() => _config.previewTopType = v!),
        ),
        RadioListTile<AttachmentType>(
          title: const Text('없음'),
          value: AttachmentType.none,
          groupValue: _config.previewTopType,
          onChanged: (v) => setState(() => _config.previewTopType = v!),
        ),
      ],
    );
  }

  Widget _buildAlignDropdown() {
    return DropdownButton<AlignmentOption>(
      value: _config.previewTopAlign,
      onChanged: (v) => setState(() => _config.previewTopAlign = v!),
      items: AlignmentOption.values
          .map((a) => DropdownMenuItem(value: a, child: Text(_alignLabel(a))))
          .toList(),
    );
  }

  Widget _buildSizeDropdown() {
    return DropdownButton<LogoSizeOption>(
      value: _config.previewTopLogoSize,
      onChanged: (v) => setState(() => _config.previewTopLogoSize = v!),
      items: LogoSizeOption.values
          .map((s) => DropdownMenuItem(value: s, child: Text(_sizeLabel(s))))
          .toList(),
    );
  }

  String _alignLabel(AlignmentOption a) {
    switch (a) {
      case AlignmentOption.left:
        return '왼쪽';
      case AlignmentOption.center:
        return '가운데';
      case AlignmentOption.right:
        return '오른쪽';
    }
  }

  String _sizeLabel(LogoSizeOption s) {
    switch (s) {
      case LogoSizeOption.small:
        return 'S (작게)';
      case LogoSizeOption.medium:
        return 'M (보통)';
      case LogoSizeOption.large:
        return 'L (크게)';
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Scaffold(body: Center(child: CircularProgressIndicator()));

    final imgPath = (_config.previewTopImagePath ?? '').trim();
    final imgFile = imgPath.isEmpty ? null : File(imgPath);

    return Scaffold(
      appBar: AppBar(title: const Text('촬영화면 상단 설정')),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('1) 표시 타입', style: TextStyle(fontWeight: FontWeight.w700)),
            _buildTypeSelector(),
            const SizedBox(height: 16),

            const Text('2) 정렬', style: TextStyle(fontWeight: FontWeight.w700)),
            _buildAlignDropdown(),
            const SizedBox(height: 16),

            const Text('3) 크기', style: TextStyle(fontWeight: FontWeight.w700)),
            _buildSizeDropdown(),
            const SizedBox(height: 16),

            if (_config.previewTopType == AttachmentType.text) ...[
              TextField(
                controller: _textController,
                decoration: const InputDecoration(
                  labelText: '상단 텍스트 입력',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
            ],

            if (_config.previewTopType == AttachmentType.image) ...[
              ElevatedButton(onPressed: _pickImage, child: const Text('이미지 선택')),
              const SizedBox(height: 12),
              if (imgFile != null && imgFile.existsSync())
                SizedBox(height: 140, child: Image.file(imgFile, fit: BoxFit.contain))
              else
                const Text('선택된 이미지가 없어요.'),
              const SizedBox(height: 12),
            ],

            const Spacer(),

            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('뒤로'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(onPressed: _goNext, child: const Text('다음 (하단 설정)')),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}