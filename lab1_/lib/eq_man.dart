/// Запис, що описує одиницю комп’ютерного обладнання навчальної лабораторії.
typedef Equipment = ({
  String invNumber,
  String type,
  String model,
  int room,
  DateTime purchaseDate,
  String condition,
});

/// Множина допустимих станів обладнання.
const Set<String> allowedConditions = {
  'Excellent',
  'Good',
  'Needs Repair',
  'Broken',
  'Old',
};

/// Кількість полів в одному CSV-рядку вхідних даних.
const int expectedCsvFields = 6;

/// Регулярний вираз для перевірки формату інвентарного номера (наприклад, INV-1001).
final RegExp invRegex = RegExp(r'^(?<prefix>[A-Z]{3})-(?<number>\d{4})$');

/// Вхідний набір CSV-рядків для тестування розбору та валідації.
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

/// Розбирає один CSV-рядок [line] у запис [Equipment] або повертає `null` при помилці формату.
Equipment? parseLine(String line) {
  final parts = line.split(',');

  if (parts.length != expectedCsvFields) {
    return null;
  }

  final invNumber = parts[0].trim();

  if (!invRegex.hasMatch(invNumber)) {
    return null;
  }

  final type = parts[1].trim();
  final model = parts[2].trim();

  final room = int.tryParse(parts[3].trim());
  if (room == null) {
    return null;
  }

  final rawDate = parts[4].trim();
  final purchaseDate = DateTime.tryParse(rawDate);
  if (purchaseDate == null) {
    return null;
  }

  final normalizedDate =
      '${purchaseDate.year.toString().padLeft(4, '0')}-'
      '${purchaseDate.month.toString().padLeft(2, '0')}-'
      '${purchaseDate.day.toString().padLeft(2, '0')}';
  if (normalizedDate != rawDate) {
    return null;
  }

  final condition = parts[5].trim();

  return (
    invNumber: invNumber,
    type: type,
    model: model,
    room: room,
    purchaseDate: purchaseDate,
    condition: condition,
  );
}

/// Перевіряє логічні обмеження полів запису [item] і повертає список повідомлень про порушення.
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

/// Повертає предикат для фільтрації обладнання за типом [targetType] без урахування регістру.
bool Function(Equipment) makeTypeFilter(String targetType) {
  return (Equipment eq) => eq.type.toLowerCase() == targetType.toLowerCase();
}

/// Критерій основного сортування списку обладнання.
enum SortCriterion { purchaseDate, room }

/// Сортує список [list] на місці за обраним критерієм [criterion] та напрямом [ascending].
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
        return '${(match as RegExpMatch).namedGroup('prefix')!}-****';
      });
    }

    final ageInDays = DateTime.now().difference(eq.purchaseDate).inDays;

    buffer.writeln(
      'ІНВ: $displayInv$separator'
      'Тип: ${eq.type}$separator'
      'Ауд: ${eq.room}$separator'
      'Вік: $ageInDays днів$separator'
      'Стан: ${eq.condition}',
    );
  }

  return buffer.toString();
}