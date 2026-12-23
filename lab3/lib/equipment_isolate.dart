import 'dart:async';
import 'dart:isolate';

import 'package:lab1/eq_man.dart';

/// Результат перевірки зміни глобальної змінної в окремому ізоляті.
typedef GlobalStateCheck = ({int insideIsolate, int inMainIsolate});

/// Глобальна змінна верхнього рівня для перевірки ізоляції пам’яті.
int globalEquipmentCounter = 0;

/// Результат агрегованого аналізу інвентарю комп’ютерної лабораторії.
final class InventoryStats {
  /// Створює об’єкт зі зведеною статистикою інвентаризації обладнання.
  const InventoryStats({
    required this.totalCount,
    required this.byType,
    required this.byCondition,
    required this.needsAttentionCount,
    required this.duplicateInvNumbers,
    required this.averageAgeDays,
    required this.checksum,
  });

  /// Загальна кількість опрацьованих одиниць обладнання.
  final int totalCount;

  /// Розподіл кількості обладнання за типом (наприклад, `PC`, `Monitor`).
  final Map<String, int> byType;

  /// Розподіл кількості обладнання за станом [EquipmentCondition].
  final Map<EquipmentCondition, int> byCondition;

  /// Кількість одиниць, стан яких потребує уваги чи обслуговування.
  final int needsAttentionCount;

  /// Кількість повторних інвентарних номерів у вибірці.
  final int duplicateInvNumbers;

  /// Середній вік обладнання у днях відносно опорної дати.
  final double averageAgeDays;

  /// Детермінована контрольна сума для перевірки збігу результатів обчислень.
  final int checksum;

  @override
  String toString() =>
      'InventoryStats(total: $totalCount, '
      'needsAttention: $needsAttentionCount, '
      'duplicates: $duplicateInvNumbers, '
      'avgAgeDays: ${averageAgeDays.toStringAsFixed(1)}, '
      'checksum: $checksum, byType: $byType, byCondition: $byCondition)';
}

/// Синхронний підрахунок статистики та контрольної суми інвентарю.
InventoryStats computeInventoryStats(
  List<Equipment> items, {
  DateTime? referenceDate,
}) {
  final now = referenceDate ?? DateTime.now();
  if (items.isEmpty) {
    return const InventoryStats(
      totalCount: 0,
      byType: {},
      byCondition: {},
      needsAttentionCount: 0,
      duplicateInvNumbers: 0,
      averageAgeDays: 0,
      checksum: 0,
    );
  }

  final byType = <String, int>{};
  final byCondition = <EquipmentCondition, int>{};
  final seenInv = <String>{};
  var needsAttentionCount = 0;
  var duplicates = 0;
  var totalAgeDays = 0;
  var checksum = 0;

  for (final item in items) {
    byType[item.type] = (byType[item.type] ?? 0) + 1;
    byCondition[item.condition] = (byCondition[item.condition] ?? 0) + 1;

    if (item.condition.requiresAttention()) {
      needsAttentionCount++;
    }
    if (!seenInv.add(item.invNumber)) {
      duplicates++;
    }

    totalAgeDays += now.difference(item.purchaseDate).inDays;

    // Додаткова CPU-навантажена детермінована контрольна сума.
    for (final code in item.invNumber.codeUnits) {
      checksum = (checksum * 31 + code) & 0x7FFFFFFF;
    }
    checksum =
        (checksum * 31 + item.room + item.condition.priorityScore) & 0x7FFFFFFF;
  }

  return InventoryStats(
    totalCount: items.length,
    byType: byType,
    byCondition: byCondition,
    needsAttentionCount: needsAttentionCount,
    duplicateInvNumbers: duplicates,
    averageAgeDays: totalAgeDays / items.length,
    checksum: checksum,
  );
}

/// Обчислює статистику інвентарю в окремому ізоляті через `Isolate.run`.
Future<InventoryStats> computeInventoryStatsInIsolate(
  List<Equipment> items, {
  DateTime? referenceDate,
}) {
  final now = referenceDate ?? DateTime.now();
  return Isolate.run(() => computeInventoryStats(items, referenceDate: now));
}

typedef _SpawnPayload = ({
  SendPort sendPort,
  List<Equipment> items,
  DateTime referenceDate,
});

void _isolateEntryPoint(_SpawnPayload payload) {
  try {
    final stats = computeInventoryStats(
      payload.items,
      referenceDate: payload.referenceDate,
    );
    Isolate.exit(payload.sendPort, stats);
  } catch (error) {
    payload.sendPort.send(error.toString());
  }
}

/// Обчислює статистику інвентарю через `Isolate.spawn` і порти.
Future<InventoryStats> computeInventoryStatsWithSpawn(
  List<Equipment> items, {
  DateTime? referenceDate,
}) async {
  final now = referenceDate ?? DateTime.now();
  final receivePort = ReceivePort();

  try {
    await Isolate.spawn<_SpawnPayload>(_isolateEntryPoint, (
      sendPort: receivePort.sendPort,
      items: items,
      referenceDate: now,
    ));

    final response = await receivePort.first;
    if (response is InventoryStats) {
      return response;
    }
    throw StateError('Помилка у дочірньому ізоляті: $response');
  } finally {
    receivePort.close();
  }
}

/// Перевіряє, що зміна [globalEquipmentCounter] усередині `Isolate.run`
/// не впливає на значення у головному ізоляті.
Future<GlobalStateCheck> demonstrateIsolatedGlobalState() async {
  globalEquipmentCounter = 10;

  final insideIsolate = await Isolate.run(() {
    globalEquipmentCounter = 999;
    return globalEquipmentCounter;
  });

  return (insideIsolate: insideIsolate, inMainIsolate: globalEquipmentCounter);
}

/// Генерує великий список обладнання для тестування ізолятів.
List<Equipment> generateLargeInventory(int count, {DateTime? baseDate}) {
  const types = ['PC', 'Monitor', 'Printer', 'Router', 'Switch', 'Projector'];
  const rooms = [301, 302, 303, 305, 310];
  const conditions = EquipmentCondition.values;
  final startDate = baseDate ?? DateTime(2020, 1, 1);

  return List<Equipment>.generate(count, (i) {
    final invSuffix = 1000 + (i % 50000);
    return Equipment(
      invNumber: 'INV-$invSuffix',
      type: types[i % types.length],
      model: 'LabModel-${i % 20}',
      room: rooms[i % rooms.length],
      purchaseDate: startDate.add(Duration(days: i % 1800)),
      condition: conditions[i % conditions.length],
    );
  });
}

/// Порівнює синхронний розрахунок із `Isolate.run`, `Isolate.spawn`
/// і перевіряє ізоляцію глобальної змінної.
Future<void> demonstrateIsolates({int count = 200000}) async {
  print('\n=== Isolate vs Sync ($count одиниць обладнання) ===');
  final items = generateLargeInventory(count);
  final refDate = DateTime(2026, 12, 1);

  var syncTicks = 0;
  final syncTimer = Timer.periodic(
    const Duration(milliseconds: 5),
    (_) => syncTicks++,
  );
  final syncWatch = Stopwatch()..start();
  final syncStats = computeInventoryStats(items, referenceDate: refDate);
  syncWatch.stop();
  syncTimer.cancel();

  var isoTicks = 0;
  final isoTimer = Timer.periodic(
    const Duration(milliseconds: 5),
    (_) => isoTicks++,
  );
  final isoWatch = Stopwatch()..start();
  final isoStats = await computeInventoryStatsInIsolate(
    items,
    referenceDate: refDate,
  );
  isoWatch.stop();
  isoTimer.cancel();

  final spawnWatch = Stopwatch()..start();
  final spawnStats = await computeInventoryStatsWithSpawn(
    items,
    referenceDate: refDate,
  );
  spawnWatch.stop();

  print(
    'Sync: ${syncWatch.elapsedMilliseconds} мс, '
    'тіків Timer(5мс): $syncTicks',
  );
  print(
    'Isolate.run: ${isoWatch.elapsedMilliseconds} мс, '
    'тіків Timer(5мс): $isoTicks',
  );
  print('Isolate.spawn: ${spawnWatch.elapsedMilliseconds} мс');
  print(
    'Контрольна сума збігається: '
    '${syncStats.checksum == isoStats.checksum && isoStats.checksum == spawnStats.checksum}',
  );
  print('Результат: $isoStats');

  print('\n=== Isolate: зміна глобальної змінної ===');
  final globalCheck = await demonstrateIsolatedGlobalState();
  print('Значення всередині Isolate.run: ${globalCheck.insideIsolate}');
  print('Значення в головному ізоляті: ${globalCheck.inMainIsolate}');
}
