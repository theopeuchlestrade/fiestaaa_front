import 'core/event_data_store.dart';
import 'core/browser_session_stub.dart'
    if (dart.library.js_interop) 'core/browser_session_web.dart';
import 'core/config.dart';
import 'features/auth/data/mobile_session_manager.dart';
import 'features/events/presentation/pages/event_create_page.dart';

import 'package:fiestaaa_front/src/features/events/presentation/pages/event_route_page.dart';

import 'features/beta_pages.dart';

import 'package:intl/intl.dart';
import 'package:fiestaaa_front/src/features/events/presentation/event_form_session.dart';

import 'dart:async';

import 'package:fiestaaa_front/src/core/locale_service.dart';
import 'package:fiestaaa_front/src/core/api_http_client.dart';
import 'package:fiestaaa_front/src/core/query_param_sanitizer.dart';
import 'package:fiestaaa_front/src/core/pending_token_storage.dart';
import 'package:fiestaaa_front/src/features/auth/data/auth_api.dart';
import 'package:fiestaaa_front/src/features/auth/data/session_storage.dart';
import 'package:fiestaaa_front/src/features/auth/domain/session_data.dart';
import 'package:fiestaaa_front/src/features/auth/presentation/pages/auth_page.dart';
import 'package:fiestaaa_front/src/features/home/presentation/pages/home_page.dart';
import 'package:fiestaaa_front/src/features/events/presentation/pages/event_trash_page.dart';
import 'package:fiestaaa_front/src/theme/fiestaaa_theme.dart';
import 'package:fiestaaa_front/src/core/push_notification_service.dart';
import 'package:fiestaaa_front/src/core/theme_service.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:fiestaaa_front/l10n/fiestaaa_localizations.dart';
import 'package:go_router/go_router.dart';

@visibleForTesting
int? parseEventRouteId(String? raw) {
  final value = int.tryParse(raw ?? '');
  return value != null && value > 0 ? value : null;
}

enum _RestoreFailure { timeout, network, server }

class FiestaaaApp extends StatefulWidget {
  const FiestaaaApp({
    super.key,
    this.initialLocation,
    this.authApi,
    this.shouldProbeCookieSession,
  });

  final String? initialLocation;
  final AuthApi? authApi;
  final Future<bool> Function()? shouldProbeCookieSession;

  @override
  State<FiestaaaApp> createState() => _FiestaaaAppState();
}

class _FiestaaaAppState extends State<FiestaaaApp> {
  static const _shareTokenKey = 'fiestaaa_pending_share_token';
  static const _verificationTokenKey = 'fiestaaa_pending_verification_token';
  late final _authApi = widget.authApi ?? AuthApi();
  final _localeService = LocaleService();
  late final ThemeService _themeService = ThemeService();
  SessionData? _session;
  bool _loadingSession = true;
  final _restoreFailure = ValueNotifier<_RestoreFailure?>(null);
  String? _pendingShareToken;
  String? _pendingEmailVerificationToken;
  String? _pendingRegistrationCompletionToken;
  String? _authFlashCode;
  bool _authFlashIsError = false;
  String? _pendingNotificationRoute;
  String? _pendingDestination;
  String? _linkedAccountId;
  PushNotificationIntent? _pendingNotificationIntent;
  int _notificationIntentSerial = 0;
  StreamSubscription<PushNotificationIntent>? _notificationIntentSub;
  StreamSubscription<ApiUnauthorizedResponse>? _unauthorizedSub;
  StreamSubscription<SessionData>? _renewedSessionSub;
  Completer<void>? _unauthorizedCleanup;
  bool _handlingUnauthorized = false;
  late final GoRouter _router;
  String? _resetToken;
  String? _lastIncomingVerification;

  @override
  void initState() {
    super.initState();
    _resetToken = Uri.base.queryParameters['token'];
    if (kIsWeb && _resetToken != null) {
      removeSensitiveQueryParameters(['token']);
    }
    // Every pushed GoRoute has an independently loadable URL. Keep it visible
    // so event/module pages survive browser reload and can be shared.
    GoRouter.optionURLReflectsImperativeAPIs = true;
    _router = GoRouter(
      initialLocation:
          widget.initialLocation ??
          Uri(
            path: Uri.base.path.isEmpty ? '/' : Uri.base.path,
            queryParameters: {
              if (Uri.base.queryParameters['q'] != null)
                'q': Uri.base.queryParameters['q']!,
              if (Uri.base.queryParameters['view'] != null)
                'view': Uri.base.queryParameters['view']!,
            },
          ).toString(),
      routes: [
        for (final page in ['privacy', 'terms', 'support', 'delete-account'])
          GoRoute(
            path: '/$page',
            builder: (context, state) => LegalPage(page: page),
          ),
        GoRoute(
          path: '/reset-password',
          builder: (context, state) => PasswordResetPage(
            token: state.uri.queryParameters['token'] ?? _resetToken,
          ),
        ),
        GoRoute(path: '/link', builder: (context, state) => _rootPage()),
        GoRoute(
          path: '/safety',
          builder: (context, state) => SafetyPage(
            token: _session!.token,
            initialHandle: state.uri.queryParameters['handle'],
            eventId: int.tryParse(state.uri.queryParameters['eventId'] ?? ''),
          ),
        ),
        GoRoute(path: '/', builder: (context, state) => _rootPage()),
        GoRoute(path: '/auth', builder: (context, state) => _authPage()),
        GoRoute(
          path: '/events',
          pageBuilder: (context, state) => NoTransitionPage(
            key: const ValueKey('home'),
            child: _homePage(
              destination: HomeDestination.events,
              query: state.uri.queryParameters['q'] ?? '',
              view: state.uri.queryParameters['view'] ?? 'upcoming',
            ),
          ),
        ),
        GoRoute(
          path: '/events/new',
          onExit: (context, state) => EventFormExitGuard.leave(),
          pageBuilder: (context, state) => NoTransitionPage(
            key: const ValueKey('create-event'),
            child: Scaffold(
              appBar: AppBar(
                leading: BackButton(onPressed: () => context.go('/events')),
              ),
              body: EventCreatePage(
                session: _session!,
                onEventCreated: () => context.go('/events'),
              ),
            ),
          ),
        ),
        GoRoute(
          path: '/events/:eventId',
          redirect: (context, state) =>
              parseEventRouteId(state.pathParameters['eventId']) == null
              ? '/events'
              : null,
          builder: (context, state) => EventRoutePage(
            session: _session!,
            eventId: parseEventRouteId(state.pathParameters['eventId'])!,
          ),
        ),
        for (final module in EventModule.values)
          GoRoute(
            path: '/events/:eventId/${module.name}',
            redirect: (context, state) =>
                parseEventRouteId(state.pathParameters['eventId']) == null
                ? '/events'
                : null,
            builder: (context, state) => EventRoutePage(
              session: _session!,
              eventId: parseEventRouteId(state.pathParameters['eventId'])!,
              module: module,
            ),
          ),
        GoRoute(
          path: '/invitations',
          redirect: (context, state) => '/events?view=invitations',
        ),
        GoRoute(
          path: '/friends',
          pageBuilder: (context, state) => NoTransitionPage(
            key: const ValueKey('home'),
            child: _homePage(destination: HomeDestination.friends),
          ),
        ),
        GoRoute(
          path: '/profile',
          pageBuilder: (context, state) => NoTransitionPage(
            key: const ValueKey('home'),
            child: _homePage(destination: HomeDestination.profile),
          ),
        ),
        GoRoute(
          path: '/trash',
          builder: (context, state) => EventTrashPage(session: _session!),
        ),
      ],
      redirect: (context, state) {
        if (state.matchedLocation == '/reset-password') {
          final incoming = state.uri.queryParameters['token'];
          if (incoming != null) {
            _resetToken = incoming;
            return '/reset-password';
          }
          return null;
        }
        if (!_loadingSession) _resetToken = null;
        if ([
          '/privacy',
          '/terms',
          '/support',
          '/delete-account',
          '/reset-password',
        ].contains(state.matchedLocation)) {
          return null;
        }
        if (state.matchedLocation == '/link') {
          final share = state.uri.queryParameters['shareToken'];
          final verification = state.uri.queryParameters['verifyEmailToken'];
          if (share != null && share.isNotEmpty) {
            _pendingShareToken = share;
            PendingTokenStorage.write(_shareTokenKey, share);
          }
          if (verification != null &&
              verification.isNotEmpty &&
              verification != _lastIncomingVerification) {
            _lastIncomingVerification = verification;
            _pendingEmailVerificationToken = verification;
            PendingTokenStorage.write(_verificationTokenKey, verification);
            if (!_loadingSession) {
              Future.microtask(() async {
                await _consumeEmailVerificationToken();
                if (mounted) {
                  setState(() {});
                  _router.refresh();
                }
              });
            }
          }
          return _loadingSession
              ? '/'
              : (_session == null ? '/auth' : '/events');
        }
        if (_loadingSession) {
          if (state.matchedLocation != '/' &&
              state.matchedLocation != '/auth') {
            _pendingDestination = state.uri.toString();
          }
          return state.matchedLocation == '/' ? null : '/';
        }
        final authenticated = _session != null;
        if (!authenticated && state.matchedLocation != '/auth') {
          if (state.matchedLocation != '/') {
            _pendingDestination = state.uri.toString();
          }
          return '/auth';
        }
        if (authenticated && _pendingNotificationRoute != null) {
          final destination = _pendingNotificationRoute!;
          _pendingNotificationRoute = null;
          if (state.matchedLocation != destination) return destination;
        }
        if (authenticated && _pendingDestination != null) {
          final destination = _pendingDestination!;
          _pendingDestination = null;
          return destination;
        }
        if (authenticated && state.matchedLocation == '/auth') return '/events';
        if (authenticated && state.matchedLocation == '/') return '/events';
        return null;
      },
    );
    _pendingShareToken =
        Uri.base.queryParameters['shareToken'] ??
        PendingTokenStorage.read(_shareTokenKey);
    _pendingEmailVerificationToken =
        Uri.base.queryParameters['verifyEmailToken'] ??
        PendingTokenStorage.read(_verificationTokenKey);
    if (_pendingShareToken != null) {
      PendingTokenStorage.write(_shareTokenKey, _pendingShareToken!);
    }
    if (_pendingEmailVerificationToken != null) {
      PendingTokenStorage.write(
        _verificationTokenKey,
        _pendingEmailVerificationToken!,
      );
    }
    if (kIsWeb &&
        (_pendingShareToken != null ||
            _pendingEmailVerificationToken != null)) {
      removeSensitiveQueryParameters(['shareToken', 'verifyEmailToken']);
    }
    _localeService.addListener(_onLocaleChanged);
    _themeService.addListener(_onThemeChanged);
    _notificationIntentSub = PushNotificationService.instance.intents.listen(
      _handlePushNotificationIntent,
    );
    _renewedSessionSub = MobileSessionManager.instance.changes.listen((
      renewed,
    ) {
      if (!mounted ||
          _session == null ||
          kIsWeb ||
          MobileSessionManager.instance.session?.token != renewed.token) {
        return;
      }
      setState(() {
        _session = renewed;
      });
      EventDataStore.instance.bind(
        renewed.token,
        renewed.email,
        accountId: renewed.publicId,
      );
      _router.refresh();
      unawaited(PushNotificationService.instance.syncSession(renewed));
    });
    _unauthorizedSub = ApiHttpClient.unauthorized.listen((response) {
      unawaited(_handleUnauthorized(response));
    });
    unawaited(_init());
  }

  Future<void> _init() async {
    await _timed(
      'LocaleService.loadSavedLocale',
      _localeService.loadSavedLocale,
    );
    PushNotificationService.instance.setLocaleTag(
      _localeService.locale?.toLanguageTag(),
    );
    await _timed('ThemeService.loadSavedTheme', _themeService.loadSavedTheme);
    await _timed(
      'consumeEmailVerificationToken',
      _consumeEmailVerificationToken,
    );
    await _timed('restoreSession', _restoreSession);
  }

  void _onLocaleChanged() {
    PushNotificationService.instance.setLocaleTag(
      _localeService.locale?.toLanguageTag(),
    );
    if (mounted) {
      setState(() {});
      _router.refresh();
    }
  }

  void _onThemeChanged() {
    if (mounted) {
      setState(() {});
      _router.refresh();
    }
  }

  Future<void> _restoreSession() async {
    final session = await _timed('SessionStorage.load', SessionStorage.load);
    if (session == null) {
      final probe =
          widget.shouldProbeCookieSession ??
          SessionStorage.shouldProbeCookieSession;
      if (await probe()) {
        await _restoreCookieSession();
        return;
      }
      if (!mounted) return;
      setState(() {
        _session = null;
        EventDataStore.instance.clear();
        _loadingSession = false;
      });
      _router.refresh();
      return;
    }

    if (!mounted) return;
    if (!kIsWeb) MobileSessionManager.instance.bind(session);
    setState(() {
      _session = session;
      EventDataStore.instance.bind(
        session.token,
        session.email,
        accountId: session.publicId,
      );
      _loadingSession = false;
    });
    _router.refresh();
    unawaited(PushNotificationService.instance.syncSession(session));
    unawaited(_refreshRestoredSession(session));
  }

  Future<void> _restoreCookieSession() async {
    if (!mounted) return;
    _restoreFailure.value = null;
    final generation = BrowserSession.generation;
    SessionData? verified;
    try {
      verified = await _timed(
        'AuthApi.validateCookieSession',
        () => _authApi.validateSession(''),
      );
    } catch (error) {
      if (!mounted) return;
      _restoreFailure.value = switch (error) {
        ApiTransportException(error: ApiTransportError.timeout) =>
          _RestoreFailure.timeout,
        ApiTransportException() => _RestoreFailure.network,
        _ => _RestoreFailure.server,
      };
      return;
    }
    if (!mounted) return;
    if (!BrowserSession.stillCurrent(generation)) return;
    // Only a confirmed 401 returns null. Never activate a local identity.
    if (verified == null) {
      await SessionStorage.clear();
      await PushNotificationService.instance.clearSession();
      BrowserSession.clear();
      EventDataStore.instance.clear();
      _authFlashCode = 'session_expired';
      _authFlashIsError = true;
    } else {
      await SessionStorage.save(verified);
      _bindCookie(verified, fresh: false);
      EventDataStore.instance.bind(
        verified.token,
        verified.email,
        accountId: verified.publicId,
      );
      unawaited(PushNotificationService.instance.syncSession(verified));
    }
    if (!mounted) return;
    setState(() {
      _session = verified;
      _loadingSession = false;
    });
    _router.refresh();
  }

  Future<void> _refreshRestoredSession(SessionData session) async {
    SessionData? refreshed;
    var validationFailed = false;
    try {
      refreshed = await _timed(
        'AuthApi.validateSession',
        () => _authApi.validateSession(session.token),
      );
    } catch (_) {
      validationFailed = true;
    }

    if (!mounted || _session?.token != session.token) return;
    if (refreshed != null) {
      refreshed = session.copyWith(
        email: refreshed.email,
        handle: refreshed.handle,
        publicId: refreshed.publicId,
      );
    }
    if (validationFailed) return;

    if (refreshed == null) {
      if (!kIsWeb) await MobileSessionManager.instance.clear();
      await SessionStorage.clear();
    }

    if (!mounted) return;
    setState(() {
      _session = refreshed;
      if (refreshed == null) {
        EventDataStore.instance.clear();
      } else {
        EventDataStore.instance.bind(
          refreshed.token,
          refreshed.email,
          accountId: refreshed.publicId,
        );
      }
      _loadingSession = false;
    });
    _router.refresh();

    if (refreshed != null) {
      unawaited(PushNotificationService.instance.syncSession(refreshed));
      await SessionStorage.save(refreshed);
    }
  }

  Future<void> _consumeEmailVerificationToken() async {
    final token = _pendingEmailVerificationToken;
    if (token == null || token.isEmpty) {
      return;
    }

    try {
      final status = await _authApi.verifyEmail(token);
      switch (status) {
        case 'setup_required':
          _pendingRegistrationCompletionToken = token;
          _authFlashCode = 'complete_registration_ready';
          _authFlashIsError = false;
          break;
        case 'already_verified':
        default:
          _authFlashCode = 'email_verified';
          _authFlashIsError = false;
          break;
      }
      PendingTokenStorage.remove(_verificationTokenKey);
    } on ApiTransportException {
      _lastIncomingVerification = null;
      _authFlashCode = 'network_error';
      _authFlashIsError = true;
      return;
    } on ApiException catch (error) {
      if (error.code == 'token_expired' ||
          error.code == 'invalid_token' ||
          error.statusCode == 410) {
        PendingTokenStorage.remove(_verificationTokenKey);
      }
      _pendingRegistrationCompletionToken = null;
      _authFlashCode = 'email_verification_failed';
      _authFlashIsError = true;
    } catch (_) {
      _pendingRegistrationCompletionToken = null;
      _authFlashCode = 'email_verification_failed';
      _authFlashIsError = true;
    } finally {
      _pendingEmailVerificationToken = null;
    }
  }

  void _bindCookie(SessionData session, {required bool fresh}) {
    if (!kIsWeb) return;
    BrowserSession.bind(() async {
      final current = await _authApi.validateSession('');
      return current != null &&
          current.publicId == session.publicId &&
          current.email == session.email;
    }, fresh: fresh);
  }

  void _forgetPrivateState() {
    _pendingNotificationIntent = null;
    _pendingNotificationRoute = null;
    _pendingDestination = null;
    _pendingRegistrationCompletionToken = null;
    _pendingShareToken = null;
    _pendingEmailVerificationToken = null;
    _lastIncomingVerification = null;
    PendingTokenStorage.remove(_shareTokenKey);
    PendingTokenStorage.remove(_verificationTokenKey);
    EventDataStore.instance.clear();
    BrowserSession.clear();
  }

  Future<void> _handleAuthenticated(SessionData session) async {
    // An old session's async cleanup must finish before saving a new login.
    await _unauthorizedCleanup?.future;
    if (!mounted) return;
    if (!kIsWeb) await MobileSessionManager.instance.clear();
    final mismatch =
        _linkedAccountId != null && _linkedAccountId != session.publicId;
    _linkedAccountId = null;
    if (mismatch) _forgetPrivateState();
    _bindCookie(session, fresh: _session == null);
    await SessionStorage.save(session);
    if (!kIsWeb) MobileSessionManager.instance.bind(session);
    unawaited(PushNotificationService.instance.syncSession(session));
    if (!mounted) return;
    setState(() {
      _session = session;
      EventDataStore.instance.bind(
        session.token,
        session.email,
        accountId: session.publicId,
      );
      _pendingRegistrationCompletionToken = null;
      _authFlashCode = null;
      _authFlashIsError = false;
    });
    final destination =
        _pendingNotificationRoute ?? _pendingDestination ?? '/events';
    _pendingNotificationRoute = null;
    _pendingDestination = null;
    _router.refresh();
    _router.go(destination);
    if (mismatch) {
      final page = _router.routerDelegate.navigatorKey.currentContext;
      if (page != null && page.mounted) {
        ScaffoldMessenger.of(page)
            .showSnackBar(SnackBar(content: Text(S.of(page).linkMismatch)));
      }
    }
  }

  void _handlePushNotificationIntent(PushNotificationIntent intent) {
    final destination = intent.route;
    if (destination == null) return;
    _pendingNotificationRoute = destination;
    if (!mounted) {
      _pendingNotificationIntent = intent;
      _notificationIntentSerial++;
      return;
    }
    setState(() {
      _pendingNotificationIntent = intent;
      _notificationIntentSerial++;
    });
    if (_session != null && !_loadingSession) {
      _pendingNotificationRoute = null;
      _router.go(destination);
    }
  }

  Future<void> _handleLogout({bool linked = false}) async {
    final linkedId = linked ? _session?.publicId : null;
    EventDataStore.instance.clear();
    final token = _session?.token;
    final refreshToken = _session?.refreshToken;
    if (!kIsWeb) await MobileSessionManager.instance.clear();
    await PushNotificationService.instance.clearSession();
    try {
      if (!linked) {
        await _authApi.logout(token: token, refreshToken: refreshToken);
      }
    } catch (error, stackTrace) {
      debugPrint('Fiestaaa logout request failed: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
    await SessionStorage.clear();
    if (!mounted) return;
    setState(() {
      _session = null;
      _forgetPrivateState();
      _linkedAccountId = linkedId;
      if (linked) _pendingDestination = '/profile';
      _authFlashCode = linked ? 'password_linked' : null;
      _authFlashIsError = false;
    });
    _router.go('/auth');
  }

  Future<void> _handleUnauthorized(ApiUnauthorizedResponse response) async {
    final rejectedSession = _session;
    if (rejectedSession == null ||
        _loadingSession ||
        _handlingUnauthorized ||
        !response.appliesToSession(
          rejectedSession.token,
          cookieSession: kIsWeb,
        )) {
      return;
    }
    _handlingUnauthorized = true;
    final cleanup = Completer<void>();
    _unauthorizedCleanup = cleanup;
    try {
      if (!kIsWeb) await MobileSessionManager.instance.clear();
      await PushNotificationService.instance.clearSession();
      await SessionStorage.clear();
      if (!mounted || _session == null) return;
      setState(() {
        _session = null;
        _forgetPrivateState();
        _authFlashCode = 'session_expired';
        _authFlashIsError = true;
      });
      _router.go('/auth');
    } finally {
      _handlingUnauthorized = false;
      _unauthorizedCleanup = null;
      cleanup.complete();
    }
  }

  @override
  void dispose() {
    EventDataStore.instance.clear();
    _localeService.removeListener(_onLocaleChanged);
    _themeService.removeListener(_onThemeChanged);
    _notificationIntentSub?.cancel();
    _unauthorizedSub?.cancel();
    _renewedSessionSub?.cancel();
    if (!kIsWeb) unawaited(MobileSessionManager.instance.clear());
    _authApi.dispose();
    PushNotificationService.instance.dispose();
    BrowserSession.detach();
    _restoreFailure.dispose();
    _router.dispose();
    super.dispose();
  }

  Future<T> _timed<T>(String label, Future<T> Function() action) async {
    final watch = Stopwatch()..start();
    try {
      return await action();
    } finally {
      debugPrint('Fiestaaa startup $label: ${watch.elapsedMilliseconds}ms');
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'Fiestaaa',
      builder: (context, child) {
        Intl.defaultLocale = Localizations.localeOf(context).toLanguageTag();
        return child ?? const SizedBox.shrink();
      },
      debugShowCheckedModeBanner: false,
      theme: buildFiestaaaTheme(),
      darkTheme: buildFiestaaaDarkTheme(),
      themeMode: _themeService.mode,
      localizationsDelegates: fiestaaaLocalizationsDelegates,
      supportedLocales: LocaleService.supportedLocales,
      locale: _localeService.locale,
      localeListResolutionCallback: (deviceLocales, _) {
        final selectedLocale = _localeService.locale;
        if (selectedLocale != null) {
          return selectedLocale;
        }
        return LocaleService.resolveDeviceLocales(deviceLocales);
      },
      routerConfig: _router,
    );
  }

  Widget _rootPage() => _loadingSession
      ? ValueListenableBuilder<_RestoreFailure?>(
          valueListenable: _restoreFailure,
          builder: (_, failure, _) => _SplashScreen(
            failure: failure,
            retry: () {
              if (_restoreFailure.value != null) {
                unawaited(_restoreCookieSession());
              }
            },
          ),
        )
      : _session == null
      ? _authPage()
      : _homePage();

  Widget _authPage() => AuthPage(
    onAuthenticated: _handleAuthenticated,
    flashCode: _authFlashCode,
    flashIsError: _authFlashIsError,
    pendingRegistrationToken: _pendingRegistrationCompletionToken,
  );

  Widget _homePage({
    HomeDestination destination = HomeDestination.events,
    String query = '',
    String view = 'upcoming',
  }) => HomePage(
    eventsQuery: query,
    eventsView: ['upcoming', 'invitations', 'owned', 'past'].contains(view)
        ? view
        : 'upcoming',
    session: _session!,
    onLogout: _handleLogout,
    onPasswordLinked: kIsWeb && passwordLinkingEnabled
        ? () => _handleLogout(linked: true)
        : null,
    onSessionUpdated: _handleAuthenticated,
    initialShareToken: _pendingShareToken,
    notificationIntent: _pendingNotificationIntent,
    notificationIntentSerial: _notificationIntentSerial,
    destination: destination,
    onShareTokenConsumed: () {
      PendingTokenStorage.remove(_shareTokenKey);
      setState(() => _pendingShareToken = null);
    },
    localeService: _localeService,
    themeService: _themeService,
  );
}

class _SplashScreen extends StatelessWidget {
  const _SplashScreen({required this.failure, required this.retry});
  final _RestoreFailure? failure;
  final VoidCallback retry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l = S.of(context);
    final message = switch (failure) {
      _RestoreFailure.timeout => l.restoreTimeout,
      _RestoreFailure.network => l.restoreOffline,
      _RestoreFailure.server => l.restoreUnavailable,
      null => null,
    };
    return Scaffold(
      body: FiestaaaBackground(
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: theme.colorScheme.primary,
                  borderRadius: BorderRadius.circular(20),
                ),
                alignment: Alignment.center,
                child: Text(
                  'F',
                  style: theme.textTheme.headlineMedium?.copyWith(
                    color: theme.colorScheme.onPrimary,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              const SizedBox(height: 20),
              if (message == null)
                const CircularProgressIndicator()
              else ...[
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(message, textAlign: TextAlign.center),
                ),
                FilledButton(onPressed: retry, child: Text(l.retry)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
