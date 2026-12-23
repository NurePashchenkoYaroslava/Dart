import 'dart:async';

import 'package:lab1/eq_man.dart';

/// Тип зміни в асинхронному сховищі.
enum RepositoryAction {
  /// Сутність додано або оновлено у сховищі.
  saved,

  /// Сутність видалено зі сховища.
  deleted,
}

/// Подія про зміну сутності в [AsyncRepository].
final class RepositoryEvent<T extends Identifiable> {
  /// Створює подію зміни сховища з дією [action], ідентифікатором [itemId]
  /// та пов’язаною сутністю [item].
  const RepositoryEvent({
    required this.action,
    required this.itemId,
    this.item,
  });

  /// Тип виконаної операції над сховищем.
  final RepositoryAction action;

  /// Ідентифікатор зміненої сутності.
  final String itemId;

  /// Сутність, якої стосується подія, або `null`, якщо її не передано.
  final T? item;

  @override
  String toString() =>
      'RepositoryEvent(action: $action, itemId: $itemId, item: $item)';
}

/// Асинхронне сховище сутностей предметної області.
///
/// Імітує затримку доступу до джерела даних за допомогою `Future.delayed`.
class AsyncRepository<T extends Identifiable> {
  /// Створює сховище із заданою затримкою операцій.
  AsyncRepository({this.operationDelay = const Duration(milliseconds: 300)});

  /// Затримка, яка імітує доступ до зовнішнього джерела даних.
  final Duration operationDelay;

  /// Внутрішнє сховище сутностей за їхніми ідентифікаторами.
  final Map<String, T> _items = {};

  /// Широкомовний контролер подій зміни сховища.
  final StreamController<RepositoryEvent<T>> _changesController =
      StreamController<RepositoryEvent<T>>.broadcast();

  /// Широкомовний потік подій збереження та видалення сутностей.
  Stream<RepositoryEvent<T>> get changes => _changesController.stream;

  /// Синхронна перевірка наявності запису (для демонстрації забутого `await`).
  bool contains(String id) => _items.containsKey(id);

  /// Завантажує сутність за ідентифікатором [id] або повертає `null`.
  Future<T?> load(String id) async {
    await Future<void>.delayed(operationDelay);
    return _items[id];
  }

  /// Завантажує всі сутності зі сховища.
  Future<List<T>> loadAll() async {
    await Future<void>.delayed(operationDelay);
    return List.unmodifiable(_items.values);
  }

  /// Зберігає або оновлює сутність [item] і сповіщає підписників [changes].
  Future<void> save(T item) async {
    await Future<void>.delayed(operationDelay);
    _items[item.id] = item;

    if (!_changesController.isClosed) {
      _changesController.add(
        RepositoryEvent<T>(
          action: RepositoryAction.saved,
          itemId: item.id,
          item: item,
        ),
      );
    }
  }

  /// Видаляє сутність за ідентифікатором [id] і сповіщає підписників [changes].
  Future<void> delete(String id) async {
    await Future<void>.delayed(operationDelay);
    final removed = _items.remove(id);

    if (removed != null && !_changesController.isClosed) {
      _changesController.add(
        RepositoryEvent<T>(
          action: RepositoryAction.deleted,
          itemId: id,
          item: removed,
        ),
      );
    }
  }

  /// Видає сутності по одній у міру «надходження» через генератор `async*`.
  ///
  /// Створюється незмінний знімок значень, щоб паралельні `save`/`delete`
  /// не спричинили `ConcurrentModificationError`.
  Stream<T> watchAll({
    Duration itemDelay = const Duration(milliseconds: 100),
  }) async* {
    final snapshot = List<T>.unmodifiable(_items.values);
    for (final item in snapshot) {
      if (itemDelay > Duration.zero) {
        await Future<void>.delayed(itemDelay);
      }
      yield item;
    }
  }

  /// Закриває контролер подій сховища.
  Future<void> dispose() => _changesController.close();
}
