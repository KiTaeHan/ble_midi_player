import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert'; // JSON 변환을 위해 필요

import 'midi_player.dart';
import 'ble_scanner.dart';

void main() => runApp(const MidiPlayerApp());

class MidiPlayerApp extends StatelessWidget {
  const MidiPlayerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF111318),
        primaryColor: const Color(0xFF256AF4),
      ),
      home: const MidiLibraryPage(),
    );
  }
}

class MidiLibraryPage extends StatefulWidget {
  const MidiLibraryPage({super.key});

  @override
  State<MidiLibraryPage> createState() => _MidiLibraryPageState();
}

class _MidiLibraryPageState extends State<MidiLibraryPage> {
  // 샘플 데이터 (실제로는 로컬 저장소나 파일 파싱 후 업데이트)
  /*
  final List<Map<String, String>> _midiFiles = [
    ,
    {
      "title": "Beethoven - Moonlight Sonata",
      "path": "download/"
      "date": "2024.03.18",
    },
  ];
  */

  List<Map<String, String>> _midiFiles = [];

  @override
  void initState() {
    super.initState();
    _loadMidiFiles().then((files) {
      if (mounted) setState(() => _midiFiles = files);
    });
  }

  // 데이터 저장
  Future<void> _saveMidiFiles(List<Map<String, String>> midiFiles) async {
    final prefs = await SharedPreferences.getInstance();

    // List<Map> → JSON 문자열로 변환
    String jsonString = jsonEncode(midiFiles);

    await prefs.setString('midiFiles', jsonString);
  }

  // 데이터 읽기
  Future<List<Map<String, String>>> _loadMidiFiles() async {
    final prefs = await SharedPreferences.getInstance();

    String? jsonString = prefs.getString('midiFiles');

    if (jsonString != null) {
      // JSON 문자열 → List<Map> 변환
      List<dynamic> jsonList = jsonDecode(jsonString);

      return jsonList.map((item) => Map<String, String>.from(item)).toList();
    }

    return [];
  }

  // 파일 선택 함수
  Future<void> _pickMidiFile() async {
    FilePickerResult? result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['mid', 'midi'],
    );

    if (result != null) {
      String? filePath = result.files.single.path;
      String fileName = result.files.single.name;

      if (filePath != null) {
        // 현재 날짜 생성 (YYYY.MM.DD 형식)
        final now = DateTime.now();
        final dateStr =
            "${now.year}.${now.month.toString().padLeft(2, '0')}.${now.day.toString().padLeft(2, '0')}";

        // 선택한 파일 정보 추가 및 저장
        setState(() {
          _midiFiles.add({
            "title": fileName,
            "path": filePath,
            "date": dateStr,
          });
        });
        await _saveMidiFiles(_midiFiles);

        // 플레이어 페이지로 이동 (파일 경로 전달)
        if (mounted) {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) =>
                  MidiPlayerPage(fileName: fileName, filePath: filePath),
            ),
          );
        }
      }
    }
  }

  // 하단 탭 클릭 시 페이지 이동 처리
  void _onItemTapped(int index) {
    switch (index) {
      case 0:
        // 라이브러리 (현재 페이지)
        break;
      case 1:
        // 플레이어 페이지로 이동
        // (탭으로 이동 시 선택된 파일이 없으므로 임시 값 전달)
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) =>
                const MidiPlayerPage(fileName: "No Selection", filePath: ""),
          ),
        );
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
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: const Text(
          "라이브러리",
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            icon: const Icon(
              Icons.add_circle_outline,
              color: Color(0xFF256AF4),
            ),
            onPressed: _pickMidiFile,
          ),
        ],
      ),
      body: Column(
        children: [
          // 검색창 (HTML의 디자인 반영)
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: TextField(
              decoration: InputDecoration(
                hintText: "MIDI 파일 검색...",
                prefixIcon: const Icon(Icons.search, color: Colors.grey),
                filled: true,
                fillColor: Colors.white.withOpacity(0.05),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          // 파일 리스트
          Expanded(
            child: ListView.builder(
              itemCount: _midiFiles.length,
              itemBuilder: (context, index) {
                final file = _midiFiles[index];
                return ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF256AF4).withOpacity(0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(
                      Icons.music_note,
                      color: Color(0xFF256AF4),
                    ),
                  ),
                  title: Text(
                    file['title']!,
                    style: const TextStyle(fontWeight: FontWeight.w500),
                  ),
                  subtitle: Text(
                    "${file['date']}",
                    style: const TextStyle(color: Colors.grey),
                  ),
                  trailing: PopupMenuButton<String>(
                    icon: const Icon(Icons.more_vert, color: Colors.grey),
                    onSelected: (value) {
                      if (value == 'play') {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => MidiPlayerPage(
                              fileName: file['title'] ?? "Unknown",
                              filePath: file['path'] ?? "",
                            ),
                          ),
                        );
                      } else if (value == 'delete') {
                        setState(() {
                          _midiFiles.removeAt(index);
                        });
                        _saveMidiFiles(_midiFiles);
                      }
                    },
                    itemBuilder: (context) => [
                      const PopupMenuItem(
                        value: 'play',
                        child: Row(
                          children: [
                            Icon(Icons.play_arrow),
                            SizedBox(width: 8),
                            Text("Play"),
                          ],
                        ),
                      ),
                      const PopupMenuItem(
                        value: 'delete',
                        child: Row(
                          children: [
                            Icon(Icons.delete, color: Colors.red),
                            SizedBox(width: 8),
                            Text("Delete", style: TextStyle(color: Colors.red)),
                          ],
                        ),
                      ),
                    ],
                  ),
                  onTap: () {},
                );
              },
            ),
          ),
        ],
      ),
      // 하단 탭 바 (HTML 하단 네비게이션 반영)
      bottomNavigationBar: BottomNavigationBar(
        backgroundColor: const Color(0xFF111318),
        selectedItemColor: const Color(0xFF256AF4),
        unselectedItemColor: Colors.grey,
        currentIndex: 0,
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
