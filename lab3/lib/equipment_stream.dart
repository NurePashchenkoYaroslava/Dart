import 'dart:async';

import 'package:lab1/async_repository.dart';
import 'package:lab1/eq_man.dart';

/// Фільтрує потік обладнання за аудиторією та потребою в увазі.
Stream<Equipment> filterEquipmentStream(
  Stream<Equipment> source, {
  int? room,
  bool onlyNeedsAttention = false,
}) {
  return source.where((eq) {
    final matchesRoom = room == null || eq.room == room;
    final matchesAttention =
        !onlyNeedsAttention || eq.condition.requiresAttention();
    return matchesRoom && matchesAttention;
  });
}

/// Перетворює потік обладнання у повідомлення пріоритету обслуговування.
Stream<String> mapToMaintenanceAlerts(Stream<Equipment> source) {
  return source.map(
    (eq) =>
        '${eq.invNumber} (${eq.type}, ауд. ${eq.room}): '
        '${evaluateMaintenanceStatus(eq)}',
  );
}

/// Словник «тип обладнання — кількість одиниць».
typedef EquipmentTypeCounts = Map<String, int>;

/// Підраховує кількість одиниць кожного типу за допомогою `await for`.
Future<EquipmentTypeCounts> countEquipmentByType(
  Stream<Equipment> source,
) async {
  final counts = <String, int>{};
  await for (final eq in source) {
    counts[eq.type] = (counts[eq.type] ?? 0) + 1;
  }
  return counts;
}

/// Допоміжний генератор для перевірки «лінивої» поведінки `async*`.
Stream<int> _lazyCounterStream(int limit) async* {
  print('Генератор async* стартував після підписки');
  for (var i = 1; i <= limit; i++) {
    yield i;
  }
}

/// Створює одноразовий потік обладнання з помилкою посередині даних.
///
/// Порядок подій: `INV-1001` -> [FormatException] -> `INV-1002` -> done.
Stream<Equipment> createStreamWithMiddleError() async* {
  yield Equipment.fromCsv(rawData[0]);
  yield* Stream<Equipment>.error(
    const FormatException('Збій датчика посередині потоку'),
  );
  yield Equipment.fromCsv(rawData[1]);
}

/// Демонструє роботу зі Stream на даних [repository].
Future<void> demonstrateStreams(AsyncRepository<Equipment> repository) async {
  print('\n=== Stream 1: лінивий запуск async* ===');
  final lazy = _lazyCounterStream(3);
  print('Потік створено, але тіло async* ще не виконувалося.');
  final collected = <int>[];
  await for (final value in lazy) {
    collected.add(value);
  }
  print('Отримані значення: $collected');

  print('\n=== Stream 2: watchAll() + трансформації + await for ===');
  final alertStream = mapToMaintenanceAlerts(
    filterEquipmentStream(
      repository.watchAll(itemDelay: const Duration(milliseconds: 50)),
      room: 301,
    ),
  );
  await for (final alert in alertStream) {
    print(alert);
  }

  final typeCounts = await countEquipmentByType(
    repository.watchAll(itemDelay: Duration.zero),
  );
  print('Кількість за типами (await for): $typeCounts');

  print('\n=== Stream 3: broadcast-потік (2 підписники + cancel) ===');
  final logSub1 = <String>[];
  final logSub2 = <String>[];

  final sub1 = repository.changes.listen(
    (event) => logSub1.add('${event.action.name}:${event.itemId}'),
  );
  final sub2 = repository.changes.listen(
    (event) => logSub2.add('${event.action.name}:${event.itemId}'),
  );

  try {
    final extraItem = Equipment.fromCsv(
      'INV-2001,PC,Lenovo ThinkCentre,304,2024-03-10,Good',
    );
    await repository.save(extraItem);
    await repository.delete(extraItem.id);
    await Future<void>.delayed(Duration.zero);
  } finally {
    await sub1.cancel();
    await sub2.cancel();
  }

  print('Підписник 1: $logSub1');
  print('Підписник 2: $logSub2');

  print('\n=== Stream 3b: подвійна підписка на одноразовий потік ===');
  final singleStream = repository.watchAll(itemDelay: Duration.zero);
  final firstSub = singleStream.listen((_) {});
  try {
    final secondSub = singleStream.listen((_) {});
    await secondSub.cancel();
  } on StateError catch (error) {
    print('Очікувана помилка повторної підписки: $error');
  } finally {
    await firstSub.cancel();
  }

  print('\n=== Stream 4: 3 події до підписки, помилка та завершення ===');
  final controller = StreamController<Equipment>();
  final done = Completer<void>();

  for (var i = 0; i < 3; i++) {
    controller.add(Equipment.fromCsv(rawData[i]));
  }
  print('До підписки додано 3 події у single-subscription StreamController.');

  final errorSub = controller.stream.listen(
    (eq) => print('Отримано елемент: ${eq.invNumber}'),
    onError: (Object error) => print('Помилка потоку: $error'),
    onDone: () {
      print('Потік завершено (onDone).');
      if (!done.isCompleted) done.complete();
    },
    cancelOnError: false,
  );

  try {
    controller.addError(
      const FormatException('Збій зчитування датчика стану обладнання'),
    );
    await controller.close();
    await done.future;
  } finally {
    await errorSub.cancel();
  }

  print('\n=== Stream 5: помилка посередині потоку (await for vs listen) ===');
  final awaitForItems = <String>[];
  try {
    await for (final eq in createStreamWithMiddleError()) {
      awaitForItems.add(eq.invNumber);
    }
  } on FormatException catch (error) {
    print('await for — спіймано помилку: $error');
  }
  print('await for — отримані елементи до зупинки: $awaitForItems');

  final listenItems = <String>[];
  final listenDone = Completer<void>();
  final middleErrorSub = createStreamWithMiddleError().listen(
    (eq) => listenItems.add(eq.invNumber),
    onError: (Object error) => print('listen — передано в onError: $error'),
    onDone: () {
      print('listen — потік завершено (onDone).');
      if (!listenDone.isCompleted) listenDone.complete();
    },
    cancelOnError: false,
  );
  try {
    await listenDone.future;
  } finally {
    await middleErrorSub.cancel();
  }
  print('listen(cancelOnError: false) — усі отримані елементи: $listenItems');
}
