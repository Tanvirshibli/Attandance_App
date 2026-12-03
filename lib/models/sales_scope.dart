/// Which slice of the sales/POS surface the signed-in user may see.
///
/// HRM resolves this from the user's HR record (`get-my-info` →
/// `user.sales_scope`) and enforces it again on every sales route. The app only
/// uses it to decide what to *render*: which blocks to show, whether to offer a
/// depot picker, and which sales people to list. It is never an access check —
/// a user who tampers with it still gets 403 from the server, because the scope
/// is recomputed there from the database.
///
/// The mode strings match `MobileSalesScopeService` in `pphl_erp`.
class SalesScope {
  const SalesScope._({
    required this.mode,
    required this.isDepotInCharge,
    required this.isSalesPerson,
    required this.depots,
  });

  static const SalesScope none = SalesScope._(
    mode: 'none',
    isDepotInCharge: false,
    isSalesPerson: false,
    depots: <String>[],
  );

  final String mode;

  /// Every sale whose *order depot* is one of [depots]. Includes sales made by
  /// people who have since moved to another depot.
  final bool isDepotInCharge;

  /// Only the sales where this employee is the sales person, across all depots.
  final bool isSalesPerson;

  /// Depot names from HRM, shown in the picker. Names rather than ids because
  /// that is the one identifier HRM and sales share without a lookup.
  final List<String> depots;

  bool get isAdmin => mode == 'admin';

  /// Whether the sales report can be shown at all.
  bool get canReadReport => isAdmin || isDepotInCharge || isSalesPerson;

  /// Whether a sales-person picker makes sense. A sales person only ever sees
  /// himself, so the picker is meaningless for him.
  bool get showPersonPicker => isAdmin || isDepotInCharge;

  /// Whether the user may choose between depots (or "all depots").
  bool get showDepotPicker => isAdmin || depots.length > 1;

  static SalesScope fromJson(Object? json, {List<String> roles = const []}) {
    if (json is! Map) {
      // Older HRM builds predate `sales_scope`. Fall back to the role name so
      // a depot in-charge is not locked out during the rollout window; the
      // server still decides what data comes back.
      return _fromRoles(roles);
    }

    final map = Map<String, dynamic>.from(json);
    final mode = (map['mode'] ?? '').toString().toLowerCase();

    if (mode.isEmpty || mode == 'none') {
      // Same rollout fallback as above.
      final fromRoles = _fromRoles(roles);
      if (fromRoles != none) return fromRoles;
    }

    final depots = <String>[];
    final rawDepots = map['depots'];
    if (rawDepots is List) {
      for (final entry in rawDepots) {
        if (entry is Map && entry['name'] != null) {
          final name = entry['name'].toString().trim();
          if (name.isNotEmpty) depots.add(name);
        } else if (entry is String && entry.trim().isNotEmpty) {
          depots.add(entry.trim());
        }
      }
    }

    return SalesScope._(
      mode: mode.isEmpty ? 'none' : mode,
      isDepotInCharge:
          map['is_depot_in_charge'] == true || mode == 'depot_in_charge',
      isSalesPerson: map['is_sales_person'] == true || mode == 'sales_person',
      depots: depots,
    );
  }

  /// Pre-`sales_scope` payloads: infer from role names only.
  static SalesScope _fromRoles(List<String> roles) {
    final hasDepotRole = roles.any(
      (role) => role.trim().toLowerCase() == 'depot in-charge',
    );

    if (!hasDepotRole) return none;

    return const SalesScope._(
      mode: 'depot_in_charge',
      isDepotInCharge: true,
      isSalesPerson: false,
      depots: <String>[],
    );
  }
}
