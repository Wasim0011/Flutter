// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'call_session_controller.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(CallSessionController)
final callSessionControllerProvider = CallSessionControllerProvider._();

final class CallSessionControllerProvider
    extends $NotifierProvider<CallSessionController, CallSessionState> {
  CallSessionControllerProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'callSessionControllerProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$callSessionControllerHash();

  @$internal
  @override
  CallSessionController create() => CallSessionController();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(CallSessionState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<CallSessionState>(value),
    );
  }
}

String _$callSessionControllerHash() =>
    r'bb116d42f43554e8f0be254a3287c619fd2e7f07';

abstract class _$CallSessionController extends $Notifier<CallSessionState> {
  CallSessionState build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<CallSessionState, CallSessionState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<CallSessionState, CallSessionState>,
              CallSessionState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
