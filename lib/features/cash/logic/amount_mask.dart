import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'money.dart';

/// Hide or show money amounts on screen (the eye button in AkarCash), for
/// when someone is looking over your shoulder. The choice is remembered.
/// Edit screens still show real amounts so you can type them.
class AmountMask {
  static const _key = 'cash_hide_amounts';
  static final hidden = ValueNotifier<bool>(false);

  static Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      hidden.value = prefs.getBool(_key) ?? false;
    } catch (_) {}
  }

  static Future<void> toggle() async {
    hidden.value = !hidden.value;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_key, hidden.value);
    } catch (_) {}
  }
}

/// [formatRm] for showing on screen: "RM •••" while amounts are hidden.
String showRm(int sen, {bool withSymbol = true}) => AmountMask.hidden.value
    ? (withSymbol ? 'RM •••' : '•••')
    : formatRm(sen, withSymbol: withSymbol);
