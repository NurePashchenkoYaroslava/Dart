import 'dart:convert';
import 'dart:io';

import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:shelf_router/shelf_router.dart';

import 'eq_man.dart';
import 'file_storage.dart';

/// Заголовок типу вмісту для всіх JSON-відповідей сервісу.
const Map<String, String> _jsonHeaders = {
  'content-type': 'application/json; charset=utf-8',
};

/// REST HTTP-сервіс керування обладнанням комп'ютерної лабораторії
/// на базі пакетів `shelf` та `shelf_router`.
class EquipmentApiService {
  /// Створює сервіс із початковими записами [initialItems] і необов'язковим [storage].
  EquipmentApiService({
    Iterable<Equipment> initialItems = const [],
    this._storage,
  }) {
    for (final item in initialItems) {
      _items[item.invNumber] = item;
    }
  }

  final FileEquipmentStorage? _storage;
  final Map<String, Equipment> _items = {};

  /// Завантажує стан із файлу [storage]; якщо файл відсутній і [seedIfMissing]
  /// дорівнює `true`, наповнює його валідними даними з [rawData].
  static Future<EquipmentApiService> fromStorage(
    FileEquipmentStorage storage, {
    bool seedIfMissing = true,
  }) async {
    final file = File(storage.filePath);
    final items = await file.exists()
        ? await storage.loadAll()
        : seedIfMissing
        ? await storage.seedFromRawData()
        : <Equipment>[];
    return EquipmentApiService(initialItems: items, storage: storage);
  }

  /// Будує маршрутизатор [Router] для всіх кінцевих точок сервісу.
  Router buildRouter() {
    final router = Router(notFoundHandler: _handleNotFound)
      ..get('/health', _handleHealth)
      ..get('/equipment', _handleList)
      ..get('/equipment/<id>', _handleGetById)
      ..post('/equipment', _handleCreate)
      ..put('/equipment/<id>', _handleUpdate)
      ..delete('/equipment/<id>', _handleDelete);
    return router;
  }

  /// Повертає готовий `shelf`-обробник із проміжним журналюванням запитів.
  Handler buildHandler({
    bool enableRequestLogging = true,
    void Function(String message, bool isError)? logger,
  }) {
    var pipeline = const Pipeline();
    if (enableRequestLogging) {
      pipeline = pipeline.addMiddleware(logRequests(logger: logger));
    }
    return pipeline.addHandler(buildRouter().call);
  }

  /// Запускає HTTP-сервер на адресі [host] і порті [port].
  Future<HttpServer> start({
    String host = '127.0.0.1',
    int port = 8080,
    bool enableRequestLogging = true,
  }) {
    return shelf_io.serve(
      buildHandler(enableRequestLogging: enableRequestLogging),
      host,
      port,
    );
  }

  Response _handleHealth(Request request) {
    return _jsonResponse(HttpStatus.ok, {
      'status': 'ok',
      'count': _items.length,
    });
  }

  Response _handleList(Request request) {
    final params = request.url.queryParameters;
    Iterable<Equipment> filtered = _items.values;

    final roomRaw = params['room'];
    if (roomRaw != null) {
      final room = int.tryParse(roomRaw);
      if (room == null) {
        return _jsonResponse(HttpStatus.badRequest, {
          'error': 'Параметр query "room" має бути цілим числом.',
        });
      }
      filtered = filtered.inRoom(room);
    }

    final typeRaw = params['type'];
    if (typeRaw != null && typeRaw.trim().isNotEmpty) {
      filtered = filtered.where(makeTypeFilter(typeRaw));
    }

    final conditionRaw = params['condition'];
    if (conditionRaw != null && conditionRaw.trim().isNotEmpty) {
      try {
        final condition = EquipmentCondition.fromLabel(conditionRaw);
        filtered = filtered.where((e) => e.condition == condition);
      } on FormatException catch (error) {
        return _jsonResponse(HttpStatus.badRequest, {'error': error.message});
      }
    }

    return _jsonResponse(
      HttpStatus.ok,
      filtered.map((e) => e.toJson()).toList(),
    );
  }

  Response _handleGetById(Request request, String id) {
    final invNumber = id.trim();
    final item = _items[invNumber];
    if (item == null) {
      return _jsonResponse(HttpStatus.notFound, {
        'error': 'Обладнання "$invNumber" не знайдено.',
      });
    }
    return _jsonResponse(HttpStatus.ok, item.toJson());
  }

  Future<Response> _handleCreate(Request request) async {
    final parsed = await _parseAndValidateBody(request);
    final errorResponse = parsed.errorResponse;
    if (errorResponse != null) {
      return errorResponse;
    }

    final item = parsed.item;
    if (item == null) {
      return _jsonResponse(HttpStatus.badRequest, {
        'error': 'Не вдалося розібрати тіло запиту.',
      });
    }

    if (_items.containsKey(item.invNumber)) {
      return _jsonResponse(HttpStatus.conflict, {
        'error': 'Запис із інвентарним номером "${item.invNumber}" уже існує.',
      });
    }

    _items[item.invNumber] = item;
    await _persist();

    return _jsonResponse(
      HttpStatus.created,
      item.toJson(),
      extraHeaders: {'location': '/equipment/${item.invNumber}'},
    );
  }

  Future<Response> _handleUpdate(Request request, String id) async {
    final invNumber = id.trim();
    if (!_items.containsKey(invNumber)) {
      return _jsonResponse(HttpStatus.notFound, {
        'error': 'Обладнання "$invNumber" не знайдено.',
      });
    }

    final parsed = await _parseAndValidateBody(request);
    final errorResponse = parsed.errorResponse;
    if (errorResponse != null) {
      return errorResponse;
    }

    final item = parsed.item;
    if (item == null) {
      return _jsonResponse(HttpStatus.badRequest, {
        'error': 'Не вдалося розібрати тіло запиту.',
      });
    }

    if (item.invNumber != invNumber) {
      return _jsonResponse(HttpStatus.badRequest, {
        'error':
            'Інвентарний номер у тілі ("${item.invNumber}") '
            'не збігається з URL ("$invNumber").',
      });
    }

    _items[invNumber] = item;
    await _persist();
    return _jsonResponse(HttpStatus.ok, item.toJson());
  }

  Future<Response> _handleDelete(Request request, String id) async {
    final invNumber = id.trim();
    final removed = _items.remove(invNumber);
    if (removed == null) {
      return _jsonResponse(HttpStatus.notFound, {
        'error': 'Обладнання "$invNumber" не знайдено.',
      });
    }
    await _persist();
    return Response(HttpStatus.noContent);
  }

  Response _handleNotFound(Request request) {
    return _jsonResponse(HttpStatus.notFound, {
      'error': 'Маршрут не знайдено.',
      'path': '/${request.url.path}',
    });
  }

  Future<({Equipment? item, Response? errorResponse})> _parseAndValidateBody(
    Request request,
  ) async {
    try {
      final rawBody = await request.readAsString();
      final Object? decoded = jsonDecode(rawBody);
      if (decoded is! Map<String, Object?>) {
        return (
          item: null,
          errorResponse: _jsonResponse(HttpStatus.badRequest, {
            'error': 'Тіло запиту має бути JSON-об\'єктом.',
          }),
        );
      }

      final item = Equipment.fromJson(decoded);
      final violations = validateEquipment(item);
      if (violations.isNotEmpty) {
        return (
          item: null,
          errorResponse: _jsonResponse(HttpStatus.badRequest, {
            'error': 'Порушено правила валідації.',
            'details': violations,
          }),
        );
      }

      return (item: item, errorResponse: null);
    } on FormatException catch (error) {
      return (
        item: null,
        errorResponse: _jsonResponse(HttpStatus.badRequest, {
          'error': error.message,
        }),
      );
    }
  }

  Future<void> _persist() async {
    final storage = _storage;
    if (storage != null) {
      await storage.saveAll(_items.values.toList());
    }
  }

  Response _jsonResponse(
    int statusCode,
    Object? body, {
    Map<String, String>? extraHeaders,
  }) {
    return Response(
      statusCode,
      body: jsonEncode(body),
      headers: {..._jsonHeaders, ...?extraHeaders},
    );
  }
}
