# Dart VM lines coverage

Commit: `96a3972a4a08c2df861aa154189f15b5dd28b3f8` · 2026-12-31T16:16:01.929Z

| Measure | Covered / total | Coverage | Enforced / target |
|---|---:|---:|---:|
| Raw collector | 10192/14823 | 68.76% | — |
| Application | 9656/13300 | 72.60% | 70% / 70% |
| authentication-sessions | 1060/1246 | 85.07% | 80% / 80% |
| permissions-participation | 1139/1372 | 83.02% | 80% / 80% |
| cache-synchronization | 813/990 | 82.12% | 80% / 80% |
| notifications-qr | 626/676 | 92.60% | 80% / 80% |

Patch: **not-requested**.

Result: **passed**.


## Largest uncovered areas

- `lib/src/features/friends/presentation/pages/friends_page.dart`: 429 uncovered collector lines (62.76%)
- `lib/src/features/events/presentation/pages/event_create_page.dart`: 298 uncovered collector lines (59.57%)
- `lib/src/features/events/presentation/pages/event_edit_page.dart`: 297 uncovered collector lines (59.70%)
- `lib/src/features/carpools/presentation/pages/event_carpools_page.dart`: 246 uncovered collector lines (43.32%)
- `lib/src/features/events/presentation/pages/event_expenses_page.dart`: 203 uncovered collector lines (68.18%)
- `lib/src/features/events/presentation/widgets/event_detail_poll_methods.dart`: 190 uncovered collector lines (33.10%)
- `lib/src/app.dart`: 126 uncovered collector lines (72.73%)
- `lib/src/features/events/presentation/pages/event_invitations_page.dart`: 122 uncovered collector lines (68.64%)
- `lib/src/features/events/presentation/widgets/event_detail_feature_methods.dart`: 103 uncovered collector lines (0.00%)
- `lib/src/features/profile/presentation/pages/profile_page.dart`: 101 uncovered collector lines (70.81%)
- `lib/src/features/events/presentation/widgets/event_detail_invitation_card.dart`: 91 uncovered collector lines (44.51%)
- `lib/src/features/events/presentation/pages/event_detail_page.dart`: 91 uncovered collector lines (73.31%)
- `lib/src/features/events/presentation/widgets/event_detail_navigation_methods.dart`: 89 uncovered collector lines (27.64%)
- `lib/src/features/home/presentation/pages/home_page.dart`: 86 uncovered collector lines (61.78%)
- `lib/src/features/carpools/presentation/pages/carpool_create_page.dart`: 83 uncovered collector lines (59.11%)

## Eligible sources absent from measurement

- `lib/src/core/pending_token_storage.dart`
- `lib/src/core/platform_http_client_stub.dart`
- `lib/src/core/platform_network_image.dart`
- `lib/src/core/platform_network_image_stub.dart`
- `lib/src/core/platform_web_socket.dart`
- `lib/src/core/platform_web_socket_stub.dart`
- `lib/src/features/auth/data/session_storage.dart`
- `lib/src/features/auth/data/session_storage_stub.dart`
- `lib/src/features/carpools/presentation/carpools_controller.dart`
- `lib/src/features/events/presentation/event_expenses_controller.dart`
- `lib/src/features/events/presentation/event_form_browser_guard.dart`
- `lib/src/features/friends/presentation/friends_controller.dart`
- `lib/src/features/invitations/presentation/pages/my_invitations_page.dart`
- `lib/src/features/profile/presentation/pages/avatar_file_picker.dart`
- `lib/src/features/qr_checkin/presentation/qr_controller.dart`

## Platform sources not measured

- `lib/src/core/browser_session_web.dart`: Browser-only adapter; Dart VM does not select this implementation. Browser functional checks are separate.
- `lib/src/core/firebase_messaging_support_web.dart`: Browser-only adapter; Dart VM does not select this implementation. Browser functional checks are separate.
- `lib/src/core/install_offer_web.dart`: Browser-only adapter; Dart VM does not select this implementation. Browser functional checks are separate.
- `lib/src/core/pending_token_storage_web.dart`: Browser-only adapter; Dart VM does not select this implementation. Browser functional checks are separate.
- `lib/src/core/platform_http_client_web.dart`: Browser-only adapter; Dart VM does not select this implementation. Browser functional checks are separate.
- `lib/src/core/query_param_sanitizer_web.dart`: Browser-only adapter; Dart VM does not select this implementation. Browser functional checks are separate.
- `lib/src/core/web_notification_html.dart`: Browser-only adapter; Dart VM does not select this implementation. Browser functional checks are separate.
- `lib/src/features/auth/data/session_storage_web.dart`: Browser-only adapter; Dart VM does not select this implementation. Browser functional checks are separate.
- `lib/src/features/auth/presentation/widgets/google_auth_impl_web.dart`: Browser-only adapter; Dart VM does not select this implementation. Browser functional checks are separate.
- `lib/src/features/events/calendar/calendar_file_export_web.dart`: Browser-only adapter; Dart VM does not select this implementation. Browser functional checks are separate.
- `lib/src/features/events/presentation/event_form_browser_guard_web.dart`: Browser-only adapter; Dart VM does not select this implementation. Browser functional checks are separate.
- `lib/src/features/profile/presentation/pages/avatar_file_picker_web.dart`: Browser-only adapter; Dart VM does not select this implementation. Browser functional checks are separate.

## Documented exclusions

- `lib/firebase_options.dart`: Generated localization/Firebase configuration, not handwritten application behavior.
- `lib/l10n/app_localizations.dart`: Generated localization/Firebase configuration, not handwritten application behavior.
- `lib/l10n/app_localizations_en.dart`: Generated localization/Firebase configuration, not handwritten application behavior.
- `lib/l10n/app_localizations_fr.dart`: Generated localization/Firebase configuration, not handwritten application behavior.
- `lib/l10n/fiestaaa_localizations.dart`: Generated localization/Firebase configuration, not handwritten application behavior.

Coverage does not certify native providers, physical devices or store delivery.

[Source CI](https://github.com/theopeuchlestrade/fiestaaa_front/actions/runs/52997095593)
