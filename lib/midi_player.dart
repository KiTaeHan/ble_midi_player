import 'package:flutter/material.dart';
import 'package:flutter_midi_command/flutter_midi_command.dart';
import 'dart:async';
import 'dart:typed_data';

import 'ble_scanner.dart';
import 'midi_parsing.dart';

class MidiPlayerPage extends StatefulWidget {
  final String fileName;
  final String filePath;

  const MidiPlayerPage({
    super.key,
    required this.fileName,
    required this.filePath,
  });

  @override
  State<MidiPlayerPage> createState() => _MidiPlayerPageState();
}

class _MidiPlayerPageState extends State<MidiPlayerPage>
    with SingleTickerProviderStateMixin {
  final MidiCommand _midiCommand = MidiCommand();
  final MidiParserService _parserService = MidiParserService();

  List<MidiNote> _parsedNotes = []; // 파싱된 노트 저장
  bool _isLoading = true; // 파싱 진행 상태
  bool _isPlaying = false;
  double _playProgress = 0.0;
  List<MidiDevice>? _connectedDevices;

  late AnimationController _animationController;
  final Stopwatch _stopwatch = Stopwatch();
  Timer? _playbackTimer;
  int _nextNoteIndex = 0;

  @override
  void initState() {
    super.initState();
    _checkBleConnection();
    _loadAndParseMidi(); // 페이지 진입 시 파싱 시작
    // 60FPS로 화면을 갱신하기 위한 컨트롤러
    _animationController =
        AnimationController(vsync: this, duration: const Duration(seconds: 1))
          ..repeat()
          ..addListener(() {
            if (_isPlaying && _parsedNotes.isNotEmpty) {
              setState(() {
                _playProgress = (_nextNoteIndex / _parsedNotes.length).clamp(
                  0.0,
                  1.0,
                );
              });
            }
          });
  }

  @override
  void dispose() {
    _stopwatch.stop();
    _playbackTimer?.cancel();
    _animationController.dispose();
    super.dispose();
  }

  // MIDI 파일 파싱 실행 함수
  Future<void> _loadAndParseMidi() async {
    if (widget.filePath.isEmpty) {
      setState(() => _isLoading = false);
      return;
    }

    try {
      setState(() => _isLoading = true);

      // 서비스 호출하여 파일 파싱
      final notes = await _parserService.parseMidiFile(widget.filePath);

      setState(() {
        _parsedNotes = notes;
        _isLoading = false;
      });

      print("파싱 완료: ${_parsedNotes.length} 개의 노트를 로드했습니다.");
    } catch (e) {
      setState(() => _isLoading = false);
      print("파싱 중 오류 발생: $e");
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text("MIDI 파일을 읽는 중 오류가 발생했습니다: $e")));
    }
  }

  // BLE 연결 상태 확인 로직
  Future<void> _checkBleConnection() async {
    _connectedDevices = await _midiCommand.devices;

    // 연결된 장치가 없으면 모달창 띄우기
    if (_connectedDevices == null || _connectedDevices!.isEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _showBleConnectDialog();
      });
    }
  }

  // BLE 장치 스캔 안내 모달
  void _showBleConnectDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return AlertDialog(
          backgroundColor: const Color(0xFF131821),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: const Text("연결된 장치 없음", style: TextStyle(color: Colors.white)),
          content: const Text(
            "현재 연결된 BLE MIDI 장치가 없습니다.\n장치 스캐너 페이지로 이동하여 장치를 연결하시겠습니까?",
            style: TextStyle(color: Colors.grey),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text("취소", style: TextStyle(color: Colors.grey)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF256AF4),
              ),
              onPressed: () {
                Navigator.pop(context);
                // BLE 스캐너 페이지로 이동 (Navigator 설정 필요)
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (context) => BleScannerPage()),
                );
              },
              child: const Text("이동하기"),
            ),
          ],
        );
      },
    );
  }

  // 재생 시작/일시정지 제어
  void _togglePlayback() {
    if (_stopwatch.isRunning) {
      _stopwatch.stop();
      _playbackTimer?.cancel();
    } else {
      _stopwatch.start();
      _startPlaybackLoop();
    }
    setState(() {});
  }

  // 실시간 MIDI 데이터 전송 루프
  void _startPlaybackLoop() {
    _playbackTimer = Timer.periodic(const Duration(milliseconds: 5), (timer) {
      if (_nextNoteIndex >= _parsedNotes.length) {
        timer.cancel();
        return;
      }

      final currentMs = _stopwatch.elapsedMilliseconds.toDouble();

      // 현재 시간에 해당하는 모든 노트를 찾아 BLE로 전송
      while (_nextNoteIndex < _parsedNotes.length &&
          _parsedNotes[_nextNoteIndex].startTime <= currentMs) {
        final note = _parsedNotes[_nextNoteIndex];
        _sendMidiToBle(
          0x90 | (note.channel & 0x0F),
          note.noteNumber,
          note.velocity,
        ); // Note On 전송

        // Note Off는 duration 뒤에 예약 전송하거나 별도 큐 관리
        // Future.delayed(Duration(milliseconds: note.duration.toInt()), () {
        //   _sendMidiToBle(0x80 | (note.channel & 0x0F), note.noteNumber, 0);
        // });

        _nextNoteIndex++;
        print(_nextNoteIndex);
      }
    });
  }

  void _sendMidiToBle(int status, int note, int velocity) {
    // BLE MIDI 표준 패킷 구성 (Header + Timestamp + MIDI Data)
    print(
      "status: 0x${status.toRadixString(16)}, note: 0x${note.toRadixString(16)}, velocity: 0x${velocity.toRadixString(16)}",
    );
    final packet = _prepareBleMidiPacket(status, note, velocity);
    _midiCommand.sendData(packet);
  }

  // BLE MIDI 표준 패킷 생성 함수
  Uint8List _prepareBleMidiPacket(int status, int note, int velocity) {
    int timestamp = DateTime.now().millisecondsSinceEpoch % 8192;
    int header = 0x80 | ((timestamp >> 7) & 0x3F);
    int lowTimestamp = 0x80 | (timestamp & 0x7F);
    return Uint8List.fromList([header, lowTimestamp, status, note, velocity]);
  }

  // 하단 탭 클릭 시 페이지 이동 처리
  void _onItemTapped(int index) {
    switch (index) {
      case 0:
        // 라이브러리 페이지로 이동 (이전 페이지로 복귀)
        Navigator.pop(context);
        break;
      case 1:
        // 플레이어 (현재 페이지)
        break;
      case 2:
        // BLE 연결 페이지로 이동
        Navigator.push(
          context,
          MaterialPageRoute(builder: (context) => const BleScannerPage()),
        );
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0A0E14), // HTML 배경색 반영
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.expand_more, size: 30),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          widget.filePath.isEmpty ? "선택파일없음" : widget.fileName,
          style: const TextStyle(fontSize: 16),
        ),
      ),

      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(color: Color(0xFF256AF4)),
            )
          : Column(
              children: [
                // 피아노 롤 시각화 영역
                Expanded(
                  child: AnimatedBuilder(
                    animation: _animationController,
                    builder: (context, child) {
                      return CustomPaint(
                        size: Size.infinite,
                        painter: PianoRollPainter(
                          notes: _parsedNotes,
                          currentMs: _stopwatch.elapsedMilliseconds.toDouble(),
                        ),
                      );
                    },
                  ),
                ),
                Text(
                  "${_parsedNotes.length} Notes Loaded",
                  style: const TextStyle(
                    color: Color(0xFF256AF4),
                    fontWeight: FontWeight.bold,
                  ),
                ),
                // 재생 컨트롤 영역
                _buildPlayerControls(),
                const SizedBox(height: 50),
              ],
            ),

      bottomNavigationBar: BottomNavigationBar(
        backgroundColor: const Color(0xFF111318),
        selectedItemColor: const Color(0xFF256AF4),
        unselectedItemColor: Colors.grey,
        currentIndex: 1,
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

  Widget _buildPlayerControls() {
    final bool isPlayable =
        widget.filePath.isNotEmpty && _parsedNotes.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24.0),
      child: Column(
        children: [
          Slider(value: _playProgress, onChanged: null),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              GestureDetector(
                onTap: isPlayable
                    ? () {
                        setState(() => _isPlaying = !_isPlaying);
                        // TODO: 3단계 - 실제 BLE 데이터 전송 타이머 시작
                        _togglePlayback();
                      }
                    : null,
                child: Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: isPlayable ? const Color(0xFF256AF4) : Colors.grey,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    _isPlaying ? Icons.pause : Icons.play_arrow,
                    size: 40,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// 피아노 롤을 그리는 Painter
class PianoRollPainter extends CustomPainter {
  final List<MidiNote> notes;
  final double currentMs;
  PianoRollPainter({required this.notes, required this.currentMs});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = const Color(0xFF256AF4);
    final double msToPx = 0.1; // 1ms당 0.1픽셀 (속도 조절 가능)
    final double noteHeight = size.height / 128; // MIDI 128개 음 배치

    for (var note in notes) {
      // 현재 재생 시점 기준으로 화면에 보일 노트만 계산
      double xPos = (note.startTime - currentMs) * msToPx + 100; // 100은 재생 바 위치
      double yPos = size.height - (note.noteNumber * noteHeight);

      // 화면 왼쪽 밖으로 완전히 나간 노트는 그리지 않음 (최적화)
      if (xPos + (note.duration * msToPx) < 0) continue;

      // 화면 오른쪽 밖으로 나간 노트는 루프 종료 (노트가 시간순 정렬되어 있다고 가정 시)
      if (xPos > size.width) break;

      if (xPos + (note.duration * msToPx) > 0 && xPos < size.width) {
        canvas.drawRRect(
          RRect.fromLTRBR(
            xPos,
            yPos,
            xPos + (note.duration * msToPx),
            yPos + noteHeight - 1,
            const Radius.circular(2),
          ),
          paint
            ..color = note.noteNumber % 12 == 0
                ? Colors.white
                : const Color(0xFF256AF4),
        );
      }
    }

    // 재생 바(Playhead) 그리기
    canvas.drawLine(
      const Offset(100, 0),
      Offset(100, size.height),
      Paint()
        ..color = Colors.red
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}
