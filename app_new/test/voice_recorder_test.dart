import 'package:doc_van_ban/services/voice_recorder.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('analyze file WAV that (15,7s, giong Ngoc An)', () async {
    final q = await VoiceRecorder.analyze('/tmp/test-ref.wav');
    print('seconds=${q.seconds.toStringAsFixed(1)} '
        'rate=${q.sampleRate} rms=${q.rms.toStringAsFixed(3)} '
        'peak=${q.peak.toStringAsFixed(3)} '
        'clip=${q.clippingPercent.toStringAsFixed(2)}% '
        'noise=${q.noiseFloor.toStringAsFixed(4)} '
        'silence=${q.silenceRatio.toStringAsFixed(2)}');
    print('verdict: ${q.verdict}');
    expect(q.seconds, closeTo(15.7, 0.1));
    expect(q.sampleRate, 44100);
    expect(q.longEnough, isTrue);
    expect(q.rms, greaterThan(0));
    expect(q.peak, lessThanOrEqualTo(1.0));
  }, timeout: const Timeout(Duration(minutes: 2)));
}
