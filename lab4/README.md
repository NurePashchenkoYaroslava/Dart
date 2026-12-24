# Лабораторна робота № 3 — асинхронне та паралельне програмування

## Призначення

Програма розширює модель комп’ютерного обладнання навчальної лабораторії (варіант 9) з ЛБ2 засобами асинхронної та паралельної обробки в Dart. Вона реалізує асинхронне сховище на основі `Future`, демонструє цикл подій, різницю між послідовним і одночасним виконанням, обробку помилок у `Future.wait` і `.wait`, роботу з одноразовими та широкомовними потоками `Stream`, винесення ресурсомістких обчислень в окремі ізоляти (`Isolate.run` та `Isolate.spawn`), а також перевіряє основну логіку модульними тестами.

## Структура проєкту

- `lib/eq_man.dart` — модель предметної області з ЛБ2: `Equipment`, `EquipmentCondition`, `EquipmentCategory`, підтипи категорій, `FirmwareUpdatable`, `EquipmentIterableExtension`, `Repository`, функції валідації, аналізу, сортування та формування звіту.
- `lib/async_repository.dart` — узагальнене асинхронне сховище `AsyncRepository<T extends Identifiable>` з імітацією затримки (`load`, `loadAll`, `save`, `delete`), синхронною перевіркою `contains()`, одноразовим потоком `watchAll()`, широкомовним потоком подій `changes` та моделями `RepositoryAction` і `RepositoryEvent`.
- `lib/future_examples.dart` — демонстрації роботи `Future` і циклу подій: порядок виконання синхронного коду, `scheduleMicrotask` і `Future`; порівняння послідовного та одночасного запуску через `Stopwatch`; обробка помилок у `Future.wait` і `.wait` (`ParallelWaitError`); перехоплення асинхронної помилки без `await` (`runZonedGuarded`) і з `await` (`try/catch`).
- `lib/equipment_stream.dart` — операції над потоками `Stream`: псевдонім типу `EquipmentTypeCounts`, фільтрація `filterEquipmentStream()`, перетворення `mapToMaintenanceAlerts()`, агрегація `countEquipmentByType()` через `await for` і сценарій `demonstrateStreams()`.
- `lib/equipment_isolate.dart` — аналіз великого масиву обладнання (`InventoryStats`, `computeInventoryStats()`), запуск обчислень у `Isolate.run` і `Isolate.spawn` (`Isolate.exit` через `ReceivePort`/`SendPort`), перевірка ізоляції глобальної змінної `globalEquipmentCounter` і сценарій `demonstrateIsolates()`.
- `bin/lab2.dart` — точка входу лабораторної роботи № 2.
- `bin/lab3.dart` — точка входу лабораторної роботи № 3; містить сценарій роботи з `AsyncRepository`, демонстрацію «забутого» `await` і запуск прикладів для `Future`, `Stream` та `Isolate`.
- `test/lab3_test.dart` — модульні тести (10 тестів у 4 групах: базова модель `Equipment`, `AsyncRepository` і `Stream`, `ParallelWaitError`, ізоляти).
- `pubspec.yaml` — метадані Dart-пакета та перелік залежностей.
- `analysis_options.yaml` — правила статичного аналізу (`package:lints/recommended.yaml`, `unawaited_futures`, `discarded_futures`).

## Прийняті рішення щодо асинхронної моделі та типів даних

- `AsyncRepository<T extends Identifiable>` використовує `Map<String, T>` і `Future.delayed(operationDelay)` (300 мс за замовчуванням), щоб зберігати швидкий пошук за ідентифікатором і наочно відтворити затримку зовнішнього сховища без прив’язки до реальної БД чи мережі.
- Метод `contains(String id)` зроблено синхронним навмисно: він дає змогу перевірити стан внутрішнього сховища одразу після виклику `save()` без `await` і зафіксувати `false` до завершення затримки.
- У `watchAll()` перед першим `yield` створюється незмінний знімок `List<T>.unmodifiable(_items.values)`. Це запобігає виникненню `ConcurrentModificationError`, якщо сховище змінюється під час обходу потоку.
- Потік `changes` у `AsyncRepository` зроблено широкомовним (`StreamController<RepositoryEvent<T>>.broadcast()`), тому що на події збереження й видалення одночасно підписуються кілька спостерігачів. Контролер закривається у методі `dispose()` в блоці `finally`, щоб уникнути витоку пам’яті.
- `StreamController` без `.broadcast()` (одноразовий) використано для перевірки буферизації: три події, додані до виклику `listen()`, не втрачаються і доставляються підписнику в порядку додавання.
- Для підрахунку статистики за типами у `countEquipmentByType()` використано цикл `await for`, оскільки потрібно дочекатися всіх елементів і повернути один підсумковий результат `Future<EquipmentTypeCounts>`. Для постійної підписки на `changes` використано `listen()` із явним викликом `sub.cancel()`.
- Псевдонім типу `typedef EquipmentTypeCounts = Map<String, int>` робить сигнатуру `countEquipmentByType()` коротшою й читабельнішою.
- `Equipment` і `InventoryStats` складаються з незмінних полів примітивних типів, `DateTime`, `enum`, `Map` і `List`, тому їх можна безпечно передавати між ізолятами.
- Для винесення обчислень використано `Isolate.run` (лаконічний варіант для одного асинхронного завдання) та `Isolate.spawn` із `ReceivePort`/`SendPort` і `Isolate.exit` (повернення результату без зайвого копіювання).
- Для порівняння синхронного й ізольованого розрахунків додано `Timer.periodic(Duration(milliseconds: 5))` і детерміновану контрольну суму `checksum`: це дозволяє одночасно перевірити коректність результату та чуйність циклу подій головного ізолята.
- У `test/lab3_test.dart` тести згруповано через `group()`, а для кожного тесту сховища створюється новий екземпляр `AsyncRepository` із малою затримкою (10 мс) у `setUp()` і закривається у `tearDown()`. Число `double` (`averageAgeDays`) перевіряється матчером `closeTo()`, а не точним `equals()`.

## Залежності

У прикладній логіці зовнішні runtime-пакети з `pub.dev` не використовуються — застосовано лише можливості Dart SDK і стандартних бібліотек (`dart:async`, `dart:isolate`, `dart:core`).

Імпорти `package:lab1/...` у файлах `bin/`, `lib/` і `test/` є внутрішніми імпортами поточного пакета (`name: lab1` у `pubspec.yaml`), а не сторонніми залежностями.

У `dev_dependencies` підключено два пакети:

- `lints: ^6.0.0` — набір рекомендованих правил статичного аналізу, підключений через `analysis_options.yaml` (додатково ввімкнено `unawaited_futures` і `discarded_futures`). Не потрапляє у runtime застосунку.
- `test: ^1.34.0` — стандартний фреймворк модульного тестування Dart із `pub.dev` для запуску тестів командою `dart test` (містить `group`, `setUp`, `tearDown`, `expect`, `expectLater`, `emitsInOrder`, `closeTo`). Потрібен лише під час розробки, тому розміщений у `dev_dependencies`, а не в `dependencies`.

## Оператори, `late`, `dynamic` та директиви `ignore`

- Оператор `!` використовується виключно як логічне заперечення: `!invRegex.hasMatch(invNumber)` та `!isOperational` у `lib/eq_man.dart`; `!_changesController.isClosed` у `lib/async_repository.dart`; `!onlyNeedsAttention` і `!done.isCompleted` у `lib/equipment_stream.dart`; `!seenInv.add(item.invNumber)` у `lib/equipment_isolate.dart`. Як null-assertion оператор `!` не використовується.
- Ключове слово `late` використовується один раз — у `test/lab3_test.dart` (`late AsyncRepository<Equipment> repository;`). Це необхідно для гарантованої ініціалізації нового, ізольованого екземпляра сховища перед кожним тестом усередині `setUp()` із подальшим закриттям у `tearDown()`. У коді `bin/` та `lib/` слово `late` не використовується.
- Явний тип `dynamic` у коді проєкту не використовується.
- У файлі `bin/lab3.dart` навмисно застосовано `// ignore: discarded_futures` і `// ignore: unawaited_futures` у функціях `saveWithoutAwaitInSyncFunction()` та `saveWithoutAwaitInAsyncFunction()`, а у `lib/future_examples.dart` — `// ignore: discarded_futures` у `demonstrateAsyncErrorHandling()`, щоб продемонструвати наслідки відсутності `await` при ввімкнених суворих правилах аналізатора.

## Перевірка та результати

Використані команди:

```powershell
dart format .
dart analyze
dart run bin/lab3.dart
dart test
```

Отримані результати:

- `dart format .` — відформатовано всі 8 Dart-файлів проєкту.
- `dart analyze` — `No issues found!`.
- `dart run bin/lab3.dart`:
  - перевірка забутого `await`: `false` / `false` одразу після викликів, `true` / `true` після паузи `450 мс`;
  - цикл подій: синхронний початок → синхронний кінець → `scheduleMicrotask` → `Future`;
  - три операції по `500 мс`: послідовно — `1541 мс`, одночасно (`Future.wait`) — `518 мс` (прискорення приблизно у 2,97 раза);
  - `Future.wait` перехопив лише помилку, а `.wait` (`ParallelWaitError`) повернув і успішні результати `[Завантаження: успішно, null, Збереження: успішно]`, і помилку операції 2;
  - асинхронна помилка без `await` перехопилася в `runZonedGuarded`, а з `await` — локальним `try/catch`;
  - `Stream`: підтверджено лінивий запуск `async*`, роботу `watchAll()` із фільтрацією та `await for`, доставку подій двом підписникам broadcast-потоку, а також буферизацію 3 подій до підписки в одноразовому `StreamController`, обробку `FormatException` і `onDone`;
  - `Isolate` (200 000 одиниць обладнання): `Sync` — `146 мс` (`0` тіків таймера `5 мс`), `Isolate.run` — `513 мс` (`7` тіків таймера), `Isolate.spawn` — `441 мс`; контрольна сума `908785728` збіглася в усіх трьох варіантах;
  - зміна глобальної змінної `globalEquipmentCounter`: `999` усередині `Isolate.run`, `10` у головному ізоляті.
- `dart test` — `00:01 +10: All tests passed!`.
