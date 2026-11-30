import 'package:challenge/core/services/session_service.dart';
import 'package:get_it/get_it.dart';

import '../../../Module/Findings/Repository/findings_local_data_source.dart';
import '../../../Module/Findings/Repository/findings_repository.dart';
import '../../../Module/Home/Repository/home_repository.dart';
import '../../../Module/Login/Repository/login_repository.dart';
import '../../../Module/PartRecord/Repository/inspection_local_data_source.dart';
import '../../../Module/PartRecord/Repository/inspection_repository.dart';
import '../../../Module/ShipInspector/Repository/parts_repository.dart';
import '../../../Module/Splash/Repository/splash_repository.dart';
import '../../network/apiService.dart';
import '../../network/apiServiceHandle.dart';
import '../../network/mockApiService.dart';
import '../../database/app_database.dart';
import '../../services/local_asset_server.dart';
import '../../services/photo_service.dart';
import '../../services/secure_storage_service.dart';
import '../../services/voice_feedback_setting.dart';
import '../../services/voice_service.dart';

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
  // Serves assets/web + assets/models to the 3D WebView on 127.0.0.1.
  getIt.registerLazySingleton<LocalAssetServer>(() => LocalAssetServer());
  // Local SQLite database + evidence photos.
  getIt.registerLazySingleton<AppDatabase>(() => AppDatabase());
  getIt.registerLazySingleton<PhotoService>(() => PhotoService());
  getIt.registerLazySingleton<VoiceService>(() => SpeechToTextVoiceService());
  getIt.registerLazySingleton<SpeechOutput>(() => FlutterTtsSpeechOutput());
  getIt.registerLazySingleton<VoiceFeedbackSetting>(
    () => VoiceFeedbackSetting(getIt<SecureStorageService>()),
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
  getIt.registerLazySingleton<HomeRepository>(
    () => HomeRepository(
      getIt<BaseAPIService>(),
      getIt<APIServiceHandlerImpl>(),
      inspections: getIt<InspectionRepository>(),
      findings: getIt<FindingsRepository>(),
    ),
  );
  getIt.registerLazySingleton<InspectionLocalDataSource>(
    () => SqfliteInspectionDataSource(getIt<AppDatabase>()),
  );
  getIt.registerLazySingleton<InspectionRepository>(
    () => InspectionRepository(getIt<InspectionLocalDataSource>()),
  );
  getIt.registerLazySingleton<FindingsLocalDataSource>(
    () => SqfliteFindingsDataSource(getIt<AppDatabase>()),
  );
  getIt.registerLazySingleton<FindingsRepository>(
    () => FindingsRepository(getIt<FindingsLocalDataSource>()),
  );
  getIt.registerLazySingleton<PartsRepository>(
    () => PartsRepository(
      getIt<BaseAPIService>(),
      getIt<APIServiceHandlerImpl>(),
    ),
  );
}
