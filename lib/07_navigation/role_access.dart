/// Role-based access for apps with several kinds of users (admin / staff /
/// customer, doctor / patient, organiser / attendee): one permission table,
/// a widget that shows or hides UI, and a route rule.
///
/// ```dart
/// const policy = RolePolicy({
///   'admin': {'*'},                                   // everything
///   'doctor': {'appointments.view', 'appointments.update', 'patients.view'},
///   'patient': {'appointments.view', 'appointments.create'},
/// });
///
/// RoleGate(
///   role: auth.currentRole,                     // TokenAuthService / profile row
///   policy: policy,
///   permission: 'appointments.update',
///   child: FilledButton(onPressed: approve, child: const Text('Approve')),
/// );
///
/// if (!policy.can(role, 'patients.view')) return const AccessDeniedView();
/// ```
///
/// **The UI check is a convenience, not security.** The backend must
/// enforce the same rules (FastAPI dependency, Supabase RLS policy) —
/// anyone can call your API without the app.
library;

import 'package:flutter/material.dart';

@immutable
class RolePolicy {
  const RolePolicy(this.permissions);

  /// role → permissions. `'*'` grants everything; `'orders.*'` grants every
  /// permission starting with `orders.`.
  final Map<String, Set<String>> permissions;

  /// From `{"admin": ["*"], "staff": ["orders.view"]}` (a config file or a
  /// backend table).
  factory RolePolicy.fromJson(Map<String, Object?> json) => RolePolicy({
    for (final MapEntry(:key, :value) in json.entries)
      key: {
        if (value is List)
          for (final p in value) '$p',
      },
  });

  /// Whether [role] has [permission]. Unknown or null roles have none.
  bool can(String? role, String permission) {
    final granted = permissions[role];
    if (granted == null) return false;
    if (granted.contains('*') || granted.contains(permission)) return true;
    return granted.any(
      (p) => p.endsWith('.*') && permission.startsWith(p.substring(0, p.length - 1)),
    );
  }

  bool canAll(String? role, Iterable<String> required) =>
      required.every((p) => can(role, p));
}

/// Shows [child] only when [role] passes; otherwise [fallback] (nothing by
/// default). Give either [permission] (checked against [policy]) or
/// [allowedRoles].
class RoleGate extends StatelessWidget {
  const RoleGate({
    super.key,
    required this.role,
    required this.child,
    this.permission,
    this.policy,
    this.allowedRoles,
    this.fallback = const SizedBox.shrink(),
  }) : assert(
         (permission != null && policy != null) || allowedRoles != null,
         'Pass permission + policy, or allowedRoles',
       );

  final String? role;
  final Widget child;
  final String? permission;
  final RolePolicy? policy;
  final Set<String>? allowedRoles;
  final Widget fallback;

  bool get allowed {
    if (allowedRoles != null && !allowedRoles!.contains(role)) return false;
    if (permission != null && policy != null) {
      return policy!.can(role, permission!);
    }
    return true;
  }

  @override
  Widget build(BuildContext context) => allowed ? child : fallback;
}

/// A full-screen "no access" message for a route the role may not open.
class AccessDeniedView extends StatelessWidget {
  const AccessDeniedView({
    super.key,
    this.message = "You don't have access to this page.",
  });

  final String message;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(),
    body: Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.lock_outline,
              size: 48,
              color: Theme.of(context).colorScheme.outline,
            ),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center),
          ],
        ),
      ),
    ),
  );
}

/// For a router redirect (`guardRedirect` in router_guard.dart): returns
/// [deniedPath] when [location] starts with a prefix in [routeRoles] whose
/// roles do not include [role]; null otherwise.
///
/// ```dart
/// roleRedirect(location: state.matchedLocation, role: auth.currentRole,
///     routeRoles: {'/admin': {'admin'}, '/doctor': {'doctor', 'admin'}});
/// ```
String? roleRedirect({
  required String location,
  required String? role,
  required Map<String, Set<String>> routeRoles,
  String deniedPath = '/',
}) {
  for (final MapEntry(key: prefix, value: roles) in routeRoles.entries) {
    final matches = location == prefix || location.startsWith('$prefix/');
    if (matches && !roles.contains(role)) {
      return location == deniedPath ? null : deniedPath;
    }
  }
  return null;
}
