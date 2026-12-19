import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smartveda/ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Dark and light themes use different surfaces', () {
    final light = appTheme();
    final dark = appTheme(brightness: Brightness.dark);
    expect(light.brightness, Brightness.light);
    expect(dark.brightness, Brightness.dark);
    expect(light.scaffoldBackgroundColor, isNot(dark.scaffoldBackgroundColor));
  });

  test('Theme preference is restored from local storage', () async {
    SharedPreferences.setMockInitialValues({});
    await changeTheme(ThemeMode.dark);
    appThemeMode.value = ThemeMode.light;
    await restoreTheme();
    expect(appThemeMode.value, ThemeMode.dark);
    await changeTheme(ThemeMode.system);
  });
}
