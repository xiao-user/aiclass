import 'dart:io';
import 'dart:typed_data';

import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/recording_feedback.dart';

void main() {
  group('安静时段', () {
    const quiet = QuietHours();

    test('21:30 到次日 7:00，跨午夜', () {
      expect(quiet.contains(DateTime(2026, 10, 8, 21, 30)), isTrue);
      expect(quiet.contains(DateTime(2026, 10, 8, 23, 59)), isTrue);
      expect(quiet.contains(DateTime(2026, 10, 9)), isTrue);
      expect(quiet.contains(DateTime(2026, 10, 9, 6, 59)), isTrue);
    });

    test('白天不是', () {
      expect(quiet.contains(DateTime(2026, 10, 8, 7)), isFalse);
      expect(quiet.contains(DateTime(2026, 10, 8, 12)), isFalse);
      expect(quiet.contains(DateTime(2026, 10, 8, 21, 29)), isFalse);
    });

    test('不跨午夜的时段也行', () {
      const lunch = QuietHours(startMinutes: 12 * 60, endMinutes: 14 * 60);
      expect(lunch.contains(DateTime(2026, 10, 8, 12, 30)), isTrue);
      expect(lunch.contains(DateTime(2026, 10, 8, 14)), isFalse);
      expect(lunch.contains(DateTime(2026, 10, 8, 11, 59)), isFalse);
    });
  });

  group('事件对应的声音和触感', () {
    test('每种事件都有对应：答对 correct + medium，答错 wrong + 轻两下，做完 complete，掌握 mastery + heavy', () {
      expect(FeedbackEvent.correct.sound, AppSound.correct);
      expect(FeedbackEvent.correct.haptic, AppHaptic.medium);
      expect(FeedbackEvent.wrong.sound, AppSound.wrong);
      expect(FeedbackEvent.wrong.haptic, AppHaptic.lightTwice);
      expect(FeedbackEvent.complete.sound, AppSound.complete);
      expect(FeedbackEvent.mastery.sound, AppSound.mastery);
      expect(FeedbackEvent.mastery.haptic, AppHaptic.heavy);
      expect(FeedbackEvent.press.sound, AppSound.tap);
      expect(FeedbackEvent.tab.haptic, AppHaptic.selection);
      expect(FeedbackEvent.select.sound, AppSound.select);
    });

    test('提示只有声音，没有触感', () {
      expect(FeedbackEvent.hint.sound, AppSound.hint);
      expect(FeedbackEvent.hint.haptic, isNull);
    });

    test('答错的声音比答对的轻（不责备）：优先级更低', () {
      expect(AppSound.wrong.priority, lessThan(AppSound.correct.priority));
      expect(
        AppSound.mastery.priority,
        greaterThan(AppSound.complete.priority),
      );
      expect(
        AppSound.complete.priority,
        greaterThan(AppSound.correct.priority),
      );
    });
  });

  group('AppFeedback', () {
    test('答对：播 correct（标准音量），触 medium', () {
      final r = RecordingFeedback();
      r.feedback.fire(FeedbackEvent.correct);
      expect(r.player.played, [(AppSound.correct, SoundVolume.standard.level)]);
      expect(r.haptics.performed, [AppHaptic.medium]);
    });

    test('音量档：轻', () {
      final r = RecordingFeedback(
        settings: const FeedbackSettings(volume: SoundVolume.light),
      );
      r.feedback.fire(FeedbackEvent.correct);
      expect(r.player.played.single.$2, SoundVolume.light.level);
      expect(SoundVolume.light.level, lessThan(SoundVolume.standard.level));
    });

    test('关掉音效：不播声音，触感照常', () {
      final r = RecordingFeedback(
        settings: const FeedbackSettings(soundEnabled: false),
      );
      r.feedback.fire(FeedbackEvent.correct);
      expect(r.player.played, isEmpty);
      expect(r.haptics.performed, [AppHaptic.medium]);
    });

    test('关掉触感：声音照常', () {
      final r = RecordingFeedback(
        settings: const FeedbackSettings(hapticsEnabled: false),
      );
      r.feedback.fire(FeedbackEvent.correct);
      expect(r.player.sounds, [AppSound.correct]);
      expect(r.haptics.performed, isEmpty);
    });

    test('安静时段：不播声音，触感照常', () {
      final r = RecordingFeedback(at: DateTime(2026, 10, 8, 22));
      r.feedback.fire(FeedbackEvent.wrong);
      expect(r.player.played, isEmpty);
      expect(r.haptics.performed, [AppHaptic.lightTwice]);
    });

    test('设置改了马上生效', () {
      final r = RecordingFeedback();
      r.feedback.fire(FeedbackEvent.select);
      r.settings = const FeedbackSettings(soundEnabled: false);
      r.advance(const Duration(seconds: 1));
      r.feedback.fire(FeedbackEvent.select);
      expect(r.player.sounds, [AppSound.select]);
    });

    test('同一个声音 80 ms 内不重复，之后可以再响', () {
      final r = RecordingFeedback();
      r.feedback.fire(FeedbackEvent.press);
      r.advance(const Duration(milliseconds: 40));
      r.feedback.fire(FeedbackEvent.press);
      expect(r.player.sounds, [AppSound.tap]);
      r.advance(const Duration(milliseconds: 60));
      r.feedback.fire(FeedbackEvent.press);
      expect(r.player.sounds, [AppSound.tap, AppSound.tap]);
    });

    test('刚响过更重要的声音，较轻的让路：答对之后紧跟的"选中"不再响', () {
      final r = RecordingFeedback();
      r.feedback.fire(FeedbackEvent.correct);
      r.advance(const Duration(milliseconds: 100));
      r.feedback.fire(FeedbackEvent.select);
      expect(r.player.sounds, [AppSound.correct]);
      // 过了一会儿就可以了
      r.advance(const Duration(milliseconds: 500));
      r.feedback.fire(FeedbackEvent.select);
      expect(r.player.sounds, [AppSound.correct, AppSound.select]);
    });

    test('先响轻的，紧接着响重要的：都响（重要的盖过去）', () {
      final r = RecordingFeedback();
      r.feedback.fire(FeedbackEvent.select);
      r.advance(const Duration(milliseconds: 100));
      r.feedback.fire(FeedbackEvent.correct);
      expect(r.player.sounds, [AppSound.select, AppSound.correct]);
    });

    test('做完一组的 complete 盖过刚响的答对', () {
      final r = RecordingFeedback();
      r.feedback.fire(FeedbackEvent.correct);
      r.advance(const Duration(milliseconds: 300));
      r.feedback.fire(FeedbackEvent.complete);
      expect(r.player.sounds, [AppSound.correct, AppSound.complete]);
    });

    test('播放器出错不影响界面', () async {
      final r = RecordingFeedback();
      r.player.failWith = StateError('没有声音设备');
      expect(() => r.feedback.fire(FeedbackEvent.correct), returnsNormally);
      await Future<void>.delayed(Duration.zero);
    });
  });

  group('音效文件', () {
    final dir = Directory('assets/sounds');

    test('每个音效都有文件，每个文件 ≤ 40 KB，合计 ≤ 300 KB', () {
      var total = 0;
      for (final sound in AppSound.values) {
        final file = File('assets/${sound.asset}');
        expect(file.existsSync(), isTrue, reason: '缺少 ${file.path}');
        final size = file.lengthSync();
        expect(size, lessThanOrEqualTo(40 * 1024), reason: sound.name);
        total += size;
      }
      expect(total, lessThanOrEqualTo(300 * 1024));
    });

    test('没有多余的文件（删了音效要同步删文件）', () {
      final names = {for (final s in AppSound.values) '${s.file}.wav'};
      for (final f in dir.listSync().whereType<File>()) {
        final name = f.uri.pathSegments.last;
        if (name.endsWith('.wav')) {
          expect(names, contains(name), reason: '$name 没有对应的 AppSound');
        }
      }
    });

    test('是单声道、16 位、22.05 kHz 的 WAV，峰值不超过 -1 dBFS', () {
      for (final sound in AppSound.values) {
        final bytes = File('assets/${sound.asset}').readAsBytesSync();
        final data = ByteData.sublistView(bytes);
        expect(String.fromCharCodes(bytes.sublist(0, 4)), 'RIFF');
        expect(String.fromCharCodes(bytes.sublist(8, 12)), 'WAVE');
        expect(
          data.getUint16(22, Endian.little),
          1,
          reason: '${sound.name} 声道',
        );
        expect(data.getUint32(24, Endian.little), 22050, reason: sound.name);
        expect(data.getUint16(34, Endian.little), 16, reason: sound.name);
        // 找 data 块
        var offset = 12;
        while (offset < bytes.length - 8) {
          final id = String.fromCharCodes(bytes.sublist(offset, offset + 4));
          final length = data.getUint32(offset + 4, Endian.little);
          if (id == 'data') {
            var peak = 0;
            for (var i = 0; i < length; i += 2) {
              final v = data.getInt16(offset + 8 + i, Endian.little).abs();
              if (v > peak) peak = v;
            }
            // -1 dBFS ≈ 0.891
            expect(peak / 32768, lessThanOrEqualTo(0.8913), reason: sound.name);
            break;
          }
          offset += 8 + length;
        }
      }
    });
  });
}
