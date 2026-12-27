import 'dart:async';
import 'dart:io';

import 'package:args/args.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'eq_man.dart';
import 'equipment_server.dart';
import 'file_storage.dart';
import 'remote_equipment_client.dart';

/// Адреса відкритого REST API за замовчуванням (не потребує ключа).
const String defaultExternalApiUrl =
    'https://jsonplaceholder.typicode.com/posts';

/// Стандартний код завершення при некоректних аргументах CLI.
const int _exitUsage = 64;

/// Стандартний код завершення при помилці виконання.
const int _exitFailure = 1;

void _addHelpFlag(ArgParser parser) {
  parser.addFlag(
    'help',
    abbr: 'h',
    negatable: false,
    help: 'Показати довідку.',
  );
}

/// Будує парсер аргументів командного рядка для консольного застосунку ЛБ4.
ArgParser buildLab4ArgParser() {
  final seedParser = ArgParser()
    ..addOption(
      'file',
      abbr: 'f',
      defaultsTo: defaultEquipmentJsonPath(),
      help: 'Шлях до JSON-файлу обладнання.',
    );
  _addHelpFlag(seedParser);

  final reportParser = ArgParser()
    ..addOption(
      'file',
      abbr: 'f',
      defaultsTo: defaultEquipmentJsonPath(),
      help: 'Шлях до JSON-файлу обладнання.',
    )
    ..addOption('room', defaultsTo: '301', help: 'Номер аудиторії для аналізу.')
    ..addOption('top', defaultsTo: '5', help: 'Кількість рядків у звіті.')
    ..addFlag('mask', help: 'Маскувати цифри інвентарного номера.');
  _addHelpFlag(reportParser);

  final scanParser = ArgParser()
    ..addOption(
      'dir',
      abbr: 'd',
      help: 'Шлях до каталогу для рекурсивного обходу.',
    );
  _addHelpFlag(scanParser);

  final countLinesParser = ArgParser()
    ..addOption('file', abbr: 'f', help: 'Шлях до текстового файлу.');
  _addHelpFlag(countLinesParser);

  final fetchParser = ArgParser()
    ..addOption(
      'url',
      abbr: 'u',
      defaultsTo: defaultExternalApiUrl,
      help: 'URL REST API.',
    )
    ..addFlag(
      'external',
      defaultsTo: true,
      help: 'Мапити зовнішню схему {id, userId, title} у Equipment.',
    );
  _addHelpFlag(fetchParser);

  final failureParser = ArgParser();
  _addHelpFlag(failureParser);

  final serveParser = buildServerArgParser();

  final root = ArgParser()
    ..addCommand('seed', seedParser)
    ..addCommand('report', reportParser)
    ..addCommand('scan', scanParser)
    ..addCommand('count-lines', countLinesParser)
    ..addCommand('fetch', fetchParser)
    ..addCommand('demo-failures', failureParser)
    ..addCommand('serve', serveParser);
  _addHelpFlag(root);

  return root;
}

/// Будує парсер аргументів для окремого запуску HTTP-сервісу (`bin/server.dart`).
ArgParser buildServerArgParser() {
  final parser = ArgParser()
    ..addOption('host', defaultsTo: '127.0.0.1', help: 'Адреса сервера.')
    ..addOption('port', abbr: 'p', defaultsTo: '8080', help: 'Порт сервера.')
    ..addOption(
      'file',
      abbr: 'f',
      defaultsTo: defaultEquipmentJsonPath(),
      help: 'JSON-файл для збереження стану.',
    );
  _addHelpFlag(parser);
  return parser;
}

/// Виконує консольний застосунок ЛБ4 з аргументами [arguments] і повертає код завершення.
Future<int> runLab4Cli(
  List<String> arguments, {
  StringSink? out,
  StringSink? err,
}) async {
  final outSink = out ?? stdout;
  final errSink = err ?? stderr;
  final parser = buildLab4ArgParser();

  final ArgResults results;
  try {
    results = parser.parse(arguments);
  } on ArgParserException catch (error) {
    errSink.writeln('Помилка аргументів: ${error.message}');
    _printLab4Usage(parser, errSink);
    return _exitUsage;
  }

  final command = results.command;
  if (results.flag('help')) {
    _printLab4Usage(parser, outSink);
    return 0;
  }
  if (command == null) {
    if (results.rest.isNotEmpty) {
      errSink.writeln('Невідома команда: ${results.rest.first}');
      _printLab4Usage(parser, errSink);
      return _exitUsage;
    }
    _printLab4Usage(parser, outSink);
    return 0;
  }

  if (command.flag('help')) {
    outSink.writeln('Команда "${command.name}":');
    final subParser = parser.commands[command.name];
    if (subParser != null) {
      outSink.writeln(subParser.usage);
    }
    return 0;
  }

  try {
    return switch (command.name) {
      'seed' => await _runSeed(command, outSink),
      'report' => await _runReport(command, outSink, errSink),
      'scan' => await _runScan(command, outSink, errSink),
      'count-lines' => await _runCountLines(command, outSink, errSink),
      'fetch' => await _runFetch(command, outSink, errSink),
      'demo-failures' => await _runFailureDemo(outSink),
      'serve' => await _startAndWaitServer(command, outSink, errSink),
      _ => _unknownCommand(command.name ?? '', errSink),
    };
  } on FileSystemException catch (error) {
    errSink.writeln('Файлова помилка: ${error.message} (${error.path})');
    return _exitFailure;
  } on FormatException catch (error) {
    errSink.writeln('Помилка формату даних: ${error.message}');
    return _exitFailure;
  } on RemoteEquipmentException catch (error) {
    errSink.writeln('Мережева помилка: $error');
    return _exitFailure;
  }
}

/// Запускає окремий HTTP-сервіс (`bin/server.dart`) і повертає код завершення.
Future<int> runServerCli(
  List<String> arguments, {
  StringSink? out,
  StringSink? err,
}) async {
  final outSink = out ?? stdout;
  final errSink = err ?? stderr;
  final parser = buildServerArgParser();

  final ArgResults results;
  try {
    results = parser.parse(arguments);
  } on ArgParserException catch (error) {
    errSink.writeln('Помилка аргументів: ${error.message}');
    errSink.writeln('Використання: dart run bin/server.dart [опції]');
    errSink.writeln(parser.usage);
    return _exitUsage;
  }

  if (results.flag('help')) {
    outSink.writeln('HTTP-сервіс обладнання комп\'ютерної лабораторії');
    outSink.writeln('Використання: dart run bin/server.dart [опції]');
    outSink.writeln(parser.usage);
    return 0;
  }

  try {
    return await _startAndWaitServer(results, outSink, errSink);
  } on FileSystemException catch (error) {
    errSink.writeln('Файлова помилка: ${error.message} (${error.path})');
    return _exitFailure;
  } on FormatException catch (error) {
    errSink.writeln('Помилка формату даних: ${error.message}');
    return _exitFailure;
  } on SocketException catch (error) {
    errSink.writeln('Помилка запуску сервера: ${error.message}');
    return _exitFailure;
  }
}

int _unknownCommand(String name, StringSink errSink) {
  errSink.writeln('Невідома команда: $name');
  return _exitUsage;
}

void _printLab4Usage(ArgParser parser, StringSink sink) {
  sink.writeln('CLI обліку обладнання комп\'ютерної лабораторії (ЛБ4)');
  sink.writeln('Використання: dart run bin/lab4.dart <команда> [опції]');
  sink.writeln(parser.usage);
  sink.writeln(
    'Команди: seed, report, scan, count-lines, fetch, demo-failures, serve',
  );
  sink.writeln('Довідка по команді: dart run bin/lab4.dart <команда> --help');
}

Future<int> _runSeed(ArgResults command, StringSink outSink) async {
  final filePath = command.option('file') ?? defaultEquipmentJsonPath();
  final storage = FileEquipmentStorage(filePath);
  final items = await storage.seedFromRawData();
  outSink.writeln(
    'Збережено ${items.length} одиниць обладнання у "$filePath".',
  );
  return 0;
}

Future<int> _runReport(
  ArgResults command,
  StringSink outSink,
  StringSink errSink,
) async {
  final filePath = command.option('file') ?? defaultEquipmentJsonPath();
  final room = int.tryParse(command.option('room') ?? '');
  final top = int.tryParse(command.option('top') ?? '');
  if (room == null || top == null || top <= 0) {
    errSink.writeln('Параметри --room і --top мають бути коректними числами.');
    return _exitUsage;
  }

  final storage = FileEquipmentStorage(filePath);
  final items = await storage.loadAll();
  if (items.isEmpty) {
    outSink.writeln('Файл порожній або відсутній. Спершу виконайте: seed');
    return 0;
  }

  final stats = analyzeEquipmentStats(items, targetRoom: room);
  outSink.writeln(
    'Статистика (ауд. $room): сумарний вік ПК ${stats.totalPcAge} дн., '
    'найновіший: ${stats.newestInRoom?.invNumber ?? "немає"}, '
    'середній вік моніторів: ${stats.avgMonitorAge.toStringAsFixed(1)} дн.\n',
  );

  final sorted = List<Equipment>.from(items);
  sortEquipments(
    sorted,
    criterion: SortCriterion.purchaseDate,
    ascending: false,
  );
  outSink.write(
    buildReport(sorted, topCount: top, maskInv: command.flag('mask')),
  );
  return 0;
}

Future<int> _runScan(
  ArgResults command,
  StringSink outSink,
  StringSink errSink,
) async {
  final dirPath = command.option('dir');
  if (dirPath == null || dirPath.trim().isEmpty) {
    errSink.writeln('Потрібно вказати каталог через --dir <шлях>.');
    return _exitUsage;
  }

  final totals = await scanDirectoryExtensions(dirPath);
  outSink.writeln('Сумарний розмір файлів у "$dirPath" за розширеннями:');
  for (final entry in totals.entries) {
    outSink.writeln('  ${entry.key.padRight(18)} ${entry.value} байт');
  }
  return 0;
}

Future<int> _runCountLines(
  ArgResults command,
  StringSink outSink,
  StringSink errSink,
) async {
  final filePath = command.option('file');
  if (filePath == null || filePath.trim().isEmpty) {
    errSink.writeln('Потрібно вказати файл через --file <шлях>.');
    return _exitUsage;
  }

  final count = await countLinesStreaming(filePath);
  outSink.writeln('Файл "$filePath" містить рядків: $count');
  return 0;
}

Future<int> _runFetch(
  ArgResults command,
  StringSink outSink,
  StringSink errSink,
) async {
  final rawUrl = command.option('url');
  final uri = rawUrl == null ? null : Uri.tryParse(rawUrl);
  if (uri == null || !uri.hasScheme) {
    errSink.writeln('Некоректний URL: "$rawUrl".');
    return _exitUsage;
  }

  final client = RemoteEquipmentClient();
  try {
    final items = await client.fetchEquipment(
      uri: uri,
      externalPostSchema: command.flag('external'),
    );
    outSink.writeln('Завантажено ${items.length} записів із $uri.');
    for (final item in items.take(5)) {
      outSink.writeln(
        '  ${item.invNumber} | ${item.type} | ${item.model} | '
        'ауд. ${item.room} | ${item.condition}',
      );
    }
    return 0;
  } finally {
    client.close();
  }
}

Future<int> _runFailureDemo(StringSink outSink) async {
  final scenarios = <String, http.Client>{
    '1. Транспортний рівень (SocketException)': MockClient(
      (_) async => throw const SocketException('Host unreachable'),
    ),
    '2. HTTP-статус (500 Internal Server Error)': MockClient(
      (_) async => http.Response('Internal Server Error', 500),
    ),
    '3. Некоректне тіло відповіді (битий JSON)': MockClient(
      (_) async => http.Response('{"invalid": [', 200),
    ),
  };

  for (final entry in scenarios.entries) {
    final client = RemoteEquipmentClient(client: entry.value);
    try {
      await client.fetchEquipment(
        uri: Uri.parse('https://example.invalid/equipment'),
      );
    } on RemoteEquipmentException catch (error) {
      outSink.writeln('${entry.key} -> $error');
    } finally {
      client.close();
      entry.value.close();
    }
  }
  return 0;
}

Future<int> _startAndWaitServer(
  ArgResults command,
  StringSink outSink,
  StringSink errSink,
) async {
  final host = command.option('host') ?? '127.0.0.1';
  final port = int.tryParse(command.option('port') ?? '');
  final filePath = command.option('file') ?? defaultEquipmentJsonPath();
  if (port == null || port <= 0 || port > 65535) {
    errSink.writeln('Порт має бути в діапазоні 1..65535.');
    return _exitUsage;
  }

  final service = await EquipmentApiService.fromStorage(
    FileEquipmentStorage(filePath),
  );
  final server = await service.start(host: host, port: port);
  outSink.writeln(
    'HTTP-сервіс обладнання запущено: '
    'http://${server.address.host}:${server.port}',
  );
  outSink.writeln('Для зупинки натисніть Ctrl+C.');

  final shutdown = Completer<void>();
  final sigSub = ProcessSignal.sigint.watch().listen((_) {
    if (!shutdown.isCompleted) {
      shutdown.complete();
    }
  });
  try {
    await shutdown.future;
  } finally {
    await sigSub.cancel();
    await server.close();
    outSink.writeln('Сервер зупинено.');
  }
  return 0;
}
