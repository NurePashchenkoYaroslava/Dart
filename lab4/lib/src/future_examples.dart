import 'dart:async';

/// Приклади асинхронного виконання операцій та обробки помилок.
class FutureExamples {
  /// Запускає всі демонстрації Future.
  static Future<void> run() async {
    await demonstrateEventLoop();
    await compareSequentialAndParallelExecution();

    await compareFutureWaitAndParallelWait();

    await demonstrateAsyncErrorHandling();
  }

  /// Порівнює послідовне та одночасне виконання трьох операцій.
  static Future<void> compareSequentialAndParallelExecution() async {
    print('\n=== Послідовне виконання Future ===');

    final sequentialWatch = Stopwatch()..start();

    await simulateOperation('A');
    await simulateOperation('B');
    await simulateOperation('C');

    sequentialWatch.stop();

    print(
      'Послідовне виконання: '
      '${sequentialWatch.elapsedMilliseconds} мс',
    );

    print('\n=== Одночасне виконання Future ===');

    final parallelWatch = Stopwatch()..start();

    await Future.wait<void>([
      simulateOperation('A'),
      simulateOperation('B'),
      simulateOperation('C'),
    ]);

    parallelWatch.stop();

    print(
      'Одночасне виконання: '
      '${parallelWatch.elapsedMilliseconds} мс',
    );
  }

  /// Імітує одну асинхронну операцію тривалістю 500 мс.
  static Future<void> simulateOperation(String name) async {
    await Future<void>.delayed(const Duration(milliseconds: 500));

    print('Операція $name завершена');
  }

  /// Порівнює обробку помилок через Future.wait та .wait.
  static Future<void> compareFutureWaitAndParallelWait() async {
    print('\n=== Обробка помилок через Future.wait ===');

    try {
      final results = await Future.wait<String>([
        successfulOperation('Завантаження'),
        failingOperation(),
        successfulOperation('Збереження'),
      ]);

      print('Результати: $results');
    } catch (error) {
      print('Future.wait перехопив помилку: $error');
    }

    print('\n=== Обробка помилок через .wait ===');

    try {
      final results = await [
        successfulOperation('Завантаження'),
        failingOperation(),
        successfulOperation('Збереження'),
      ].wait;

      print('Результати: $results');
    } on ParallelWaitError<List<String?>, List<AsyncError?>> catch (error) {
      print('Успішні результати: ${error.values}');

      for (var i = 0; i < error.errors.length; i++) {
        final taskError = error.errors[i];

        if (taskError != null) {
          print('Помилка операції ${i + 1}: ${taskError.error}');
        }
      }
    }
  }

  /// Імітує успішне завершення операції.
  static Future<String> successfulOperation(String name) async {
    await Future<void>.delayed(const Duration(milliseconds: 150));

    return '$name: успішно';
  }

  /// Імітує операцію, яка завершується помилкою.
  static Future<String> failingOperation() async {
    await Future<void>.delayed(const Duration(milliseconds: 150));

    throw StateError('Помилка під час виконання операції');
  }

  /// Демонструє обробку асинхронної помилки.
  static Future<void> demonstrateAsyncErrorHandling() async {
    print('\n=== Асинхронна помилка без await ===');

    runZonedGuarded(
      () {
        try {
          // ignore: discarded_futures
          throwAsyncError();
        } catch (error) {
          print('Локальний try/catch перехопив: $error');
        }
      },
      (error, stackTrace) {
        print('Помилку перехоплено за межами локального try/catch: $error');
      },
    );

    // Очікуємо, поки асинхронна помилка виникне.
    await Future<void>.delayed(const Duration(milliseconds: 200));

    print('\n=== Асинхронна помилка з await ===');

    try {
      await throwAsyncError();
    } catch (error) {
      print('Помилку успішно перехоплено через await: $error');
    }
  }

  /// Створює асинхронну помилку після невеликої затримки.
  static Future<void> throwAsyncError() async {
    await Future<void>.delayed(const Duration(milliseconds: 100));

    throw StateError('Демонстраційна асинхронна помилка');
  }

  /// Демонструє порядок виконання синхронного коду,
  /// черги мікрозадач і черги подій.
  static Future<void> demonstrateEventLoop() async {
    print('\n=== Цикл подій: microtask vs event queue ===');
    print('1. Синхронний початок');

    final eventFuture = Future<void>(() {
      print('4. Черга подій (Future)');
    });

    scheduleMicrotask(() {
      print('3. Черга мікрозадач (scheduleMicrotask)');
    });

    print('2. Синхронний кінець');

    await eventFuture;
  }
}
