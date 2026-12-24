import 'package:lab1/eq_man.dart';

void main() {
  print('Етап 1: розбір, валідація та сховище');

  final repository = Repository<Equipment>();
  var processedLines = 0;

  void logProcessed() {
    processedLines++;
  }

  for (final line in rawData) {
    logProcessed();

    try {
      final parsed = Equipment.fromCsv(line);
      final violations = validateEquipment(parsed);

      if (violations.isEmpty) {
        repository.add(parsed);
      } else {
        print('Помилка валідації в $line: $violations');
      }
    } on FormatException catch (error) {
      print('Помилка розбору формату: $line (${error.message})');
    }
  }

  print(
    'Оброблено рядків: $processedLines. '
    'Успішно додано до сховища: ${repository.length}\n',
  );

  // Перевірка роботи фабричного конструктора
  final defaultFirst = Equipment.defaultEquipment();
  final defaultSecond = Equipment.defaultEquipment();

  print(
    'Повторно отримано той самий стандартний об’єкт: '
    '${identical(defaultFirst, defaultSecond)}',
  );

  // Перевірка == та hashCode у Set
  final copyA = Equipment.fromCsv(rawData.first);
  final copyB = Equipment.fromCsv(rawData.first);
  final equipmentSet = <Equipment>{copyA, copyB};

  print(
    'Кількість елементів у Set для двох однакових об’єктів: '
    '${equipmentSet.length}',
  );

  // Перевірка пошуку за ідентифікатором
  final foundEquipment = repository.findById('INV-1001');

  print(
    'Пошук обладнання за ID INV-1001: '
    '${foundEquipment != null ? "знайдено" : "не знайдено"}\n',
  );

  // Перевірка обробки невідомого стану
  try {
    EquipmentCondition.fromLabel('UnknownState');
  } on FormatException catch (error) {
    print('Перевірка невідомого стану: ${error.message}\n');
  }

  print('Етап 2: конвеєри обробки та деструктуризація record');

  final targetRoom = 301;

  final (:totalPcAge, :newestInRoom, :avgMonitorAge) = analyzeEquipmentStats(
    repository.all,
    targetRoom: targetRoom,
  );

  print('1. Загальний час експлуатації всіх ПК: $totalPcAge днів');

  print(
    '2. Найновіше обладнання в ауд. $targetRoom: '
    '${newestInRoom?.invNumber ?? "Немає"}',
  );

  print(
    '3. Середній вік моніторів: '
    '${avgMonitorAge.toStringAsFixed(1)} днів\n',
  );

  print('Етап 3: групування, категорії та зіставлення зі зразком');

  final groupedByType = <String, List<Equipment>>{};

  for (final eq in repository.all) {
    groupedByType.putIfAbsent(eq.type, () => []).add(eq);
  }

  for (final entry in groupedByType.entries) {
    print('Тип "${entry.key}": ${entry.value.length} одиниць');
  }

  // Перевірка поліморфізму для різних категорій
  for (final type in ['PC', 'Monitor', 'Router']) {
    final category = EquipmentCategory.fromType(type);

    print(
      'Тип "$type": ${category.title}, '
      'технічне обслуговування раз на '
      '${category.maintenanceIntervalMonths()} міс.',
    );
  }

  // Перевірка категорії, домішки та амортизації
  final foundPc = repository.findById('INV-1001');

  if (foundPc != null) {
    final category = foundPc.category;

    print(
      '\nКатегорія ${foundPc.invNumber}: ${category.title}, '
      'ТО раз на ${category.maintenanceIntervalMonths()} міс., '
      'амортизація ${(getDepreciationRate(category) * 100).toStringAsFixed(0)}%',
    );

    print(
      'Стан потребує уваги: '
      '${foundPc.condition.requiresAttention()}',
    );

    if (category is FirmwareUpdatable) {
      print(category.checkFirmwareStatus(foundPc.ageInDays));
    }

    print('Оцінка обслуговування: ${evaluateMaintenanceStatus(foundPc)}');
  }

  final brokenItem = repository.findById('INV-1010');

  if (brokenItem != null) {
    print(
      'Оцінка для ${brokenItem.invNumber}: '
      '${evaluateMaintenanceStatus(brokenItem)}',
    );
  }

  print('\nЕтап 4: сортування та звіт');

  final sortedByDate = List<Equipment>.from(repository.all);
  sortEquipments(
    sortedByDate,
    criterion: SortCriterion.purchaseDate,
    ascending: false,
  );
  final report = buildReport(sortedByDate, topCount: 5, maskInv: true);
  print(report);

  final sortedByRoom = List<Equipment>.from(repository.all);
  sortEquipments(sortedByRoom, criterion: SortCriterion.room, ascending: true);
  print(
    'Перший запис при сортуванні за аудиторією: '
    '${sortedByRoom.first.invNumber} (ауд. ${sortedByRoom.first.room})',
  );
}
