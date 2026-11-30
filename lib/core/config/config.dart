/// App-wide constants and storage keys.
class Config {
  Config._();

  static const String appName = 'Inspectra Marine';
  static const String appSubtitle = 'Vessel & Engine Room Inspector';
  static const String appVersion = 'v1.0.0';

  /// The vessel loaded in the 3D inspector.
  static const String vesselName = 'MV Ocean Pioneer';
  /// Full-quality model, used on normal and high-end phones.
  static const String shipModelPath = '/models/container-ship.glb';

  /// Mobile-optimised model (tool/optimize_model.sh), used automatically
  /// by the viewer on low-end phones (<= 3 GB RAM).
  static const String shipModelLowPath = '/models/container-ship-mobile.glb';

  /// Separate engine-room scene (12 selectable machines, EngineRoom_* nodes).
  static const String engineRoomModelPath = '/models/engine-room.glb';

  /// Minimum time the splash stays visible (so the branding is readable).
  static const Duration splashMinDuration = Duration(milliseconds: 2400);

  /// Email domains shown as "Valid fleet domain verified" on login.
  static const List<String> fleetDomains = [
    'nordicfleet.io',
    'marineinspect.io',
  ];

  /// Demo accounts (also in assets/data/mock_users.json).
  static const String demoInspectorEmail = 'h.vanderberg@nordicfleet.io';
  static const String demoInspectorPassword = 'Inspect#2026';
  static const String demoSupervisorEmail = 's.rao@nordicfleet.io';
  static const String demoSupervisorPassword = 'Supervise#2026';

  // Secure storage keys
  static const String keyToken = 'auth_token';
  static const String keyUser = 'auth_user';
  static const String keyThemeIsDark = 'app_theme_is_dark';
  static const String keyVoiceFeedback = 'app_voice_feedback';
}
