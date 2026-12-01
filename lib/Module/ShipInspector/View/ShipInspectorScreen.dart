import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'package:challenge/widgets/state_views.dart';
import '../../../core/config/config.dart';
import '../../../core/network/results.dart';
import '../../../core/services/session_service.dart';
import '../../../core/services/local_asset_server.dart';
import '../../../core/services/voice_feedback_setting.dart';
import '../../../core/services/voice_service.dart';
import '../../../core/utils/appColor/appColor.dart';
import '../../../core/utils/dependencyInjection/api_service_launcher.dart';
import '../../Findings/Repository/findings_repository.dart';
import '../../Findings/View/widgets/add_finding_dialog.dart';
import '../../Findings/model/finding_record.dart';
import '../../MainShell/bloc/main_shell_cubit.dart';
import '../../PartRecord/View/RecordInspectionScreen.dart';
import '../Repository/viewer_bridge.dart';
import '../bloc/inspector_bloc.dart';
import '../bloc/inspector_event.dart';
import '../bloc/inspector_state.dart';
import '../voice/findings_speech.dart';
import '../voice/voice_command.dart';
import '../model/part_catalog.dart';
import '../model/viewer_message.dart';
import 'widgets/inspector_bottom_bar.dart';
import 'widgets/inspector_loading_overlay.dart';
import 'widgets/inspector_overlay_button.dart';
import 'widgets/part_info_sheet.dart';
import 'widgets/part_list_sheet.dart';
import 'widgets/voice_command_sheet.dart';

/// 3D Inspector tab: three.js ship viewer in a WebView + Flutter overlays.
class ShipInspectorScreen extends StatelessWidget {
  const ShipInspectorScreen({super.key});

  @override
  Widget build(BuildContext context) {
    // webview_flutter and the local asset server (dart:io) exist only on
    // Android/iOS. On Flutter Web (Chrome) show a clear message instead of
    // crashing with "WebViewPlatform.instance != null".
    if (kIsWeb) return const _UnsupportedPlatformView();
    return const _ShipInspectorView();
  }
}

class _UnsupportedPlatformView extends StatelessWidget {
  const _UnsupportedPlatformView();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.darkBackground,
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Theme(
            data: ThemeData.dark(useMaterial3: true),
            child: const EmptyStateView(
              icon: Icons.phone_android_rounded,
              title: 'The 3D inspector runs on Android and iOS',
              message: 'Run the app on a phone or emulator: '
                  'flutter run --release',
            ),
          ),
        ),
      ),
    );
  }
}

class _ShipInspectorView extends StatefulWidget {
  const _ShipInspectorView();

  @override
  State<_ShipInspectorView> createState() => _ShipInspectorScreenState();
}

class _ShipInspectorScreenState extends State<_ShipInspectorView> {
  late final WebViewController _controller;
  late final InspectorBloc _bloc;

  /// Checklist ticks per part id, kept while the inspector is open so
  /// closing and reopening the info sheet doesn't lose them.
  final Map<String, Set<String>> _ticks = {};

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(AppColors.darkBackground)
      // JS -> Flutter: every viewer message becomes a Bloc event.
      ..addJavaScriptChannel(
        'FlutterBridge',
        onMessageReceived: (m) =>
            _bloc.add(ViewerMessageReceived(ViewerMessage.parse(m.message))),
      );
    // Flutter -> JS goes through the bridge the Bloc owns.
    _bloc = InspectorBloc(
      bridge: WebViewViewerBridge(
        _controller,
        getIt<LocalAssetServer>(),
      ),
    )..add(const InspectorStarted());
    // Badges and "N Open Findings" follow changes made on any screen
    // (Home > Open Findings, Review, voice, this screen's sheets).
    _findingsRepo = getIt.isRegistered<FindingsRepository>()
        ? getIt<FindingsRepository>()
        : null;
    _findingsRepo?.changes.addListener(_onFindingsChanged);
    _startViewer();
  }

  FindingsRepository? _findingsRepo;

  void _onFindingsChanged() {
    if (mounted) _bloc.add(const FindingsRefreshRequested());
  }

  /// Starts the local asset server (once) and opens the viewer page.
  Future<void> _startViewer() async {
    try {
      final LocalAssetServer server = getIt<LocalAssetServer>();
      await server.start();
      await _controller.loadRequest(
        // The viewer picks the ship model by device memory (full / mobile)
        // and loads the engine room on demand.
        server.url('/web/viewer.html', WebViewViewerBridge.viewerQuery()),
      );
    } catch (e) {
      debugPrint('3D viewer start failed: $e');
      _bloc.add(const ViewerMessageReceived(
        ViewerError("Couldn't start the 3D viewer. Please try again."),
      ));
    }
  }

  void _retry() {
    // The Bloc reloads whichever scene is active (ship or engine room).
    _bloc.add(const ViewerReloadRequested());
  }

  @override
  void dispose() {
    _findingsRepo?.changes.removeListener(_onFindingsChanged);
    _speechOutput()?.stop();
    _bloc.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BlocProvider.value(
      value: _bloc,
      child: _InspectorView(
        controller: _controller,
        onRetry: _retry,
        ticks: _ticks,
      ),
    );
  }
}

class _InspectorView extends StatelessWidget {
  const _InspectorView({
    required this.controller,
    required this.onRetry,
    required this.ticks,
  });

  final WebViewController controller;
  final VoidCallback onRetry;
  final Map<String, Set<String>> ticks;

  /// Info sheet for the selected part -> Record Inspection / Add Finding.
  Future<void> _openInfoSheet(
    BuildContext context,
    PartInfo part, {
    int initialTab = 0,
  }) async {
    final InspectorBloc bloc = context.read<InspectorBloc>();
    final Set<String> partTicks = ticks.putIfAbsent(part.id, () => <String>{});
    final PartSheetResult? result = await PartInfoSheet.show(
      context,
      part: part,
      ticks: partTicks,
      openFindings: bloc.state.openFindingsFor(part.id),
      initialTab: initialTab,
      onFindingsChanged: () => bloc.add(const FindingsRefreshRequested()),
    );
    if (result == null || !context.mounted) return;
    switch (result.action) {
      case PartSheetAction.recordInspection:
        final bool? saved =
            await RecordInspectionScreen.open(context, part, result.checklist);
        // A saved record starts a fresh checklist next time.
        if (saved == true) partTicks.clear();
      case PartSheetAction.addFinding:
        final FindingRecord? created = await AddFindingDialog.show(
          context,
          part: part,
        );
        if (created != null && context.mounted) {
          bloc.add(const FindingsRefreshRequested());
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(
              SnackBar(content: Text('Finding added for ${part.name}')),
            );
        }
    }
  }

  Future<void> _openPartList(BuildContext context, InspectorState state) async {
    final PartCatalog? catalog = state.catalog;
    if (catalog == null) return;
    final PartInfo? picked =
        await PartListSheet.show(context, catalog, selectedId: state.selected?.id, engineRoom: state.isEngineRoom);
    if (picked != null && context.mounted) {
      context.read<InspectorBloc>().add(PartSelected(picked)); // zooms like a tap
    }
  }

  /// Says [text] aloud and, unless [snack] is false, shows it too.
  void _say(BuildContext context, String text, {bool snack = true}) {
    _speechOutput()?.speak(text);
    if (snack && context.mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(text)));
    }
  }

  static const String _selectFirst =
      'Select a part first, for example say "show main engine".';

  void _handleVoiceCommand(
    BuildContext context,
    InspectorBloc bloc,
    VoiceCommand command,
  ) {
    final InspectorState state = bloc.state;
    switch (command) {
      case VoiceEnterEngineRoom():
        if (state.isEngineRoom) {
          _say(context, 'You are already in the engine room.');
        } else {
          bloc.add(const EnterEngineRoomRequested());
          _say(context, 'Opening the engine room.', snack: false);
        }
      case VoiceExitEngineRoom():
        if (state.isEngineRoom) {
          bloc.add(const ExitEngineRoomRequested());
          _say(context, 'Back to ship.', snack: false);
        } else {
          bloc.add(const ResetViewRequested());
          _say(context, 'Back to the ship view.', snack: false);
        }
      case VoiceResetView():
        bloc.add(const ResetViewRequested());
        _say(context, 'View reset.', snack: false);
      case VoiceClearSelection():
        bloc.add(const SelectionCleared());
        _say(context, 'Selection cleared.', snack: false);
      case VoicePartList():
        _openPartList(context, state);
      case VoiceRecordInspection():
        if (state.selected != null) {
          _openInfoSheet(context, state.selected!);
        } else {
          _say(context, _selectFirst);
        }
      case VoiceListFindings():
        _listFindings(context, bloc);
      case VoiceAddFinding(:final dictation, :final severity):
        _addFindingByVoice(context, bloc, dictation, severity);
      case VoiceSelectPart(:final query):
        final PartCatalog? catalog = state.catalog;
        if (catalog == null) {
          _say(context, 'The part list is still loading. Try again in a moment.');
          return;
        }
        final PartInfo? part = VoicePartMatcher.match(catalog, query);
        if (part == null) {
          _say(context, _notUnderstood(query));
          return;
        }
        bloc.add(PartSelected(part)); // switches scene first if needed
        _say(context, 'Showing ${part.name}.', snack: false);
      case VoiceUnknown(:final transcript):
        _say(context, _notUnderstood(transcript));
    }
  }

  static String _notUnderstood(String heard) =>
      'Sorry, I didn\'t understand "$heard". Try "show main engine", '
      '"list findings", "add finding", "reset view" or "back to ship".';

  /// "list findings": opens the selected part's Findings tab and reads the
  /// findings aloud, newest first.
  Future<void> _listFindings(BuildContext context, InspectorBloc bloc) async {
    final PartInfo? part = bloc.state.selected;
    final FindingsRepository? repo = getIt.isRegistered<FindingsRepository>()
        ? getIt<FindingsRepository>()
        : null;
    if (repo == null) {
      _say(context, 'Findings are not available right now.');
      return;
    }
    if (part == null) {
      // Nothing selected: read out the vessel's open findings instead.
      final APIResult<List<FindingRecord>> open =
          await repo.all(status: FindingStatus.open);
      if (!context.mounted) return;
      switch (open) {
        case Success(:final model):
          _say(context, FindingsSpeech.describeOpen(model));
        case Failure(:final errorMessage):
          _say(context, errorMessage);
      }
      return;
    }
    final APIResult<List<FindingRecord>> result = await repo.forPart(part.id);
    if (!context.mounted) return;
    switch (result) {
      case Success(:final model):
        _say(context, FindingsSpeech.describe(part.name, model), snack: false);
        _openInfoSheet(context, part, initialTab: 1);
      case Failure(:final errorMessage):
        _say(context, errorMessage);
    }
  }

  /// "add finding <dictation>": saves the finding against the selected part
  /// with the signed-in inspector's name and the current time. Without a
  /// dictation the Add Finding form opens instead.
  Future<void> _addFindingByVoice(
    BuildContext context,
    InspectorBloc bloc,
    String dictation,
    FindingSeverity? severity,
  ) async {
    final PartInfo? part = bloc.state.selected;
    if (part == null) {
      _say(context, _selectFirst);
      return;
    }
    if (dictation.trim().isEmpty) {
      final FindingRecord? created =
          await AddFindingDialog.show(context, part: part);
      if (created != null && context.mounted) {
        bloc.add(const FindingsRefreshRequested());
        _say(context, 'Finding added for ${part.name}.');
      }
      return;
    }
    final FindingsRepository? repo = getIt.isRegistered<FindingsRepository>()
        ? getIt<FindingsRepository>()
        : null;
    if (repo == null) {
      _say(context, 'Findings are not available right now.');
      return;
    }
    final String inspector = getIt.isRegistered<SessionService>()
        ? (getIt<SessionService>().currentUser?.name ?? '')
        : '';
    final APIResult<FindingRecord> result = await repo.create(
      part: part,
      description: dictation,
      severity: severity ?? FindingSeverity.medium,
      inspectorName: inspector,
    );
    if (!context.mounted) return;
    switch (result) {
      case Success(:final model):
        bloc.add(const FindingsRefreshRequested());
        _say(
          context,
          '${model.severity.label} severity finding saved for ${part.name}: '
          '${model.description}',
        );
      case Failure(:final errorMessage):
        _say(context, errorMessage);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: MultiBlocListener(
        listeners: [
          // A new part was selected (tap or part list): open its info sheet.
          BlocListener<InspectorBloc, InspectorState>(
            // Every selection opens the sheet, including tapping the part
            // that is already highlighted (sheetRequests always increases).
            listenWhen: (p, c) =>
                c.selected != null && c.sheetRequests != p.sheetRequests,
            listener: (context, state) =>
                _openInfoSheet(context, state.selected!),
          ),
          // The engine room (or ship) couldn't be opened: say why.
          BlocListener<InspectorBloc, InspectorState>(
            listenWhen: (p, c) =>
                c.sceneError != null && c.sceneError != p.sceneError,
            listener: (context, state) => _say(context, state.sceneError!),
          ),
        ],
        child: BlocBuilder<InspectorBloc, InspectorState>(
          builder: (context, state) {
            final InspectorBloc bloc = context.read<InspectorBloc>();
            // With a scene chip ("Engine Room", "Opening engine room…") the
            // top row is too narrow on phones for text labels, so those show
            // icons only. Tablets / wide screens (>= 480 dp) have room and
            // keep "Reset view" / "Part list" everywhere.
            final bool chipShown = state.isEngineRoom || state.switchingScene;
            final bool compactBar =
                chipShown && MediaQuery.sizeOf(context).width < 480;
            return Scaffold(
              backgroundColor: AppColors.darkBackground,
              body: Stack(
                children: [
                  // The 3D view. EagerGestureRecognizer hands drags/pinches to
                  // the WebView so orbit, zoom and pan work inside the tab.
                  Positioned.fill(
                    child: WebViewWidget(
                      controller: controller,
                      gestureRecognizers: {
                        Factory<OneSequenceGestureRecognizer>(
                          () => EagerGestureRecognizer(),
                        ),
                      },
                    ),
                  ),

                  // Top bar: back, Reset view, Part list (pinned to the top)
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    child: SafeArea(
                      bottom: false,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Row(
                          children: [
                            InspectorOverlayButton(
                              icon: Icons.arrow_back_rounded,
                              tooltip: state.isEngineRoom
                                  ? 'Back to ship'
                                  : 'Back to Home',
                              onPressed: state.switchingScene
                                  ? null
                                  : state.isEngineRoom
                                  ? () => bloc.add(
                                      const ExitEngineRoomRequested())
                                  : () => context
                                      .read<MainShellCubit>()
                                      .select(MainTab.home),
                            ),
                            if (state.switchingScene) ...[
                              const SizedBox(width: 8),
                              Flexible(
                                child: _SceneChip(
                                  label: state.isEngineRoom
                                      ? 'Returning to ship…'
                                      : 'Opening engine room…',
                                ),
                              ),
                            ] else if (state.isEngineRoom) ...[
                              const SizedBox(width: 8),
                              const Flexible(
                                child: _SceneChip(label: 'Engine Room'),
                              ),
                            ],
                            const Spacer(),
                            InspectorOverlayButton(
                              key: const Key('reset_view_button'),
                              icon: Icons.refresh_rounded,
                              // Icons only on narrow phones with a scene
                              // chip (see compactBar); tooltip + screen-
                              // reader label kept.
                              label: compactBar ? null : 'Reset view',
                              tooltip: 'Reset view',
                              onPressed: state.isReady && !state.switchingScene
                                  ? () => bloc.add(const ResetViewRequested())
                                  : null,
                            ),
                            InspectorOverlayButton(
                              key: const Key('part_list_button'),
                              icon: Icons.format_list_bulleted_rounded,
                              label: compactBar ? null : 'Part list',
                              tooltip: 'Part list',
                              onPressed: state.isReady &&
                                      !state.switchingScene &&
                                      state.catalog != null
                                  ? () => _openPartList(context, state)
                                  : null,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),

                  // Bottom: vessel / selection card + mic
                  if (state.isReady)
                    Positioned(
                      // Stay above Android's navigation bar (tablets,
                      // 3-button navigation) and clear of side notches.
                      left: 16 + MediaQuery.viewPaddingOf(context).left,
                      right: 16 + MediaQuery.viewPaddingOf(context).right,
                      bottom: 16 + MediaQuery.viewPaddingOf(context).bottom,
                      child: InspectorBottomBar(
                        selected: state.selected,
                        title: state.isEngineRoom
                            ? 'Engine Room'
                            : Config.vesselName,
                        emptyHint: state.isEngineRoom
                            ? 'Tap a machine to inspect it'
                            : 'Tap a part to inspect it',
                        openFindingsCount: state.selected == null
                            ? 0
                            : state.openFindingsFor(state.selected!.id),
                        totalOpenFindings: state.totalOpenFindings,
                        onOpenDetails: state.selected == null
                            ? null
                            : () => _openInfoSheet(context, state.selected!),
                        onClearSelection: () => bloc.add(const SelectionCleared()),
                        onMic: () => VoiceCommandSheet.show(
                          context,
                          voiceService: getIt.isRegistered<VoiceService>()
                              ? getIt<VoiceService>()
                              : null,
                          speech: _speechOutput(),
                          selectedPartName: state.selected?.name,
                          onCommand: (cmd) => _handleVoiceCommand(context, bloc, cmd),
                        ),
                      ),
                    ),

                  // FPS (debug builds only) - to check the 30 FPS target.
                  if (kDebugMode && state.fps != null && state.isReady)
                    Positioned(
                      top: MediaQuery.paddingOf(context).top + 56,
                      left: 16,
                      child: _FpsChip(fps: state.fps!),
                    ),

                  if (state.status == InspectorStatus.loading)
                    InspectorLoadingOverlay(
                      progress: state.progress,
                      preparing: state.preparing,
                    ),

                  if (state.status == InspectorStatus.error)
                    Positioned.fill(
                      child: ColoredBox(
                        color: AppColors.darkBackground,
                        child: Theme(
                          data: ThemeData.dark(useMaterial3: true),
                          child: ErrorStateView(
                            message: state.errorMessage ??
                                "Couldn't load the 3D model.",
                            onRetry: onRetry,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _SceneChip extends StatelessWidget {
  const _SceneChip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: AppColors.pillFill,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.pillBorder),
      ),
      child: Text(
        label,
        maxLines: 1,
        softWrap: false,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: Colors.white,
        ),
      ),
    );
  }
}

class _FpsChip extends StatelessWidget {
  const _FpsChip({required this.fps});

  final int fps;

  @override
  Widget build(BuildContext context) {
    final bool ok = fps >= 30;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: (ok ? AppColors.pass : AppColors.attention).withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        '$fps FPS',
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: Colors.white,
        ),
      ),
    );
  }
}

/// Text-to-speech, if registered (absent in widget tests).
/// The app's voice, or null when "Voice feedback" is off in Profile.
SpeechOutput? _speechOutput() {
  if (getIt.isRegistered<VoiceFeedbackSetting>() &&
      !getIt<VoiceFeedbackSetting>().enabled) {
    return null;
  }
  return getIt.isRegistered<SpeechOutput>() ? getIt<SpeechOutput>() : null;
}
