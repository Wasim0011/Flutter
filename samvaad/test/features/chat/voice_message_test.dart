import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:samvaad/features/auth/domain/entities/app_user.dart';
import 'package:samvaad/features/auth/presentation/controllers/onboarding_controller.dart';
import 'package:samvaad/features/auth/presentation/providers/auth_providers.dart';
import 'package:samvaad/features/auth/presentation/providers/profile_photo_providers.dart';
import 'package:samvaad/features/chat/data/services/voice_recorder_service.dart';
import 'package:samvaad/features/chat/domain/entities/conversation.dart';
import 'package:samvaad/features/chat/domain/entities/message.dart';
import 'package:samvaad/features/chat/presentation/controllers/message_thread_controller.dart';
import 'package:samvaad/features/chat/presentation/pages/conversation_page.dart';
import 'package:samvaad/features/chat/presentation/providers/chat_providers.dart';
import 'package:samvaad/features/chat/presentation/widgets/voice_message_player.dart';

import 'fakes/fake_chat_repository.dart';

class _FakeVoiceRecorderService implements VoiceRecorderService {
  final StreamController<String> _transcriptController =
      StreamController<String>.broadcast();
  final StreamController<double> _amplitudeController =
      StreamController<double>.broadcast();
  bool started = false;
  bool cancelled = false;
  RecordedVoiceNote noteToReturn = RecordedVoiceNote(
    bytes: Uint8List.fromList(<int>[10, 20, 30, 40]),
    fileName: 'voice_test.m4a',
    duration: const Duration(seconds: 6),
    transcript: 'Meet me at five',
  );

  @override
  Stream<String> get liveTranscriptStream => _transcriptController.stream;

  @override
  Stream<double> get amplitudeStream => _amplitudeController.stream;

  @override
  Future<bool> startRecording({bool enableAutoCaption = true}) async {
    started = true;
    return true;
  }

  void emitLiveTranscript(String text) {
    _transcriptController.add(text);
  }

  @override
  Future<RecordedVoiceNote?> stopRecording() async {
    started = false;
    return noteToReturn;
  }

  @override
  Future<void> cancelRecording() async {
    started = false;
    cancelled = true;
  }

  @override
  Future<void> dispose() async {
    await _transcriptController.close();
    await _amplitudeController.close();
  }
}

class _FakeVoicePlaybackController implements VoicePlaybackController {
  final StreamController<Duration> _positionController =
      StreamController<Duration>.broadcast();
  final StreamController<Duration> _durationController =
      StreamController<Duration>.broadcast();
  final StreamController<bool> _playingController =
      StreamController<bool>.broadcast();
  final StreamController<void> _completedController =
      StreamController<void>.broadcast();

  String? playedUrl;
  bool paused = false;
  Duration? seekedTo;

  @override
  Stream<Duration> get positionStream => _positionController.stream;

  @override
  Stream<Duration> get durationStream => _durationController.stream;

  @override
  Stream<bool> get isPlayingStream => _playingController.stream;

  @override
  Stream<void> get completedStream => _completedController.stream;

  @override
  Future<void> playUrl(String url) async {
    playedUrl = url;
    paused = false;
    _playingController.add(true);
  }

  @override
  Future<void> playBytes(Uint8List bytes) async {
    paused = false;
    _playingController.add(true);
  }

  @override
  Future<void> pause() async {
    paused = true;
    _playingController.add(false);
  }

  @override
  Future<void> resume() async {
    paused = false;
    _playingController.add(true);
  }

  @override
  Future<void> seek(Duration position) async {
    seekedTo = position;
    _positionController.add(position);
  }

  @override
  Future<void> dispose() async {
    await _positionController.close();
    await _durationController.close();
    await _playingController.close();
    await _completedController.close();
  }
}

void main() {
  group('Voice messages & audio notes', () {
    test('previewLabel formats audio messages with and without captions', () {
      final audioOnly = Message(
        id: 'm1',
        conversationId: 'c1',
        senderId: 'u1',
        text: '',
        sentAt: DateTime(2026, 12, 15, 0, 30),
        type: MessageType.audio,
        audioUrl: 'https://example.com/voice.m4a',
        audioDurationMs: 5000,
      );
      expect(audioOnly.isAudio, isTrue);
      expect(audioOnly.audioDuration, const Duration(seconds: 5));
      expect(audioOnly.previewLabel, '🎤 Voice message');

      final audioWithCaption = Message(
        id: 'm2',
        conversationId: 'c1',
        senderId: 'u1',
        text: 'On my way now',
        sentAt: DateTime(2026, 12, 15, 0, 31),
        type: MessageType.audio,
        audioUrl: 'https://example.com/voice2.m4a',
        audioDurationMs: 4000,
      );
      expect(audioWithCaption.previewLabel, '🎤 On my way now');
    });

    testWidgets('records voice note, sends it, and supports inline playback', (
      tester,
    ) async {
      final fakeRepo = FakeChatRepository();
      final fakeRecorder = _FakeVoiceRecorderService();
      final fakePlayback = _FakeVoicePlaybackController();
      addTearDown(() async {
        fakeRepo.dispose();
        await fakeRecorder.dispose();
        await fakePlayback.dispose();
      });

      final convResult = await fakeRepo.createOrGetDirectConversation(
        currentUserId: 'u1',
        otherUserId: 'u2',
      );
      late Conversation conv;
      convResult.fold(onSuccess: (c) => conv = c, onFailure: (_) {});

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            chatRepositoryProvider.overrideWithValue(fakeRepo),
            authStateChangesProvider.overrideWith(
              (ref) => Stream<AppUser?>.value(
                const AppUser(id: 'u1', phoneNumber: '+919876543210'),
              ),
            ),
            communicationPreferenceProvider(
              'u1',
            ).overrideWith((ref) async => CommunicationPreference.noPreference),
            messageThreadProvider(
              conv.id,
            ).overrideWith((ref) => fakeRepo.watchMessages(conv.id)),
            userPhotoUrlProvider(
              'u2',
            ).overrideWith((ref) => Stream<String?>.value(null)),
          ],
          child: MaterialApp(
            home: ConversationPage(
              conversationId: conv.id,
              title: 'Wasim',
              voiceRecorder: fakeRecorder,
              voicePlaybackFactory: (_) => fakePlayback,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      // 1. Tap microphone to start recording
      await tester.tap(find.byTooltip('Record voice message'));
      await tester.pump();
      await tester.pump();
      expect(fakeRecorder.started, isTrue);
      expect(find.text('Recording...'), findsOneWidget);

      // 2. Stop recording to enter review mode
      await tester.tap(find.bySemanticsLabel('Stop recording'));
      await tester.pump();
      await tester.pump();
      expect(find.text('Voice note (0:06)'), findsOneWidget);

      // 3. Send the recorded voice note
      await tester.tap(find.bySemanticsLabel('Send voice message'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      // Inline voice bubble renders with duration and closed caption
      expect(find.text('0:06'), findsOneWidget);
      expect(find.text('Meet me at five'), findsOneWidget);

      // 4. Play and pause inline audio
      await tester.tap(find.bySemanticsLabel('Play voice message'));
      await tester.pump();
      expect(fakePlayback.playedUrl, 'https://example.com/fake_voice_test.m4a');

      await tester.tap(find.bySemanticsLabel('Pause voice message'));
      await tester.pump();
      expect(fakePlayback.paused, isTrue);
    });
  });
}
