import 'package:get_it/get_it.dart';

import '../../../Module/Login/Repository/login_repository.dart';
import '../../../Module/Splash/Repository/splash_repository.dart';
import '../../network/apiService.dart';
import '../../network/apiServiceHandle.dart';
import '../../network/mockApiService.dart';
import '../../services/secure_storage_service.dart';
import '../../services/session_service.dart';

final GetIt getIt = GetIt.instance;

/// Registers services and repositories. Cubits are NOT registered here;
/// they are created in the widget tree and pull dependencies from [getIt].
void APIServiceLauncher() {
  /// 1. Core services
  getIt.registerLazySingleton<SecureStorageService>(
    () => SecureStorageService(),
  );
  getIt.registerLazySingleton<SessionService>(
    () => SessionService(getIt<SecureStorageService>()),
  );

  /// 2. API service + response handler.
  /// To use a real backend, register an HTTP implementation of
  /// BaseAPIService here instead of MockApiService - nothing else changes.
  getIt.registerLazySingleton<BaseAPIService>(() => MockApiService());
  getIt.registerLazySingleton<APIServiceHandlerImpl>(
    () => APIServiceHandlerImpl(),
  );

  /// 3. Repositories
  getIt.registerLazySingleton<SplashRepository>(
    () => SplashRepository(getIt<SessionService>()),
  );
  getIt.registerLazySingleton<LoginRepository>(
    () => LoginRepository(
      getIt<BaseAPIService>(),
      getIt<APIServiceHandlerImpl>(),
      getIt<SessionService>(),
    ),
  );
}
