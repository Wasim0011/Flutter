/// Domain representation of an authenticated Samvaad user.
class AppUser {
  const AppUser({
    required this.id,
    required this.phoneNumber,
    this.displayName,
    this.communicationPreference,
    this.photoUrl,
  });

  /// Stable unique identifier for this user.
  final String id;

  /// E.164-formatted phone number (e.g. "+919876543210") used to sign in.
  final String phoneNumber;

  /// Optional display name, set during onboarding. Null until then.
  final String? displayName;

  /// How this user prefers to communicate. Null until onboarding sets it.
  final CommunicationPreference? communicationPreference;

  /// Optional HTTPS download URL for the user's profile picture.
  final String? photoUrl;

  AppUser copyWith({
    String? id,
    String? phoneNumber,
    String? displayName,
    CommunicationPreference? communicationPreference,
    String? photoUrl,
  }) {
    return AppUser(
      id: id ?? this.id,
      phoneNumber: phoneNumber ?? this.phoneNumber,
      displayName: displayName ?? this.displayName,
      communicationPreference:
          communicationPreference ?? this.communicationPreference,
      photoUrl: photoUrl ?? this.photoUrl,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AppUser &&
          other.id == id &&
          other.phoneNumber == phoneNumber &&
          other.displayName == displayName &&
          other.communicationPreference == communicationPreference &&
          other.photoUrl == photoUrl);

  @override
  int get hashCode => Object.hash(
    id,
    phoneNumber,
    displayName,
    communicationPreference,
    photoUrl,
  );

  @override
  String toString() =>
      'AppUser(id: $id, phoneNumber: $phoneNumber, displayName: $displayName, '
      'communicationPreference: $communicationPreference, photoUrl: $photoUrl)';
}

/// How a user prefers to communicate within Samvaad.
enum CommunicationPreference {
  captionsFirst,
  signLanguage,
  textFirst,
  noPreference,
}
