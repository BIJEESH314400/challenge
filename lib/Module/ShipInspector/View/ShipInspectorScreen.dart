import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'package:challenge/widgets/state_views.dart';
import '../../../core/config/config.dart';
import '../../../core/services/local_asset_server.dart';
import '../../../core/services/voice_service.dart';
import '../../../core/utils/appColor/appColor.dart';
import '../../../core/utils/dependencyInjection/api_service_launcher.dart';
import '../../Findings/View/widgets/add_finding_dialog.dart';
import '../../Findings/model/finding_record.dart';
import '../../MainShell/bloc/main_shell_cubit.dart';
import '../../PartRecord/View/RecordInspectionScreen.dart';
import '../Repository/viewer_bridge.dart';
import '../bloc/inspector_bloc.dart';
import '../bloc/inspector_event.dart';
import '../bloc/inspector_state.dart';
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
    _startViewer();
  }

  /// Starts the local asset server (once) and opens the viewer page.
  Future<void> _startViewer() async {
    try {
      final LocalAssetServer server = getIt<LocalAssetServer>();
      await server.start();
      await _controller.loadRequest(
        // The viewer picks the model by device memory (full / mobile).
        server.url('/web/viewer.html', {
          'model': Config.shipModelPath,
          'modelLow': Config.shipModelLowPath,
        }),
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
  Future<void> _openInfoSheet(BuildContext context, PartInfo part) async {
    final InspectorBloc bloc = context.read<InspectorBloc>();
    final Set<String> partTicks = ticks.putIfAbsent(part.id, () => <String>{});
    final PartSheetResult? result = await PartInfoSheet.show(
      context,
      part: part,
      ticks: partTicks,
      openFindings: bloc.state.openFindingsFor(part.id),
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

  void _handleVoiceCommand(
    BuildContext context,
    InspectorBloc bloc,
    VoiceCommand command,
  ) {
    switch (command) {
      case VoiceEnterEngineRoom():
        bloc.add(const EnterEngineRoomRequested());
      case VoiceExitEngineRoom():
        bloc.add(const ExitEngineRoomRequested());
      case VoiceResetView():
        bloc.add(const ResetViewRequested());
      case VoiceClearSelection():
        bloc.add(const SelectionCleared());
      case VoicePartList():
        _openPartList(context, bloc.state);
      case VoiceRecordInspection():
        if (bloc.state.selected != null) {
          _openInfoSheet(context, bloc.state.selected!);
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Select a part first')),
          );
        }
      case VoiceAddFinding():
        if (bloc.state.selected != null) {
          _openInfoSheet(context, bloc.state.selected!);
        }
      case VoiceSelectPart(:final query):
        final PartCatalog? catalog = bloc.state.catalog;
        if (catalog == null) return;
        final List<PartInfo> matches = catalog.search(query);
        if (matches.isEmpty) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('No part matching "$query"')),
          );
          return;
        }
        bloc.add(PartSelected(matches.first));
      case VoiceUnknown(:final transcript):
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Not understood: "$transcript"')),
        );
    }
  }

  void _comingSoon(BuildContext context, String feature) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('$feature is coming next')));
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: MultiBlocListener(
        listeners: [
          // A new part was selected (tap or part list): open its info sheet.
          BlocListener<InspectorBloc, InspectorState>(
            listenWhen: (p, c) =>
                c.selected != null && c.selected?.id != p.selected?.id,
            listener: (context, state) =>
                _openInfoSheet(context, state.selected!),
          ),
        ],
        child: BlocBuilder<InspectorBloc, InspectorState>(
          builder: (context, state) {
            final InspectorBloc bloc = context.read<InspectorBloc>();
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
                              onPressed: state.isEngineRoom
                                  ? () => bloc.add(
                                      const ExitEngineRoomRequested())
                                  : () => context
                                      .read<MainShellCubit>()
                                      .select(MainTab.home),
                            ),
                            if (state.isEngineRoom) ...[
                              const SizedBox(width: 8),
                              const _SceneChip(label: 'Engine Room'),
                            ],
                            const Spacer(),
                            InspectorOverlayButton(
                              key: const Key('reset_view_button'),
                              icon: Icons.refresh_rounded,
                              label: 'Reset view',
                              onPressed: state.isReady
                                  ? () => bloc.add(const ResetViewRequested())
                                  : null,
                            ),
                            InspectorOverlayButton(
                              key: const Key('part_list_button'),
                              icon: Icons.format_list_bulleted_rounded,
                              label: 'Part list',
                              onPressed: state.isReady && state.catalog != null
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
                      left: 16,
                      right: 16,
                      bottom: 16,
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

