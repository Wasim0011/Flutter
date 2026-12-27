import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

class CallTonePlayer {
  final AudioPlayer _player = AudioPlayer();

  Future<void> playRingback() => _playLoop(
    assetPath: 'audio/ringback.wav',
    usage: AndroidUsageType.voiceCommunicationSignalling,
    speakerphone: false,
  );

  Future<void> playRingtone() => _playLoop(
    assetPath: 'audio/ringtone.wav',
    usage: AndroidUsageType.notificationRingtone,
    speakerphone: true,
  );

  Future<void> _playLoop({
    required String assetPath,
    required AndroidUsageType usage,
    required bool speakerphone,
  }) async {
    try {
      await _player.stop();
      await _player.setReleaseMode(ReleaseMode.loop);
      await _player.setAudioContext(
        AudioContext(
          android: AudioContextAndroid(
            isSpeakerphoneOn: speakerphone,
            contentType: AndroidContentType.sonification,
            usageType: usage,
            audioFocus: AndroidAudioFocus.gainTransientMayDuck,
          ),
        ),
      );
      await _player.play(AssetSource(assetPath));
    } catch (e) {
      debugPrint('CallTonePlayer ($assetPath): $e');
    }
  }

  Future<void> stop() async {
    try {
      await _player.stop();
    } catch (_) {}
  }

  Future<void> dispose() async {
    try {
      await _player.dispose();
    } catch (_) {}
  }
}
