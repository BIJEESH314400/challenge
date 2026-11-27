import 'dart:convert';

import 'package:challenge/Module/Splash/Repository/splash_repository.dart';
import 'package:challenge/Module/Splash/bloc/splash_cubit.dart';
import 'package:challenge/Module/Splash/bloc/splash_state.dart';
import 'package:challenge/Module/Splash/model/splash_model.dart';
import 'package:challenge/core/config/config.dart';
import 'package:challenge/core/model/user_model.dart';
import 'package:challenge/core/services/session_service.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fakes.dart';

void main() {
  const Duration fast = Duration(milliseconds: 100);

  SplashCubit buildCubit(FakeStorage storage) => SplashCubit(
        repository: SplashRepository(SessionService(storage)),
        minDuration: fast,
      );

  test('no saved session -> goes to login', () async {
    final cubit = buildCubit(FakeStorage());
    await cubit.start();

    expect(cubit.state.status, SplashStatus.completed);
    expect(cubit.state.progress, 1);
    expect(cubit.state.destination, SplashDestination.login);
    await cubit.close();
  });

  test('saved token + user -> goes to home (auto-login)', () async {
    const user = UserModel(
      id: 'U-1',
      name: 'Test',
      email: 't@nordicfleet.io',
      role: UserRole.inspector,
    );
    final cubit = buildCubit(FakeStorage({
      Config.keyToken: 'mock-token',
      Config.keyUser: jsonEncode(user.toJson()),
    }));
    await cubit.start();

    expect(cubit.state.destination, SplashDestination.home);
    await cubit.close();
  });

  test('corrupted saved user -> goes to login and clears storage', () async {
    final storage = FakeStorage({
      Config.keyToken: 'mock-token',
      Config.keyUser: 'not-json',
    });
    final cubit = buildCubit(storage);
    await cubit.start();

    expect(cubit.state.destination, SplashDestination.login);
    expect(storage.data, isEmpty);
    await cubit.close();
  });
}
