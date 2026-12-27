# Лабораторна робота № 4 

- Додано залежність path у pubspec.yaml та оновлено pubspec.lock
- Додано методи copyWith(), toJson() та fromJson() з явною перевіркою типів у Equipment
- Реалізовано FileEquipmentStorage (збереження/завантаження JSON через p.join, seedFromRawData)
- Додано scanDirectoryExtensions() та потоковий підрахунок рядків countLinesStreaming() через openRead()
- Експортовано file_storage.dart через фасад lib/lab1.dart

- Додано залежності args, http, shelf і shelf_router у pubspec.yaml та оновлено pubspec.lock
- Реалізовано RemoteEquipmentClient (GET через http.Client, мапінг REST API, 3 рівні відмов)
- Реалізовано EquipmentApiService на базі shelf і shelf_router (GET /health, GET/POST /equipment, GET/PUT/DELETE /equipment/<id>, logRequests, UTF-8 JSON)
- Винесено розбір аргументів і команди CLI (package:args, stderr, exitCode) у lib/src/cli.dart
- Додано тонкі точки входу bin/lab4.dart і bin/server.dart, згенеровано data/equipment.json
- Оновлено публічний фасад lib/lab1.dart
