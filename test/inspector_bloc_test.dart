import 'dart:convert';
import 'dart:io';

import 'package:challenge/Module/ShipInspector/Repository/parts_repository.dart';
import 'package:challenge/Module/ShipInspector/Repository/viewer_bridge.dart';
import 'package:challenge/Module/ShipInspector/bloc/inspector_bloc.dart';
import 'package:challenge/Module/ShipInspector/bloc/inspector_event.dart';
import 'package:challenge/Module/ShipInspector/bloc/inspector_state.dart';
import 'package:challenge/Module/ShipInspector/model/viewer_message.dart';
import 'package:challenge/core/network/apiServiceHandle.dart';
import 'package:challenge/core/network/mockApiService.dart';
import 'package:challenge/core/network/mock/mock_parts_backend.dart';
import 'package:challenge/core/services/local_asset_server.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fakes.dart';

/// Records what the Bloc asked the 3D viewer to do (no WebView needed).
class FakeViewerBridge extends ViewerBridge {
  final List<String> calls = [];
  List<String>? lastMembers;
  Map<String, int>? lastBadges;

  @override
  Future<void> select(List<String> members, String label,
      {String category = ''}) async {
    calls.add('select:$label');
    lastMembers = members;
  }

  @override
  Future<void> clearSelection() async => calls.add('clear');

  @override
  Future<void> resetView() async => calls.add('reset');

  @override
  Future<void> setBadges(Map<String, int> countsByNode) async {
    calls.add('badges');
    lastBadges = Map<String, int>.from(countsByNode);
  }
}

Future<void> _settle() => Future<void>.delayed(const Duration(milliseconds: 20));

void main() {
  final String partsJson = File('assets/data/parts.json').readAsStringSync();
  late FakeViewerBridge bridge;
  late InspectorBloc bloc;

  setUp(() async {
    bridge = FakeViewerBridge();
    bloc = InspectorBloc(
      bridge: bridge,
      partsRepository: PartsRepository(
        MockApiService(
          bundle: FakeBundle('{}', files: {MockPartsBackend.partsAsset: partsJson}),
          latency: Duration.zero,
        ),
        APIServiceHandlerImpl(),
      ),
    )..add(const InspectorStarted());
    // parts.json is > 50 KB, so Flutter decodes it on a background isolate:
    // wait for the catalogue instead of a fixed delay.
    await bloc.stream
        .firstWhere((s) => s.catalog != null)
        .timeout(const Duration(seconds: 10));
  });

  tearDown(() => bloc.close());

  void fromViewer(String json) =>
      bloc.add(ViewerMessageReceived(ViewerMessage.parse(json)));

  test('starts loading, catalogue loaded', () {
    expect(bloc.state.status, InspectorStatus.loading);
    expect(bloc.state.catalog, isNotNull);
  });

  test('progress then loaded -> ready', () async {
    fromViewer('{"type":"progress","value":0.64,"phase":"downloading"}');
    await _settle();
    expect(bloc.state.progress, closeTo(0.64, 0.001));
    fromViewer('{"type":"progress","value":1,"phase":"preparing"}');
    await _settle();
    expect(bloc.state.preparing, isTrue);
    fromViewer('{"type":"loaded","nodes":496,"triangles":576563}');
    await _settle();
    expect(bloc.state.status, InspectorStatus.ready);
  });

  test('tapping a crane part selects and highlights the whole crane', () async {
    fromViewer('{"type":"partTapped","node":"Crane_Glass"}');
    await _settle();
    expect(bloc.state.selected?.id, 'crane-1');
    expect(bridge.calls.last, 'select:Gantry Crane 1');
    expect(bridge.lastMembers, containsAll(['Tower_007', 'Crane_Car']));
  });

  test('tapping a container door selects its container', () async {
    fromViewer('{"type":"partTapped","node":"Red_Door_069"}');
    await _settle();
    expect(bloc.state.selected?.id, startsWith('container-red-'));
  });

  test('tapping empty space clears the selection', () async {
    fromViewer('{"type":"partTapped","node":"Mashine02"}');
    await _settle();
    fromViewer('{"type":"emptyTapped"}');
    await _settle();
    expect(bloc.state.selected, isNull);
    expect(bridge.calls.last, 'clear');
  });

  test('Reset view clears selection and resets camera', () async {
    bloc.add(const NodeSelected('Help017'));
    await _settle();
    expect(bloc.state.selected?.name, 'Hull Fitting 17');
    bloc.add(const ResetViewRequested());
    await _settle();
    expect(bloc.state.selected, isNull);
    expect(bridge.calls.last, 'reset');
  });

  test('picking from the part list zooms like a tap', () async {
    final part = bloc.state.catalog!.search('propeller').single;
    bloc.add(PartSelected(part));
    await _settle();
    expect(bloc.state.selected, part);
    expect(bridge.calls.last, 'select:Propeller');
  });

  test('engine room hotspot raises a one-shot request', () async {
    fromViewer('{"type":"engineRoomTapped"}');
    await _settle();
    expect(bloc.state.engineRoomRequests, 1);
  });

  test('viewer error -> error state; reload -> loading again', () async {
    fromViewer('{"type":"error","message":"boom"}');
    await _settle();
    expect(bloc.state.status, InspectorStatus.error);
    expect(bloc.state.errorMessage, 'boom');
    bloc.add(const ViewerReloadRequested());
    await _settle();
    expect(bloc.state.status, InspectorStatus.loading);
    expect(bloc.state.catalog, isNotNull); // catalogue kept
  });

  group('ViewerMessage.parse', () {
    test('bad JSON is ignored safely', () {
      expect(ViewerMessage.parse('not json'), isA<ViewerUnknown>());
      expect(ViewerMessage.parse('{"type":"nope"}'), isA<ViewerUnknown>());
    });

    test('progress is clamped to 0..1', () {
      final m = ViewerMessage.parse('{"type":"progress","value":3}') as ViewerProgress;
      expect(m.value, 1.0);
    });
  });

  group('LocalAssetServer path rules', () {
    test('only whitelisted folders, GET only, no ..', () {
      expect(LocalAssetServer.assetPathFor('GET', '/web/viewer.html'),
          'assets/web/viewer.html');
      expect(LocalAssetServer.assetPathFor('GET', '/models/container-ship.glb'),
          'assets/models/container-ship.glb');
      expect(LocalAssetServer.assetPathFor('GET', '/data/mock_users.json'), isNull);
      expect(LocalAssetServer.assetPathFor('GET', '/web/../data/mock_users.json'), isNull);
      expect(LocalAssetServer.assetPathFor('POST', '/web/viewer.html'), isNull);
      expect(LocalAssetServer.assetPathFor('GET', '/web/'), isNull);
    });
  });

  test('bundled viewer files exist and are wired', () {
    final html = File('assets/web/viewer.html').readAsStringSync();
    expect(html, contains('viewer.js'));
    expect(File('assets/web/viewer.js').lengthSync(), greaterThan(100000));
    expect(jsonDecode(partsJson)['groups'], isNotEmpty);
  });
}
