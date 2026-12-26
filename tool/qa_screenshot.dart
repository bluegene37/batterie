import 'dart:io';
import 'package:flutter_driver/flutter_driver.dart';

Future<void> main(List<String> args) async {
  if (args.isEmpty) {
    stderr.writeln('usage: dart run tool/qa_screenshot.dart <ws-uri> [out-dir]');
    exit(64);
  }

  final wsUri = args[0];
  final outDir = args.length > 1 ? args[1] : '/tmp';
  await Directory(outDir).create(recursive: true);

  stdout.writeln('Connecting to Flutter Driver at $wsUri...');
  final driver = await FlutterDriver.connect(
    dartVmServiceUrl: wsUri,
    printCommunication: false,
    logCommunicationToFile: false,
  );

  try {
    // Gene - Dec, 26, 2026: capture both compact popover and expanded cockpit screenshots in light and dark themes
    Future<void> snap(String fileName) async {
      try {
        await driver.waitUntilNoTransientCallbacks(
          timeout: const Duration(seconds: 2),
        );
      } catch (_) {
        // Proceed after fixed settle delay if an ambient animation stays active.
      }
      await Future.delayed(const Duration(milliseconds: 700));
      final bytes = await driver.screenshot();
      final outPath = '$outDir/$fileName';
      await File(outPath).writeAsBytes(bytes);
      stdout.writeln('Wrote $outPath (${bytes.length} bytes)');
    }

    await driver.requestData('compact');
    await driver.requestData('light');
    await snap('batterie_light.png');

    await driver.requestData('dark');
    await snap('batterie_dark.png');

    await driver.requestData('cockpit');
    await driver.requestData('light');
    await snap('batterie_cockpit_light.png');

    await driver.requestData('dark');
    await snap('batterie_cockpit_dark.png');
  } finally {
    await driver.close();
  }
}
