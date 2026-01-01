import 'dart:io';
import 'dart:typed_data';
import 'package:tekartik_midi/midi.dart';
import 'package:tekartik_midi/midi_parser.dart';

/// UI 시각화와 BLE 전송을 위한 통합 노트 모델
class MidiNote {
  final int noteNumber;   // MIDI 음번호 (0-127)
  final int velocity;     // 세기 (0-127)
  final double startTime; // 시작 시간 (ms)
  final double duration;  // 지속 시간 (ms)
  final int channel;      // MIDI 채널

  MidiNote({
    required this.noteNumber,
    required this.velocity,
    required this.startTime,
    required this.duration,
    required this.channel,
  });
}

class MidiParserService {
  /// MIDI 파일을 로드하여 정렬된 MidiNote 리스트 반환
  Future<List<MidiNote>> parseMidiFile(String filePath) async {
    final file = File(filePath);
    final Uint8List bytes = await file.readAsBytes();

    // MIDI 파일 구조 읽기
    final parser = FileParser(MidiParser(bytes));
    parser.parseFile();
    final midiFile = parser.file!;

    final List<MidiNote> extractedNotes = [];

    // 템포 및 시간 계산을 위한 변수 (기본값: 120BPM)
    int? ppq = midiFile.ppq;
    double microsecondsPerBeat = 500000;

    for (var track in midiFile.tracks) {
      int currentTick = 0;
      Map<int, MidiNote> activeNotes = {}; // Note On 상태 저장

      for (var event in track.events) {
        currentTick += event.deltaTime;

        // 시간 계산: Tick -> Milliseconds
        double currentTimeMs =
            (currentTick * microsecondsPerBeat) / (ppq! * 1000);

        final midiEvent = event.midiEvent;

        // 1. 템포 변경 감지
        if (midiEvent is TempoEvent) {
          microsecondsPerBeat = midiEvent.tempo.toDouble();
        }

        // 2. Note On (음 누름)
        if (midiEvent is NoteOnEvent) {
          if (midiEvent.velocity > 0) {
            activeNotes[midiEvent.note] = MidiNote(
              noteNumber: midiEvent.note,
              velocity: midiEvent.velocity,
              startTime: currentTimeMs,
              duration: 0,
              channel: midiEvent.channel,
            );
          } else {
            // Velocity 0은 Note Off와 동일
            _completeNote(
              extractedNotes,
              activeNotes,
              midiEvent.note,
              currentTimeMs,
            );
          }
        }

        // 3. Note Off (음 뗌)
        if (midiEvent is NoteOffEvent) {
          _completeNote(
            extractedNotes,
            activeNotes,
            midiEvent.note,
            currentTimeMs,
          );
        }
      }
    }

    // 모든 음표를 시작 시간 순으로 정렬
    extractedNotes.sort((a, b) => a.startTime.compareTo(b.startTime));
    return extractedNotes;
  }

  void _completeNote(
    List<MidiNote> list,
    Map<int, MidiNote> active,
    int note,
    double endTime,
  ) {
    if (active.containsKey(note)) {
      final startNote = active[note]!;
      list.add(
        MidiNote(
          noteNumber: startNote.noteNumber,
          velocity: startNote.velocity,
          startTime: startNote.startTime,
          duration: endTime - startNote.startTime,
          channel: startNote.channel,
        ),
      );
      active.remove(note);
    }
  }
}
