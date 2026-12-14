abstract interface class Identifiable {
  String get id;
}

class const Equipment({
  required final String invNumber,
  required final String type,
  required final String model,
  required final int room,
  required final DateTime purchaseDate,
  required final String condition,
}) implements Identifiable {
  // Кешований стандартний екземпляр обладнання
  static final Equipment _defaultEquipment = Equipment(
    invNumber: 'INV-0000',
    type: 'Unknown',
    model: 'Default equipment',
    room: 1,
    purchaseDate: DateTime(2000, 1, 1),
    condition: 'Good',
  );

  // Іменований фабричний конструктор для розбору CSV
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

    final purchaseDate = DateTime.tryParse(parts[4].trim());
    if (purchaseDate == null) {
      throw FormatException('Неправильний формат дати.');
    }

    final condition = parts[5].trim();

    return Equipment(
      invNumber: invNumber,
      type: type,
      model: model,
      room: room,
      purchaseDate: purchaseDate,
      condition: condition,
    );
  }

  factory Equipment.defaultEquipment() => _defaultEquipment;

  @override
  String get id => invNumber;

  int get ageInDays => DateTime.now().difference(purchaseDate).inDays;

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

const Set<String> allowedConditions = {
  'Excellent',
  'Good',
  'Needs Repair',
  'Broken',
  'Old',
};

const int expectedCsvFields = 6;

final RegExp invRegex = RegExp(r'^(?<prefix>[A-Z]{3})-(?<number>\d{4})$');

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
  'INV-1016,Laptop,Asus ROG,1050,2050-01-01,UnknownState',
  'INV-1013,PC,Dell Optiplex,abc,2022-09-01,Good',
  'INV-1014,Printer,Epson L3150,301,202-99-99,Good',
  'INV-1015,Monitor,Samsung',
  'BAD-FORMAT,Laptop,MacBook,301,2024-01-01,Good',
];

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

  if (!allowedConditions.contains(item.condition)) {
    violations.add(
      'Невідомий стан обладнання: "${item.condition}". '
      'Очікується одне з: $allowedConditions',
    );
  }

  return violations;
}

bool Function(Equipment) makeTypeFilter(String targetType) {
  return (Equipment eq) => eq.type.toLowerCase() == targetType.toLowerCase();
}

// Узагальнене сховище сутностей із обмеженням типу
class Repository<T extends Identifiable> {
  final Map<String, T> _items = {};

  void add(T item) => _items[item.id] = item;

  T? findById(String id) => _items[id];

  Iterable<T> where(bool Function(T) test) => _items.values.where(test);

  List<T> get all => List.unmodifiable(_items.values);

  int get length => _items.length;
}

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
        return '${(match as RegExpMatch).namedGroup('prefix')!}-****';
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
