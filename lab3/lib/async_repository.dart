import 'package:lab1/eq_man.dart';

/// Асинхронне сховище сутностей предметної області.
///
/// Імітує затримку доступу до джерела даних за допомогою Future.delayed.
class AsyncRepository<T extends Identifiable> {
  /// Створює сховище із заданою затримкою операцій.
  AsyncRepository({
    this.operationDelay = const Duration(milliseconds: 300),
  });

  /// Затримка, яка імітує доступ до зовнішнього джерела даних.
  final Duration operationDelay;

  /// Внутрішнє сховище сутностей за їхніми ідентифікаторами.
  final Map<String, T> _items = {};

  /// Завантажує сутність за ідентифікатором [id].
  ///
  /// Повертає `null`, якщо сутність відсутня.
  Future<T?> load(String id) async {
    await Future<void>.delayed(operationDelay);

    return _items[id];
  }

  /// Зберігає або оновлює сутність [item].
  ///
  /// Як ключ використовується її унікальний ідентифікатор.
  Future<void> save(T item) async {
    await Future<void>.delayed(operationDelay);

    _items[item.id] = item;
  }

  /// Видаляє сутність за ідентифікатором [id].
  Future<void> delete(String id) async {
    await Future<void>.delayed(operationDelay);

    _items.remove(id);
  }
}