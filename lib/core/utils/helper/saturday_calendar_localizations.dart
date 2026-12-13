import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart';

class SaturdayMaterialLocalizationsDelegate
    extends LocalizationsDelegate<MaterialLocalizations> {
  const SaturdayMaterialLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) {
    return locale.languageCode == 'ar' || locale.languageCode == 'en';
  }

  @override
  Future<MaterialLocalizations> load(Locale locale) async {
    final languageCode = locale.languageCode;

    final fullYearFormat = DateFormat.y(languageCode);
    final compactDateFormat = DateFormat.yMd(languageCode);
    final shortDateFormat = DateFormat.yMd(languageCode);
    final mediumDateFormat = DateFormat.yMMMd(languageCode);
    final longDateFormat = DateFormat.yMMMMEEEEd(languageCode);
    final yearMonthFormat = DateFormat.yMMMM(languageCode);
    final shortMonthDayFormat = DateFormat.MMMd(languageCode);

    final decimalFormat = NumberFormat.decimalPattern(languageCode);
    final twoDigitFormat = NumberFormat('00', languageCode);

    if (languageCode == 'ar') {
      return SaturdayArabicMaterialLocalizations(
        localeName: 'ar',
        fullYearFormat: fullYearFormat,
        compactDateFormat: compactDateFormat,
        shortDateFormat: shortDateFormat,
        mediumDateFormat: mediumDateFormat,
        longDateFormat: longDateFormat,
        yearMonthFormat: yearMonthFormat,
        shortMonthDayFormat: shortMonthDayFormat,
        decimalFormat: decimalFormat,
        twoDigitZeroPaddedFormat: twoDigitFormat,
      );
    }

    return SaturdayEnglishMaterialLocalizations(
      localeName: 'en',
      fullYearFormat: fullYearFormat,
      compactDateFormat: compactDateFormat,
      shortDateFormat: shortDateFormat,
      mediumDateFormat: mediumDateFormat,
      longDateFormat: longDateFormat,
      yearMonthFormat: yearMonthFormat,
      shortMonthDayFormat: shortMonthDayFormat,
      decimalFormat: decimalFormat,
      twoDigitZeroPaddedFormat: twoDigitFormat,
    );
  }

  @override
  bool shouldReload(covariant SaturdayMaterialLocalizationsDelegate old) {
    return false;
  }
}

class SaturdayArabicMaterialLocalizations extends MaterialLocalizationAr {
  SaturdayArabicMaterialLocalizations({
    required super.localeName,
    required super.fullYearFormat,
    required super.compactDateFormat,
    required super.shortDateFormat,
    required super.mediumDateFormat,
    required super.longDateFormat,
    required super.yearMonthFormat,
    required super.shortMonthDayFormat,
    required super.decimalFormat,
    required super.twoDigitZeroPaddedFormat,
  });

  @override
  int get firstDayOfWeekIndex => 5;
}

class SaturdayEnglishMaterialLocalizations extends MaterialLocalizationEn {
  SaturdayEnglishMaterialLocalizations({
    required super.localeName,
    required super.fullYearFormat,
    required super.compactDateFormat,
    required super.shortDateFormat,
    required super.mediumDateFormat,
    required super.longDateFormat,
    required super.yearMonthFormat,
    required super.shortMonthDayFormat,
    required super.decimalFormat,
    required super.twoDigitZeroPaddedFormat,
  });

  @override
  int get firstDayOfWeekIndex => 5;
}
