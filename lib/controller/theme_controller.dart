import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spendify/config/app_theme.dart';

class ThemeController extends GetxController {
  static ThemeController get to => Get.find();

  /// O tema claro ainda tem telas quebradas (auditoria de 22/12/2026: 20 de 45
  /// itens). Enquanto for falso, o app fica no escuro e a opção some do Perfil.
  /// Quem já tinha escolhido o claro não perde a escolha: ela só não é lida.
  static bool temaClaroLiberado = false;

  /// O tema com que o app abre, dado o que o aparelho tinha guardado.
  static bool abreNoEscuro(bool? guardado) =>
      !temaClaroLiberado || (guardado ?? true);

  final _isDarkMode = true.obs;

  bool get isDarkMode => _isDarkMode.value;

  ThemeMode get themeMode =>
      _isDarkMode.value ? ThemeMode.dark : ThemeMode.light;

  @override
  void onInit() {
    super.onInit();
    _loadTheme();
  }

  void toggleTheme() {
    _isDarkMode.value = !_isDarkMode.value;
    Get.changeTheme(
      _isDarkMode.value ? AppTheme.darkTheme() : AppTheme.lightTheme(),
    );
    _saveTheme();
  }

  Future<void> _loadTheme() async {
    final prefs = await SharedPreferences.getInstance();
    _isDarkMode.value = abreNoEscuro(prefs.getBool('isDarkMode'));
    Get.changeTheme(
      _isDarkMode.value ? AppTheme.darkTheme() : AppTheme.lightTheme(),
    );
  }

  Future<void> _saveTheme() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('isDarkMode', _isDarkMode.value);
  }

  // Convenience helpers for theme-aware colours used in custom widgets.
  Color surface(BuildContext context) =>
      Theme.of(context).colorScheme.surface;

  Color onSurface(BuildContext context) =>
      Theme.of(context).colorScheme.onSurface;
}
