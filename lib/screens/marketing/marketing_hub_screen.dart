import 'package:animate_do/animate_do.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../../models/app_permissions.dart';
import '../../models/marketing_models.dart';
import '../../models/zone_scope.dart';
import '../../services/marketing_service.dart';
import '../../services/permission_service.dart';
import '../../services/zone_scope_service.dart';
import '../../utils/marketing_filters.dart';
import '../../widgets/marketing_filter_bar.dart';
import '../../widgets/marketing_list_rows.dart';
import '../../widgets/ui/ui.dart';
import '../../widgets/voice_input_field.dart';
import 'farm_form_screen.dart';
import 'followup_form_screen.dart';
import 'market_detail_screen.dart';
import 'market_form_screen.dart';
import 'party_detail_screen.dart';
import 'party_form_screen.dart';

/// Farms, Dealers and Markets.
///
/// One full-screen list per tab, with the active tab's Create action and the
/// Follow-ups tile pinned to the bottom. Each tab's landing is the full list —
/// search, the tab's filter bar and the record rows — rather than a preview
/// card; the separate "All farms" / "All dealers" / "All markets" screens it
/// used to link to were removed once they became identical to this.
class MarketingHubScreen extends StatefulWidget {
  const MarketingHubScreen({super.key});

  @override
  State<MarketingHubScreen> createState() => _MarketingHubScreenState();
}

class _MarketingHubScreenState extends State<MarketingHubScreen>
    with TickerProviderStateMixin {
  final MarketingService _service = MarketingService();

  /// The API caps `limit` at 500 and defaults to 100. A full list is only worth
  /// having with more rows than that, and the lists are narrowed to the
  /// employee's zones client-side afterwards — a low server-side limit would cut
  /// the visible rows, not just the page size.
  static const int _listLimit = 200;

  // Assigned in initState rather than as a lazy field initializer: a lazy
  // controller would be constructed for the first time inside dispose() when a
  // screen is torn down before its first build, and the mixin would then look
  // up a TickerMode on an already deactivated element. Deliberately *not*
  // `late final` — [PermissionService] can shrink the visible tab set after
  // this screen is built, and [_syncTabController] has to replace it.
  late TabController _tabController;

  bool _loadingFeature = true;
  bool _enabled = true;
  bool _loadingRecords = false;

  /// The employee's assigned zones, resolved from the HRM profile against the
  /// Sales zone master. Null when they hold no zones or the master is
  /// unreachable, in which case every list stays unfiltered.
  ZoneScope? _scope;

  List<Party> _farms = const [];
  List<Party> _dealers = const [];
  List<Market> _markets = const [];

  /// Market id -> district, needed because a party carries no district of its
  /// own; the area pill resolves it through the market the party sits in.
  Map<int, String> _marketDistricts = const {};

  /// One filter state per tab key. Kept apart so narrowing the dealer list
  /// cannot follow the officer onto the markets tab (and back).
  final Map<String, MarketingFilters> _filtersByTab = {};

  /// Per-tab search text and its controller, kept apart for the same reason the
  /// filters are. The query is applied on submit, matching how the old "All …"
  /// screens behaved; the pool is already loaded, so no request is spent.
  final Map<String, TextEditingController> _searchControllers = {};
  final Map<String, String> _searchTextByTab = {};

  String? _farmsError;
  String? _dealersError;
  String? _marketsError;

  /// The three record tabs and everything that varies between them, so a tab
  /// cannot be hidden without its list, action bar and controller staying in
  /// step. See [_visibleTabs] for the permission filter.
  ///
  /// `final`, not `const`: `AppIcons.*` are getters, so an icon cannot be a
  /// compile-time constant.
  static final _tabs = <_TabAction>[
    _TabAction(
      key: 'farm',
      label: 'Farms',
      icon: AppIcons.farms,
      create: 'Add farm',
      color: AppColors.accent,
    ),
    _TabAction(
      key: 'dealer',
      label: 'Dealers',
      icon: AppIcons.store,
      create: 'Add dealer',
      color: AppColors.primary,
    ),
    _TabAction(
      key: 'market',
      label: 'Markets',
      icon: AppIcons.store,
      create: 'Add market',
      color: AppColors.secondary,
    ),
  ];

  /// Tabs the user may see, in catalogue order.
  ///
  /// `markets.read` alone should surface Markets and not the Farms tab, so the
  /// whole tab set is derived rather than a fixed list of three.
  List<_TabAction> _visibleTabs(PermissionService permissions) =>
      _tabs
          .where((tab) => permissions.canAny(
                AppPermissions.marketingReadPermissions(tab.key),
              ))
          .toList();

  @override
  void initState() {
    super.initState();
    // Seeded with the full set; [didChangeDependencies] resizes it to the tabs
    // this user may actually see before the first build.
    _tabController = TabController(length: _tabs.length, vsync: this);
    // The permission list lands with the background profile fetch, so it can
    // arrive after this screen has already rendered once. Listening here — and
    // on the service itself, not inside the AnimatedBuilder — is what lets the
    // tab set be resized *outside* the build phase, which is the only safe
    // place to swap a TabController.
    PermissionService.instance.addListener(_onPermissionsChanged);
    _init();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncTabController(_visibleTabs(PermissionService.instance));
  }

  @override
  void dispose() {
    PermissionService.instance.removeListener(_onPermissionsChanged);
    for (final controller in _searchControllers.values) {
      controller.dispose();
    }
    _tabController.dispose();
    super.dispose();
  }

  void _onPermissionsChanged() {
    if (!mounted) {
      return;
    }
    // Resize first, then rebuild. Doing it in the other order would build a
    // TabBar whose controller length disagrees with its tab count.
    _syncTabController(_visibleTabs(PermissionService.instance));
    setState(() {});
  }

  /// Resizes the controller to [tabs] when the visible set has changed.
  ///
  /// **Must not run inside `build`, and must not dispose the old controller
  /// immediately.** Creating a `TabController` allocates an `AnimationController`
  /// through this state, and disposing the previous one while a `TabBar` or
  /// `TabBarView` from the tree being rebuilt still holds it throws "A
  /// TabController was used after being disposed". So the swap happens here, in
  /// the frame *before* the build that needs it, and the retired controller is
  /// released after that frame has been laid out.
  ///
  /// This is why the mixin is `TickerProviderStateMixin` rather than
  /// `SingleTickerProviderStateMixin`: during the frame between the swap and the
  /// deferred dispose, two controllers are alive, and the single-ticker mixin
  /// asserts on exactly that.
  void _syncTabController(List<_TabAction> tabs) {
    // `TabController(length: 0)` is a hard error, so an empty visible set keeps
    // the current controller and the build renders the "nothing to show" state
    // instead of a tab bar. The field is never left uninitialised, which is
    // what would otherwise turn this into a LateInitializationError.
    final wanted = tabs.isEmpty ? _tabController.length : tabs.length;
    if (_tabController.length == wanted) {
      return;
    }
    final selected = _tabController.index;
    final outgoing = _tabController;
    final replacement = TabController(length: wanted, vsync: this);
    replacement.index = selected < wanted ? selected : 0;
    _tabController = replacement;

    final frame = SchedulerBinding.instance.currentFrameTimeStamp;
    final readyAt =
        frame == Duration.zero ? Duration.zero : frame + const Duration(milliseconds: 1);
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (SchedulerBinding.instance.currentFrameTimeStamp >= readyAt) {
        outgoing.dispose();
      } else {
        // The callback landed in the same frame it was registered, before the
        // tree that still referenced [outgoing] was rebuilt.
        SchedulerBinding.instance
            .addPostFrameCallback((_) => outgoing.dispose());
      }
    });
  }

  Future<void> _init() async {
    final enabled = await _service.isMarketingEnabled();
    if (!mounted) return;
    setState(() {
      _enabled = enabled;
      _loadingFeature = false;
    });
    if (enabled) {
      await _loadRecords();
    }
  }

  Future<void> _loadRecords() async {
    if (!_enabled) return;
    setState(() {
      _loadingRecords = true;
      _farmsError = null;
      _dealersError = null;
      _marketsError = null;
    });

    _scope = await ZoneScopeService.instance.load();
    final scope = _scope;
    // Parties have no district of their own, so their zone comes from the
    // market they sit in.
    final marketDistricts = await ZoneScopeService.instance.loadMarketDistricts();

    // Master lists are company-wide (omit employee_id) and fetched unfiltered,
    // then narrowed to the employee's zones here. Filtering before any limit
    // matters: a server-side `zone_id` would both drop every record created
    // before zone tagging (zone_id NULL) and take the first N rows from other
    // zones, leaving nothing to show.
    // The API filters `party_type` exactly, so each pool is fetched type by
    // type: an "Existing dealer" is stored as an outlet and a plain farmhand as
    // a farmer, and loading only 'dealer'/'farm' dropped both from the list.
    final farmsResult = await _service.listPartiesPool(
      const ['farm', 'farmer'],
      limit: _listLimit,
    );
    final dealersResult = await _service.listPartiesPool(
      const ['dealer', 'outlet'],
      limit: _listLimit,
    );
    final marketsResult = await _service.listMarkets(limit: _listLimit);

    if (!mounted) return;

    List<Party> inScope(List<Party> parties) {
      if (scope == null || scope.isEmpty) return parties;
      return parties
          .where((p) => scope.matches(
                zoneId: p.zoneId,
                zoneName: p.zoneName,
                district: p.marketId == null
                    ? null
                    : marketDistricts[p.marketId],
              ))
          .toList();
    }

    setState(() {
      _loadingRecords = false;
      _marketDistricts = marketDistricts;
      if (farmsResult.success) {
        _farms = inScope(farmsResult.data ?? const []);
      } else {
        _farms = const [];
        _farmsError = farmsResult.message ?? 'Could not load farms.';
      }
      if (dealersResult.success) {
        _dealers = inScope(dealersResult.data ?? const []);
      } else {
        _dealers = const [];
        _dealersError = dealersResult.message ?? 'Could not load dealers.';
      }
      if (marketsResult.success) {
        final markets = marketsResult.data ?? const [];
        _markets = (scope == null || scope.isEmpty)
            ? markets
            : markets
                .where((m) => scope.matches(
                      zoneId: m.zoneId,
                      zoneName: m.zoneName,
                      district: m.district,
                    ))
                .toList();
      } else {
        _markets = const [];
        _marketsError = marketsResult.message ?? 'Could not load markets.';
      }
    });
  }

  Future<void> _open(Widget screen) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
    if (!mounted || !_enabled) return;
    await _loadRecords();
  }

  Color _statusColor(String? status) {
    switch ((status ?? '').toLowerCase()) {
      case 'active':
        return AppColors.success;
      case 'inactive':
        return AppColors.error;
      case 'prospect':
        return AppColors.warning;
      default:
        return AppColors.info;
    }
  }

  void _createFor(int index) {
    switch (_tabs[index].key) {
      case 'farm':
        _open(const FarmFormScreen());
      case 'dealer':
        _open(const PartyFormScreen(initialPartyType: 'dealer'));
      default:
        _open(const MarketFormScreen());
    }
  }

  /// Explains a locked action rather than silently swallowing the tap — the
  /// feature stays visible so the user can see it exists and ask for it.
  void _explainDenied(String tabKey) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            PermissionService.instance.denialMessage(tabKey),
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    // The permission list arrives with the background profile fetch, after this
    // screen's first build, so the tab set is recomputed on every rebuild and
    // the controller is resized to match.
    return AnimatedBuilder(
      animation: PermissionService.instance,
      builder: (context, _) => _buildHub(PermissionService.instance),
    );
  }

  Widget _buildHub(PermissionService permissions) {
    final tabs = _visibleTabs(permissions);
    final controller = _tabController;

    return Scaffold(
      backgroundColor: AppColors.canvas,
      body: Column(
        children: [
          const AppHeader(
            title: 'Farms, Dealers and Markets',
            subtitle: 'Tap a record to open it',
          ),
          if (_loadingFeature)
            const Expanded(
              child: Center(child: CircularProgressIndicator()),
            )
          else if (!_enabled)
            Expanded(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: AppEmptyState(
                    icon: AppIcons.farms,
                    title: 'Farms, Dealers and Markets disabled',
                    subtitle:
                        'Ask an admin to enable marketing.enabled in mobile app settings.',
                    onRetry: _init,
                  ),
                ),
              ),
            )
          else if (tabs.isEmpty)
            Expanded(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: AppEmptyState(
                    icon: AppIcons.farms,
                    title: 'Nothing to show yet',
                    subtitle:
                        'You do not have permission to view farms, dealers or markets.',
                  ),
                ),
              ),
            )
          else ...[
            if (_scope != null && !_scope!.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                    AppSpace.gutter, 0, AppSpace.gutter, AppSpace.md),
                child: _ZoneScopeNote(scope: _scope!),
              ),
            Container(
              color: AppColors.canvas,
              child: TabBar(
                controller: controller,
                indicatorSize: TabBarIndicatorSize.tab,
                indicatorWeight: 3,
                dividerColor: AppColors.line,
                labelStyle: AppType.bodySm.copyWith(fontWeight: FontWeight.w700),
                unselectedLabelStyle:
                    AppType.bodySm.copyWith(color: AppColors.inkMuted),
                labelColor: AppColors.ink,
                unselectedLabelColor: AppColors.inkMuted,
                tabs: [
                  for (final tab in tabs) Tab(icon: Icon(tab.icon), text: tab.label),
                ],
              ),
            ),
            // Each tab's list takes all the height the action bar does not need
            // and scrolls on its own. Tabs are still built lazily.
            Expanded(
              child: TabBarView(
                controller: controller,
                children: [
                  for (final tab in tabs) _listFor(tab),
                ],
              ),
            ),
          ],
        ],
      ),
      bottomNavigationBar: _enabled && tabs.isNotEmpty
          ? _HubActionBar(
              controller: controller,
              labels: tabs,
              permissions: permissions,
              onCreate: _createFor,
              onDenied: _explainDenied,
              onFollowUps: () =>
                  _open(const FollowupFormScreen(showListMode: true)),
            )
          : null,
    );
  }

  /// Statuses a party or market can hold, mirroring the party list's chip set.
  static const List<String> _partyStatusOptions = [
    'All',
    'active',
    'inactive',
    'prospect',
  ];

  MarketingFilters _filtersFor(String tabKey) =>
      _filtersByTab[tabKey] ?? const MarketingFilters();

  void _applyFilters(String tabKey, MarketingFilters filters) {
    setState(() => _filtersByTab[tabKey] = filters);
  }

  TextEditingController _searchControllerFor(String tabKey) =>
      _searchControllers.putIfAbsent(tabKey, () => TextEditingController());

  void _applySearch(String tabKey) {
    setState(
      () => _searchTextByTab[tabKey] =
          (_searchControllers[tabKey]?.text ?? '').trim(),
    );
  }

  /// Clears both the filter bar and the search box for one tab, so the empty
  /// state's way out cannot leave a query still narrowing the list.
  void _clearNarrowing(String tabKey, MarketingFilters filters) {
    _searchControllers[tabKey]?.clear();
    setState(() {
      _filtersByTab[tabKey] = filters.cleared;
      _searchTextByTab[tabKey] = '';
    });
  }

  Widget _searchFieldFor(_TabAction tab) {
    final controller = _searchControllerFor(tab.key);
    final isMarket = tab.key == 'market';
    return TextField(
      controller: controller,
      onSubmitted: (_) => _applySearch(tab.key),
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        hintText: isMarket ? 'Search markets' : 'Search name, phone, code…',
        prefixIcon: const Icon(Icons.search_rounded),
        suffixIcon: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            VoiceMicButton(controller: controller),
            IconButton(
              icon: const Icon(Icons.arrow_forward_rounded),
              onPressed: () => _applySearch(tab.key),
            ),
          ],
        ),
        filled: true,
        fillColor: AppColors.surface,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
      ),
    );
  }

  bool _matchesParty(Party party, MarketingFilters filters) =>
      marketingStatusMatches(party.status, filters.status) &&
      marketingTypeMatches(party.partyType, filters.type) &&
      marketingAreaMatches(
        zoneId: party.zoneId,
        zoneName: party.zoneName,
        district:
            party.marketId == null ? null : _marketDistricts[party.marketId],
        area: filters.area,
      );

  bool _matchesMarket(Market market, MarketingFilters filters) =>
      marketingStatusMatches(market.status, filters.status) &&
      marketingTypeListMatches(market.productTypes, filters.type) &&
      marketingAreaMatches(
        zoneId: market.zoneId,
        zoneName: market.zoneName,
        district: market.district,
        area: filters.area,
      );

  /// Type choices for a tab, derived from the rows it loaded: a pill offering a
  /// value nobody carries would only ever empty the list.
  List<String> _typeOptionsFor(_TabAction tab) {
    switch (tab.key) {
      case 'farm':
        return marketingDerivedOptions(_farms.map((p) => p.partyType));
      case 'dealer':
        return marketingDerivedOptions(_dealers.map((p) => p.partyType));
      default:
        return marketingDerivedOptions(_markets.expand((m) => m.productTypes));
    }
  }

  /// The landing body for one tab: search, the tab's existing filter bar, then
  /// the same rows the standalone "All …" screens used to show.
  ///
  /// Narrowing stays client-side over the pools [_loadRecords] already fetched
  /// and zone-scoped, so a keystroke or a pill never costs a request or resets
  /// the officer's scroll position.
  Widget _listFor(_TabAction tab) {
    final filters = _filtersFor(tab.key);
    final query = _searchTextByTab[tab.key] ?? '';

    Widget buildList({
      required String? error,
      required IconData icon,
      required String emptyLabel,
      required int count,
      required bool narrowed,
      required Widget Function(int index) rowAt,
      required VoidCallback? onClear,
    }) {
      return RefreshIndicator(
        onRefresh: _loadRecords,
        color: tab.color,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(
            parent: BouncingScrollPhysics(),
          ),
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                    AppSpace.gutter, AppSpace.md, AppSpace.gutter, 0),
                child: _searchFieldFor(tab),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                    AppSpace.gutter, AppSpace.sm, AppSpace.gutter, 0),
                child: MarketingFilterBar(
                  filters: filters,
                  dimensions: const [
                    MarketingFilterDimension.status,
                    MarketingFilterDimension.type,
                    MarketingFilterDimension.area,
                  ],
                  options: {
                    MarketingFilterDimension.status: _partyStatusOptions,
                    MarketingFilterDimension.type: _typeOptionsFor(tab),
                    MarketingFilterDimension.area: marketingAreaOptions(_scope),
                  },
                  onChanged: (next) => _applyFilters(tab.key, next),
                ),
              ),
            ),
            if (_loadingRecords)
              const SliverFillRemaining(
                child: Center(child: CircularProgressIndicator()),
              )
            else if (error != null)
              SliverFillRemaining(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpace.lg),
                    child: AppEmptyState(
                      icon: icon,
                      title: 'Could not load',
                      subtitle: error,
                      tone: AppEmptyTone.error,
                      // AppEmptyState takes a plain callback, so the async
                      // reload is fire-and-forget here; it guards its own
                      // setState.
                      onRetry: () => _loadRecords(),
                    ),
                  ),
                ),
              )
            else if (count == 0)
              SliverFillRemaining(
                // The clear action makes the column taller than the viewport on
                // short screens, so let the sliver grow with it.
                hasScrollBody: false,
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpace.lg),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AppEmptyState(
                          icon: icon,
                          title: emptyLabel,
                          subtitle: narrowed
                              ? 'Nothing in your zones matches these filters.'
                              : (_scope != null && !_scope!.isEmpty)
                                  ? 'These zones have none recorded yet.'
                                  : 'Tap Add to create the first one.',
                        ),
                        if (onClear != null)
                          AppButton(
                            label: 'Clear filters',
                            icon: Icons.close_rounded,
                            kind: AppButtonKind.secondary,
                            expand: false,
                            onPressed: onClear,
                          ),
                      ],
                    ),
                  ),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(
                    AppSpace.gutter, AppSpace.md, AppSpace.gutter, AppSpace.xl),
                sliver: SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (context, index) => FadeInUp(
                      delay: Duration(milliseconds: 30 * index),
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: rowAt(index),
                      ),
                    ),
                    childCount: count,
                  ),
                ),
              ),
          ],
        ),
      );
    }

    switch (tab.key) {
      case 'farm':
        final parties = _farms
            .where((p) =>
                _matchesParty(p, filters) &&
                marketingTextMatches(query, [p.displayName, p.phone, p.code]))
            .toList();
        final narrowed = filters.isActive || query.isNotEmpty;
        return buildList(
          error: _farmsError,
          icon: tab.icon,
          emptyLabel: narrowed
              ? 'No farms match these filters'
              : 'No farms in your zones yet',
          count: parties.length,
          narrowed: narrowed,
          rowAt: (index) => MarketingPartyRow(
            party: parties[index],
            statusColor: _statusColor(parties[index].status),
            onTap: () => _open(
              PartyDetailScreen(
                partyId: parties[index].id,
                initialParty: parties[index],
              ),
            ),
          ),
          onClear: narrowed ? () => _clearNarrowing(tab.key, filters) : null,
        );
      case 'dealer':
        final parties = _dealers
            .where((p) =>
                _matchesParty(p, filters) &&
                marketingTextMatches(query, [p.displayName, p.phone, p.code]))
            .toList();
        final narrowed = filters.isActive || query.isNotEmpty;
        return buildList(
          error: _dealersError,
          icon: tab.icon,
          emptyLabel: narrowed
              ? 'No dealers match these filters'
              : 'No dealers in your zones yet',
          count: parties.length,
          narrowed: narrowed,
          rowAt: (index) => MarketingPartyRow(
            party: parties[index],
            statusColor: _statusColor(parties[index].status),
            onTap: () => _open(
              PartyDetailScreen(
                partyId: parties[index].id,
                initialParty: parties[index],
              ),
            ),
          ),
          onClear: narrowed ? () => _clearNarrowing(tab.key, filters) : null,
        );
      default:
        final markets = _markets
            .where((m) =>
                _matchesMarket(m, filters) &&
                marketingTextMatches(
                    query, [m.displayName, m.code, m.locationLine]))
            .toList();
        final narrowed = filters.isActive || query.isNotEmpty;
        return buildList(
          error: _marketsError,
          icon: tab.icon,
          emptyLabel: narrowed
              ? 'No markets match these filters'
              : 'No markets in your zones yet',
          count: markets.length,
          narrowed: narrowed,
          rowAt: (index) => MarketingMarketRow(
            market: markets[index],
            onTap: () => _open(MarketDetailScreen(market: markets[index])),
          ),
          onClear: narrowed ? () => _clearNarrowing(tab.key, filters) : null,
        );
    }
  }
}

class _TabAction {
  _TabAction({
    required this.key,
    required this.label,
    required this.icon,
    required this.create,
    required this.color,
  });

  /// Matches [AppPermissions.marketingReadPermissions] and
  /// [AppPermissions.moduleCreatePermissions], so the tab, its list and its
  /// create button all resolve from the same key.
  final String key;
  final String label;
  final IconData icon;
  final String create;
  final Color color;
}

/// Read-only strip naming the zones every list on this screen is scoped to, so
/// a short list reads as "Zone A has three markets" rather than a mystery.
class _ZoneScopeNote extends StatelessWidget {
  const _ZoneScopeNote({required this.scope});

  final ZoneScope scope;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.md,
        vertical: AppSpace.sm,
      ),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.map_outlined, size: 18, color: AppColors.primary),
          const SizedBox(width: AppSpace.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Showing ${scope.label}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
                if (scope.districtNames.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    scope.districtSummary,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.inkMuted,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Create for the selected tab, plus the Follow-ups tile.
///
/// Follow-ups belongs to no single tab and has to stay reachable from all
/// three. The old View-all pill is gone: each tab now *is* the full list, so a
/// button opening a second copy of it no longer has a destination.
class _HubActionBar extends StatelessWidget {
  const _HubActionBar({
    required this.controller,
    required this.labels,
    required this.permissions,
    required this.onCreate,
    required this.onDenied,
    required this.onFollowUps,
  });

  final TabController controller;
  final List<_TabAction> labels;
  final PermissionService permissions;
  final void Function(int index) onCreate;
  final void Function(String tabKey) onDenied;
  final VoidCallback onFollowUps;

  @override
  Widget build(BuildContext context) {
    // AnimatedBuilder on the controller so the pill re-labels on swipe without
    // rebuilding the whole screen body behind it.
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final index = controller.index.clamp(0, labels.length - 1);
        final label = labels[index];
        // A missing `*.create` disables the pill rather than removing it: the
        // user can see the feature exists, and tapping tells them who to ask.
        // Removing it would make the app look like it simply lacks the feature.
        final canCreate = permissions.canCreateIn(label.key);

        return Container(
          decoration: BoxDecoration(
            color: AppColors.surface,
            border: Border(top: BorderSide(color: AppColors.line)),
          ),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                  AppSpace.gutter, AppSpace.sm, AppSpace.gutter, AppSpace.sm),
              child: Row(
                children: [
                  Expanded(
                    child: AppPillButton(
                      icon: Icons.add_rounded,
                      label: label.create,
                      onTap: canCreate
                          ? () => onCreate(index)
                          : () => onDenied(label.key),
                      color: label.color,
                      enabled: canCreate,
                      dense: true,
                    ),
                  ),
                  const SizedBox(width: AppSpace.xs),
                  // Fixed, so the Create pill takes the remaining width and the
                  // Follow-ups target never moves as the label changes.
                  AppIconTile(
                    icon: AppIcons.note,
                    color: AppColors.warning,
                    semanticLabel: 'Follow-ups',
                    onTap: onFollowUps,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
