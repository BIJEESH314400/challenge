import 'package:material_ui/material_ui.dart';

import 'screens/splash_screen.dart';
import 'theme/app_theme.dart';

void main() {
  runApp(const MarineInspectApp());
}

/// Root widget for the MarineInspect 3D application.
class MarineInspectApp extends StatelessWidget {
  const MarineInspectApp({
    super.key,
    this.splashDuration = const Duration(milliseconds: 2400),
    this.autoNavigateFromSplash = true,
  });

  final Duration splashDuration;
  final bool autoNavigateFromSplash;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'MarineInspect 3D',
      debugShowCheckedModeBanner: false,
      theme: buildMarineInspectTheme(),
      home: SplashScreen(
        loadingDuration: splashDuration,
        autoNavigate: autoNavigateFromSplash,
      ),
    );
  }
}
