import 'package:competition_toolkit/07_navigation/role_access.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers.dart';

void main() {
  final policy = RolePolicy.fromJson({
    'admin': ['*'],
    'staff': ['orders.*', 'reports.view'],
    'customer': ['orders.view'],
  });

  test('RolePolicy wildcards and unknown roles', () {
    expect(policy.can('admin', 'anything'), isTrue);
    expect(policy.can('staff', 'orders.refund'), isTrue);
    expect(policy.can('staff', 'ordersX'), isFalse);
    expect(policy.can('customer', 'orders.refund'), isFalse);
    expect(policy.can(null, 'orders.view'), isFalse);
    expect(policy.can('ghost', 'orders.view'), isFalse);
    expect(policy.canAll('staff', ['orders.view', 'reports.view']), isTrue);
    expect(policy.canAll('customer', ['orders.view', 'reports.view']), isFalse);
  });

  test('roleRedirect by path prefix', () {
    const routes = {
      '/admin': {'admin'},
      '/doctor': {'doctor', 'admin'},
    };
    expect(
      roleRedirect(
        location: '/admin/users',
        role: 'doctor',
        routeRoles: routes,
      ),
      '/',
    );
    expect(
      roleRedirect(location: '/doctor', role: 'doctor', routeRoles: routes),
      isNull,
    );
    expect(
      roleRedirect(location: '/administrator', role: null, routeRoles: routes),
      isNull,
    );
    expect(
      roleRedirect(
        location: '/admin',
        role: null,
        routeRoles: routes,
        deniedPath: '/admin',
      ),
      isNull,
    );
  });

  testWidgets('RoleGate shows child or fallback', (tester) async {
    await tester.pumpWidget(
      wrap(
        RoleGate(
          role: 'customer',
          permission: 'orders.refund',
          policy: policy,
          child: const Text('Refund'),
        ),
      ),
    );
    expect(find.text('Refund'), findsNothing);
    await tester.pumpWidget(
      wrap(
        const RoleGate(
          role: 'staff',
          allowedRoles: {'staff'},
          child: Text('Staff area'),
        ),
      ),
    );
    expect(find.text('Staff area'), findsOneWidget);
    await tester.pumpWidget(
      wrap(
        const RoleGate(
          role: null,
          allowedRoles: {'staff'},
          fallback: Text('No access'),
          child: Text('x'),
        ),
      ),
    );
    expect(find.text('No access'), findsOneWidget);
  });
}
