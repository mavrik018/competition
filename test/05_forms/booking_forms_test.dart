import 'dart:async';

import 'package:competition_toolkit/05_forms/dynamic_form.dart';
import 'package:competition_toolkit/05_forms/time_slot_picker.dart';
import 'package:competition_toolkit/05_forms/validators.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers.dart';

void main() {
  final day = DateTime(2026, 6, 10);
  DateTime at(int h, [int m = 0]) => DateTime(2026, 6, 10, h, m);

  group('generateDaySlots', () {
    test('back-to-back slots that end by closing time', () {
      final slots = generateDaySlots(
        day: day,
        openHour: 9,
        closeHour: 11,
        slotLength: const Duration(minutes: 45),
      );
      expect(slots.map((s) => s.start), [at(9), at(9, 45)]);
      expect(slots.every((s) => s.isAvailable), isTrue);
    });

    test('booked, break and past statuses (past wins, then break)', () {
      final slots = generateDaySlots(
        day: day,
        openHour: 9,
        closeHour: 13,
        slotLength: const Duration(hours: 1),
        booked: [(at(10, 30), at(11, 30)), (at(12), at(13))],
        breaks: [(at(12), at(13))],
        now: at(9, 10),
      );
      expect(slots.map((s) => s.status), [
        SlotStatus.past,
        SlotStatus.booked, // 10–11 overlaps 10:30–11:30
        SlotStatus.booked, // 11–12 overlaps too
        SlotStatus.breakTime,
      ]);
    });

    test('lead time, step, and invalid input', () {
      final slots = generateDaySlots(
        day: day,
        openHour: 9,
        closeHour: 10,
        slotLength: const Duration(minutes: 30),
        step: const Duration(minutes: 15),
        now: at(8, 50),
        minLeadTime: const Duration(minutes: 30),
      );
      expect(slots.map((s) => (s.start.minute, s.status)), [
        (0, SlotStatus.past),
        (15, SlotStatus.past),
        (30, SlotStatus.available),
      ]);
      expect(generateDaySlots(day: day, openHour: 17, closeHour: 9), isEmpty);
      expect(generateDaySlots(day: day, slotLength: Duration.zero), isEmpty);
    });
  });

  testWidgets('TimeSlotPicker disables unavailable slots and selects', (
    tester,
  ) async {
    BookableSlot? picked;
    final slots = [
      BookableSlot(at(9), at(9, 30), SlotStatus.available),
      BookableSlot(at(9, 30), at(10), SlotStatus.booked),
    ];
    await tester.pumpWidget(
      wrap(
        TimeSlotPicker(
          slots: slots,
          onSelected: (s) => picked = s,
          use24Hour: true,
        ),
      ),
    );
    await tester.tap(find.text('09:30'));
    expect(picked, isNull);
    await tester.tap(find.text('09:00'));
    expect(picked, slots.first);

    await tester.pumpWidget(
      wrap(
        TimeSlotPicker(
          slots: [slots.last],
          onSelected: (_) {},
          hideUnavailable: true,
        ),
      ),
    );
    expect(find.textContaining('No'), findsOneWidget);
  });

  group('validators', () {
    test('strongPassword', () {
      final v = Validators.strongPassword(requireSymbol: true);
      expect(v('short1!'), isNotNull);
      expect(v('longenough1'), contains('symbol'));
      expect(v('longenough1!'), isNull);
      expect(Validators.strongPassword()('password'), isNotNull);
    });

    test('personName, oneOf, digits, when', () {
      expect(Validators.personName()("Zoë O'Neil-Khan"), isNull);
      expect(Validators.personName()('محمد علی'), isNull);
      expect(Validators.personName()('R2D2'), isNotNull);
      expect(Validators.personName()('  '), isNull);
      expect(Validators.oneOf(['Cash', 'Card'])('card'), isNull);
      expect(
        Validators.oneOf(['Cash', 'Card'])('cheque'),
        contains('Cash, Card'),
      );
      expect(Validators.digits(6)('123456'), isNull);
      expect(Validators.digits(6)('12345a'), 'Enter 6 digits');
      var business = false;
      final company = Validators.when(() => business, Validators.required());
      expect(company(''), isNull);
      business = true;
      expect(company(''), isNotNull);
    });
  });

  group('DateRules', () {
    final now = DateTime(2026, 6, 10, 15);

    test('past/future by calendar day', () {
      expect(DateRules.notInPast(DateTime(2026, 6, 10, 8), now: now), isNull);
      expect(DateRules.notInPast(DateTime(2026, 6, 9), now: now), isNotNull);
      expect(DateRules.notInFuture(DateTime(2026, 6, 11), now: now), isNotNull);
      expect(DateRules.notInPast(null, now: now), isNull);
      expect(DateRules.required(null), isNotNull);
    });

    test('within, endAfterStart, minimumAge, notPastMoment', () {
      expect(
        DateRules.within(
          DateTime(2026, 7, 1),
          min: DateTime(2026, 6, 1),
          max: DateTime(2026, 6, 30),
        ),
        'Pick a date on or before 2026-06-30',
      );
      expect(DateRules.endAfterStart(at(10), at(10)), isNotNull);
      expect(DateRules.endAfterStart(at(10), at(10), allowEqual: true), isNull);
      // Turns 18 tomorrow → not yet.
      expect(
        DateRules.minimumAge(DateTime(2008, 6, 11), 18, now: now),
        isNotNull,
      );
      expect(DateRules.minimumAge(DateTime(2008, 6, 10), 18, now: now), isNull);
      expect(
        DateRules.notPastMoment(DateTime(2026, 6, 10, 14), now: now),
        isNotNull,
      );
    });
  });

  group('DynamicForm', () {
    test('time parsing', () {
      expect(parseTimeOfDay('9:05'), const TimeOfDay(hour: 9, minute: 5));
      expect(parseTimeOfDay('24:00'), isNull);
      expect(parseTimeOfDay(42), isNull);
      expect(formatTimeOfDay(const TimeOfDay(hour: 7, minute: 3)), '07:03');
      expect(
        FieldSpec.fromJson({'type': 'time', 'key': 'at'}),
        isA<TimeFieldSpec>(),
      );
    });

    testWidgets('onSubmit errors are shown and the form stays usable', (
      tester,
    ) async {
      var attempts = 0;
      final key = GlobalKey<DynamicFormState>();
      await tester.pumpWidget(
        wrap(
          SingleChildScrollView(
            child: DynamicForm(
              key: key,
              fields: const [TimeFieldSpec(key: 'at', label: 'Time')],
              initialValues: const {'at': '10:30'},
              errorMessage: (e) => 'Server said: $e',
              onSubmit: (values) async {
                attempts++;
                expect(values['at'], '10:30');
                if (attempts == 1) throw 'slot taken';
              },
            ),
          ),
        ),
      );
      expect(await key.currentState!.submit(), isFalse);
      await tester.pump();
      expect(find.text('Server said: slot taken'), findsOneWidget);
      expect(await key.currentState!.submit(), isTrue);
      await tester.pump();
      expect(find.text('Server said: slot taken'), findsNothing);
    });

    testWidgets('date validator runs and a double submit is ignored', (
      tester,
    ) async {
      final gate = Completer<void>();
      var calls = 0;
      final key = GlobalKey<DynamicFormState>();
      Widget form(DateTime value) => wrap(
        SingleChildScrollView(
          child: DynamicForm(
            key: key,
            fields: [
              DateFieldSpec(
                key: 'd',
                label: 'Date',
                validator: (d) =>
                    DateRules.notInPast(d, now: DateTime(2026, 6, 10)),
              ),
            ],
            initialValues: {'d': value.toIso8601String()},
            onSubmit: (_) {
              calls++;
              return gate.future;
            },
          ),
        ),
      );
      await tester.pumpWidget(form(DateTime(2026, 6, 1)));
      expect(await key.currentState!.submit(), isFalse);
      await tester.pump();
      expect(find.text('Pick today or a later date'), findsOneWidget);

      await tester.pumpWidget(form(DateTime(2026, 6, 12)));
      await tester.pumpWidget(Container());
      await tester.pumpWidget(form(DateTime(2026, 6, 12)));
      final first = key.currentState!.submit();
      expect(await key.currentState!.submit(), isFalse);
      gate.complete();
      expect(await first, isTrue);
      expect(calls, 1);
    });
  });
}
