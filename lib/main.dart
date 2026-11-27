import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'core/config/config.dart';
import 'core/routes/app_navigation.dart';
import 'core/routes/app_route_observer.dart';
import 'core/utils/dependencyInjection/api_service_launcher.dart';
import 'Module/Splash/View/SplashScreen.dart';
import 'theme/ThemeCubit.dart';
import 'theme/app_theme.dart';
import 'theme/theme_state.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);

  // 1. Dependency injection (GetIt)
  APIServiceLauncher();

  runApp(
    MultiBlocProvider(
      providers: [
        BlocProvider(create: (_) => ThemeCubit()),
      ],
      child: const MarineInspectApp(),
    ),
  );
}

class MarineInspectApp extends StatelessWidget {
  const MarineInspectApp({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<ThemeCubit, ThemeState>(
      builder: (context, themeState) {
        return MaterialApp(
          navigatorKey: appNavigatorKey,
          navigatorObservers: [appRouteObserver],
          title: Config.appName,
          debugShowCheckedModeBanner: false,
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: themeState.themeMode,
          home: const SplashScreen(),
        );
      },
    );
  }
}
