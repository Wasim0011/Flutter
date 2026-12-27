import 'package:flutter/foundation.dart';
import 'package:livekit_client/livekit_client.dart';

/// Thin wrapper around a LiveKit [Room] connection.
class LiveKitRoomService {
  Room? _room;
  CameraPosition _cameraPosition = CameraPosition.front;

  Room get room =>
      _room ?? (throw StateError('Not connected — call connect() first.'));

  bool get isConnected => _room != null;
  CameraPosition get cameraPosition => _cameraPosition;

  Future<void> connect({
    required String url,
    required String token,
    bool enableCamera = true,
  }) async {
    _cameraPosition = CameraPosition.front;
    final Room room = Room();
    await room.connect(url, token);
    await room.localParticipant?.setCameraEnabled(enableCamera);
    await room.localParticipant?.setMicrophoneEnabled(true);
    _room = room;
    await setSpeakerEnabled(enableCamera);
  }

  Future<void> setCameraEnabled(bool enabled) async {
    await _room?.localParticipant?.setCameraEnabled(enabled);
  }

  Future<void> setMicrophoneEnabled(bool enabled) async {
    await _room?.localParticipant?.setMicrophoneEnabled(enabled);
  }

  Future<void> setSpeakerEnabled(bool enabled) async {
    try {
      // livekit_client 2.15+: replaces deprecated Hardware.instance.setSpeakerphoneOn.
      // If your analyzer asks for a force parameter, pass force: true.
      await AudioManager.instance.setSpeakerOutputPreferred(enabled);
    } catch (e) {
      debugPrint('Speaker route failed: $e');
    }
  }

  Future<void> switchCamera() async {
    final LocalVideoTrack? track = _room
        ?.localParticipant
        ?.videoTrackPublications
        .where((pub) => pub.track != null && !pub.muted)
        .map((pub) => pub.track)
        .firstOrNull;
    if (track == null) return;

    final CameraPosition next = _cameraPosition == CameraPosition.front
        ? CameraPosition.back
        : CameraPosition.front;
    await track.setCameraPosition(next);
    _cameraPosition = next;
  }

  Future<void> disconnect() async {
    await _room?.disconnect();
    await _room?.dispose();
    _room = null;
    _cameraPosition = CameraPosition.front;
  }
}
