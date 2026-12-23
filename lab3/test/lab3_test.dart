import 'dart:async';

import 'package:lab1/async_repository.dart';
import 'package:lab1/eq_man.dart';
import 'package:lab1/equipment_isolate.dart';
import 'package:lab1/equipment_stream.dart';
import 'package:lab1/future_examples.dart';
import 'package:test/test.dart';

void main() {
  Equipment makeEquipment({
    required String invNumber,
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
      purchaseDate: purchaseDate ?? DateTime(2024, 1, 10),
      condition: condition,
    );
  }

  group('Equipment (базова модель)', () {
    test('fromCsv коректно розбирає валідний рядок', () {
      final eq = Equipment.fromCsv(rawData.first);
      expect(eq.invNumber, equals('INV-1001'));
      expect(eq.type, equals('PC'));
      expect(eq.room, equals(301));
      expect(eq.condition, equals(EquipmentCondition.good));
    });

    test('fromCsv кидає FormatException на некоректному рядку', () {
      expect(
        () =>
            Equipment.fromCsv('BAD-FORMAT,Laptop,MacBook,301,2024-01-01,Good'),
        throwsFormatException,
      );
    });

    test('validateEquipment виявляє порушення для INV-1016', () {
      final eq = Equipment.fromCsv(
        'INV-1016,Laptop,Asus ROG,1050,2050-01-01,Good',
      );
      final violations = validateEquipment(eq);
      expect(violations.length, equals(2));
    });
  });

  group('AsyncRepository та Streams', () {
    late AsyncRepository<Equipment> repository;

    setUp(() {
      repository = AsyncRepository<Equipment>(
        operationDelay: const Duration(milliseconds: 10),
      );
    });

    tearDown(() => repository.dispose());

    test('save, load та delete працюють коректно', () async {
      final item = makeEquipment(invNumber: 'INV-1001');

      expect(await repository.load(item.id), isNull);

      final saveFuture = repository.save(item);
      expect(repository.contains(item.id), isFalse);
      await saveFuture;

      expect(repository.contains(item.id), isTrue);
      expect(await repository.load(item.id), equals(item));

      await repository.delete(item.id);
      expect(await repository.load(item.id), isNull);
    });

    test('watchAll видає всі записи і не падає при зміні сховища', () async {
      final item1 = makeEquipment(invNumber: 'INV-1001');
      final item2 = makeEquipment(invNumber: 'INV-1002', type: 'Monitor');
      final extra = makeEquipment(invNumber: 'INV-1003', room: 302);

      await repository.save(item1);
      await repository.save(item2);

      final emitted = <String>[];
      await for (final eq in repository.watchAll(
        itemDelay: const Duration(milliseconds: 5),
      )) {
        emitted.add(eq.invNumber);
        await repository.save(extra);
      }

      expect(emitted, equals(['INV-1001', 'INV-1002']));
    });

    test('changes (broadcast) доставляє події та реагує на cancel()', () async {
      final sub1Events = <String>[];
      final sub2Events = <String>[];

      final sub1 = repository.changes.listen(
        (e) => sub1Events.add('${e.action.name}:${e.itemId}'),
      );
      final sub2 = repository.changes.listen(
        (e) => sub2Events.add('${e.action.name}:${e.itemId}'),
      );

      final item1 = makeEquipment(invNumber: 'INV-3001');
      await repository.save(item1);
      await Future<void>.delayed(Duration.zero);

      await sub1.cancel();

      await repository.delete(item1.id);
      await Future<void>.delayed(Duration.zero);
      await sub2.cancel();

      expect(sub1Events, equals(['saved:INV-3001']));
      expect(sub2Events, equals(['saved:INV-3001', 'deleted:INV-3001']));
    });

    test(
      'filterEquipmentStream і countEquipmentByType коректно агрегують',
      () async {
        final items = [
          makeEquipment(
            invNumber: 'INV-1',
            type: 'PC',
            room: 301,
            condition: EquipmentCondition.broken,
          ),
          makeEquipment(
            invNumber: 'INV-2',
            type: 'PC',
            room: 301,
            condition: EquipmentCondition.good,
          ),
          makeEquipment(
            invNumber: 'INV-3',
            type: 'Monitor',
            room: 302,
            condition: EquipmentCondition.needsRepair,
          ),
        ];
        for (final item in items) {
          await repository.save(item);
        }

        final attentionIds = filterEquipmentStream(
          repository.watchAll(itemDelay: Duration.zero),
          room: 301,
          onlyNeedsAttention: true,
        ).map((e) => e.invNumber);

        await expectLater(attentionIds, emitsInOrder(['INV-1', emitsDone]));

        final counts = await countEquipmentByType(
          repository.watchAll(itemDelay: Duration.zero),
        );
        expect(counts, equals({'PC': 2, 'Monitor': 1}));
      },
    );

    test('повторна підписка на одноразовий потік кидає StateError', () async {
      // 1. Потік із watchAll() (async*)
      final singleStream = repository.watchAll(itemDelay: Duration.zero);
      final firstSub = singleStream.listen((_) {});
      try {
        expect(
          () => singleStream.listen((_) {}),
          throwsA(
            isA<StateError>().having(
              (e) => e.message,
              'message',
              equals('Stream has already been listened to.'),
            ),
          ),
        );
      } finally {
        await firstSub.cancel();
      }

      // 2. Потік зі звичайного StreamController
      final controller = StreamController<Equipment>();
      final ctrlFirstSub = controller.stream.listen((_) {});
      try {
        expect(
          () => controller.stream.listen((_) {}),
          throwsA(
            isA<StateError>().having(
              (e) => e.message,
              'message',
              equals('Stream has already been listened to.'),
            ),
          ),
        );
      } finally {
        await ctrlFirstSub.cancel();
        await controller.close();
      }
    });

    test(
      'single-subscription StreamController буферизує 3 події до listen()',
      () async {
        final controller = StreamController<Equipment>();
        final received = <String>[];
        final done = Completer<void>();

        for (var i = 0; i < 3; i++) {
          controller.add(Equipment.fromCsv(rawData[i]));
        }

        final sub = controller.stream.listen(
          (eq) => received.add(eq.invNumber),
          onDone: () {
            if (!done.isCompleted) done.complete();
          },
        );

        try {
          await controller.close();
          await done.future;
        } finally {
          await sub.cancel();
        }

        expect(received, equals(['INV-1001', 'INV-1002', 'INV-1003']));
      },
    );

    test('помилка посередині потоку: await for зупиняється, '
        'listen(cancelOnError: false) продовжує до onDone', () async {
      // 1. await for: кидає виняток і зупиняє споживання після помилки
      final awaitForEvents = <String>[];
      Object? awaitForError;

      try {
        await for (final eq in createStreamWithMiddleError()) {
          awaitForEvents.add(eq.invNumber);
        }
      } on FormatException catch (error) {
        awaitForError = error;
      }

      expect(awaitForEvents, equals(['INV-1001']));
      expect(awaitForError, isA<FormatException>());

      // 2. listen(cancelOnError: false): передає помилку в onError і йде далі
      final listenEvents = <String>[];
      final listenErrors = <Object>[];
      var isDone = false;
      final done = Completer<void>();

      final sub = createStreamWithMiddleError().listen(
        (eq) => listenEvents.add(eq.invNumber),
        onError: (Object error) => listenErrors.add(error),
        onDone: () {
          isDone = true;
          if (!done.isCompleted) done.complete();
        },
        cancelOnError: false,
      );

      try {
        await done.future;
      } finally {
        await sub.cancel();
      }

      expect(listenEvents, equals(['INV-1001', 'INV-1002']));
      expect(listenErrors.length, equals(1));
      expect(listenErrors.first, isA<FormatException>());
      expect(isDone, isTrue);
    });
  });

  group('Future .wait та ParallelWaitError', () {
    test('повертає успішні результати разом із деталями збою', () async {
      try {
        await [
          FutureExamples.successfulOperation('Завантаження'),
          FutureExamples.failingOperation(),
          FutureExamples.successfulOperation('Збереження'),
        ].wait;
        fail('Очікувався ParallelWaitError');
      } on ParallelWaitError<List<String?>, List<AsyncError?>> catch (error) {
        expect(error.values[0], equals('Завантаження: успішно'));
        expect(error.values[1], isNull);
        expect(error.values[2], equals('Збереження: успішно'));
        expect(error.errors[0], isNull);
        expect(error.errors[1]?.error, isA<StateError>());
        expect(error.errors[2], isNull);
      }
    });
  });

  group('Isolates', () {
    test(
      'Isolate.run та Isolate.spawn збігаються із sync-розрахунком',
      () async {
        final refDate = DateTime(2026, 1, 1);
        final items = [
          makeEquipment(
            invNumber: 'INV-1',
            type: 'PC',
            purchaseDate: DateTime(2025, 1, 1),
            condition: EquipmentCondition.good,
          ),
          makeEquipment(
            invNumber: 'INV-1',
            type: 'PC',
            purchaseDate: DateTime(2025, 12, 22),
            condition: EquipmentCondition.broken,
          ),
          makeEquipment(
            invNumber: 'INV-2',
            type: 'Monitor',
            purchaseDate: DateTime(2025, 12, 27),
            condition: EquipmentCondition.needsRepair,
          ),
        ];

        final syncStats = computeInventoryStats(items, referenceDate: refDate);
        final runStats = await computeInventoryStatsInIsolate(
          items,
          referenceDate: refDate,
        );
        final spawnStats = await computeInventoryStatsWithSpawn(
          items,
          referenceDate: refDate,
        );

        for (final stats in [runStats, spawnStats]) {
          expect(stats.totalCount, equals(syncStats.totalCount));
          expect(stats.byType, equals({'PC': 2, 'Monitor': 1}));
          expect(stats.needsAttentionCount, equals(2));
          expect(stats.duplicateInvNumbers, equals(1));
          expect(stats.averageAgeDays, closeTo(syncStats.averageAgeDays, 1e-9));
          expect(stats.checksum, equals(syncStats.checksum));
        }
      },
    );

    test('computeInventoryStatsInIsolate обробляє порожній список', () async {
      final stats = await computeInventoryStatsInIsolate(const []);
      expect(stats.totalCount, equals(0));
      expect(stats.byType, isEmpty);
      expect(stats.byCondition, isEmpty);
      expect(stats.checksum, equals(0));
    });
  });
}
