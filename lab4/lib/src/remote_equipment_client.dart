import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'eq_man.dart';

/// Категорія збою під час звернення до зовнішнього HTTP-сервісу.
enum RemoteFetchFailureKind {
  /// Збій транспортного рівня (відсутня мережа, DNS, таймаут).
  transport,

  /// Сервер відповів кодом помилки HTTP (поза діапазоном 200..299).
  httpStatus,

  /// Некоректний JSON або невідповідність структурі моделі [Equipment].
  invalidPayload,
}

/// Виняток, що описує рівень відмови мережевої взаємодії.
class RemoteEquipmentException implements Exception {
  /// Створює опис мережевої помилки.
  const RemoteEquipmentException({
    required this.kind,
    required this.message,
    this.statusCode,
    this.cause,
  });

  /// Рівень відмови.
  final RemoteFetchFailureKind kind;

  /// Людиночитабельне пояснення проблеми.
  final String message;

  /// HTTP-код відповіді (заповнюється для [RemoteFetchFailureKind.httpStatus]).
  final int? statusCode;

  /// Першопричина винятку, якщо наявна.
  final Object? cause;

  @override
  String toString() {
    final codePart = statusCode != null ? ' (HTTP $statusCode)' : '';
    return 'RemoteEquipmentException[${kind.name}]$codePart: $message';
  }
}

/// Перетворює об'єкт зовнішнього REST API формату `{id, userId, title}`
/// у доменну сутність [Equipment].
Equipment mapPostJsonToEquipment(Map<String, Object?> json) {
  final id = json['id'];
  if (id is! int || id < 0) {
    throw const FormatException('Поле "id" має бути невід\'ємним int.');
  }

  final userId = json['userId'];
  if (userId is! int || userId < 0) {
    throw const FormatException('Поле "userId" має бути невід\'ємним int.');
  }

  final rawTitle = json['title'];
  if (rawTitle is! String || rawTitle.trim().isEmpty) {
    throw const FormatException('Поле "title" має бути непорожнім рядком.');
  }

  const types = ['PC', 'Monitor', 'Printer', 'Router', 'Switch'];
  final trimmedTitle = rawTitle.trim();
  final model = trimmedTitle.length > 32
      ? trimmedTitle.substring(0, 32)
      : trimmedTitle;

  return Equipment(
    invNumber: 'API-${(id % 10000).toString().padLeft(4, '0')}',
    type: types[id % types.length],
    model: model,
    room: 301 + (userId % 10),
    purchaseDate: DateTime(2024, 1, 1).add(Duration(days: id % 365)),
    condition: EquipmentCondition.values[id % EquipmentCondition.values.length],
  );
}

/// HTTP-клієнт для завантаження переліку обладнання з REST API.
class RemoteEquipmentClient {
  /// Створює клієнт із можливістю передати тестовий [client] і [timeout].
  RemoteEquipmentClient({
    http.Client? client,
    this.timeout = const Duration(seconds: 5),
  }) : _client = client ?? http.Client(),
       _ownsClient = client == null;

  final http.Client _client;
  final bool _ownsClient;

  /// Максимальний час очікування відповіді від сервера.
  final Duration timeout;

  /// Виконує GET-запит за адресою [uri] і повертає розібраний список обладнання.
  ///
  /// Якщо [externalPostSchema] дорівнює `true`, відповідь трактується як
  /// демонстраційний набір об'єктів `{id, userId, title}`. Інакше очікується
  /// нативна JSON-схема [Equipment].
  Future<List<Equipment>> fetchEquipment({
    required Uri uri,
    bool externalPostSchema = false,
  }) async {
    final http.Response response;
    try {
      response = await _client
          .get(uri, headers: const {'Accept': 'application/json'})
          .timeout(timeout);
    } on TimeoutException catch (error) {
      throw RemoteEquipmentException(
        kind: RemoteFetchFailureKind.transport,
        message: 'Перевищено час очікування (${timeout.inSeconds} с).',
        cause: error,
      );
    } on SocketException catch (error) {
      throw RemoteEquipmentException(
        kind: RemoteFetchFailureKind.transport,
        message: 'Немає з\'єднання з хостом ${uri.host}: ${error.message}',
        cause: error,
      );
    } on http.ClientException catch (error) {
      throw RemoteEquipmentException(
        kind: RemoteFetchFailureKind.transport,
        message: 'Помилка HTTP-клієнта: ${error.message}',
        cause: error,
      );
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw RemoteEquipmentException(
        kind: RemoteFetchFailureKind.httpStatus,
        statusCode: response.statusCode,
        message: 'Сервер повернув неуспішний статус-код.',
      );
    }

    try {
      final bodyText = utf8.decode(response.bodyBytes);
      final Object? decoded = jsonDecode(bodyText);
      if (decoded is! List<Object?>) {
        throw const FormatException('Очікувався JSON-масив у відповіді.');
      }

      final items = <Equipment>[];
      for (var i = 0; i < decoded.length; i++) {
        final rawItem = decoded[i];
        if (rawItem is! Map<String, Object?>) {
          throw FormatException('Елемент $i відповіді не є JSON-об\'єктом.');
        }
        items.add(
          externalPostSchema
              ? mapPostJsonToEquipment(rawItem)
              : Equipment.fromJson(rawItem),
        );
      }
      return items;
    } on FormatException catch (error) {
      throw RemoteEquipmentException(
        kind: RemoteFetchFailureKind.invalidPayload,
        message: 'Некоректні дані у відповіді: ${error.message}',
        cause: error,
      );
    }
  }

  /// Закриває внутрішній [http.Client], якщо його було створено самим клієнтом.
  void close() {
    if (_ownsClient) {
      _client.close();
    }
  }
}
