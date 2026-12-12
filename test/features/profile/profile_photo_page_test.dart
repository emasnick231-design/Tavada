import 'dart:typed_data';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:tavada_eats/core/di/injection.dart';
import 'package:tavada_eats/core/error/failure.dart';
import 'package:tavada_eats/core/models/user_profile.dart';
import 'package:tavada_eats/core/session/session_cubit.dart';
import 'package:tavada_eats/features/profile/domain/repositories/account_settings_repository.dart';
import 'package:tavada_eats/features/profile/presentation/pages/profile_photo_page.dart';

import '../../helpers/helpers.dart';

class _Session extends MockCubit<SessionState> implements SessionCubit {}

class _Settings extends Mock implements AccountSettingsRepository {}

void main() {
  const user = UserProfile(
    id: 'u_tunde',
    firstName: 'Tunde',
    lastName: 'Bakare',
    email: 't@x.com',
    avatarUrl: 'assets/images/avatars/parrot.png',
  );
  const photo = 'assets/images/avatars/reviewer_kemi.jpg';
  late _Session session;
  late _Settings settings;

  setUpAll(() => registerFallbackValue(Uint8List(0)));

  setUp(() {
    session = _Session();
    settings = _Settings();
    sl.registerSingleton<AccountSettingsRepository>(settings);
  });

  tearDown(sl.reset);

  void signedIn(UserProfile u) {
    final state = SessionState(user: u);
    when(() => session.state).thenReturn(state);
    whenListen(
      session,
      const Stream<SessionState>.empty(),
      initialState: state,
    );
  }

  // Pictures keep a shimmer running while they load, so never "settle".
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }
  }

  Future<void> open(WidgetTester tester) {
    // A phone screen, so the framing buttons are on screen.
    tester.view.physicalSize = const Size(390, 845) * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    return tester.pumpApp(
      BlocProvider<SessionCubit>.value(
        value: session,
        // The picker hands back a real file from the repo.
        child: ProfilePhotoPage(picker: (_) async => photo),
      ),
    );
  }

  testWidgets('pick, frame and save: uploads a 512 px PNG and updates the '
      'session', (tester) async {
    signedIn(user);
    const updated = UserProfile(
      id: 'u_tunde',
      firstName: 'Tunde',
      lastName: 'Bakare',
      email: 't@x.com',
      avatarUrl: '/data/mock_media/avatar.png',
    );
    Uint8List? sent;
    when(() => settings.updateAvatar(any())).thenAnswer((i) async {
      sent = i.positionalArguments.first as Uint8List;
      return const Right<Failure, UserProfile>(updated);
    });
    await open(tester);
    await settle(tester);
    expect(find.text('Remove photo'), findsNothing); // default avatar

    await tester.tap(find.text('Choose from library'));
    await settle(tester);
    expect(find.text('Move and scale'), findsOneWidget);

    await tester.runAsync(() async {
      await tester.tap(find.text('Use this photo'));
      // Let the boundary render to an image and the cubit finish.
      for (var i = 0; i < 20 && sent == null; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        await tester.pump();
      }
    });
    await settle(tester);

    expect(sent, isNotNull);
    expect(sent!.sublist(0, 4), [0x89, 0x50, 0x4E, 0x47]); // PNG
    // Width and height live big-endian at bytes 16..23 of the IHDR chunk.
    final header = ByteData.sublistView(sent!, 16, 24);
    expect(header.getUint32(0), 512);
    expect(header.getUint32(4), 512);
    verify(() => session.updateUser(updated)).called(1);
    expect(find.text('Profile photo updated'), findsOneWidget);
    expect(find.text('Profile photo'), findsOneWidget); // back on overview
    await tester.pump(const Duration(seconds: 3)); // toast goes away
  });

  testWidgets('remove asks first, then resets to the default avatar', (
    tester,
  ) async {
    signedIn(user.copyWith(avatarUrl: photo));
    when(settings.removeAvatar).thenAnswer(
      (_) async => const Right<Failure, UserProfile>(user),
    );
    await open(tester);
    await settle(tester);

    await tester.tap(find.text('Remove photo'));
    await settle(tester);
    expect(find.text('Remove your photo?'), findsOneWidget);
    await tester.tap(find.text('Remove'));
    await settle(tester);

    verify(settings.removeAvatar).called(1);
    verify(() => session.updateUser(user)).called(1);
    expect(find.text('Profile photo removed'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3)); // toast goes away
  });
}
