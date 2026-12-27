# Лабораторна робота № 4 — модульний застосунок, файли, мережа, тестування та HTTP-сервіс

## Призначення

Застосунок завершує наскрізний проєкт обліку комп’ютерного обладнання навчальної лабораторії (варіант 9). Він має канонічну структуру Dart-пакета (`lib/src/` + фасад `lib/lab1.dart`), надає консольний інтерфейс (CLI) для роботи з JSON-файлом, рекурсивного сканування каталогів, потокового читання через `openRead()` та завантаження даних із відкритого REST API, а також містить власний REST HTTP-сервіс на базі `shelf` і `shelf_router`.

## Структура проєкту

- `lib/lab1.dart` — єдиний публічний фасад бібліотеки (`library;` і директиви `export`).
- `lib/src/eq_man.dart` — модель `Equipment` (`copyWith`, ручні `toJson`/`fromJson` із перевіркою типів і дат), `EquipmentCondition`, ієрархія `EquipmentCategory`, `FirmwareUpdatable`, `Repository`, функції валідації, аналізу, сортування та звіту.
- `lib/src/file_storage.dart` — `FileEquipmentStorage` (JSON-файл через `p.join`), `scanDirectoryExtensions()` та потоковий `countLinesStreaming()` через `File.openRead()`.
- `lib/src/remote_equipment_client.dart` — HTTP-клієнт `RemoteEquipmentClient` (`http.Client`), мапінг зовнішнього REST API та три рівні відмов (`transport`, `httpStatus`, `invalidPayload`).
- `lib/src/equipment_server.dart` — REST HTTP-сервіс `EquipmentApiService` (`shelf`, `shelf_router`, `Middleware` `logRequests`, відповіді `application/json; charset=utf-8`).
- `lib/src/cli.dart` — розбір аргументів командного рядка (`package:args`) і реалізація команд для CLI та сервера (`stderr`, `exitCode`).
- `lib/src/async_repository.dart`, `future_examples.dart`, `equipment_stream.dart`, `equipment_isolate.dart` — асинхронна логіка, потоки та ізоляти з ЛБ3 (перенесені до `lib/src/` із відносними імпортами).
- `bin/lab4.dart` — тонка точка входу консольного застосунку (`exitCode = await runLab4Cli(arguments);`).
- `bin/server.dart` — тонка точка входу HTTP-сервісу (`exitCode = await runServerCli(arguments);`).
- `bin/lab2.dart`, `bin/lab3.dart` — точки входу попередніх лабораторних робіт (імпортують фасад `package:lab1/lab1.dart`).
- `data/equipment.json` — файл інвентарю у форматі JSON (12 базових записів після `seed`).
- `test/lab3_test.dart`, `test/lab4_test.dart` — модульні й інтеграційні тести (модель, сховище, потоки, ізоляти, JSON, файли, CLI, HTTP-клієнт із `MockClient` та обробники `shelf`).
- `CHANGELOG.md` — історія змін версій `0.1.0–1.0.0`.
- `pubspec.yaml`, `analysis_options.yaml` — конфігурація пакета (`sdk: ^3.13.4`) і правила аналізатора (`package:lints/recommended.yaml`, `unawaited_futures`, `discarded_futures`).

Усю прикладну логіку та обробники HTTP винесено з `bin/` у `lib/src/`, щоб її можна було імпортувати й покривати модульними тестами.

## Запуск

### Консольний застосунок (`bin/lab4.dart`)

```powershell
# Довідка (глобальна та для окремої команди)
dart run bin/lab4.dart --help
dart run bin/lab4.dart report --help

# Заповнення data/equipment.json валідними записами з rawData
dart run bin/lab4.dart seed

# Статистика й звіт за аудиторією з маскуванням інвентарного номера
dart run bin/lab4.dart report --room 301 --top 5 --mask

# Рекурсивний підрахунок розміру файлів за розширеннями
dart run bin/lab4.dart scan --dir lib

# Потоковий підрахунок рядків через openRead()
dart run bin/lab4.dart count-lines --file data/equipment.json

# Завантаження з відкритого REST API (без ключа) та демонстрація 3 рівнів відмов
dart run bin/lab4.dart fetch
dart run bin/lab4.dart demo-failures
```

При відсутності обов’язкових опцій або некоректних аргументах повідомлення спрямовуються у `stderr`, а код завершення дорівнює `64` (`1` — при файлових, форматних чи мережевих помилках).

### HTTP-сервіс (`bin/server.dart`)

Запуск у першому терміналі:

```powershell
dart run bin/server.dart --port 8080
```

Маршрути:
- `GET /health` — перевірка стану сервісу та кількості записів;
- `GET /equipment` — перелік обладнання (фільтри `room`, `type`, `condition`);
- `GET /equipment/<id>` — один запис (`200` або `404`);
- `POST /equipment` — створення запису (`201`, `400` на некоректне тіло/валідацію, `409` на дублікат);
- `PUT /equipment/<id>` — оновлення запису (`200`, `400`, `404`);
- `DELETE /equipment/<id>` — видалення запису (`204`, `404`).

Приклади запитів у другому терміналі (PowerShell):

```powershell
Invoke-RestMethod [http://127.0.0.1:8080/health](http://127.0.0.1:8080/health)
Invoke-RestMethod "[http://127.0.0.1:8080/equipment?room=301](http://127.0.0.1:8080/equipment?room=301)"
Invoke-RestMethod [http://127.0.0.1:8080/equipment/INV-1001](http://127.0.0.1:8080/equipment/INV-1001)
$body = '{"invNumber":"INV-5001","type":"PC","model":"Dell Lab","room":304,"purchaseDate":"2025-05-01","condition":"Good"}'
Invoke-RestMethod -Method Post -Uri [http://127.0.0.1:8080/equipment](http://127.0.0.1:8080/equipment) -ContentType "application/json; charset=utf-8" -Body $body
dart run bin/lab4.dart fetch --url [http://127.0.0.1:8080/equipment](http://127.0.0.1:8080/equipment) --no-external
```

## Залежності

Актуальні зафіксовані версії містяться у `pubspec.yaml` та `pubspec.lock`.

- **`path`** (`dependencies`) — кросплатформна побудова й нормалізація шляхів (`p.join`, `p.dirname`, `p.extension`). *Альтернатива:* ручна конкатенація з `/` або `\`. *Чому обрано:* коректно працює на Windows і POSIX.
- **`args`** (`dependencies`) — розбір підкоманд, опцій, прапорців і генерація `--help`. *Альтернатива:* ручний розбір `List<String>`. *Чому обрано:* офіційний пакет команди Dart із готовою валідацією та `ArgParserException`.
- **`http`** (`dependencies`) — виконання GET-запитів через `http.Client` та підміна мережі в тестах через `MockClient`. *Альтернатива:* `HttpClient` із `dart:io`. *Чому обрано:* лаконічніший API і зручне модульне тестування без реальної мережі.
- **`shelf`** (`dependencies`) — побудова HTTP-сервісу, `Pipeline`, `Middleware` журналювання `logRequests`. *Альтернатива:* низькорівневий `HttpServer` із `dart:io`. *Чому обрано:* чиста композиція обробників і стандартизовані `Request`/`Response`.
- **`shelf_router`** (`dependencies`) — декларативна маршрутизація (`/equipment/<id>`, власний `notFoundHandler`). *Альтернатива:* ручний розбір `request.url.path`. *Чому обрано:* прості параметри маршрутів і нативна інтеграція із `shelf`.
- **`lints: ^6.0.0`** (`dev_dependencies`) — рекомендовані правила статичного аналізу Effective Dart.
- **`test: ^1.34.0`** (`dev_dependencies`) — фреймворк модульного й інтеграційного тестування (`group`, `setUp`, `expectLater`, `closeTo`).

## Оператори, `late`, `dynamic` та директиви `ignore`

- **Оператор `!`** використовується виключно як логічне заперечення (`!invRegex.hasMatch(...)`, `!isOperational`, `!await file.exists()`, `!_items.containsKey(...)`, `!_changesController.isClosed`, `!onlyNeedsAttention`, `!done.isCompleted`, `!seenInv.add(...)`, `!shutdown.isCompleted`, `!uri.hasScheme`). Як null-assertion оператор `!` не застосовується.
- **Ключове слово `late`** у `bin/` та `lib/` не використовується. У `test/lab3_test.dart` та `test/lab4_test.dart` воно застосовується для змінних, які ініціалізуються перед кожним тестом у `setUp()` задля ізоляції стану (`repository`, `tempDir`, `jsonPath`, `service`, `handler`).
- **Тип `dynamic`** явно не використовується: JSON-декодування й валідація працюють через `Object?` із явними перевірками `is` / `is!`.
- **Директиви `// ignore:`** (`discarded_futures`, `unawaited_futures`) збережено лише з ЛБ3 у `bin/lab3.dart` і `lib/src/future_examples.dart` для демонстрації наслідків відсутності `await`.
- **Гілка `FirmwareUpdatable() => 0.20`** у `getDepreciationRate()` (`lib/src/eq_man.dart`) залишена навмисно: у Dart 3.13.4 без неї аналізатор фіксує `non_exhaustive_switch_expression` через `base mixin FirmwareUpdatable on EquipmentCategory`.

## Перевірка та збірка

```powershell
dart format .
dart analyze
dart test
dart pub deps
dart pub outdated
dart doc
dart compile exe bin/lab4.dart -o build/lab4.exe
```

Каталоги `.dart_tool/`, `build/`, `doc/api/` та файл `.env` виключено в `.gitignore`.
