import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'eq_man.dart';

/// Повертає стандартний шлях до JSON-файлу інвентарю всередині [baseDir].
String defaultEquipmentJsonPath([String baseDir = 'data']) =>
    p.join(baseDir, 'equipment.json');

/// Файлове сховище списку обладнання у форматі JSON.
class FileEquipmentStorage {
  /// Створює файлове сховище за шляхом [filePath].
  const FileEquipmentStorage(this.filePath);

  /// Шлях до JSON-файлу на диску.
  final String filePath;

  /// Зберігає список обладнання [items] у JSON-файл із форматованими відступами.
  Future<void> saveAll(List<Equipment> items) async {
    final file = File(filePath);
    final parentDir = Directory(p.dirname(file.path));
    if (!await parentDir.exists()) {
      await parentDir.create(recursive: true);
    }

    const encoder = JsonEncoder.withIndent('  ');
    final encoded = encoder.convert(items.map((e) => e.toJson()).toList());
    await file.writeAsString('$encoded\n', encoding: utf8);
  }

  /// Завантажує список обладнання з JSON-файлу.
  ///
  /// Якщо файл ще не існує або порожній, повертає порожній список.
  /// Кидає [FormatException], якщо вміст файлу не відповідає схемі.
  Future<List<Equipment>> loadAll() async {
    final file = File(filePath);
    if (!await file.exists()) {
      return [];
    }

    final raw = await file.readAsString(encoding: utf8);
    if (raw.trim().isEmpty) {
      return [];
    }

    final Object? decoded = jsonDecode(raw);
    if (decoded is! List<Object?>) {
      throw const FormatException('Очікувався JSON-масив одиниць обладнання.');
    }

    final result = <Equipment>[];
    for (var i = 0; i < decoded.length; i++) {
      final entry = decoded[i];
      if (entry is! Map<String, Object?>) {
        throw FormatException('Елемент із індексом $i не є JSON-об\'єктом.');
      }
      result.add(Equipment.fromJson(entry));
    }
    return result;
  }

  /// Формує початковий JSON-файл із валідних записів [rawData].
  Future<List<Equipment>> seedFromRawData() async {
    final valid = <Equipment>[];
    for (final line in rawData) {
      try {
        final item = Equipment.fromCsv(line);
        if (validateEquipment(item).isEmpty) {
          valid.add(item);
        }
      } on FormatException {
        // Пошкоджені тестові рядки з rawData пропускаються під час ініціалізації.
      }
    }
    await saveAll(valid);
    return valid;
  }
}

/// Рекурсивно обходить каталог [directoryPath] і підсумовує розмір файлів
/// у байтах для кожного розширення.
/// Результат відсортовано за спаданням сумарного розміру.
/// Кидає [FileSystemException], якщо каталог не існує.
Future<Map<String, int>> scanDirectoryExtensions(String directoryPath) async {
  final dir = Directory(p.normalize(directoryPath));
  if (!await dir.exists()) {
    throw FileSystemException('Каталог не знайдено.', dir.path);
  }

  final sizesByExt = <String, int>{};
  await for (final entity in dir.list(recursive: true, followLinks: false)) {
    if (entity is File) {
      final ext = p.extension(entity.path).toLowerCase();
      final key = ext.isEmpty ? '(без розширення)' : ext;
      final stat = await entity.stat();
      sizesByExt[key] = (sizesByExt[key] ?? 0) + stat.size;
    }
  }

  final sortedEntries = sizesByExt.entries.toList()
    ..sort((a, b) => b.value.compareTo(a.value));
  return Map<String, int>.fromEntries(sortedEntries);
}

/// Рахує кількість рядків у текстовому файлі [filePath] потоково через
/// [File.openRead] з конвеєром декодерів, не завантажуючи файл у пам'ять цілком.
///
/// Кидає [FileSystemException], якщо файл не існує.
Future<int> countLinesStreaming(String filePath) async {
  final file = File(p.normalize(filePath));
  if (!await file.exists()) {
    throw FileSystemException('Файл не знайдено.', file.path);
  }

  final lines = file
      .openRead()
      .transform(utf8.decoder)
      .transform(const LineSplitter());
  var count = 0;
  await for (final _ in lines) {
    count++;
  }
  return count;
}
