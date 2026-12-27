import 'dart:io';

import 'package:lab1/lab1.dart';

Future<void> main(List<String> arguments) async {
  exitCode = await runServerCli(arguments);
}
