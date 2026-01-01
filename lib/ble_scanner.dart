import 'package:flutter/material.dart';
import 'package:flutter_midi_command/flutter_midi_command.dart';
import 'dart:async';

import 'midi_player.dart';

class BleScannerPage extends StatefulWidget {
  const BleScannerPage({super.key});

  @override
  State<BleScannerPage> createState() => _BleScannerPageState();
}

class _BleScannerPageState extends State<BleScannerPage> {
  final MidiCommand _midiCommand = MidiCommand();
  StreamSubscription<String>? _setupSubscription;
  bool _isScanning = false;

  @override
  void initState() {
    super.initState();
    // 장치 상태 변화(연결됨/끊김 등)를 감지
    _setupSubscription = _midiCommand.onMidiSetupChanged?.listen((data) {
      setState(() {});
    });
    _startScan();
  }

  @override
  void dispose() {
    _setupSubscription?.cancel();
    _midiCommand.stopScanningForBluetoothDevices();
    super.dispose();
  }

  // 스캔 시작
  Future<void> _startScan() async {
    setState(() => _isScanning = true);
    await _midiCommand.startScanningForBluetoothDevices();
    // 보통 5~10초 후 스캔 중지 (원하는 대로 조절 가능)
    Timer(const Duration(seconds: 10), () {
      _midiCommand.stopScanningForBluetoothDevices();
      if (mounted) setState(() => _isScanning = false);
    });
  }

  // 장치 연결/해제 토글
  void _toggleConnection(MidiDevice device) {
    if (device.connected) {
      _midiCommand.disconnectDevice(device);
    } else {
      _midiCommand.connectToDevice(device);
    }
  }

  // 하단 탭 클릭 시 페이지 이동 처리
  void _onItemTapped(int index) {
    switch (index) {
      case 0:
        // 라이브러리 (메인 페이지로 복귀)
        Navigator.popUntil(context, (route) => route.isFirst);
        break;
      case 1:
        // 플레이어 페이지로 이동
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) =>
                const MidiPlayerPage(fileName: "No Selection", filePath: ""),
          ),
        );
        break;
      case 2:
        // BLE 연결 (현재 페이지)
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F172A), // HTML의 background-dark 반영
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: const Text(
          "Bluetooth 연결",
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
        ),
        actions: [
          if (_isScanning)
            const Center(
              child: Padding(
                padding: EdgeInsets.only(right: 16.0),
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Color(0xFF3B82F6),
                  ),
                ),
              ),
            )
          else
            IconButton(
              icon: const Icon(Icons.refresh, color: Color(0xFF3B82F6)),
              onPressed: _startScan,
            ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 상단 상태 카드 (HTML 디자인 반영)
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF1E293B), Color(0xFF0F172A)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: Colors.white10),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFF3B82F6).withOpacity(0.1),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.bluetooth_searching,
                      color: Color(0xFF3B82F6),
                    ),
                  ),
                  const SizedBox(width: 16),
                  const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        "스캔 상태",
                        style: TextStyle(color: Colors.grey, fontSize: 13),
                      ),
                      Text(
                        "주변 장치를 찾는 중...",
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 20.0, vertical: 8.0),
            child: Text(
              "발견된 장치",
              style: TextStyle(
                color: Colors.white70,
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),

          // 장치 리스트 영역
          Expanded(
            child: FutureBuilder<List<MidiDevice>?>(
              future: _midiCommand.devices,
              builder: (context, snapshot) {
                if (!snapshot.hasData || snapshot.data!.isEmpty) {
                  return const Center(
                    child: Text(
                      "장치를 찾을 수 없습니다.",
                      style: TextStyle(color: Colors.grey),
                    ),
                  );
                }

                return ListView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: snapshot.data!.length,
                  itemBuilder: (context, index) {
                    final device = snapshot.data![index];
                    return Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      decoration: BoxDecoration(
                        color: const Color(0xFF1E293B), // surface-dark 반영
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: device.connected
                              ? const Color(0xFF3B82F6)
                              : Colors.transparent,
                        ),
                      ),
                      child: ListTile(
                        leading: Icon(
                          device.type == "Bluetooth"
                              ? Icons.bluetooth
                              : Icons.usb,
                          color: device.connected
                              ? const Color(0xFF3B82F6)
                              : Colors.white24,
                        ),
                        title: Text(
                          device.name,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: Text(
                          device.connected ? "연결됨" : "연결 가능",
                          style: TextStyle(
                            color: device.connected
                                ? const Color(0xFF3B82F6)
                                : Colors.grey,
                          ),
                        ),
                        trailing: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: device.connected
                                ? Colors.red.withOpacity(0.1)
                                : const Color(0xFF3B82F6),
                            foregroundColor: device.connected
                                ? Colors.red
                                : Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                            elevation: 0,
                          ),
                          onPressed: () => _toggleConnection(device),
                          child: Text(device.connected ? "해제" : "연결"),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
      // 하단 탭 바 (이전 페이지들과 동일한 테마)
      bottomNavigationBar: BottomNavigationBar(
        backgroundColor: const Color(0xFF111318),
        selectedItemColor: const Color(0xFF256AF4),
        unselectedItemColor: Colors.grey,
        currentIndex: 2, // 'BLE 연결' 탭 활성화
        onTap: _onItemTapped,
        type: BottomNavigationBarType.fixed,
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.library_music),
            label: "라이브러리",
          ),
          BottomNavigationBarItem(icon: Icon(Icons.play_circle), label: "플레이어"),
          BottomNavigationBarItem(icon: Icon(Icons.bluetooth), label: "BLE 연결"),
        ],
      ),
    );
  }
}
