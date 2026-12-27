import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:args/args.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lab1/lab1.dart';
import 'package:path/path.dart' as p;
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

void main() {
  Equipment sampleEquipment({
    String invNumber = 'INV-2001',
    String type = 'PC',
    String model = 'Dell Optiplex 7090',
    int room = 301,
    DateTime? purchaseDate,
    EquipmentCondition condition = EquipmentCondition.good,
  }) {
    return Equipment(
      invNumber: invNumber,
      type: type,
      model: model,
      room: room,
      purchaseDate: purchaseDate ?? DateTime(2024, 3, 15),
      condition: condition,
    );
  }

  group('Equipment JSON серіалізація та copyWith', () {
    test('toJson та fromJson зберігають усі поля без втрат', () {
      final original = sampleEquipment(
        condition: EquipmentCondition.needsRepair,
      );
      final restored = Equipment.fromJson(original.toJson());
      expect(restored, equals(original));
    });

    test('fromJson кидає FormatException на некоректному типі поля room', () {
      final broken = sampleEquipment().toJson()..['room'] = '301';
      expect(() => Equipment.fromJson(broken), throwsFormatException);
    });

    test('fromJson кидає FormatException на неіснуючій даті YYYY-MM-DD', () {
      final broken = sampleEquipment().toJson()
        ..['purchaseDate'] = '2026-02-31';
      expect(() => Equipment.fromJson(broken), throwsFormatException);
    });

    test(
      'fromJson кидає FormatException на невалідному invNumber чи стані',
      () {
        final badInv = sampleEquipment().toJson()..['invNumber'] = 'BAD';
        final badCond = sampleEquipment().toJson()..['condition'] = 'Unknown';
        expect(() => Equipment.fromJson(badInv), throwsFormatException);
        expect(() => Equipment.fromJson(badCond), throwsFormatException);
      },
    );

    test('copyWith змінює лише передані поля без мутації оригіналу', () {
      final original = sampleEquipment(room: 301);
      final updated = original.copyWith(
        room: 305,
        condition: EquipmentCondition.broken,
      );
      expect(original.room, equals(301));
      expect(updated.room, equals(305));
      expect(updated.condition, equals(EquipmentCondition.broken));
      expect(updated.invNumber, equals(original.invNumber));
    });
  });

  group('FileEquipmentStorage, scan та openRead', () {
    late Directory tempDir;
    late String jsonPath;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('lab4_equipment_');
      jsonPath = p.join(tempDir.path, 'nested', 'equipment.json');
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });
    });

    test('saveAll та loadAll коректно працюють через p.join', () async {
      final storage = FileEquipmentStorage(jsonPath);
      final items = [
        sampleEquipment(invNumber: 'INV-2001'),
        sampleEquipment(invNumber: 'INV-2002', type: 'Monitor', room: 302),
      ];

      await storage.saveAll(items);
      final loaded = await storage.loadAll();

      expect(loaded, equals(items));
    });

    test('loadAll кидає FormatException на пошкодженому JSON-файлі', () async {
      final file = File(jsonPath);
      await file.parent.create(recursive: true);
      await file.writeAsString('{"not": "a list"}', encoding: utf8);

      final storage = FileEquipmentStorage(jsonPath);
      await expectLater(storage.loadAll(), throwsFormatException);
    });

    test('seedFromRawData зберігає 12 валідних записів із rawData', () async {
      final storage = FileEquipmentStorage(jsonPath);
      final seeded = await storage.seedFromRawData();
      final loaded = await storage.loadAll();

      expect(seeded, hasLength(12));
      expect(loaded, equals(seeded));
    });

    test(
      'scanDirectoryExtensions підсумовує розміри за розширеннями',
      () async {
        final sub = Directory(p.join(tempDir.path, 'sub'));
        await sub.create();
        await File(p.join(tempDir.path, 'a.txt')).writeAsBytes([1, 2, 3]);
        await File(p.join(sub.path, 'b.txt')).writeAsBytes([4, 5]);
        await File(p.join(tempDir.path, 'c.json')).writeAsBytes([1, 2, 3, 4]);

        final result = await scanDirectoryExtensions(tempDir.path);
        expect(result['.txt'], equals(5));
        expect(result['.json'], equals(4));
      },
    );

    test(
      'scanDirectoryExtensions кидає FileSystemException без каталогу',
      () async {
        final missing = p.join(tempDir.path, 'does_not_exist');
        await expectLater(
          scanDirectoryExtensions(missing),
          throwsA(isA<FileSystemException>()),
        );
      },
    );

    test('countLinesStreaming точно рахує рядки UTF-8 файлу', () async {
      final logPath = p.join(tempDir.path, 'inventory.log');
      await File(logPath).writeAsString(
        'INV-1001 ПК\nINV-1002 Монітор\r\nINV-1003 Принтер\n',
        encoding: utf8,
      );

      expect(await countLinesStreaming(logPath), equals(3));
    });
  });

  group('CLI аргументи (package:args)', () {
    test('розбирає команду report з опціями і значеннями за замовчуванням', () {
      final parser = buildLab4ArgParser();
      final results = parser.parse(['report', '--room', '303', '--mask']);
      final cmd = results.command;

      expect(cmd, isNotNull);
      expect(cmd?.name, equals('report'));
      expect(cmd?.option('room'), equals('303'));
      expect(cmd?.option('top'), equals('5'));
      expect(cmd?.flag('mask'), isTrue);
      expect(cmd?.option('file'), equals(defaultEquipmentJsonPath()));
    });

    test('розбирає команду scan із --dir та прапорцем --help', () {
      final parser = buildLab4ArgParser();
      final scanRes = parser.parse(['scan', '-d', 'lib']);
      expect(scanRes.command?.name, equals('scan'));
      expect(scanRes.command?.option('dir'), equals('lib'));

      final helpRes = parser.parse(['scan', '--help']);
      expect(helpRes.command?.flag('help'), isTrue);
    });

    test('кидає ArgParserException на невідомій опції та повертає 64 на невідомій команді', () async {
      final parser = buildLab4ArgParser();
      expect(
        () => parser.parse(['--nope']),
        throwsA(isA<ArgParserException>()),
      );
      expect(
        () => parser.parse(['report', '--nope']),
        throwsA(isA<ArgParserException>()),
      );

      final parsedUnknown = parser.parse(['unknown-command']);
      expect(parsedUnknown.command, isNull);
      expect(parsedUnknown.rest, equals(['unknown-command']));

      final out = StringBuffer();
      final err = StringBuffer();
      final code = await runLab4Cli(['unknown-command'], out: out, err: err);
      expect(code, equals(64));
      expect(err.toString(), contains('unknown-command'));
    });

    test(
      'runLab4Cli повертає код 64 і пише у stderr при відсутньому --dir',
      () async {
        final out = StringBuffer();
        final err = StringBuffer();

        final code = await runLab4Cli(['scan'], out: out, err: err);

        expect(code, equals(64));
        expect(err.toString(), contains('--dir'));
        expect(out.toString(), isEmpty);
      },
    );
  });

  group('RemoteEquipmentClient та 3 рівні відмов', () {
    test('коректно мапить відповідь зовнішнього REST API', () async {
      final mock = MockClient(
        (_) async => http.Response.bytes(
          utf8.encode(
            jsonEncode([
              {'userId': 2, 'id': 15, 'title': 'Dell Lab Workstation'},
            ]),
          ),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        ),
      );
      final client = RemoteEquipmentClient(client: mock);
      addTearDown(client.close);

      final items = await client.fetchEquipment(
        uri: Uri.parse('https://example.test/posts'),
        externalPostSchema: true,
      );
      expect(items, hasLength(1));
      expect(items.first.invNumber, equals('API-0015'));
      expect(items.first.room, equals(303));
    });

    test('розпізнає відмову рівня 1: транспорт (TimeoutException)', () async {
      final mock = MockClient(
        (_) async => throw TimeoutException('Request timeout'),
      );
      final client = RemoteEquipmentClient(client: mock);
      addTearDown(client.close);

      await expectLater(
        client.fetchEquipment(uri: Uri.parse('https://example.test/eq')),
        throwsA(
          isA<RemoteEquipmentException>().having(
            (e) => e.kind,
            'kind',
            RemoteFetchFailureKind.transport,
          ),
        ),
      );
    });

    test('розпізнає відмову рівня 2: HTTP-статус 500', () async {
      final mock = MockClient((_) async => http.Response('fail', 500));
      final client = RemoteEquipmentClient(client: mock);
      addTearDown(client.close);

      await expectLater(
        client.fetchEquipment(uri: Uri.parse('https://example.test/eq')),
        throwsA(
          isA<RemoteEquipmentException>()
              .having((e) => e.kind, 'kind', RemoteFetchFailureKind.httpStatus)
              .having((e) => e.statusCode, 'statusCode', 500),
        ),
      );
    });

    test('розпізнає відмову рівня 3: некоректний JSON', () async {
      final mock = MockClient((_) async => http.Response('{broken', 200));
      final client = RemoteEquipmentClient(client: mock);
      addTearDown(client.close);

      await expectLater(
        client.fetchEquipment(uri: Uri.parse('https://example.test/eq')),
        throwsA(
          isA<RemoteEquipmentException>().having(
            (e) => e.kind,
            'kind',
            RemoteFetchFailureKind.invalidPayload,
          ),
        ),
      );
    });
  });

  group('EquipmentApiService (shelf + shelf_router)', () {
    late EquipmentApiService service;
    late Handler handler;

    setUp(() {
      service = EquipmentApiService(
        initialItems: [
          sampleEquipment(invNumber: 'INV-1001', room: 301),
          sampleEquipment(invNumber: 'INV-1002', type: 'Monitor', room: 302),
        ],
      );
      handler = service.buildHandler(enableRequestLogging: false);
    });

    test('GET /health та фільтрація GET /equipment?room=301', () async {
      final health = await handler(
        Request('GET', Uri.parse('http://localhost/health')),
      );
      expect(health.statusCode, equals(200));
      expect(
        health.headers['content-type'],
        equals('application/json; charset=utf-8'),
      );
      expect(jsonDecode(await health.readAsString()), {
        'status': 'ok',
        'count': 2,
      });

      final filtered = await handler(
        Request('GET', Uri.parse('http://localhost/equipment?room=301')),
      );
      final list = jsonDecode(await filtered.readAsString()) as List<Object?>;
      expect(list, hasLength(1));
    });

    test('GET /equipment/<id> повертає 200 або 404 JSON', () async {
      final okRes = await handler(
        Request('GET', Uri.parse('http://localhost/equipment/INV-1001')),
      );
      expect(okRes.statusCode, equals(200));

      final missingRes = await handler(
        Request('GET', Uri.parse('http://localhost/equipment/INV-9999')),
      );
      expect(missingRes.statusCode, equals(404));
      expect(
        missingRes.headers['content-type'],
        equals('application/json; charset=utf-8'),
      );
    });

    test(
      'POST /equipment повертає 400 на некоректний JSON або порушення правил',
      () async {
        final badJsonRes = await handler(
          Request(
            'POST',
            Uri.parse('http://localhost/equipment'),
            body: '{broken',
            headers: {'content-type': 'application/json'},
          ),
        );
        expect(badJsonRes.statusCode, equals(400));

        final invalidItem = sampleEquipment(invNumber: 'INV-4001', room: 1050);
        final invalidRes = await handler(
          Request(
            'POST',
            Uri.parse('http://localhost/equipment'),
            body: jsonEncode(invalidItem.toJson()),
            headers: {'content-type': 'application/json'},
          ),
        );
        expect(invalidRes.statusCode, equals(400));
      },
    );

    test('повний цикл POST -> дублікат 409 -> PUT -> DELETE -> 404', () async {
      final createdItem = sampleEquipment(invNumber: 'INV-3001', room: 305);

      final createRes = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost/equipment'),
          body: jsonEncode(createdItem.toJson()),
          headers: {'content-type': 'application/json'},
        ),
      );
      expect(createRes.statusCode, equals(201));

      final dupRes = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost/equipment'),
          body: jsonEncode(createdItem.toJson()),
          headers: {'content-type': 'application/json'},
        ),
      );
      expect(dupRes.statusCode, equals(409));

      final updated = createdItem.copyWith(
        condition: EquipmentCondition.needsRepair,
      );
      final putRes = await handler(
        Request(
          'PUT',
          Uri.parse('http://localhost/equipment/INV-3001'),
          body: jsonEncode(updated.toJson()),
          headers: {'content-type': 'application/json'},
        ),
      );
      expect(putRes.statusCode, equals(200));

      final delRes = await handler(
        Request('DELETE', Uri.parse('http://localhost/equipment/INV-3001')),
      );
      expect(delRes.statusCode, equals(204));

      final missingRes = await handler(
        Request('GET', Uri.parse('http://localhost/equipment/INV-3001')),
      );
      expect(missingRes.statusCode, equals(404));
    });

    test(
      'middleware журналює запит, а невідомий маршрут повертає 404 JSON',
      () async {
        final logs = <String>[];
        final loggedHandler = service.buildHandler(
          logger: (message, _) => logs.add(message),
        );

        final res = await loggedHandler(
          Request('GET', Uri.parse('http://localhost/no-such-route')),
        );
        expect(res.statusCode, equals(404));
        expect(
          res.headers['content-type'],
          equals('application/json; charset=utf-8'),
        );
        expect(logs, hasLength(1));
        expect(logs.first, contains('no-such-route'));
      },
    );
  });
}
