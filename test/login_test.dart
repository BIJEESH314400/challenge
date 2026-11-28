import 'package:challenge/Module/Login/Repository/login_repository.dart';
import 'package:challenge/Module/Login/bloc/login_cubit.dart';
import 'package:challenge/Module/Login/bloc/login_validation.dart';
import 'package:challenge/core/commonApiBloc/commonStateBloc.dart';
import 'package:challenge/core/config/config.dart';
import 'package:challenge/core/model/user_model.dart';
import 'package:challenge/core/network/apiServiceHandle.dart';
import 'package:challenge/core/network/apiUrls.dart';
import 'package:challenge/core/network/mockApiService.dart';
import 'package:challenge/core/network/results.dart';
import 'package:challenge/core/services/session_service.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fakes.dart';

void main() {
  group('LoginValidation', () {
    test('email rules', () {
      expect(LoginValidation.email(''), isNotNull);
      expect(LoginValidation.email('not-an-email'), isNotNull);
      expect(LoginValidation.email('a@b.io'), isNull);
    });

    test('password needs 8+ characters', () {
      expect(LoginValidation.password('short'), isNotNull);
      expect(LoginValidation.password('12345678'), isNull);
    });

    test('fleet domain check', () {
      expect(LoginValidation.isFleetDomain('x@nordicfleet.io'), isTrue);
      expect(LoginValidation.isFleetDomain('x@gmail.com'), isFalse);
      expect(LoginValidation.isFleetDomain('nordicfleet.io'), isFalse);
    });
  });

  group('MockApiService', () {
    final api = MockApiService(
      bundle: FakeBundle(testUsersJson),
      latency: Duration.zero,
    );

    test('demo/login returns a server-style body', () async {
      final result = await api.postAPICall(APIURLS.login, {
        'email': 'inspector@nordicfleet.io',
        'password': 'Inspect#2026',
      });
      expect(result, isA<Success>());
      final body = (result as Success).model as Map<String, dynamic>;
      expect(body['StatusCode'], 0);
      expect(body['Token'], startsWith('mock.'));
      expect((body['User'] as Map).containsKey('password'), isFalse);
    });

    test('unknown URL -> 404 failure', () async {
      final result = await api.getAPICall('demo/unknown');
      expect(result, isA<Failure>());
      expect((result as Failure).errorCode, '404');
    });
  });

  group('LoginCubit', () {
    late FakeStorage storage;
    late SessionService session;
    late LoginRepository repository;
    late LoginCubit cubit;

    setUp(() {
      storage = FakeStorage();
      session = SessionService(storage);
      repository = LoginRepository(
        MockApiService(bundle: FakeBundle(testUsersJson), latency: Duration.zero),
        APIServiceHandlerImpl(),
        session,
      );
      cubit = LoginCubit(repository: repository);
    });

    tearDown(() => cubit.close());

    test('valid credentials -> Loading then Success, session saved', () async {
      final states = <APIState>[];
      final sub = cubit.stream.listen(states.add);

      await cubit.login(
        email: 'Inspector@NordicFleet.io ', // case + spaces are ignored
        password: 'Inspect#2026',
      );
      await Future<void>.delayed(Duration.zero);
      await sub.cancel();

      expect(states.first, isA<ApiLoading>());
      expect(states.last, isA<ApiSuccess<UserModel>>());
      final user = (states.last as ApiSuccess<UserModel>).data;
      expect(user.role, UserRole.inspector);

      // Secure token storage + in-memory session
      expect(storage.data[Config.keyToken], startsWith('mock.'));
      expect(session.isLoggedIn, isTrue);
    });

    test('supervisor gets supervisor role', () async {
      await cubit.login(email: 'boss@nordicfleet.io', password: 'Supervise#2026');
      final user = (cubit.state as ApiSuccess<UserModel>).data;
      expect(user.role, UserRole.supervisor);
    });

    test('wrong password -> Failure, nothing saved', () async {
      await cubit.login(email: 'inspector@nordicfleet.io', password: 'wrongpass1');

      expect(cubit.state, isA<ApiFailure>());
      expect((cubit.state as ApiFailure).error, 'Invalid email or password');
      expect((cubit.state as ApiFailure).errorCode, '401');
      expect(storage.data, isEmpty);
      expect(session.isLoggedIn, isFalse);
    });

    test('clearError resets failure to initial', () async {
      await cubit.login(email: 'inspector@nordicfleet.io', password: 'wrongpass1');
      cubit.clearError();
      expect(cubit.state, isA<ApiInitial>());
    });

    test('logout calls demo/logout and clears the session', () async {
      await cubit.login(email: 'inspector@nordicfleet.io', password: 'Inspect#2026');
      await repository.logout();
      expect(session.isLoggedIn, isFalse);
      expect(storage.data, isEmpty);
    });
  });
}
