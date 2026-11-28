import 'dart:convert';
import 'dart:io';

import 'package:challenge/Module/ShipInspector/Repository/parts_repository.dart';
import 'package:challenge/Module/ShipInspector/model/part_catalog.dart';
import 'package:challenge/core/network/apiServiceHandle.dart';
import 'package:challenge/core/network/mockApiService.dart';
import 'package:challenge/core/network/mock/mock_parts_backend.dart';
import 'package:challenge/core/network/results.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fakes.dart';

/// These tests run against the REAL assets/data/parts.json,
/// so they also check the generated file itself.
void main() {
  final String raw = File('assets/data/parts.json').readAsStringSync();
  final PartCatalog catalog =
      PartCatalog.fromJson(jsonDecode(raw) as Map<String, dynamic>);

  group('friendly names (prefix rules + overrides)', () {
    test('brief examples: Mashine02 and Help017', () {
      final propeller = catalog.resolve('Mashine02');
      expect(propeller.name, 'Propeller');
      expect(propeller.category, 'Propulsion');

      final fitting = catalog.resolve('Help017');
      expect(fitting.name, 'Hull Fitting 17'); // {n} = trailing number
      expect(fitting.assembly, 'Accommodation Block'); // position override
    });

    test('longest prefix wins, overrides beat rules', () {
      final tiny = PartCatalog.fromJson({
        'checklists': {
          'a': ['1', '2', '3'],
          'default': ['x', 'y', 'z'],
        },
        'rules': [
          {'prefix': 'Red_Container', 'name': 'Red Container {n}',
           'category': 'Cargo', 'assembly': 'Deck', 'checklist': 'a'},
          {'prefix': 'Red_Container_Locks', 'name': 'Lock Bars {n}',
           'category': 'Cargo', 'assembly': 'Container', 'checklist': 'a'},
        ],
        'overrides': {
          'Red_Container007': {'name': 'Special Box'},
        },
      });
      expect(tiny.resolve('Red_Container_Locks003').name, 'Lock Bars 3');
      expect(tiny.resolve('Red_Container012').name, 'Red Container 12');
      expect(tiny.resolve('Red_Container').name, 'Red Container'); // no number
      expect(tiny.resolve('Red_Container007').name, 'Special Box');
      expect(tiny.resolve('Red_Container007').category, 'Cargo'); // from rule
    });

    test('unknown node falls back safely', () {
      final p = catalog.resolve('Mystery_Node_42');
      expect(p.name, 'Mystery_Node_42');
      expect(p.category, 'Other');
      expect(p.checklist.length, greaterThanOrEqualTo(3));
    });
  });

  group('group selection (brief requirement 5)', () {
    test('tapping a crane part selects the whole crane', () {
      final crane = catalog.resolve('Crane_Glass'); // cabin glass of crane 1
      expect(crane.id, 'crane-1');
      expect(crane.name, 'Gantry Crane 1');
      expect(crane.members, containsAll(['Tower_007', 'Upper_Crane_Part', 'Crane_Car']));
      expect(crane.rawName, 'Crane_Glass');
    });

    test('tapping a container door selects its container', () {
      final container = catalog.resolve('Red_Door_069');
      expect(container.id, startsWith('container-red-'));
      expect(container.members, contains('Red_Door_069'));
      expect(container.members.where((m) => m.startsWith('Red_Container')),
          isNotEmpty);
      expect(container.assembly, startsWith('Cargo Bay'));
    });

    test('every group member resolves back to its own group', () {
      for (final part in catalog.allParts.where((p) => p.isGroup)) {
        for (final member in part.members) {
          expect(catalog.resolve(member).id, part.id, reason: member);
        }
      }
    });
  });

  group('catalog content', () {
    test('185 selectable parts, each with >= 3 checklist items', () {
      expect(catalog.allParts.length, 185);
      for (final p in catalog.allParts) {
        expect(p.checklist.length, greaterThanOrEqualTo(3), reason: p.name);
        expect(p.category, isNot('Other'), reason: p.rawName);
      }
    });

    test('99 containers and 2 cranes', () {
      expect(catalog.allParts.where((p) => p.id.startsWith('container-')).length, 99);
      expect(catalog.allParts.where((p) => p.id.startsWith('crane-')).length, 2);
    });

    test('search matches name, category and raw name', () {
      expect(catalog.search('propeller').single.rawName, 'Mashine02');
      expect(catalog.search('mashine').single.name, 'Propeller');
      expect(catalog.search('crane').length, greaterThanOrEqualTo(2));
      expect(catalog.search('zzz-nothing'), isEmpty);
      expect(catalog.search('   ').length, catalog.allParts.length);
    });
  });

  test('PartsRepository loads demo/parts once and caches it', () async {
    final repo = PartsRepository(
      MockApiService(
        bundle: FakeBundle('{}', files: {MockPartsBackend.partsAsset: raw}),
        latency: Duration.zero,
      ),
      APIServiceHandlerImpl(),
    );
    final first = await repo.getCatalog();
    final second = await repo.getCatalog();
    expect(first, isA<Success<PartCatalog>>());
    expect(identical((first as Success).model, (second as Success).model), isTrue);
  });
}
