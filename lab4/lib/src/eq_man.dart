/// Контракт для сутностей, які мають унікальний рядковий ідентифікатор.
abstract interface class Identifiable {
  /// Унікальний ідентифікатор сутності.
  String get id;
}

/// Перелічення можливих станів обладнання з полями та методами оцінювання.
enum EquipmentCondition {
  /// Відмінний стан, повністю справне обладнання.
  excellent('Excellent', isOperational: true, priorityScore: 1),

  /// Добрий робочий стан.
  good('Good', isOperational: true, priorityScore: 2),

  /// Потребує планового або позапланового ремонту.
  needsRepair('Needs Repair', isOperational: false, priorityScore: 4),

  /// Несправне обладнання, непридатне до роботи.
  broken('Broken', isOperational: false, priorityScore: 5),

  /// Застаріле обладнання, що поки придатне до експлуатації.
  old('Old', isOperational: true, priorityScore: 3);

  /// Створює константний елемент стану обладнання.
  const EquipmentCondition(
    this.label, {
    required this.isOperational,
    required this.priorityScore,
  });

  /// Текстова назва стану у вхідних даних.
  final String label;

  /// Ознака того, чи придатне обладнання до експлуатації.
  final bool isOperational;

  /// Числовий пріоритет уваги до стану (від 1 до 5).
  final int priorityScore;

  /// Повертає `true`, якщо обладнання непрацездатне або має високий пріоритет зносу.
  bool requiresAttention() => !isOperational || priorityScore >= 3;

  /// Перетворює текстову мітку [raw] на відповідний елемент [EquipmentCondition].
  static EquipmentCondition fromLabel(String raw) {
    final normalized = raw.trim().toLowerCase();

    for (final value in EquipmentCondition.values) {
      if (value.label.toLowerCase() == normalized) {
        return value;
      }
    }

    throw FormatException('Невідомий стан обладнання: "$raw".');
  }

  @override
  String toString() => label;
}

/// Запечатана ієрархія категорій комп’ютерного обладнання.
sealed class EquipmentCategory {
  /// Ініціалізує категорію обладнання з назвою [title].
  const EquipmentCategory(this.title);

  /// Назва категорії обладнання.
  final String title;

  /// Повертає рекомендований інтервал технічного обслуговування в місяцях.
  int maintenanceIntervalMonths();

  /// Визначає категорію обладнання за його текстовим типом [rawType].
  factory EquipmentCategory.fromType(String rawType) {
    return switch (rawType.trim().toLowerCase()) {
      'pc' || 'laptop' => const ComputingDevice('Обчислювальна техніка'),
      'monitor' || 'projector' => const DisplayDevice('Пристрої виведення'),
      _ => const NetworkPeripheral('Мережеве та периферійне обладнання'),
    };
  }
}

/// Домішка з обмеженням `on` для категорій пристроїв із оновлюваною прошивкою.
base mixin FirmwareUpdatable on EquipmentCategory {
  /// Перевіряє актуальність прошивки на основі віку пристрою [ageInDays].
  String checkFirmwareStatus(int ageInDays) {
    final limitDays = maintenanceIntervalMonths() * 30;

    return ageInDays > limitDays
        ? '[$title] Потрібне оновлення прошивки'
        : '[$title] Прошивка актуальна';
  }
}

/// Категорія обчислювальної техніки (ПК, ноутбуки).
final class ComputingDevice extends EquipmentCategory with FirmwareUpdatable {
  /// Створює категорію обчислювальної техніки.
  const ComputingDevice(super.title);

  @override
  int maintenanceIntervalMonths() => 6;
}

/// Категорія мережевого та периферійного обладнання.
final class NetworkPeripheral extends EquipmentCategory with FirmwareUpdatable {
  /// Створює категорію мережевого та периферійного обладнання.
  const NetworkPeripheral(super.title);

  @override
  int maintenanceIntervalMonths() => 12;
}

/// Категорія пристроїв виведення зображення (монітори, проєктори).
final class DisplayDevice extends EquipmentCategory {
  /// Створює категорію пристроїв виведення.
  const DisplayDevice(super.title);

  @override
  int maintenanceIntervalMonths() => 18;
}

/// Обчислює річну норму амортизації для категорії [category] через вичерпний `switch`.
double getDepreciationRate(EquipmentCategory category) => switch (category) {
  ComputingDevice() => 0.25,
  NetworkPeripheral() => 0.20,
  DisplayDevice() => 0.15,
  FirmwareUpdatable() => 0.20,
};

/// Незмінна сутність одиниці комп’ютерного обладнання навчальної лабораторії.
class const Equipment({
  required final String invNumber,
  required final String type,
  required final String model,
  required final int room,
  required final DateTime purchaseDate,
  required final EquipmentCondition condition,
}) implements Identifiable {
  // Кешований стандартний екземпляр обладнання
  static final Equipment _defaultEquipment = Equipment(
    invNumber: 'INV-0000',
    type: 'Unknown',
    model: 'Default equipment',
    room: 1,
    purchaseDate: DateTime(2000, 1, 1),
    condition: EquipmentCondition.good,
  );

  /// Створює екземпляр [Equipment] із CSV-рядка [line] або викидає [FormatException].
  factory Equipment.fromCsv(String line) {
    final parts = line.split(',');

    if (parts.length != expectedCsvFields) {
      throw FormatException('Очікується $expectedCsvFields полів.');
    }

    final invNumber = parts[0].trim();

    if (!invRegex.hasMatch(invNumber)) {
      throw FormatException('Неправильний формат інвентарного номера.');
    }

    final type = parts[1].trim();
    final model = parts[2].trim();

    final room = int.tryParse(parts[3].trim());
    if (room == null) {
      throw FormatException('Номер аудиторії не є цілим числом.');
    }

    final dateText = parts[4].trim();
    if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(dateText)) {
      throw FormatException('Неправильний формат дати.');
    }

    final purchaseDate = DateTime.tryParse(dateText);
    if (purchaseDate == null) {
      throw FormatException('Неправильний формат дати.');
    }

    final normalizedDate =
        '${purchaseDate.year.toString().padLeft(4, '0')}-'
        '${purchaseDate.month.toString().padLeft(2, '0')}-'
        '${purchaseDate.day.toString().padLeft(2, '0')}';
    if (normalizedDate != dateText) {
      throw FormatException('Неіснуюча календарна дата.');
    }

    final condition = EquipmentCondition.fromLabel(parts[5]);

    return Equipment(
      invNumber: invNumber,
      type: type,
      model: model,
      room: room,
      purchaseDate: purchaseDate,
      condition: condition,
    );
  }

  /// Повертає кешований стандартний екземпляр обладнання.
  factory Equipment.defaultEquipment() => _defaultEquipment;

  /// Створює копію об'єкта [Equipment] із заміною переданих полів.
  Equipment copyWith({
    String? invNumber,
    String? type,
    String? model,
    int? room,
    DateTime? purchaseDate,
    EquipmentCondition? condition,
  }) {
    return Equipment(
      invNumber: invNumber ?? this.invNumber,
      type: type ?? this.type,
      model: model ?? this.model,
      room: room ?? this.room,
      purchaseDate: purchaseDate ?? this.purchaseDate,
      condition: condition ?? this.condition,
    );
  }

  /// Серіалізує сутність обладнання у JSON-сумісну мапу.
  Map<String, Object?> toJson() => {
    'invNumber': invNumber,
    'type': type,
    'model': model,
    'room': room,
    'purchaseDate': purchaseDate.toIso8601String(),
    'condition': condition.label,
  };

  /// Створює екземпляр [Equipment] із JSON-мапи [json] з явною перевіркою типів.
  ///
  /// Кидає [FormatException], якщо поле відсутнє, має невірний тип або формат.
  factory Equipment.fromJson(Map<String, Object?> json) {
    final invNumber = json['invNumber'];
    if (invNumber is! String || !invRegex.hasMatch(invNumber.trim())) {
      throw const FormatException(
        'Поле "invNumber" має бути рядком формату AAA-0000.',
      );
    }

    final type = json['type'];
    if (type is! String || type.trim().isEmpty) {
      throw const FormatException('Поле "type" має бути непорожнім рядком.');
    }

    final model = json['model'];
    if (model is! String || model.trim().isEmpty) {
      throw const FormatException('Поле "model" має бути непорожнім рядком.');
    }

    final room = json['room'];
    if (room is! int) {
      throw const FormatException('Поле "room" має бути цілим числом.');
    }

    final rawDate = json['purchaseDate'];
    if (rawDate is! String) {
      throw const FormatException(
        'Поле "purchaseDate" має бути рядком дати ISO-8601.',
      );
    }

    final trimmedDate = rawDate.trim();
    final purchaseDate = DateTime.tryParse(trimmedDate);
    if (purchaseDate == null) {
      throw FormatException('Некоректна дата "purchaseDate": "$rawDate".');
    }

    // Перевірка календарної коректності для короткої дати YYYY-MM-DD.
    if (RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(trimmedDate)) {
      final normalized =
          '${purchaseDate.year.toString().padLeft(4, '0')}-'
          '${purchaseDate.month.toString().padLeft(2, '0')}-'
          '${purchaseDate.day.toString().padLeft(2, '0')}';
      if (normalized != trimmedDate) {
        throw FormatException('Неіснуюча календарна дата: "$trimmedDate".');
      }
    }

    final rawCondition = json['condition'];
    if (rawCondition is! String) {
      throw const FormatException('Поле "condition" має бути рядком.');
    }

    return Equipment(
      invNumber: invNumber.trim(),
      type: type.trim(),
      model: model.trim(),
      room: room,
      purchaseDate: purchaseDate,
      condition: EquipmentCondition.fromLabel(rawCondition),
    );
  }

  @override
  String get id => invNumber;

  /// Обчислює вік обладнання в повних днях від дати придбання.
  int get ageInDays => DateTime.now().difference(purchaseDate).inDays;

  /// Визначає категорію обладнання за його типом.
  EquipmentCategory get category => EquipmentCategory.fromType(type);

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;

    return other is Equipment &&
        other.invNumber == invNumber &&
        other.type == type &&
        other.model == model &&
        other.room == room &&
        other.purchaseDate == purchaseDate &&
        other.condition == condition;
  }

  @override
  int get hashCode =>
      Object.hash(invNumber, type, model, room, purchaseDate, condition);

  @override
  String toString() {
    return 'Equipment('
        'invNumber: $invNumber, '
        'type: $type, '
        'model: $model, '
        'room: $room, '
        'purchaseDate: $purchaseDate, '
        'condition: $condition)';
  }
}

/// Методи розширення для агрегування та фільтрації колекцій [Equipment].
extension EquipmentIterableExtension on Iterable<Equipment> {
  /// Обчислює середній вік обладнання в днях або повертає `0.0` для порожньої колекції.
  double get averageAgeInDays {
    if (isEmpty) return 0.0;

    final total = fold<int>(0, (sum, eq) => sum + eq.ageInDays);
    return total / length;
  }

  /// Відбирає обладнання, розміщене в аудиторії [room].
  Iterable<Equipment> inRoom(int room) => where((eq) => eq.room == room);
}

/// Узагальнене сховище сутностей, що реалізують [Identifiable].
class Repository<T extends Identifiable> {
  final Map<String, T> _items = {};

  /// Додає або оновлює елемент [item] у сховищі за його ідентифікатором.
  void add(T item) => _items[item.id] = item;

  /// Шукає сутність за ідентифікатором [id] або повертає `null`.
  T? findById(String id) => _items[id];

  /// Повертає елементи сховища, що задовольняють умову [test].
  Iterable<T> where(bool Function(T) test) => _items.values.where(test);

  /// Повертає незмінний список усіх збережених сутностей.
  List<T> get all => List.unmodifiable(_items.values);

  /// Повертає кількість елементів у сховищі.
  int get length => _items.length;
}

/// Очікувана кількість полів у CSV-рядку.
const int expectedCsvFields = 6;

/// Регулярний вираз для перевірки формату інвентарного номера (наприклад, `INV-1001`).
final RegExp invRegex = RegExp(r'^(?<prefix>[A-Z]{3})-(?<number>\d{4})$');

/// Тестовий набір CSV-рядків для розбору та валідації обладнання.
const List<String> rawData = [
  'INV-1001,PC,Dell Optiplex 7090,301,2022-09-01,Good',
  'INV-1002,Monitor,Dell UltraSharp,301,2022-09-01,Good',
  'INV-1003,PC,HP EliteDesk,302,2021-05-15,Needs Repair',
  'INV-1004,Projector,Epson EB-X05,301,2020-11-10,Good',
  'INV-1005,Printer,HP LaserJet Pro,305,2023-01-20,Excellent',
  'INV-1006,PC,Dell Optiplex 7090,302,2022-09-01,Good',
  'INV-1007,Router,Cisco Catalyst,305,2019-04-12,Old',
  'INV-1008,Monitor,LG 27UP850,303,2023-08-14,Excellent',
  'INV-1009,PC,Lenovo ThinkCentre,303,2021-12-01,Good',
  'INV-1010,PC,Dell Optiplex 7090,301,2022-09-01,Broken',
  'INV-1011,Switch,MikroTik CRS,305,2023-02-28,Good',
  'INV-1012,Monitor,Dell UltraSharp,302,2022-09-01,Good',
  'INV-1016,Laptop,Asus ROG,1050,2050-01-01,Good',
  'INV-1013,PC,Dell Optiplex,abc,2022-09-01,Good',
  'INV-1014,Printer,Epson L3150,301,202-99-99,Good',
  'INV-1015,Monitor,Samsung',
  'BAD-FORMAT,Laptop,MacBook,301,2024-01-01,Good',
];

/// Перевіряє логічні обмеження полів [item] і повертає перелік виявлених порушень.
List<String> validateEquipment(Equipment item) {
  final violations = <String>[];
  final currentDate = DateTime.now();

  if (item.room <= 0 || item.room > 999) {
    violations.add(
      'Номер аудиторії (${item.room}) поза допустимим діапазоном.',
    );
  }

  if (item.purchaseDate.isAfter(currentDate)) {
    violations.add('Дата придбання не може бути в майбутньому.');
  }

  if (item.purchaseDate.year < 1990) {
    violations.add(
      'Підозріло стара дата придбання: ${item.purchaseDate.year} рік.',
    );
  }

  return violations;
}

/// Створює предикат для відбору обладнання за типом [targetType] без урахування регістру.
bool Function(Equipment) makeTypeFilter(String targetType) {
  return (Equipment eq) => eq.type.toLowerCase() == targetType.toLowerCase();
}

/// Критерій основного сортування списку обладнання.
enum SortCriterion { purchaseDate, room }

/// Сортує список [list] за вибраним критерієм [criterion] та напрямом [ascending].
void sortEquipments(
  List<Equipment> list, {
  SortCriterion criterion = SortCriterion.purchaseDate,
  bool ascending = true,
}) {
  list.sort((a, b) {
    int cmp = switch (criterion) {
      SortCriterion.purchaseDate => a.purchaseDate.compareTo(b.purchaseDate),
      SortCriterion.room => a.room.compareTo(b.room),
    };

    if (cmp == 0) {
      cmp = switch (criterion) {
        SortCriterion.purchaseDate => a.room.compareTo(b.room),
        SortCriterion.room => a.purchaseDate.compareTo(b.purchaseDate),
      };
    }

    return ascending ? cmp : -cmp;
  });
}

/// Обчислює статистичні показники для [items] та аудиторії [targetRoom], повертаючи іменований запис.
({int totalPcAge, Equipment? newestInRoom, double avgMonitorAge})
analyzeEquipmentStats(Iterable<Equipment> items, {required int targetRoom}) {
  final isPc = makeTypeFilter('PC');

  final totalPcAge = items
      .where(isPc)
      .map((eq) => eq.ageInDays)
      .fold<int>(0, (sum, days) => sum + days);

  final newestInRoom = items.inRoom(targetRoom).fold<Equipment?>(null, (
    newest,
    eq,
  ) {
    if (newest == null) return eq;
    return eq.purchaseDate.isAfter(newest.purchaseDate) ? eq : newest;
  });

  final isMonitor = makeTypeFilter('Monitor');
  final avgMonitorAge = items.where(isMonitor).averageAgeInDays;

  return (
    totalPcAge: totalPcAge,
    newestInRoom: newestInRoom,
    avgMonitorAge: avgMonitorAge,
  );
}

/// Визначає пріоритет технічного обслуговування обладнання [eq] через зіставлення зі зразком.
String evaluateMaintenanceStatus(Equipment eq) => switch (eq) {
  Equipment(condition: EquipmentCondition.broken) =>
    'Критичний: потрібна заміна або списання',
  Equipment(condition: EquipmentCondition.needsRepair, :final ageInDays)
      when ageInDays > 1000 =>
    'Високий: зношене обладнання потребує ремонту',
  Equipment(condition: EquipmentCondition.needsRepair) =>
    'Середній: плановий ремонт',
  Equipment(:final ageInDays) when ageInDays > 1825 =>
    'Низький: термін експлуатації понад 5 років',
  _ => 'Нормальний стан',
};

/// Формує текстовий звіт за першими [topCount] записами списку [items].
String buildReport(
  List<Equipment> items, {
  int topCount = 5,
  bool maskInv = false,
  String separator = ' | ',
}) {
  final buffer = StringBuffer();
  buffer.writeln('ЗВІТ ПРО ОБЛАДНАННЯ');

  final displayItems = items.take(topCount);

  for (final eq in displayItems) {
    String displayInv = eq.invNumber;

    if (maskInv) {
      displayInv = displayInv.replaceAllMapped(invRegex, (match) {
        if (match is RegExpMatch) {
          return '${match.namedGroup('prefix')}-****';
        }

        return displayInv;
      });
    }

    buffer.writeln(
      'ІНВ: $displayInv$separator'
      'Тип: ${eq.type}$separator'
      'Ауд: ${eq.room}$separator'
      'Вік: ${eq.ageInDays} днів$separator'
      'Стан: ${eq.condition}',
    );
  }

  return buffer.toString();
}
