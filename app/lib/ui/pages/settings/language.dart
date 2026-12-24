import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../i18n/translations.g.dart';
import '../../../state/app_preferences.dart';
import '../../components/app_card.dart';
import '../../components/basics.dart';
import '../../components/fields.dart';
import '../../theme/colors.dart';
import '../../theme/width_class.dart';

/// Shows [child] in the language that the user chose. Without a choice it follows the system.
class LanguageFollower extends StatefulWidget {
  /// Creates the follower.
  const LanguageFollower({super.key, required this.child});

  /// The app.
  final Widget child;

  @override
  State<LanguageFollower> createState() => _LanguageFollowerState();
}

class _LanguageFollowerState extends State<LanguageFollower> {
  late final AppPreferences _preferences = context.read<AppPreferences>();
  String? _shown;

  @override
  void initState() {
    super.initState();
    _preferences.addListener(_follow);
    _follow();
  }

  void _follow() {
    final code = _preferences.language;
    if (code == _shown) return;
    _shown = code;
    final locale = AppLocale.values.where((locale) => locale.languageCode == code).firstOrNull;
    unawaited(locale == null ? LocaleSettings.useDeviceLocale() : LocaleSettings.setLocale(locale));
  }

  @override
  void dispose() {
    _preferences.removeListener(_follow);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// The language of the app.
class LanguageCard extends StatelessWidget {
  /// Creates the card.
  const LanguageCard({super.key, required this.widthClass});

  /// The window's class.
  final WidthClass widthClass;

  /// Each language in its own words, so that everyone finds theirs.
  static const _names = {
    AppLocale.en: 'English',
    AppLocale.ar: 'العربية',
    AppLocale.de: 'Deutsch',
    AppLocale.es: 'Español',
    AppLocale.fr: 'Français',
    AppLocale.he: 'עברית',
    AppLocale.it: 'Italiano',
    AppLocale.ja: '日本語',
  };

  @override
  Widget build(BuildContext context) {
    final t = context.t.settings.language;
    final preferences = context.watch<AppPreferences>();
    return AppCard(
      widthClass: widthClass,
      title: t.title,
      children: [
        const SizedBox(height: 8),
        AppSelect<String?>(
          label: '',
          semanticLabel: t.title,
          value: preferences.language,
          hint: t.system,
          options: {
            null: t.system,
            for (final MapEntry(key: locale, value: name) in _names.entries) locale.languageCode: name,
          },
          onChanged: (code) => preferences.language = code,
        ),
        if (preferences.problem case final reason?) Note(t.notKept(reason: reason), color: context.colors.warn),
      ],
    );
  }
}
