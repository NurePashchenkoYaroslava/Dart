import 'package:lab1/async_repository.dart';
import 'package:lab1/eq_man.dart';
import 'package:lab1/future_examples.dart';

Future<void> main() async {
  final repository = AsyncRepository<Equipment>();

  print('=== Асинхронне сховище обладнання ===');

  final equipment = Equipment.fromCsv(rawData.first);

  await repository.save(equipment);

  print('Збережено обладнання: ${equipment.id}');

  final loadedEquipment = await repository.load(equipment.id);

  print(
    'Завантажено: ${loadedEquipment?.model ?? "Не знайдено"}',
  );

  print('\n=== Демонстрація забутого await ===');

  final equipmentWithoutAwait1 = Equipment.fromCsv(rawData[1]);
  final equipmentWithoutAwait2 = Equipment.fromCsv(rawData[2]);

  saveWithoutAwaitInSyncFunction(
    repository,
    equipmentWithoutAwait1,
  );

  print('Основна програма продовжила виконання.');

  await saveWithoutAwaitInAsyncFunction(
    repository,
    equipmentWithoutAwait2,
  );

  print('Асинхронна функція завершилася, не чекаючи збереження.');

  await Future<void>.delayed(
    const Duration(milliseconds: 350),
  );

  final savedFirst = await repository.load(
    equipmentWithoutAwait1.id,
  );

  final savedSecond = await repository.load(
    equipmentWithoutAwait2.id,
  );

  print('Результат першого збереження: ${savedFirst != null}');
  print('Результат другого збереження: ${savedSecond != null}');

  await repository.delete(equipment.id);

  final deletedEquipment = await repository.load(equipment.id);

  print('Після видалення запис існує: '
      '${deletedEquipment != null}');

  // Демонстрація асинхронного виконання та обробки помилок.
  await FutureExamples.run();
}

/// Демонструє відкидання Future у синхронній функції.
void saveWithoutAwaitInSyncFunction(
  AsyncRepository<Equipment> repository,
  Equipment equipment,
) {
  // ignore: discarded_futures
  repository.save(equipment);
}

/// Демонструє відсутність await усередині async-функції.
Future<void> saveWithoutAwaitInAsyncFunction(
  AsyncRepository<Equipment> repository,
  Equipment equipment,
) async {
  // ignore: unawaited_futures
  repository.save(equipment);
}