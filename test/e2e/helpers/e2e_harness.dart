import 'dart:convert';
import 'dart:io';

import 'package:challenge/Module/Home/Repository/home_repository.dart';
import 'package:challenge/Module/Login/Repository/login_repository.dart';
import 'package:challenge/Module/MainShell/View/MainShellScreen.dart';
import 'package:challenge/Module/PartRecord/Repository/inspection_local_data_source.dart';
import 'package:challenge/Module/PartRecord/Repository/inspection_repository.dart';
import 'package:challenge/Module/ShipInspector/Repository/parts_repository.dart';
import 'package:challenge/Module/ShipInspector/Repository/viewer_bridge.dart';
import 'package:challenge/Module/ShipInspector/bloc/inspector_bloc.dart';
import 'package:challenge/Module/ShipInspector/bloc/inspector_event.dart';
import 'package:challenge/Module/Splash/Repository/splash_repository.dart';
import 'package:challenge/core/database/app_database.dart';
import 'package:challenge/core/model/user_model.dart';
import 'package:challenge/core/network/apiService.dart';
import 'package:challenge/core/network/apiServiceHandle.dart';
import 'package:challenge/core/network/mock/mock_auth_backend.dart';
import 'package:challenge/core/network/mock/mock_dashboard_backend.dart';
import 'package:challenge/core/network/mock/mock_parts_backend.dart';
import 'package:challenge/core/network/mockApiService.dart';
import 'package:challenge/core/network/results.dart';
import 'package:challenge/core/routes/app_navigation.dart';
import 'package:challenge/core/routes/app_route_observer.dart';
import 'package:challenge/core/services/local_asset_server.dart';
import 'package:challenge/core/services/photo_service.dart';
import 'package:challenge/core/services/secure_storage_service.dart';
import 'package:challenge/core/services/session_service.dart';
import 'package:challenge/core/utils/dependencyInjection/api_service_launcher.dart';
import 'package:challenge/theme/ThemeCubit.dart';
import 'package:challenge/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// In-memory [SecureStorageService] test double.
class E2EFakeStorage extends SecureStorageService {
  E2EFakeStorage([Map<String, String>? initial]) : data = initial ?? {};

  final Map<String, String> data;

  @override
  Future<String?> read(String key) async => data[key];

  @override
  Future<void> write(String key, String value) async => data[key] = value;

  @override
  Future<void> delete(String key) async => data.remove(key);
}

/// Asset bundle serving custom asset strings for deterministic tests.
class E2EFakeBundle extends CachingAssetBundle {
  E2EFakeBundle({
    this.fallback = '{}',
    this.files = const {},
  });

  final String fallback;
  final Map<String, String> files;

  @override
  Future<ByteData> load(String key) async {
    final String content = files[key] ?? fallback;
    return ByteData.sublistView(Uint8List.fromList(utf8.encode(content)));
  }
}

/// Programmable [PhotoService] test double avoiding platform image pickers.
class E2EFakePhotoService extends PhotoService {
  E2EFakePhotoService([
    this.nextResult = const Success<String?>(null),
  ]);

  APIResult<String?> nextResult;
  final List<PhotoSource> calls = [];

  @override
  Future<APIResult<String?>> pick(PhotoSource source) async {
    calls.add(source);
    return nextResult;
  }
}

/// Recording [ViewerBridge] test double compatible with current [InspectorBloc].
class E2EFakeViewerBridge extends ViewerBridge {
  final List<String> calls = [];
  List<String>? lastMembers;
  String? lastLabel;
  String? lastCategory;
  Map<String, int>? lastBadges;

  @override
  Future<void> select(
    List<String> members,
    String label, {
    String category = '',
  }) async {
    calls.add('select:$label');
    lastMembers = members;
    lastLabel = label;
    lastCategory = category;
  }

  @override
  Future<void> clearSelection() async {
    calls.add('clear');
  }

  @override
  Future<void> resetView() async {
    calls.add('reset');
  }

  @override
  Future<void> setBadges(Map<String, int> countsByNode) async {
    calls.add('badges');
    lastBadges = Map<String, int>.from(countsByNode);
  }
}

/// Minimal valid 1x1 RGBA PNG bytes for file-backed [Image.file] tests.
const List<int> validPng1x1Bytes = <int>[
  137, 80, 78, 71, 13, 10, 26, 10, 0, 0, 0, 13, 73, 72, 68, 82, 0, 0, 0, 1, 0,
  0, 0, 1, 8, 6, 0, 0, 0, 31, 21, 196, 137, 0, 0, 0, 13, 73, 68, 65, 84, 120,
  156, 99, 248, 207, 192, 240, 31, 0, 5, 0, 1, 255, 137, 153, 61, 29, 0, 0, 0,
  0, 73, 69, 78, 68, 174, 66, 96, 130,
];

/// Creates a unique temp directory under [Directory.systemTemp].
Directory createE2ETempDir([String prefix = 'marineinspect_e2e_']) =>
    Directory.systemTemp.createTempSync(prefix);

/// Writes a valid 1x1 PNG file inside [dir] and returns it.
File createTempPhotoFile(Directory dir, {String name = 'evidence.png'}) {
  final File file = File('${dir.path}/$name');
  file.writeAsBytesSync(validPng1x1Bytes);
  return file;
}

const UserModel defaultTestInspector = UserModel(
  id: 'U-1',
  name: 'Test Inspector',
  email: 'inspector@nordicfleet.io',
  role: UserRole.inspector,
);

const String defaultTestUsersJson = '''
{
  "users": [
    {
      "id": "U-1",
      "name": "Test Inspector",
      "email": "inspector@nordicfleet.io",
      "password": "Inspect#2026",
      "role": "inspector"
    },
    {
      "id": "U-2",
      "name": "Test Supervisor",
      "email": "boss@nordicfleet.io",
      "password": "Supervise#2026",
      "role": "supervisor"
    }
  ]
}
''';

const String defaultTestDashboardJson = '''
{
  "vessel": {
    "id": "V-1",
    "name": "MV Ocean Pioneer",
    "type": "Container Ship",
    "lastInspection": "2026-11-24"
  },
  "stats": {
    "partsInspected": 12,
    "openFindings": 4,
    "pending": 2
  },
  "recentInspections": []
}
''';

/// Holds initialized test dependencies and temp directory for cleanup.
class E2ETestContext {
  E2ETestContext({
    required this.tempDir,
    required this.db,
    required this.storage,
    required this.session,
    required this.photoService,
    required this.viewerBridge,
    required this.apiService,
    required this.inspectionRepository,
    required this.partsRepository,
  });

  final Directory tempDir;
  final AppDatabase db;
  final E2EFakeStorage storage;
  final SessionService session;
  final E2EFakePhotoService photoService;
  final E2EFakeViewerBridge viewerBridge;
  final MockApiService apiService;
  final InspectionRepository inspectionRepository;
  final PartsRepository partsRepository;

  Future<void> dispose() async {
    await db.close();
    await getIt.reset();
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  }
}

bool _ffiInitialized = false;

void ensureSqfliteFfiInitialized() {
  if (_ffiInitialized) return;
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
  _ffiInitialized = true;
}

/// Resets [getIt], opens an isolated FFI SQLite DB in a temp directory,
/// and registers all current services/repositories matching [APIServiceLauncher].
Future<E2ETestContext> setupE2EDi({
  UserModel? loggedInUser = defaultTestInspector,
  String? dashboardJson,
  String? usersJson,
  String? partsJson,
  E2EFakePhotoService? photoService,
  E2EFakeViewerBridge? viewerBridge,
}) async {
  ensureSqfliteFfiInitialized();
  await getIt.reset();

  final Directory tempDir = createE2ETempDir();
  await databaseFactory.setDatabasesPath(tempDir.path);

  final E2EFakeStorage storage = E2EFakeStorage();
  final SessionService session = SessionService(storage);
  if (loggedInUser != null) {
    await session.saveSession(token: 'mock.e2e.token', user: loggedInUser);
  }

  final String resolvedPartsJson = partsJson ??
      File('assets/data/parts.json').readAsStringSync();
  final E2EFakeBundle bundle = E2EFakeBundle(
    files: {
      MockAuthBackend.usersAsset: usersJson ?? defaultTestUsersJson,
      MockDashboardBackend.dashboardAsset:
          dashboardJson ?? defaultTestDashboardJson,
      MockPartsBackend.partsAsset: resolvedPartsJson,
    },
  );

  final MockApiService apiService = MockApiService(
    bundle: bundle,
    latency: Duration.zero,
  );
  final APIServiceHandlerImpl apiHandler = APIServiceHandlerImpl();
  final AppDatabase db = AppDatabase();
  final E2EFakePhotoService photos = photoService ?? E2EFakePhotoService();
  final E2EFakeViewerBridge bridge = viewerBridge ?? E2EFakeViewerBridge();
  final SqfliteInspectionDataSource inspectionDs =
      SqfliteInspectionDataSource(db);
  final InspectionRepository inspectionRepo =
      InspectionRepository(inspectionDs);
  final PartsRepository partsRepo = PartsRepository(apiService, apiHandler);

  getIt.registerSingleton<SecureStorageService>(storage);
  getIt.registerSingleton<SessionService>(session);
  getIt.registerSingleton<LocalAssetServer>(LocalAssetServer(bundle: bundle));
  getIt.registerSingleton<AppDatabase>(db);
  getIt.registerSingleton<PhotoService>(photos);
  getIt.registerSingleton<BaseAPIService>(apiService);
  getIt.registerSingleton<APIServiceHandlerImpl>(apiHandler);
  getIt.registerSingleton<SplashRepository>(SplashRepository(session));
  getIt.registerSingleton<LoginRepository>(
    LoginRepository(apiService, apiHandler, session),
  );
  getIt.registerSingleton<HomeRepository>(
    HomeRepository(apiService, apiHandler),
  );
  getIt.registerSingleton<InspectionLocalDataSource>(inspectionDs);
  getIt.registerSingleton<InspectionRepository>(inspectionRepo);
  getIt.registerSingleton<PartsRepository>(partsRepo);

  return E2ETestContext(
    tempDir: tempDir,
    db: db,
    storage: storage,
    session: session,
    photoService: photos,
    viewerBridge: bridge,
    apiService: apiService,
    inspectionRepository: inspectionRepo,
    partsRepository: partsRepo,
  );
}

/// Pumps [child] inside [ThemeCubit] + [MaterialApp] with [AppTheme].
Future<void> pumpE2EApp(
  WidgetTester tester,
  Widget child, {
  SecureStorageService? storage,
  bool wrapInScaffold = false,
  bool useAppNavigator = false,
}) async {
  final Widget body = wrapInScaffold ? Scaffold(body: child) : child;
  await tester.pumpWidget(
    BlocProvider<ThemeCubit>(
      create: (_) => ThemeCubit(storage: storage),
      child: MaterialApp(
        navigatorKey: useAppNavigator ? appNavigatorKey : null,
        navigatorObservers: useAppNavigator ? [appRouteObserver] : const [],
        theme: AppTheme.lightTheme,
        darkTheme: AppTheme.darkTheme,
        home: body,
      ),
    ),
  );
}

/// Pumps [MainShellScreen] inside the full app theme wrapper and settles.
Future<void> pumpMainShell(
  WidgetTester tester, {
  SecureStorageService? storage,
  bool useAppNavigator = false,
}) async {
  await pumpE2EApp(
    tester,
    const MainShellScreen(),
    storage: storage,
    useAppNavigator: useAppNavigator,
  );
  await tester.pumpAndSettle();
}

/// Creates and starts an [InspectorBloc] wired to [E2EFakeViewerBridge]
/// and waits until the part catalog finishes loading.
Future<InspectorBloc> createReadyInspectorBloc(
  E2ETestContext ctx, {
  bool dispatchStarted = true,
}) async {
  final InspectorBloc bloc = InspectorBloc(
    bridge: ctx.viewerBridge,
    partsRepository: ctx.partsRepository,
  );
  if (dispatchStarted) {
    bloc.add(const InspectorStarted());
    await bloc.stream
        .firstWhere((s) => s.catalog != null)
        .timeout(const Duration(seconds: 10));
  }
  return bloc;
}
