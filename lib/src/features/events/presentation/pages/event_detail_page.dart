import 'package:fiestaaa_front/src/features/events/presentation/widgets/event_calendar_card.dart';
import 'package:fiestaaa_front/src/core/event_data_store.dart';
import 'package:fiestaaa_front/src/core/presentation/widgets/route_back_button.dart';
import 'package:fiestaaa_front/src/core/presentation/widgets/fiestaaa_motion.dart';
import 'package:fiestaaa_front/src/core/presentation/widgets/event_module_header.dart';
import 'package:fiestaaa_front/src/core/api_error_localizer.dart';
import 'package:fiestaaa_front/src/core/presentation/widgets/async_content.dart';
import 'package:fiestaaa_front/src/core/platform_network_image.dart';
import 'package:fiestaaa_front/src/features/beta_pages.dart';
import 'package:fiestaaa_front/src/features/events/presentation/widgets/event_personal_summary.dart';
import 'package:go_router/go_router.dart';
import 'package:fiestaaa_front/src/core/presentation/widgets/realtime_status_banner.dart';
import 'package:fiestaaa_front/src/core/refresh_queue.dart';

import 'dart:async';

import 'package:fiestaaa_front/src/features/auth/data/auth_api.dart';
import 'package:fiestaaa_front/src/features/auth/domain/session_data.dart';
import 'package:fiestaaa_front/src/features/events/data/events_api.dart';
import 'package:fiestaaa_front/src/features/events/domain/event_item_model.dart';
import 'package:fiestaaa_front/src/features/events/domain/item_contribution_model.dart';
import 'package:fiestaaa_front/src/features/events/domain/event_poll_model.dart';
import 'package:fiestaaa_front/src/features/events/domain/event_model.dart';
import 'package:fiestaaa_front/src/features/events/presentation/pages/event_expenses_page.dart';
import 'package:fiestaaa_front/src/features/events/presentation/event_items_filters.dart';
import 'package:fiestaaa_front/src/features/events/presentation/pages/event_edit_page.dart';
import 'package:fiestaaa_front/src/features/events/presentation/pages/event_invitations_page.dart';
import 'package:fiestaaa_front/src/features/events/presentation/widgets/event_items_filter_controls.dart';
import 'package:fiestaaa_front/src/features/carpools/presentation/pages/event_carpools_page.dart';
import 'package:fiestaaa_front/src/features/invitations/data/invitations_api.dart';
import 'package:fiestaaa_front/src/features/invitations/domain/invitation_model.dart';
import 'package:fiestaaa_front/src/features/payment_providers/data/payment_providers_api.dart';
import 'package:fiestaaa_front/src/features/payment_providers/domain/payment_provider_model.dart';
import 'package:fiestaaa_front/src/features/qr_checkin/presentation/pages/my_qr_code_page.dart';
import 'package:fiestaaa_front/src/features/qr_checkin/presentation/pages/qr_scanner_page.dart';
import 'package:fiestaaa_front/src/theme/fiestaaa_theme.dart';
import 'package:fiestaaa_front/src/core/presentation/widgets/quasi_fullscreen_modal.dart';
import 'package:fiestaaa_front/src/core/realtime_client.dart';
import 'package:fiestaaa_front/src/core/config.dart';
import 'package:fiestaaa_front/src/core/map_destination.dart';
import 'package:fiestaaa_front/src/core/external_uri_guard.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb;
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:fiestaaa_front/l10n/app_localizations.dart';

part '../widgets/event_detail_item_methods.dart';
part '../widgets/event_detail_poll_methods.dart';
part '../widgets/event_detail_data_methods.dart';
part '../widgets/event_detail_feature_methods.dart';
part '../widgets/event_detail_header_methods.dart';
part '../widgets/event_detail_summary_sections.dart';
part '../widgets/event_detail_navigation_methods.dart';
part '../widgets/event_detail_list_sections.dart';
part '../widgets/event_detail_action_widgets.dart';
part '../widgets/event_detail_invitation_card.dart';
part '../widgets/event_detail_poll_widgets.dart';
part '../widgets/event_detail_item_widgets.dart';
part '../widgets/event_detail_detail_tile.dart';

String _displayName(BuildContext context, String? handle) {
  final trimmed = handle?.trim() ?? '';
  return trimmed.isEmpty ? S.of(context).guest : trimmed;
}

String _displayInitial(BuildContext context, String? handle) {
  final name = _displayName(context, handle);
  return name.isEmpty ? '?' : name[0].toUpperCase();
}

String _formatEventAddress(BuildContext context, EventModel event) {
  final summary = event.shortAddressSummary;
  final secondary = summary.secondary?.trim();
  if (secondary == null || secondary.isEmpty) {
    return summary.primary;
  }

  final l10n = S.of(context);
  return switch (summary.relation) {
    EventAddressRelation.region => l10n.addressWithRegion(
      summary.primary,
      secondary,
    ),
    EventAddressRelation.locality => l10n.addressWithLocality(
      summary.primary,
      secondary,
    ),
    EventAddressRelation.none => summary.primary,
  };
}

enum EventModule { items, polls, expenses, carpools, participants }

class EventDetailPage extends StatefulWidget {
  const EventDetailPage({
    super.key,
    required this.event,
    required this.session,
    this.onEventUpdated,
    this.onEventRemoved,
    this.onInvitationStatusChanged,
    this.module,
    this.contextRefreshFailed = false,
    this.onContextRetry,
    this.eventsApi,
    this.invitationsApi,
    this.paymentProvidersApi,
    this.realtimeClientFactory,
  });

  final EventModule? module;
  final bool contextRefreshFailed;
  final VoidCallback? onContextRetry;
  final EventsApi? eventsApi;
  final InvitationsApi? invitationsApi;
  final PaymentProvidersApi? paymentProvidersApi;
  final RealtimeClient Function(String token, int eventId)?
  realtimeClientFactory;
  final EventModel event;
  final SessionData session;
  final VoidCallback? onEventUpdated;
  final ValueChanged<int>? onEventRemoved;
  final void Function(int eventId, String status)? onInvitationStatusChanged;

  @override
  State<EventDetailPage> createState() => _EventDetailPageState();
}

class _EventDetailPageState extends State<EventDetailPage> {
  final _refreshQueue = RefreshQueue();
  int _scopeGeneration = 0;
  late final _eventsApi = widget.eventsApi ?? EventsApi();
  late final _invitationsApi = widget.invitationsApi ?? InvitationsApi();
  late final _paymentProvidersApi =
      widget.paymentProvidersApi ?? PaymentProvidersApi();
  final ValueNotifier<int> _modalRefreshTick = ValueNotifier<int>(0);
  late EventModel _currentEvent;
  bool _eventUnavailable = false;
  List<EventItemModel>? _eventItems;
  Map<int, List<ItemContributionModel>> _contributions = {};
  bool _loadingItems = true;
  List<EventItemModel>? _summaryItems;
  bool _contributionsKnown = false;
  bool _invitationKnown = false;
  final _invitationKey = GlobalKey();
  String? _itemsError;
  int? _reservingItemId;
  int? _deletingItemId;
  InvitationModel? _myInvitation;
  bool _loadingMyInvitation = false;
  bool _creatingCustomItem = false;
  bool _loadingPaymentProviders = true;
  String? _paymentProvidersError;
  Map<int, PaymentProviderModel> _providersById = {};
  bool _sharingLink = false;
  RealtimeClient? _realtime;
  StreamSubscription<Map<String, dynamic>>? _realtimeSub;
  List<PollModel>? _polls;
  bool _loadingPolls = true;
  String? _pollsError;
  int? _votingPollId;
  int? _deletingPollId;
  bool _creatingPoll = false;
  StreamSubscription<EventAccessChange>? _accessSub;
  bool _seenRealtimeReady = false;
  bool _contextVerified = false;
  bool _pollsExpanded = true;
  EventItemKind _itemsKind = EventItemKind.need;
  EventItemsScope _itemsScope = EventItemsScope.all;
  EventItemsSort _itemsSort = EventItemsSort.smart;

  @override
  void setState(VoidCallback fn) {
    super.setState(fn);
    if (mounted) {
      _modalRefreshTick.value++;
    }
  }

  void _updateState(VoidCallback fn) => setState(fn);

  @override
  void initState() {
    super.initState();
    _currentEvent = widget.event;
    _contextVerified =
        !EventDataStore.instance.applies(widget.session.token) ||
        EventDataStore.instance.isFresh(
          widget.session.token,
          _currentEvent.id,
          'context',
        );
    _hydrateSnapshots();
    _loadVisibleData();
    _loadMyInvitation();
    if (widget.module == null && _canShowPaymentFeature) {
      _loadPaymentProviders();
    }
    _startRealtime();
    _accessSub = EventDataStore.instance.accessChanges.listen((change) {
      if (!mounted ||
          change.generation != EventDataStore.instance.generation ||
          change.eventId != _currentEvent.id) {
        return;
      }
      if (change.denied) {
        _leaveUnavailableEvent();
        return;
      }
      _scopeGeneration++;
      _updateState(() {
        _myInvitation = null;
        _invitationKnown = false;
      });
      _loadMyInvitation();
    });
  }

  bool get _needsItems => widget.module == EventModule.items;
  bool get _needsPolls =>
      widget.module == EventModule.polls || widget.module == null;

  void _hydrateSnapshots() {
    final store = EventDataStore.instance;
    _myInvitation = store.peek<InvitationModel>(
      widget.session.token,
      _currentEvent.id,
      'access',
      fresh: true,
    );
    _invitationKnown = store.isFresh(
      widget.session.token,
      _currentEvent.id,
      'access',
    );
    if (!store.canReuseProtected(widget.session.token, _currentEvent.id)) {
      return;
    }
    _eventItems = store.peek<List<EventItemModel>>(
      widget.session.token,
      _currentEvent.id,
      'items:${_itemsScope.apiValue}',
    );
    _summaryItems = _eventItems;
    _polls = store.peek<List<PollModel>>(
      widget.session.token,
      _currentEvent.id,
      'polls',
    );
    _loadingItems = _eventItems == null;
    _loadingPolls = _polls == null;
    final contributions = store.peek<List<ItemContributionModel>>(
      widget.session.token,
      _currentEvent.id,
      'contributions',
    );
    if (contributions != null) {
      _contributions = {};
      for (final c in contributions) {
        _contributions.putIfAbsent(c.itemId, () => []).add(c);
      }
      _contributionsKnown = true;
    }
  }

  Future<void> _loadVisibleData({bool refresh = false}) async {
    if (refresh) {
      final store = EventDataStore.instance;
      if (_needsItems) {
        store.invalidate(_currentEvent.id, [
          'items:${_itemsScope.apiValue}',
          'items:all',
          'contributions',
        ]);
      }
      if (_needsPolls) store.invalidate(_currentEvent.id, ['polls']);
    }
    await Future.wait([
      if (_needsItems) _loadItems(showLoading: false),
      if (_needsPolls) _loadPolls(showLoading: false),
    ]);
  }

  @override
  void didUpdateWidget(covariant EventDetailPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.contextRefreshFailed && !oldWidget.contextRefreshFailed) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _showRefreshFailure(retry: widget.onContextRetry);
      });
    }
    if (oldWidget.event.id == widget.event.id &&
        oldWidget.session.token == widget.session.token &&
        oldWidget.session.email == widget.session.email &&
        oldWidget.session.publicId == widget.session.publicId &&
        !identical(oldWidget.event, widget.event)) {
      _currentEvent = widget.event;
      _contextVerified =
          !EventDataStore.instance.applies(widget.session.token) ||
          EventDataStore.instance.isFresh(
            widget.session.token,
            _currentEvent.id,
            'context',
          );
      _loadVisibleData();
      _loadMyInvitation();
      if (_isOwner && _realtime == null) _startRealtime();
    }
    if (oldWidget.event.id != widget.event.id ||
        oldWidget.session.token != widget.session.token ||
        oldWidget.session.email != widget.session.email ||
        oldWidget.session.publicId != widget.session.publicId) {
      _scopeGeneration++;
      _currentEvent = widget.event;
      _contextVerified =
          !EventDataStore.instance.applies(widget.session.token) ||
          EventDataStore.instance.isFresh(
            widget.session.token,
            _currentEvent.id,
            'context',
          );
      _eventUnavailable = false;
      _eventItems = null;
      _polls = null;
      _myInvitation = null;
      _contributions = {};
      _summaryItems = null;
      _contributionsKnown = false;
      _invitationKnown = false;
      _startRealtime();
      _resync();
    }
  }

  @override
  void dispose() {
    _refreshQueue.dispose();
    _accessSub?.cancel();
    if (widget.eventsApi == null) _eventsApi.dispose();
    _invitationsApi.dispose();
    _paymentProvidersApi.dispose();
    _realtimeSub?.cancel();
    _realtime?.dispose();
    _modalRefreshTick.dispose();
    super.dispose();
  }

  bool get _isOwner =>
      _contextVerified &&
      widget.session.email.toLowerCase() ==
          _currentEvent.ownerEmail.toLowerCase();

  bool get _hasAcceptedInvitation => _myInvitation?.status == 'Accepted';
  bool get _isWaitingInvitation => _myInvitation?.status == 'Waiting';
  bool get _isReadOnly => _currentEvent.isReadOnly;
  bool get _canContributeItems =>
      !_isReadOnly && (_isOwner || _hasAcceptedInvitation);
  bool get _canVotePolls =>
      !_isReadOnly && (_isOwner || _hasAcceptedInvitation);

  String? get _playlistUrl => _currentEvent.playlistUrl?.trim();
  String? get _playlistProvider => _currentEvent.playlistProvider?.trim();
  bool _isFeatureEnabled(String feature) =>
      _currentEvent.enabledFeatures.contains(feature);
  bool get _canShowPlaylistFeature =>
      _isFeatureEnabled(eventFeaturePlaylist) &&
      (_playlistProvider?.isNotEmpty ?? false) &&
      (_playlistUrl?.isNotEmpty ?? false);
  bool get _canShowPaymentFeature =>
      _isFeatureEnabled(eventFeaturePayment) &&
      _currentEvent.paymentProviderId != null &&
      (_currentEvent.paymentIdentifier?.trim().isNotEmpty ?? false);
  bool get _canShowTicketingFeature {
    if (!_isFeatureEnabled(eventFeatureTicketing) || _isReadOnly) {
      return false;
    }
    if (_isOwner) {
      return true;
    }
    return _hasAcceptedInvitation || _isWaitingInvitation;
  }

  Map<String, String> _moduleLocations() {
    final l = S.of(context);
    if (!_isOwner && !_hasAcceptedInvitation) return {};
    return {
      if (_isFeatureEnabled(eventFeatureItems))
        l.itemsModule: '/events/${_currentEvent.id}/items',
      if (_isFeatureEnabled(eventFeaturePolls))
        l.pollsModule: '/events/${_currentEvent.id}/polls',
      if (_isFeatureEnabled(eventFeatureExpenses))
        l.expensesModule: '/events/${_currentEvent.id}/expenses',
      if (_isFeatureEnabled(eventFeatureCarpools))
        l.carpools: '/events/${_currentEvent.id}/carpools',
      l.participants: '/events/${_currentEvent.id}/participants',
    };
  }

  Widget _modulePage(EventModule module) {
    final l = S.of(context);
    final feature = switch (module) {
      EventModule.items => eventFeatureItems,
      EventModule.polls => eventFeaturePolls,
      EventModule.expenses => eventFeatureExpenses,
      EventModule.carpools => eventFeatureCarpools,
      EventModule.participants => null,
    };
    final title = switch (module) {
      EventModule.items => l.itemsModule,
      EventModule.polls => l.pollsModule,
      EventModule.expenses => l.expensesModule,
      EventModule.carpools => l.carpools,
      EventModule.participants => l.participants,
    };
    void back() {
      if (context.canPop()) {
        context.pop();
      } else {
        context.go('/events/${_currentEvent.id}');
      }
    }

    // Do not mount restricted modules before membership is known.
    final allowed = _isOwner || _hasAcceptedInvitation;
    if (!allowed || (feature != null && !_isFeatureEnabled(feature))) {
      return Scaffold(
        body: FiestaaaPageLayout(
          child: ListView(
            children: [
              EventModuleHeader(
                title: title,
                eventName: _currentEvent.name,
                eventId: _currentEvent.id,
              ),
              if (!_isOwner && !_invitationKnown && _loadingMyInvitation)
                const Center(child: CircularProgressIndicator())
              else ...[
                Text(
                  betaText(
                    context,
                    feature != null && !_isFeatureEnabled(feature)
                        ? 'Ce module est désactivé.'
                        : 'Accepte l’invitation pour accéder à ce module.',
                    feature != null && !_isFeatureEnabled(feature)
                        ? 'This module is disabled.'
                        : 'Accept the invitation to access this module.',
                  ),
                ),
                if (!_invitationKnown && !_isOwner)
                  TextButton(
                    onPressed: _loadMyInvitation,
                    child: Text(l.retry),
                  ),
                TextButton(onPressed: back, child: Text(_currentEvent.name)),
              ],
            ],
          ),
        ),
      );
    }
    if (module == EventModule.carpools) {
      return EventCarpoolsPage(
        moduleLocations: _moduleLocations(),
        eventId: _currentEvent.id,
        eventName: _currentEvent.name,
        eventDate: _currentEvent.startDateTime,
        session: widget.session,
        isOwner: _isOwner,
        hasAcceptedInvitation: _hasAcceptedInvitation,
        eventReadOnly: _isReadOnly,
        realtimeStream: _realtime?.stream,
      );
    }
    if (module == EventModule.expenses) {
      return EventExpensesPage(
        moduleLocations: _moduleLocations(),
        eventId: _currentEvent.id,
        eventName: _currentEvent.name,
        ownerEmail: _currentEvent.ownerEmail,
        session: widget.session,
        isOwner: _isOwner,
        hasAcceptedInvitation: _hasAcceptedInvitation,
        isReadOnly: _isReadOnly,
        realtimeStream: _realtime?.stream,
      );
    }
    if (module == EventModule.participants) {
      return EventInvitationsPage(
        eventDate: _currentEvent.date,
        moduleLocations: _moduleLocations(),
        session: widget.session,
        eventId: _currentEvent.id,
        eventName: _currentEvent.name,
        ownerEmail: _currentEvent.ownerEmail,
        eventReadOnly: _isReadOnly,
        realtimeStream: _realtime?.stream,
      );
    }
    return Scaffold(
      body: RealtimeStatusBanner(
        stream: _realtime?.stream,
        child: FiestaaaPageLayout(
          child: RefreshIndicator(
            onRefresh: _resync,
            child: ListView(
              key: PageStorageKey('event-${_currentEvent.id}-${module.name}'),
              children: [
                EventModuleHeader(
                  title: title,
                  eventName: _currentEvent.name,
                  eventId: _currentEvent.id,
                  locations: _moduleLocations(),
                ),
                if (_isReadOnly) _buildReadOnlyBanner(),
                if (module == EventModule.items)
                  _buildItemsBlock(showTitle: false, collapsible: false)
                else
                  _buildPollsBlock(showTitle: false, collapsible: false),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.module != null) return _modulePage(widget.module!);
    return Scaffold(
      body: RealtimeStatusBanner(
        stream: _realtime?.stream,
        child: FiestaaaPageLayout(
          child: RefreshIndicator(
            onRefresh: _resync,
            child: ListView(
              key: PageStorageKey('event-${_currentEvent.id}-overview'),
              padding: EdgeInsets.zero,
              children: [
                _buildHeader(),
                EventPersonalSummary(
                  event: _currentEvent,
                  email: widget.session.email,
                  owner: _isOwner,
                  accepted: _hasAcceptedInvitation,
                  waiting: false,
                  invitationKnown: true,
                  items: _summaryItems,
                  contributions: _contributionsKnown
                      ? _contributions.values.expand((c) => c).toList()
                      : null,
                  polls: _pollsError == null ? _polls : null,
                  onInvitation: () {
                    final target = _invitationKey.currentContext;
                    if (target != null) {
                      Scrollable.ensureVisible(
                        target,
                        duration: const Duration(milliseconds: 200),
                      );
                    }
                  },
                  onItems: _openItemsModal,
                  onPolls: _openPollsModal,
                  onRetry: _resync,
                ),
                if (_isReadOnly) _buildReadOnlyBanner(),
                if (!_isOwner && (_isWaitingInvitation || !_invitationKnown))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    key: _invitationKey,
                    child: _InvitationStatusCard(
                      invitation: _myInvitation,
                      loading: _loadingMyInvitation,
                      onRespond: _respondInvitation,
                      readOnly: _isReadOnly,
                      deadline: _currentEvent.invitationDeadline,
                    ),
                  ),
                Card(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      EventCalendarCard(
                        event: _currentEvent,
                        schedule: _scheduleValue(),
                      ),
                      if (_currentEvent.invitationDeadline != null &&
                          !_isOwner &&
                          _isWaitingInvitation)
                        _DetailTile(
                          icon: Icons.hourglass_bottom,
                          label: S.of(context).responseBefore,
                          value:
                              _currentEvent.formattedInvitationDeadline ??
                              DateFormat.yMMMMd(S.of(context).localeName)
                                  .format(_currentEvent.invitationDeadline!),
                        ),
                      ListTile(
                        leading: Icon(
                          Icons.place_outlined,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                        title: Text(S.of(context).address),
                        subtitle: Text(
                          _formatEventAddress(context, _currentEvent),
                        ),
                        trailing: const Icon(Icons.open_in_new),
                        onTap: _openMap,
                      ),
                      if (_currentEvent.description.trim().isNotEmpty)
                        ListTile(
                          leading: Icon(
                            Icons.description_outlined,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                          title: Text(S.of(context).description),
                          subtitle: Text(_currentEvent.description),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                _buildFeatureActionsSection(),
                TextButton.icon(
                  onPressed: () =>
                      context.push('/safety?eventId=${_currentEvent.id}'),
                  icon: const Icon(Icons.flag_outlined),
                  label: Text(
                    betaText(
                      context,
                      'Signaler cet événement',
                      'Report this event',
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
