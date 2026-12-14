/// Bookable time slots for appointment / reservation apps: generate a day's
/// slots from opening hours, mark booked and past ones unavailable, and
/// let the user pick one.
///
/// ```dart
/// final slots = generateDaySlots(
///   day: selectedDay,
///   openHour: 9, closeHour: 17,
///   slotLength: const Duration(minutes: 30),
///   booked: [for (final b in bookings) (b.start, b.end)],
///   breaks: [(DateTime(d.year, d.month, d.day, 13), DateTime(d.year, d.month, d.day, 14))],
///   now: DateTime.now(),
///   minLeadTime: const Duration(hours: 1),     // no booking 5 minutes ahead
/// );
/// TimeSlotPicker(
///   slots: slots,
///   selected: chosen,
///   onSelected: (slot) => setState(() => chosen = slot),
/// );
/// ```
///
/// **Always re-check availability on the server when saving** — two users
/// can pick the same free slot at the same time. Rule-based conflict
/// detection across calendars lives in `13_smart_features/smart_scheduling`.
library;

import 'package:flutter/material.dart';

import '../01_design_system/app_tokens.dart';

enum SlotStatus { available, booked, past, breakTime }

@immutable
class BookableSlot {
  const BookableSlot(this.start, this.end, this.status);

  final DateTime start;
  final DateTime end;
  final SlotStatus status;

  bool get isAvailable => status == SlotStatus.available;

  bool overlaps(DateTime otherStart, DateTime otherEnd) =>
      start.isBefore(otherEnd) && otherStart.isBefore(end);

  @override
  bool operator ==(Object other) =>
      other is BookableSlot && other.start == start && other.end == end;

  @override
  int get hashCode => Object.hash(start, end);

  @override
  String toString() => 'BookableSlot($start–$end, ${status.name})';
}

/// Slots of [slotLength] from [openHour] to [closeHour] on [day] (only
/// slots that end by closing time). Overlaps with [booked] → booked,
/// with [breaks] → breakTime, starting before `now + minLeadTime` → past.
/// [step] defaults to [slotLength] (back-to-back slots).
List<BookableSlot> generateDaySlots({
  required DateTime day,
  int openHour = 9,
  int closeHour = 17,
  Duration slotLength = const Duration(minutes: 30),
  Duration? step,
  List<(DateTime, DateTime)> booked = const [],
  List<(DateTime, DateTime)> breaks = const [],
  DateTime? now,
  Duration minLeadTime = Duration.zero,
}) {
  if (slotLength <= Duration.zero || closeHour <= openHour) return const [];
  final increment = step ?? slotLength;
  if (increment <= Duration.zero) return const [];
  final open = DateTime(day.year, day.month, day.day, openHour);
  final close = DateTime(day.year, day.month, day.day, closeHour);
  final earliest = now?.add(minLeadTime);
  final slots = <BookableSlot>[];
  for (var start = open; !start.add(slotLength).isAfter(close); start = start.add(increment)) {
    final end = start.add(slotLength);
    bool hits(List<(DateTime, DateTime)> ranges) =>
        ranges.any((r) => start.isBefore(r.$2) && r.$1.isBefore(end));
    final status = earliest != null && start.isBefore(earliest)
        ? SlotStatus.past
        : hits(breaks)
        ? SlotStatus.breakTime
        : hits(booked)
        ? SlotStatus.booked
        : SlotStatus.available;
    slots.add(BookableSlot(start, end, status));
  }
  return slots;
}

/// A wrap of time chips; unavailable slots are disabled (with the reason
/// for screen readers). Shows [emptyText] when no slot is available.
class TimeSlotPicker extends StatelessWidget {
  const TimeSlotPicker({
    super.key,
    required this.slots,
    required this.onSelected,
    this.selected,
    this.hideUnavailable = false,
    this.emptyText = 'No times available on this day.',
    this.use24Hour = false,
  });

  final List<BookableSlot> slots;
  final BookableSlot? selected;
  final ValueChanged<BookableSlot> onSelected;
  final bool hideUnavailable;
  final String emptyText;
  final bool use24Hour;

  String _label(DateTime t) {
    final m = t.minute.toString().padLeft(2, '0');
    if (use24Hour) return '${t.hour.toString().padLeft(2, '0')}:$m';
    final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
    return '$h:$m ${t.hour < 12 ? 'AM' : 'PM'}';
  }

  @override
  Widget build(BuildContext context) {
    final visible = hideUnavailable
        ? slots.where((s) => s.isAvailable).toList()
        : slots;
    if (!visible.any((s) => s.isAvailable)) {
      return Padding(
        padding: const EdgeInsets.all(Gap.md),
        child: Text(emptyText, style: Theme.of(context).textTheme.bodyMedium),
      );
    }
    return Wrap(
      spacing: Gap.sm,
      runSpacing: Gap.sm,
      children: [
        for (final slot in visible)
          Semantics(
            label: slot.isAvailable
                ? null
                : '${_label(slot.start)}, ${switch (slot.status) {
                    SlotStatus.booked => 'booked',
                    SlotStatus.past => 'not available',
                    SlotStatus.breakTime => 'break',
                    SlotStatus.available => '',
                  }}',
            child: ChoiceChip(
              label: Text(
                _label(slot.start),
                style: slot.isAvailable
                    ? null
                    : const TextStyle(decoration: TextDecoration.lineThrough),
              ),
              selected: slot == selected,
              onSelected: slot.isAvailable ? (_) => onSelected(slot) : null,
            ),
          ),
      ],
    );
  }
}
