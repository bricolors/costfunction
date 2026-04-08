// lib/screen/bottom_custom_screen.dart
// 역할/개요:
//  - 출력물(프린트) "하단" 섹션 커스터마이징 화면.
//  - ✅ 이번 버전은 이미지 복사 저장 없이 "경로(picked.path)"만 저장한다.
//  - 저장은 반드시 savePrintBottomToPrefs()로 "부분 저장" 한다.

import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:camera/camera.dart';

import '../model/printer_config.dart';

class BottomCustomScreen extends StatefulWidget {
  final List<CameraDescription> cameras;
  const BottomCustomScreen({super.key, required this.cameras});

  @override
  State<BottomCustomScreen> createState() => _BottomCustomScreenState();
}

class _BottomCustomScreenState extends State<BottomCustomScreen> {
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
    _textController.text = _config.printBottomText ?? '';
    if (!mounted) return;
    setState(() => _loading = false);
  }

  Future<void> _pickImage() async {
    try {
      final picker = ImagePicker();
      final XFile? picked = await picker.pickImage(source: ImageSource.gallery);
      if (picked == null) return;

      _config.printBottomImagePath = picked.path;
      _config.printBottomType = AttachmentType.image;

      await _config.savePrintBottomToPrefs();

      if (!mounted) return;
      setState(() {});
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('하단 이미지 경로 저장 완료: ${picked.path}')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('이미지 선택 실패: $e')));
    }
  }

  Future<void> _clearImage() async {
    _config.printBottomImagePath = null;
    if (_config.printBottomType == AttachmentType.image) {
      _config.printBottomType = AttachmentType.none;
    }
    await _config.savePrintBottomToPrefs();
    if (!mounted) return;
    setState(() {});
  }

  Future<void> _finish() async {
    if (_config.printBottomType == AttachmentType.text) {
      _config.printBottomText = _textController.text;
    } else {
      _config.printBottomText = null;
    }

    if (_config.printBottomType == AttachmentType.image) {
      final p = (_config.printBottomImagePath ?? '').trim();
      if (p.isEmpty || !File(p).existsSync()) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('이미지 경로가 유효하지 않습니다. 다시 선택해주세요.')),
        );
        return;
      }
    } else {
      _config.printBottomImagePath = null;
    }

    await _config.savePrintBottomToPrefs();

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('출력물 하단 설정 저장 완료')),
    );
    Navigator.pop(context, true);
  }

  Widget _buildTypeSelector() {
    return Column(
      children: [
        RadioListTile<AttachmentType>(
          title: const Text('텍스트 사용'),
          value: AttachmentType.text,
          groupValue: _config.printBottomType,
          onChanged: (v) async {
            if (v == null) return;
            setState(() => _config.printBottomType = v);
            await _config.savePrintBottomToPrefs();
          },
        ),
        RadioListTile<AttachmentType>(
          title: const Text('이미지 사용'),
          value: AttachmentType.image,
          groupValue: _config.printBottomType,
          onChanged: (v) async {
            if (v == null) return;
            setState(() => _config.printBottomType = v);
            await _config.savePrintBottomToPrefs();
          },
        ),
        RadioListTile<AttachmentType>(
          title: const Text('출력 안함'),
          value: AttachmentType.none,
          groupValue: _config.printBottomType,
          onChanged: (v) async {
            if (v == null) return;
            setState(() => _config.printBottomType = v);
            await _config.savePrintBottomToPrefs();
          },
        ),
      ],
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

  Widget _buildAlignDropdown() {
    return DropdownButton<AlignmentOption>(
      value: _config.printBottomAlign,
      onChanged: (v) async {
        if (v == null) return;
        setState(() => _config.printBottomAlign = v);
        await _config.savePrintBottomToPrefs();
      },
      items: AlignmentOption.values
          .map((a) => DropdownMenuItem(value: a, child: Text(_alignLabel(a))))
          .toList(),
    );
  }

  String _sizeLabel(LogoSizeOption s) {
    switch (s) {
      case LogoSizeOption.small:
        return '작게';
      case LogoSizeOption.medium:
        return '보통';
      case LogoSizeOption.large:
        return '크게';
    }
  }

  Widget _buildSizeDropdown() {
    return DropdownButton<LogoSizeOption>(
      value: _config.printBottomLogoSize,
      onChanged: (v) async {
        if (v == null) return;
        setState(() => _config.printBottomLogoSize = v);
        await _config.savePrintBottomToPrefs();
      },
      items: LogoSizeOption.values
          .map((s) => DropdownMenuItem(value: s, child: Text(_sizeLabel(s))))
          .toList(),
    );
  }

  Widget _buildImagePreview() {
    final path = (_config.printBottomImagePath ?? '').trim();
    if (path.isEmpty) return const Text('선택된 하단 이미지가 없습니다.', style: TextStyle(color: Colors.grey));

    final file = File(path);
    if (!file.existsSync()) {
      return const Text('하단 이미지 파일이 존재하지 않습니다(삭제/이동되었을 수 있어요).',
          style: TextStyle(color: Colors.red));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('현재 하단 이미지 미리보기'),
        const SizedBox(height: 8),
        Image.file(file, height: 120, fit: BoxFit.contain),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: Text(path,
                  maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, color: Colors.black54)),
            ),
            TextButton.icon(onPressed: _clearImage, icon: const Icon(Icons.clear), label: const Text('제거')),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Scaffold(body: Center(child: CircularProgressIndicator()));

    return Scaffold(
      appBar: AppBar(title: const Text('하단 커스터마이징(출력물)')),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('출력 형태 선택'),
            _buildTypeSelector(),
            const SizedBox(height: 20),

            const Text('정렬 / 크기 선택'),
            Row(
              children: [
                Expanded(child: _buildAlignDropdown()),
                const SizedBox(width: 16),
                _buildSizeDropdown(),
              ],
            ),
            const SizedBox(height: 20),

            if (_config.printBottomType == AttachmentType.text)
              TextField(controller: _textController, decoration: const InputDecoration(labelText: '텍스트 입력')),

            if (_config.printBottomType == AttachmentType.image) ...[
              ElevatedButton(onPressed: _pickImage, child: const Text('이미지 선택')),
              const SizedBox(height: 12),
              _buildImagePreview(),
            ],

            const Spacer(),

            SizedBox(
              width: double.infinity,
              child: ElevatedButton(onPressed: _finish, child: const Text('저장 완료')),
            ),
          ],
        ),
      ),
    );
  }
}