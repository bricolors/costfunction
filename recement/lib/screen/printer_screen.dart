// lib/screen/printer_screen.dart
// 역할: "홈(프린터 연결)" 화면
// - USB 프린터 목록 스캔/표시/연결 토글
// - 홈에서 바로: (1)QR 토글 (2)출력물 커스터마이징 (3)촬영화면 커스터마이징 이동
//
// 이번 수정 핵심:
// - 하단 흰색 "촬영 시작하기" 버튼 제거
// - 프린터 연결 여부와 상관없이 "키오스크 모드 시작" 가능하게 변경

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_thermal_printer/flutter_thermal_printer.dart';
import 'package:flutter_thermal_printer/utils/printer.dart';

import '../model/printer_config.dart';

class PrinterScreen extends StatefulWidget {
  const PrinterScreen({super.key});

  @override
  State<PrinterScreen> createState() => _PrinterScreenState();
}

class _PrinterScreenState extends State<PrinterScreen> {
  final FlutterThermalPrinter _printerPlugin = FlutterThermalPrinter.instance;

  List<Printer> _usbPrinters = [];
  StreamSubscription<List<Printer>>? _deviceSub;

  PrintConfig? _config;
  bool _configLoading = true;

  @override
  void initState() {
    super.initState();
    _loadConfig();
    _scanPrinters();
    _listenPrinterStream();
  }

  @override
  void dispose() {
    _deviceSub?.cancel();
    super.dispose();
  }

  /// 역할: SharedPreferences에서 PrintConfig를 읽어옴
  Future<void> _loadConfig() async {
    final loaded = await PrintConfig.loadFromPrefs();
    if (!mounted) return;
    setState(() {
      _config = loaded;
      _configLoading = false;
    });
  }

  /// ✅ 역할: 홈에서는 QR 토글만 저장(전체 저장 금지!)
  Future<void> _saveConfig() async {
    if (_config == null) return;
    await _config!.saveShowQrToPrefs(); // ✅ 핵심 변경: 부분 저장
  }

  Future<void> _scanPrinters() async {
    await _printerPlugin.getPrinters(
      connectionTypes: [ConnectionType.USB],
    );
  }

  void _listenPrinterStream() {
    _deviceSub?.cancel();

    _deviceSub = _printerPlugin.devicesStream.listen((devices) {
      if (!mounted) return;
      setState(() {
        _usbPrinters = devices;
      });
    });
  }

  Future<void> _toggleConnect(Printer printer) async {
    final bool isConnected = printer.isConnected == true;

    if (isConnected) {
      await _printerPlugin.disconnect(printer);
    } else {
      await _printerPlugin.connect(printer);
    }

    await _scanPrinters();
  }

  @override
  Widget build(BuildContext context) {
    final bool ready = !_configLoading && _config != null;

    return Scaffold(
      backgroundColor: Colors.grey[850],
      appBar: AppBar(
        title: const Text('홈 - 프린터 연결'),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              _buildTitleCard(),
              const SizedBox(height: 16),

              Expanded(child: _buildPrinterListCard()),
              const SizedBox(height: 16),

              _buildConfigCard(ready: ready),
              const SizedBox(height: 16),

              _buildKioskStartButton(enabled: true), // 항상 활성화 (프린터 없어도 진행)
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTitleCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 22),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
      ),
      child: const Center(
        child: Text(
          'recent photo kiosk',
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
        ),
      ),
    );
  }

  Widget _buildPrinterListCard() {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    '프린터 목록',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                ),
                IconButton(
                  onPressed: _scanPrinters,
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
          ),
          const Divider(height: 1),

          Expanded(
            child: _usbPrinters.isEmpty
                ? const Center(child: Text('연결 가능한 USB 프린터가 없습니다'))
                : ListView.separated(
                    itemCount: _usbPrinters.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final printer = _usbPrinters[index];
                      final isConnected = printer.isConnected == true;

                      return ListTile(
                        leading: Icon(
                          Icons.circle,
                          size: 10,
                          color: isConnected ? Colors.green : Colors.red,
                        ),
                        title: Text(printer.name ?? 'No Name'),
                        trailing: Text(
                          isConnected ? '연결됨' : '연결 안됨',
                          style: TextStyle(
                            color: isConnected ? Colors.green : Colors.grey,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        onTap: () => _toggleConnect(printer),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildConfigCard({required bool ready}) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
      ),
      child: ready
          ? Column(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  child: Row(
                    children: const [
                      Expanded(
                        child: Text(
                          '현재 환경설정 상태',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),

                SwitchListTile(
                  title: const Text('QR코드 출력'),
                  value: _config!.showQr,
                  onChanged: (value) async {
                    setState(() {
                      _config!.showQr = value;
                    });
                    await _saveConfig(); // ✅ 부분 저장
                  },
                ),
                const Divider(height: 1),

                ListTile(
                  title: const Text('출력물 커스터마이징'),
                  subtitle: const Text('상단/하단 이미지·텍스트 및 정렬 설정'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () async {
                    // 역할: 출력물 커스터마이징 화면으로 이동
                    await Navigator.pushNamed(context, '/print_customize');
                    // ✅ 역할: 돌아오면 최신 prefs 다시 로드해서 홈 상태 최신화
                    await _loadConfig();
                  },
                ),
                const Divider(height: 1),

                ListTile(
                  title: const Text('촬영화면 커스터마이징'),
                  subtitle: const Text('촬영 화면 상/하단 옵션 설정'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () async {
                    await Navigator.pushNamed(context, '/preview_customize');
                    await _loadConfig();
                  },
                ),
              ],
            )
          : const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator()),
            ),
    );
  }

  Widget _buildKioskStartButton({required bool enabled}) {
    return SizedBox(
      width: double.infinity,
      height: 64,
      child: ElevatedButton(
        onPressed: () {
          Navigator.pushNamed(context, '/kiosk_landing');
        },
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.black,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          elevation: 4,
        ),
        child: const Text(
          '🎯 키오스크 모드 시작 (축제용)',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w900,
          ),
        ),
      ),
    );
  }
}