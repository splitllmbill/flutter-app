import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Use the shipped typeface so responsive tests exercise real text metrics.
Future<void> loadLandingFonts() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  final loader = FontLoader('PlusJakartaSans');
  for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold']) {
    loader.addFont(rootBundle.load('assets/fonts/PlusJakartaSans-$weight.ttf'));
  }
  await loader.load();
}
