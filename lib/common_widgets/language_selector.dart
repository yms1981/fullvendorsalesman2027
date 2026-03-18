import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';
import '../theme/app_theme.dart';

class LanguageSelector extends StatefulWidget {
  final Function(Locale)? onLanguageChanged;

  const LanguageSelector({
    super.key,
    this.onLanguageChanged,
  });

  @override
  State<LanguageSelector> createState() => _LanguageSelectorState();
}

class _LanguageSelectorState extends State<LanguageSelector> {
  late final List<LanguageOption> _languages;

  @override
  void initState() {
    super.initState();
    _languages = [
      LanguageOption(
        locale: const Locale('en', 'US'),
        name: 'English',
        flag: 'assets/flags/us.png',
      ),
      LanguageOption(
        locale: const Locale('es', 'ES'),
        name: 'Español',
        flag: 'assets/flags/es.png',
      ),
      LanguageOption(
        locale: const Locale('fr', 'FR'),
        name: 'Français',
        flag: 'assets/flags/fr.png',
      ),
      LanguageOption(
        locale: const Locale('de', 'DE'),
        name: 'Deutsch',
        flag: 'assets/flags/de.png',
      ),
      LanguageOption(
        locale: const Locale('it', 'IT'),
        name: 'Italiano',
        flag: 'assets/flags/it.png',
      ),
      LanguageOption(
        locale: const Locale('pt', 'BR'),
        name: 'Português',
        flag: 'assets/flags/br.png',
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final currentLocale = context.locale;

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.primaryColor.withOpacity(0.3)),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<LanguageOption>(
          value: _languages.firstWhere(
            (lang) => lang.locale == currentLocale,
            orElse: () => _languages.first,
          ),
          isExpanded: true,
          icon: const Icon(
            Icons.keyboard_arrow_down,
            color: AppTheme.primaryColor,
          ),
          style: const TextStyle(
            color: AppTheme.secondaryColor,
            fontSize: 16,
            fontWeight: FontWeight.w500,
          ),
          items: _languages.map((LanguageOption language) {
            return DropdownMenuItem<LanguageOption>(
              value: language,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                child: Row(
                  children: [
                    Container(
                      width: 24,
                      height: 18,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(4),
                        image: DecorationImage(
                          image: AssetImage(language.flag),
                          fit: BoxFit.cover,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      language.name.isNotEmpty ? language.name : 'Unknown',
                      style: const TextStyle(
                        color: AppTheme.secondaryColor,
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }).toList(),
          onChanged: (LanguageOption? newLanguage) {
            if (newLanguage != null) {
              context.setLocale(newLanguage.locale);
              widget.onLanguageChanged?.call(newLanguage.locale);
            }
          },
        ),
      ),
    );
  }
}

class LanguageOption {
  final Locale locale;
  final String name;
  final String flag;

  LanguageOption({
    required this.locale,
    required this.name,
    required this.flag,
  })  : assert(name.isNotEmpty, 'Name cannot be empty'),
        assert(flag.isNotEmpty, 'Flag path cannot be empty');

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is LanguageOption &&
        other.locale == locale &&
        other.name == name &&
        other.flag == flag;
  }

  @override
  int get hashCode => Object.hash(locale, name, flag);
}
