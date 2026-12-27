# Changelog

Усі суттєві зміни проєкту обліку комп'ютерного обладнання лабораторії (варіант 9).

## 1.0.0 — ЛБ4
- Перебудовано пакет у канонічну структуру `lib/src/` + фасад `lib/lab1.dart`.
- Додано `copyWith()`, ручні `toJson()` та `fromJson()` до моделі `Equipment`.
- Реалізовано `FileEquipmentStorage` (JSON через `p.join`), `scanDirectoryExtensions()` і потокове читання `countLinesStreaming()` через `openRead()`.
- Додано `RemoteEquipmentClient` (`package:http`) із обробкою 3 рівнів відмов.
- Реалізовано REST HTTP-сервіс `EquipmentApiService` (`shelf`, `shelf_router`, `logRequests`, UTF-8 JSON) і точку входу `bin/server.dart`.
- Винесено CLI-логіку (`package:args`) у `lib/src/cli.dart` з тонкою точкою входу `bin/lab4.dart`.
- Додано 24 модульні та інтеграційні тести у `test/lab4_test.dart`, оновлено `.gitignore`, `CHANGELOG.md` і `///`-коментарі.

## 0.3.0 — ЛБ3
- Реалізовано `AsyncRepository<T>`, демонстрації `Future`, `Stream` та `Isolate`.
- Підключено `package:test` (`dev_dependencies`) і додано `test/lab3_test.dart`.
- Увімкнено правила `unawaited_futures` і `discarded_futures` в `analysis_options.yaml`.

## 0.2.0 — ЛБ2
- Замінено `record` на незмінний клас `Equipment`, додано `EquipmentCondition`, `sealed class EquipmentCategory`, `FirmwareUpdatable`, `Repository<T>` і зіставлення зі зразком.

## 0.1.0 — ЛБ1
- Базовий розбір CSV-рядків, валідація, конвеєри обробки, регулярні вирази.
