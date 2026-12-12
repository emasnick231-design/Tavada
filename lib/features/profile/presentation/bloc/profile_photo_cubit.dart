import 'dart:typed_data';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:meta/meta.dart';
import 'package:tavada_eats/core/bloc/view_status.dart';
import 'package:tavada_eats/core/error/failure.dart';
import 'package:tavada_eats/core/error/result.dart';
import 'package:tavada_eats/core/models/user_profile.dart';
import 'package:tavada_eats/features/profile/domain/repositories/account_settings_repository.dart';

/// What the last successful save did to the profile photo.
enum PhotoChange { updated, removed }

@immutable
class ProfilePhotoState {
  const ProfilePhotoState({
    this.pickedPath,
    this.status = SubmitStatus.idle,
    this.failure,
    this.change,
    this.updatedUser,
  });

  /// A photo the customer picked and is now framing; `null` on the
  /// overview.
  final String? pickedPath;
  final SubmitStatus status;
  final Failure? failure;
  final PhotoChange? change;

  /// The account after the change, for the session.
  final UserProfile? updatedUser;

  bool get isFraming => pickedPath != null;
}

/// Changes or removes the signed-in customer's profile photo.
///
/// Flow: [picked] a photo → frame it on screen → [upload] the framed
/// square; or [remove] to go back to the default avatar.
class ProfilePhotoCubit extends Cubit<ProfilePhotoState> {
  ProfilePhotoCubit(this._repository, {this.onSaved})
    : super(const ProfilePhotoState());

  final AccountSettingsRepository _repository;

  /// Runs once the server saved the change — even when the screen (and this
  /// cubit) was closed meanwhile — so the session shows the new photo.
  final void Function(UserProfile user)? onSaved;

  /// Ignored while saving: the save in flight is for the current photo.
  void picked(String path) {
    if (state.status.isSubmitting) return;
    emit(ProfilePhotoState(pickedPath: path));
  }

  /// Back to the overview without saving (not while a save is running).
  void cancelFraming() {
    if (state.status.isSubmitting) return;
    emit(const ProfilePhotoState());
  }

  Future<void> upload(Uint8List bytes) => _save(
    PhotoChange.updated,
    () => _repository.updateAvatar(bytes),
  );

  Future<void> remove() => _save(PhotoChange.removed, _repository.removeAvatar);

  Future<void> _save(
    PhotoChange change,
    FutureResult<UserProfile> Function() run,
  ) async {
    if (state.status.isSubmitting) return;
    final picked = state.pickedPath;
    emit(
      ProfilePhotoState(pickedPath: picked, status: SubmitStatus.submitting),
    );
    final result = await run();
    result.fold((_) {}, (user) => onSaved?.call(user));
    if (isClosed) return;
    emit(
      result.fold(
        // Keep the framing open so a failed upload can be retried.
        (f) => ProfilePhotoState(
          pickedPath: picked,
          status: SubmitStatus.failure,
          failure: f,
        ),
        (user) => ProfilePhotoState(
          status: SubmitStatus.success,
          change: change,
          updatedUser: user,
        ),
      ),
    );
  }
}
