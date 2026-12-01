/// Shared formatting and validation utilities for fees, dates, times, and phones.
class FeeHelper {
  FeeHelper._();

  /// Returns true when [rawFee] represents a valid positive fee amount.
  static bool hasValidFee(dynamic rawFee) {
    return parseNumericFee(rawFee) != null;
  }

  /// Extracts a positive numeric fee if present, or null when unavailable.
  static double? parseNumericFee(dynamic rawFee) {
    if (rawFee == null) return null;
    if (rawFee is num) {
      return rawFee > 0 ? rawFee.toDouble() : null;
    }

    final text = rawFee.toString().trim();
    if (text.isEmpty) return null;

    final lower = text.toLowerCase();
    if (lower.contains('contact') ||
        lower == 'n/a' ||
        lower == 'na' ||
        lower == 'not available' ||
        lower == 'none') {
      return null;
    }

    // Strip common currency prefixes and thousand separators (e.g. "Rs. 2,000", "PKR 1500").
    final cleaned = text
        .replaceAll(RegExp(r'^(rs\.?|pkr)\s*', caseSensitive: false), '')
        .replaceAll(',', '')
        .trim();

    final parsed = double.tryParse(cleaned);
    if (parsed == null || parsed <= 0) return null;
    return parsed;
  }

  /// Formats [rawFee] consistently across cards, details, booking, and history.
  static String formatFee(dynamic rawFee) {
    final amount = parseNumericFee(rawFee);
    if (amount == null) {
      return 'Contact Clinic';
    }

    if (amount == amount.roundToDouble()) {
      return 'PKR ${_withCommas(amount.round())}';
    }
    return 'PKR ${amount.toStringAsFixed(0)}';
  }

  /// Stores a clean numeric string when valid, or empty string when omitted.
  static String normalizeForStorage(String input) {
    final amount = parseNumericFee(input);
    if (amount == null) return '';
    if (amount == amount.roundToDouble()) {
      return amount.round().toString();
    }
    return amount.toStringAsFixed(0);
  }

  static String _withCommas(int number) {
    final str = number.toString();
    final buffer = StringBuffer();
    for (int i = 0; i < str.length; i++) {
      final posFromEnd = str.length - i;
      buffer.write(str[i]);
      if (posFromEnd > 1 && posFromEnd % 3 == 1) {
        buffer.write(',');
      }
    }
    return buffer.toString();
  }
}

class PhoneHelper {
  PhoneHelper._();

  /// Normalizes a phone string by keeping leading '+' and digits.
  static String normalize(String input) {
    final trimmed = input.trim();
    if (trimmed.isEmpty) return '';
    final hasPlus = trimmed.startsWith('+');
    final digits = trimmed.replaceAll(RegExp(r'[^\d]'), '');
    if (digits.isEmpty) return '';
    return hasPlus ? '+$digits' : digits;
  }

  /// Validates phone numbers (7 to 15 digits, allowing spaces/dashes/parentheses).
  static bool isValid(String? input) {
    if (input == null || input.trim().isEmpty) return false;
    final trimmed = input.trim();
    if (!RegExp(r'^[\d\s\-\+\(\)]+$').hasMatch(trimmed)) return false;
    final digits = trimmed.replaceAll(RegExp(r'[^\d]'), '');
    return digits.length >= 7 && digits.length <= 15;
  }

  static String? validateOptional(String? value) {
    if (value == null || value.trim().isEmpty) return null;
    if (!isValid(value)) {
      return 'Enter a valid phone number (7–15 digits)';
    }
    return null;
  }

  static String? validateRequired(
    String? value, {
    String label = 'phone number',
  }) {
    if (value == null || value.trim().isEmpty) {
      return 'Please enter $label';
    }
    if (!isValid(value)) {
      return 'Enter a valid $label (7–15 digits)';
    }
    return null;
  }
}

class ScheduleHelper {
  ScheduleHelper._();

  static const List<String> allWeekdays = [
    'Mon',
    'Tue',
    'Wed',
    'Thu',
    'Fri',
    'Sat',
    'Sun',
  ];

  static const List<String> defaultAvailableDays = [
    'Mon',
    'Tue',
    'Wed',
    'Thu',
    'Fri',
    'Sat',
  ];

  static const List<String> masterTimeSlots = [
    '08:00 AM',
    '09:00 AM',
    '10:00 AM',
    '11:00 AM',
    '12:00 PM',
    '01:00 PM',
    '02:00 PM',
    '03:00 PM',
    '04:00 PM',
    '05:00 PM',
    '06:00 PM',
    '07:00 PM',
    '08:00 PM',
  ];

  static const List<String> defaultAvailableSlots = [
    '09:00 AM',
    '10:00 AM',
    '11:00 AM',
    '12:00 PM',
    '02:00 PM',
    '03:00 PM',
    '04:00 PM',
    '05:00 PM',
  ];

  static String weekdayShort(DateTime date) {
    // DateTime.weekday: 1 = Mon .. 7 = Sun
    return allWeekdays[date.weekday - 1];
  }

  static String toDateKey(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static String formatReadableDate(DateTime date) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${weekdayShort(date)}, ${date.day} ${months[date.month - 1]} ${date.year}';
  }

  static String slotSlug(String timeSlot) {
    return timeSlot.trim().toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]+'), '_');
  }

  static String buildSlotId(String doctorId, String dateKey, String timeSlot) {
    return '${doctorId}_${dateKey}_${slotSlug(timeSlot)}';
  }

  /// Parses strings like "09:00 AM" or "02:30 PM" to minutes since midnight.
  static int? parseTimeToMinutes(String timeSlot) {
    final match = RegExp(
      r'^(\d{1,2}):(\d{2})\s*(AM|PM)$',
      caseSensitive: false,
    ).firstMatch(timeSlot.trim());
    if (match == null) return null;

    var hour = int.parse(match.group(1)!);
    final minute = int.parse(match.group(2)!);
    final period = match.group(3)!.toUpperCase();

    if (period == 'AM') {
      if (hour == 12) hour = 0;
    } else {
      if (hour != 12) hour += 12;
    }
    return hour * 60 + minute;
  }

  /// Returns true if [timeSlot] on [date] is in the past relative to [now].
  static bool isSlotInPast(DateTime date, String timeSlot, {DateTime? now}) {
    final reference = now ?? DateTime.now();
    final selectedDay = DateTime(date.year, date.month, date.day);
    final today = DateTime(reference.year, reference.month, reference.day);

    if (selectedDay.isBefore(today)) return true;
    if (selectedDay.isAfter(today)) return false;

    final minutes = parseTimeToMinutes(timeSlot);
    if (minutes == null) return false;
    final currentMinutes = reference.hour * 60 + reference.minute;
    return minutes <= currentMinutes;
  }

  /// Formats minutes since midnight into "hh:mm AM/PM".
  static String formatMinutesToTime(int totalMinutes) {
    final normalized = totalMinutes.clamp(0, 23 * 60 + 59);
    final hour24 = normalized ~/ 60;
    final minute = normalized % 60;
    final period = hour24 >= 12 ? 'PM' : 'AM';
    var hour12 = hour24 % 12;
    if (hour12 == 0) hour12 = 12;
    return '${hour12.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')} $period';
  }

  /// Generates chronological slots between [startTime] and [endTime], skipping optional break window.
  static List<String> generateTimeSlots({
    required String startTime,
    required String endTime,
    int durationMinutes = 60,
    String? breakStart,
    String? breakEnd,
  }) {
    final startMin = parseTimeToMinutes(startTime);
    final endMin = parseTimeToMinutes(endTime);
    if (startMin == null ||
        endMin == null ||
        durationMinutes <= 0 ||
        startMin >= endMin) {
      return const [];
    }

    final breakStartMin = breakStart != null
        ? parseTimeToMinutes(breakStart)
        : null;
    final breakEndMin = breakEnd != null ? parseTimeToMinutes(breakEnd) : null;
    final hasValidBreak =
        breakStartMin != null &&
        breakEndMin != null &&
        breakStartMin < breakEndMin;

    final result = <String>[];
    var cursor = startMin;
    while (cursor + durationMinutes <= endMin) {
      final slotEnd = cursor + durationMinutes;
      final overlapsBreak =
          hasValidBreak && cursor < breakEndMin && slotEnd > breakStartMin;
      if (!overlapsBreak) {
        result.add(formatMinutesToTime(cursor));
      }
      cursor += durationMinutes;
    }
    return result;
  }
}
