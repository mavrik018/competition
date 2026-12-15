/// Small composable validators for `TextFormField.validator`.
///
/// Newly written. The source apps validated inline with one-off lambdas
/// (`(v) => v == null || v.isEmpty ? 'Required' : null`) repeated across the
/// sign-in, sign-up and composer screens, with slightly different rules and
/// wording each time. These return `null` when valid and a message when not,
/// which is exactly what [FormField] expects.
///
/// ```dart
/// TextFormField(
///   validator: Validators.compose([
///     Validators.required('Enter your email'),
///     Validators.email(),
///   ]),
/// )
/// ```
library;

typedef StringValidator = String? Function(String? value);

abstract final class Validators {
  /// Fails on null, empty or whitespace-only input.
  static StringValidator required([
    String message = 'This field is required',
  ]) =>
      (value) => (value == null || value.trim().isEmpty) ? message : null;

  /// A pragmatic email check: something@something.tld, no spaces. Empty input
  /// passes — combine with [required] when the field is mandatory.
  static StringValidator email([
    String message = 'Enter a valid email address',
  ]) {
    final pattern = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$');
    return (value) {
      final text = value?.trim() ?? '';
      if (text.isEmpty) return null;
      return pattern.hasMatch(text) ? null : message;
    };
  }

  static StringValidator minLength(int min, [String? message]) =>
      (value) => (value ?? '').length < min
      ? (message ?? 'Must be at least $min characters')
      : null;

  static StringValidator maxLength(int max, [String? message]) =>
      (value) => (value ?? '').length > max
      ? (message ?? 'Must be at most $max characters')
      : null;

  /// For "confirm password": compares against another field's current text.
  static StringValidator matches(
    String Function() other, [
    String message = "Doesn't match",
  ]) =>
      (value) => value == other() ? null : message;

  /// Whole numbers within an optional range. Empty input passes.
  static StringValidator integer({
    int? min,
    int? max,
    String? message,
  }) => (value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return null;
    final number = int.tryParse(text);
    if (number == null) return message ?? 'Enter a whole number';
    if (min != null && number < min) return message ?? 'Must be at least $min';
    if (max != null && number > max) return message ?? 'Must be at most $max';
    return null;
  };

  /// Decimal numbers (`3`, `2.5`, `-1`, `1,5` with a comma) within an
  /// optional range. [maxDecimals] limits digits after the point (2 for
  /// money). Empty input passes.
  static StringValidator number({
    num? min,
    num? max,
    int? maxDecimals,
    String? message,
  }) => (value) {
    final text = value?.trim().replaceAll(',', '.') ?? '';
    if (text.isEmpty) return null;
    final number = num.tryParse(text);
    if (number == null || !number.isFinite) return message ?? 'Enter a number';
    if (maxDecimals != null) {
      final point = text.indexOf('.');
      final decimals = point < 0 ? 0 : text.length - point - 1;
      if (decimals > maxDecimals) {
        return message ??
            (maxDecimals == 0
                ? 'Enter a whole number'
                : 'Use at most $maxDecimals decimal place${maxDecimals == 1 ? '' : 's'}');
      }
    }
    if (min != null && number < min) return message ?? 'Must be at least $min';
    if (max != null && number > max) return message ?? 'Must be at most $max';
    return null;
  };

  /// A phone number: optional leading +, then 7–15 digits; spaces, dashes,
  /// dots and brackets are allowed as separators. Empty input passes.
  static StringValidator phone([
    String message = 'Enter a valid phone number',
  ]) => (value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return null;
    if (!RegExp(r'^\+?[\d\s\-().]+$').hasMatch(text)) return message;
    final digits = text.replaceAll(RegExp(r'\D'), '').length;
    return digits >= 7 && digits <= 15 ? null : message;
  };

  /// An http(s) URL with a host. Empty input passes.
  static StringValidator url([String message = 'Enter a valid web address']) =>
      (value) {
        final text = value?.trim() ?? '';
        if (text.isEmpty) return null;
        final uri = Uri.tryParse(text.contains('://') ? text : 'https://$text');
        final ok =
            uri != null &&
            (uri.scheme == 'http' || uri.scheme == 'https') &&
            uri.host.contains('.');
        return ok ? null : message;
      };

  /// Matches a regular expression (whole input). Empty input passes.
  static StringValidator pattern(RegExp regex, String message) => (value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return null;
    final match = regex.firstMatch(text);
    return match != null && match.start == 0 && match.end == text.length
        ? null
        : message;
  };

  /// At least [minLength] characters with a letter and a digit (and,
  /// with [requireSymbol], a non-alphanumeric character). Pair with
  /// `PasswordChecklist` to show the rules live.
  static StringValidator strongPassword({
    int minLength = 8,
    bool requireSymbol = false,
    String? message,
  }) => (value) {
    final text = value ?? '';
    final ok =
        text.length >= minLength &&
        RegExp('[A-Za-z]').hasMatch(text) &&
        RegExp(r'\d').hasMatch(text) &&
        (!requireSymbol || RegExp(r'[^A-Za-z0-9]').hasMatch(text));
    return ok
        ? null
        : message ??
              'Use $minLength+ characters with letters and numbers'
                  '${requireSymbol ? ' and a symbol' : ''}';
  };

  /// A person's name: letters (any language), spaces, apostrophes, dots
  /// and hyphens, 2–60 characters. Empty input passes.
  static StringValidator personName([
    String message = 'Enter a valid name',
  ]) => (value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return null;
    return RegExp(r"^[\p{L}][\p{L} .'\-]{1,59}$", unicode: true).hasMatch(text)
        ? null
        : message;
  };

  /// One of [allowed] (case-insensitive). Empty input passes.
  static StringValidator oneOf(Iterable<String> allowed, [String? message]) =>
      (value) {
        final text = value?.trim().toLowerCase() ?? '';
        if (text.isEmpty) return null;
        return allowed.any((a) => a.toLowerCase() == text)
            ? null
            : message ?? 'Choose one of: ${allowed.join(', ')}';
      };

  /// Exactly [length] digits (OTP, PIN). Empty input passes.
  static StringValidator digits(int length, [String? message]) => (value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return null;
    return RegExp('^\\d{$length}\$').hasMatch(text)
        ? null
        : message ?? 'Enter $length digits';
  };

  /// Runs [validator] only when [condition] is true (e.g. "company name is
  /// required if account type is business").
  static StringValidator when(
    bool Function() condition,
    StringValidator validator,
  ) => (value) => condition() ? validator(value) : null;

  /// Runs [validators] in order and returns the first failure.
  static StringValidator compose(List<StringValidator> validators) => (value) {
    for (final validate in validators) {
      final error = validate(value);
      if (error != null) return error;
    }
    return null;
  };
}

/// Checks for picked dates (DateField, DynamicForm `DateFieldSpec.validator`,
/// booking flows). Each returns null when valid. Comparisons are by
/// calendar day unless noted, so "today" is not "in the past".
abstract final class DateRules {
  static DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

  static String? required(DateTime? value, [String message = 'Pick a date']) =>
      value == null ? message : null;

  /// Today or later. Null passes (combine with [required]).
  static String? notInPast(
    DateTime? value, {
    DateTime? now,
    String message = 'Pick today or a later date',
  }) {
    if (value == null) return null;
    return _day(value).isBefore(_day(now ?? DateTime.now())) ? message : null;
  }

  /// Today or earlier (birth dates, expense dates).
  static String? notInFuture(
    DateTime? value, {
    DateTime? now,
    String message = "The date can't be in the future",
  }) {
    if (value == null) return null;
    return _day(value).isAfter(_day(now ?? DateTime.now())) ? message : null;
  }

  /// Within [min]…[max] inclusive (either may be null).
  static String? within(
    DateTime? value, {
    DateTime? min,
    DateTime? max,
    String? message,
  }) {
    if (value == null) return null;
    final day = _day(value);
    if (min != null && day.isBefore(_day(min))) {
      return message ?? 'Pick a date on or after ${_iso(min)}';
    }
    if (max != null && day.isAfter(_day(max))) {
      return message ?? 'Pick a date on or before ${_iso(max)}';
    }
    return null;
  }

  /// [end] strictly after [start] (exact times; set [allowEqual] for
  /// same-moment ranges). Null on either side passes.
  static String? endAfterStart(
    DateTime? start,
    DateTime? end, {
    bool allowEqual = false,
    String message = 'The end must be after the start',
  }) {
    if (start == null || end == null) return null;
    final ok = allowEqual ? !end.isBefore(start) : end.isAfter(start);
    return ok ? null : message;
  }

  /// At least [years] old on [now] (sign-up age gates).
  static String? minimumAge(
    DateTime? birthDate,
    int years, {
    DateTime? now,
    String? message,
  }) {
    if (birthDate == null) return null;
    final today = now ?? DateTime.now();
    var age = today.year - birthDate.year;
    if (today.month < birthDate.month ||
        (today.month == birthDate.month && today.day < birthDate.day)) {
      age--;
    }
    return age >= years ? null : message ?? 'You must be at least $years';
  }

  /// A moment that is not already past (exact time, with [leeway]) — for
  /// booking a time slot today.
  static String? notPastMoment(
    DateTime? value, {
    DateTime? now,
    Duration leeway = Duration.zero,
    String message = 'That time has already passed',
  }) {
    if (value == null) return null;
    return value.isBefore((now ?? DateTime.now()).add(leeway)) ? message : null;
  }

  static String _iso(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}
