import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';
import 'package:tavada_eats/core/models/delivery_address.dart';
import 'package:tavada_eats/core/models/user_profile.dart';
import 'package:tavada_eats/core/session/user_data_vault.dart';
import 'package:tavada_eats/core/storage/secure_storage.dart';

part 'session_cubit.freezed.dart';
part 'session_cubit.g.dart';

/// App-wide session: who is using the app and where we deliver to.
///
/// Persisted with HydratedBloc, observed by the router for redirects.
@freezed
abstract class SessionState with _$SessionState {
  const factory SessionState({
    /// Set once the user passed the welcome screen (signed in or as guest).
    @Default(false) bool hasCompletedWelcome,

    /// Signed-in customer; `null` means guest.
    UserProfile? user,

    /// Current delivery address chosen in onboarding/home/checkout.
    DeliveryAddress? address,
  }) = _SessionState;

  const SessionState._();

  factory SessionState.fromJson(Map<String, dynamic> json) =>
      _$SessionStateFromJson(json);

  bool get isAuthenticated => user != null;
  bool get isGuest => user == null;
  bool get needsAddress => address == null;
}

class SessionCubit extends HydratedCubit<SessionState> {
  SessionCubit(this._secureStorage, {this._vault})
    : super(const SessionState());

  final SecureStorage _secureStorage;

  /// Keeps each customer's delivery address while they are signed out.
  final UserDataVault? _vault;

  /// "Continue as guest" on the welcome screen. Only lasts for this launch:
  /// see [fromJson].
  void continueAsGuest() => emit(state.copyWith(hasCompletedWelcome: true));

  /// Called by the auth feature after a successful sign in / sign up.
  ///
  /// A returning customer gets their own delivery address back. A guest who
  /// just picked an address keeps it; switching straight from another
  /// account never keeps that account's address.
  Future<void> signIn({
    required UserProfile user,
    required String accessToken,
    String? refreshToken,
  }) async {
    await _secureStorage.writeTokens(
      accessToken: accessToken,
      refreshToken: refreshToken,
    );
    final previous = state.user;
    var address = state.address;
    if (previous != null && previous.id != user.id) {
      await _vault?.saveAddress(previous.id, address);
      address = null;
    }
    address = _vault?.address(user.id) ?? address;
    emit(
      state.copyWith(user: user, address: address, hasCompletedWelcome: true),
    );
  }

  /// Replaces the signed-in customer's profile after they edited it.
  ///
  /// Only for that same customer: an answer that lands after they signed
  /// out (or switched account) must not sign them back in, without tokens,
  /// or overwrite someone else's profile.
  void updateUser(UserProfile user) {
    if (state.user?.id != user.id) return;
    emit(state.copyWith(user: user));
  }

  void setAddress(DeliveryAddress address) =>
      emit(state.copyWith(address: address));

  /// Clears credentials and returns the user to the welcome screen.
  ///
  /// Nothing about the customer stays visible to the next person on the
  /// device: their delivery address is put away in the [UserDataVault] and
  /// comes back only when they sign in again.
  Future<void> signOut() async {
    final user = state.user;
    try {
      if (user != null) await _vault?.saveAddress(user.id, state.address);
      await _secureStorage.clear();
    } finally {
      // Even if storage fails, the customer must end up signed out.
      emit(
        state.copyWith(user: null, address: null, hasCompletedWelcome: false),
      );
    }
  }

  /// Run once at launch: a session restored as a guest (fresh install, iOS
  /// reinstall whose Keychain survived, unreadable saved session) must not
  /// keep a previous customer's tokens around.
  Future<void> reconcileCredentials() async {
    if (state.isGuest) await _secureStorage.clear();
  }

  @override
  SessionState? fromJson(Map<String, dynamic> json) {
    final restored = SessionState.fromJson(json);
    // Anyone without an account starts every launch on the welcome screen
    // (sign up / log in / continue as guest); only signed-in customers go
    // straight to the app. The delivery address is kept either way.
    return restored.isGuest
        ? restored.copyWith(hasCompletedWelcome: false)
        : restored;
  }

  @override
  Map<String, dynamic>? toJson(SessionState state) => state.toJson();
}
