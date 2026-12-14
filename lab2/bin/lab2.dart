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
    '${equipmentSet.length}\n',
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

  print('Етап 2: конвеєри обробки');

  final validEquipments = repository.all;
  final isPc = makeTypeFilter('PC');

  final totalPcAgeDays = validEquipments
      .where(isPc)
      .map((eq) => eq.ageInDays)
      .fold<int>(0, (sum, days) => sum + days);

  print('1. Загальний час експлуатації всіх ПК: $totalPcAgeDays днів');

  final targetRoom = 301;

  final newestInRoom = validEquipments
      .where((eq) => eq.room == targetRoom)
      .fold<Equipment?>(null, (newest, eq) {
        if (newest == null) return eq;
        return eq.purchaseDate.isAfter(newest.purchaseDate) ? eq : newest;
      });

  print(
    '2. Найновіше обладнання в ауд. $targetRoom: '
    '${newestInRoom?.invNumber ?? "Немає"}',
  );

  final isMonitor = makeTypeFilter('Monitor');

  final monitorAges = validEquipments
      .where(isMonitor)
      .map((eq) => eq.ageInDays);

  final averageMonitorAge = monitorAges.isEmpty
      ? 0.0
      : monitorAges.fold<int>(0, (sum, age) => sum + age) / monitorAges.length;

  print(
    '3. Середній вік моніторів: '
    '${averageMonitorAge.toStringAsFixed(1)} днів\n',
  );

  print('Етап 3: групування, категорії та домішки');

  final groupedByType = <String, List<Equipment>>{};

  for (final eq in repository.all) {
    groupedByType.putIfAbsent(eq.type, () => []).add(eq);
  }

  for (final entry in groupedByType.entries) {
    print('Тип "${entry.key}": ${entry.value.length} одиниць');
  }

  print('');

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
  }

  final brokenItem = repository.findById('INV-1010');

  if (brokenItem != null) {
    print(
      'Обладнання ${brokenItem.invNumber} потребує уваги: '
      '${brokenItem.condition.requiresAttention()}',
    );
  }

  print('\nЕтап 4: сортування та звіт');

  void sortEquipments(List<Equipment> list, {bool ascending = true}) {
    list.sort((a, b) {
      int cmp = a.purchaseDate.compareTo(b.purchaseDate);

      if (cmp == 0) {
        cmp = a.room.compareTo(b.room);
      }

      return ascending ? cmp : -cmp;
    });
  }

  final sortedList = List<Equipment>.from(repository.all);
  sortEquipments(sortedList, ascending: false);
  final report = buildReport(sortedList, topCount: 5, maskInv: true);
  print(report);
}
