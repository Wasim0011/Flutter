// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'incoming_call_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Most recent non-stale call ringing for [userId].

@ProviderFor(nextIncomingCall)
final nextIncomingCallProvider = NextIncomingCallFamily._();

/// Most recent non-stale call ringing for [userId].

final class NextIncomingCallProvider
    extends $FunctionalProvider<AsyncValue<Call?>, Call?, Stream<Call?>>
    with $FutureModifier<Call?>, $StreamProvider<Call?> {
  /// Most recent non-stale call ringing for [userId].
  NextIncomingCallProvider._({
    required NextIncomingCallFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'nextIncomingCallProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$nextIncomingCallHash();

  @override
  String toString() {
    return r'nextIncomingCallProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $StreamProviderElement<Call?> $createElement($ProviderPointer pointer) =>
      $StreamProviderElement(pointer);

  @override
  Stream<Call?> create(Ref ref) {
    final argument = this.argument as String;
    return nextIncomingCall(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is NextIncomingCallProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$nextIncomingCallHash() => r'4dbf23a6177304605bc4836372a7be7da377bc9e';

/// Most recent non-stale call ringing for [userId].

final class NextIncomingCallFamily extends $Family
    with $FunctionalFamilyOverride<Stream<Call?>, String> {
  NextIncomingCallFamily._()
    : super(
        retry: null,
        name: r'nextIncomingCallProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// Most recent non-stale call ringing for [userId].

  NextIncomingCallProvider call(String userId) =>
      NextIncomingCallProvider._(argument: userId, from: this);

  @override
  String toString() => r'nextIncomingCallProvider';
}

@ProviderFor(watchCall)
final watchCallProvider = WatchCallFamily._();

final class WatchCallProvider
    extends $FunctionalProvider<AsyncValue<Call?>, Call?, Stream<Call?>>
    with $FutureModifier<Call?>, $StreamProvider<Call?> {
  WatchCallProvider._({
    required WatchCallFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'watchCallProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$watchCallHash();

  @override
  String toString() {
    return r'watchCallProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $StreamProviderElement<Call?> $createElement($ProviderPointer pointer) =>
      $StreamProviderElement(pointer);

  @override
  Stream<Call?> create(Ref ref) {
    final argument = this.argument as String;
    return watchCall(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is WatchCallProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$watchCallHash() => r'307a214cfaf657c34dc5d62a11ef75e3772d8b2e';

final class WatchCallFamily extends $Family
    with $FunctionalFamilyOverride<Stream<Call?>, String> {
  WatchCallFamily._()
    : super(
        retry: null,
        name: r'watchCallProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  WatchCallProvider call(String callId) =>
      WatchCallProvider._(argument: callId, from: this);

  @override
  String toString() => r'watchCallProvider';
}

@ProviderFor(callPeerProfile)
final callPeerProfileProvider = CallPeerProfileFamily._();

final class CallPeerProfileProvider
    extends
        $FunctionalProvider<
          AsyncValue<CallPeerProfile>,
          CallPeerProfile,
          FutureOr<CallPeerProfile>
        >
    with $FutureModifier<CallPeerProfile>, $FutureProvider<CallPeerProfile> {
  CallPeerProfileProvider._({
    required CallPeerProfileFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'callPeerProfileProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$callPeerProfileHash();

  @override
  String toString() {
    return r'callPeerProfileProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $FutureProviderElement<CallPeerProfile> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<CallPeerProfile> create(Ref ref) {
    final argument = this.argument as String;
    return callPeerProfile(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is CallPeerProfileProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$callPeerProfileHash() => r'8955e94e156de1f06725b249f4f07efb43760e64';

final class CallPeerProfileFamily extends $Family
    with $FunctionalFamilyOverride<FutureOr<CallPeerProfile>, String> {
  CallPeerProfileFamily._()
    : super(
        retry: null,
        name: r'callPeerProfileProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  CallPeerProfileProvider call(String userId) =>
      CallPeerProfileProvider._(argument: userId, from: this);

  @override
  String toString() => r'callPeerProfileProvider';
}
