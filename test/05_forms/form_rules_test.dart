// Regression tests: decimal precision, time-field and cross-field rules,
// and prefilled values arriving after the form opened (OCR / AI).

import 'package:competition_toolkit/05_forms/dynamic_form.dart';
import 'package:competition_toolkit/05_forms/validators.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers.dart';

void main() {
  test('Validators.number maxDecimals', () {
    final money = Validators.number(min: 0.01, maxDecimals: 2);
    expect(money('12.50'), isNull);
    expect(money('12,5'), isNull);
    expect(money('12'), isNull);
    expect(money('12.505'), 'Use at most 2 decimal places');
    expect(Validators.number(maxDecimals: 0)('1.5'), 'Enter a whole number');
    expect(Validators.number(maxDecimals: 1)('1.25'), 'Use at most 1 decimal place');
    expect(Validators.number()('1e999'), 'Enter a number'); // infinity
  });

  testWidgets('number field enforces maxDecimals', (tester) async {
    await tester.pumpWidget(
      wrap(
        DynamicForm(
          fields: const [
            NumberFieldSpec(key: 'amount', label: 'Amount', maxDecimals: 2),
          ],
          onSubmit: (_) {},
        ),
      ),
    );
    await tester.enterText(find.byType(TextField), '9.999');
    await tester.tap(find.text('Submit'));
    await tester.pump();
    expect(find.text('Use at most 2 decimal places'), findsOneWidget);
  });

  testWidgets('time-field validator and cross-field validator block submit',
      (tester) async {
    Map<String, Object?>? submitted;
    final key = GlobalKey<DynamicFormState>();
    await tester.pumpWidget(
      wrap(
        DynamicForm(
          key: key,
          fields: [
            TimeFieldSpec(
              key: 'at',
              label: 'Time',
              validator: (t) =>
                  t != null && t.hour < 9 ? 'We open at 9:00' : null,
            ),
            const NumberFieldSpec(key: 'min', label: 'Min'),
            const NumberFieldSpec(key: 'max', label: 'Max'),
          ],
          initialValues: const {'at': '08:30', 'min': 5, 'max': 2},
          validator: (v) => (v['min']! as num) > (v['max']! as num)
              ? 'Min must not exceed max'
              : null,
          onSubmit: (values) => submitted = values,
        ),
      ),
    );
    expect(await key.currentState!.submit(), isFalse);
    await tester.pump();
    expect(find.text('We open at 9:00'), findsOneWidget);
    expect(submitted, isNull);

    // Fix the time (as a prefill update), leave the range wrong.
    await tester.pumpWidget(
      wrap(
        DynamicForm(
          key: key,
          fields: [
            TimeFieldSpec(
              key: 'at',
              label: 'Time',
              validator: (t) =>
                  t != null && t.hour < 9 ? 'We open at 9:00' : null,
            ),
            const NumberFieldSpec(key: 'min', label: 'Min'),
            const NumberFieldSpec(key: 'max', label: 'Max'),
          ],
          initialValues: const {'at': '10:00', 'min': 5, 'max': 2},
          validator: (v) => (v['min']! as num) > (v['max']! as num)
              ? 'Min must not exceed max'
              : null,
          onSubmit: (values) => submitted = values,
        ),
      ),
    );
    expect(await key.currentState!.submit(), isFalse);
    await tester.pump();
    expect(find.text('We open at 9:00'), findsNothing);
    expect(find.text('Min must not exceed max'), findsOneWidget);
    expect(submitted, isNull);
  });

  testWidgets('values extracted after the form opened fill only the changed '
      'fields; text the user typed elsewhere is kept', (tester) async {
    Widget form(Map<String, Object?> initial) => wrap(
      SingleChildScrollView(
        child: DynamicForm(
          fields: const [
            TextFieldSpec(key: 'merchant', label: 'Merchant'),
            NumberFieldSpec(key: 'total', label: 'Total'),
            ChoiceFieldSpec(
              key: 'category',
              label: 'Category',
              options: [FieldOption('food', 'Food'), FieldOption('travel', 'Travel')],
            ),
            TextFieldSpec(key: 'note', label: 'Note'),
          ],
          initialValues: initial,
          onSubmit: (_) {},
        ),
      ),
    );
    await tester.pumpWidget(form(const {}));
    await tester.enterText(find.byType(TextField).last, 'lunch with team');

    // OCR / AI result arrives.
    await tester.pumpWidget(
      form(const {'merchant': 'Cafe Uno', 'total': 12.5, 'category': 'food'}),
    );
    await tester.pump();
    expect(find.text('Cafe Uno'), findsOneWidget);
    expect(find.text('12.5'), findsOneWidget);
    expect(find.text('Food'), findsOneWidget);
    expect(find.text('lunch with team'), findsOneWidget);

    // A rebuild with an equal map does not reset what the user changed.
    await tester.enterText(find.byType(TextField).first, 'Cafe Uno Ltd');
    await tester.pumpWidget(
      form(const {'merchant': 'Cafe Uno', 'total': 12.5, 'category': 'food'}),
    );
    expect(find.text('Cafe Uno Ltd'), findsOneWidget);
  });
}
