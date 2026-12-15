import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/providers.dart';
import '../features/coach/coach.dart';
import '../features/auth/login_screen.dart';
import '../features/auth/signup_screen.dart';
import '../features/auth/username_step.dart';
import '../features/changelog/changelog_screen.dart';
import '../features/friends/conversation_screen.dart';
import '../features/friends/invite_link.dart';
import '../features/friends/friends_screen.dart';
import '../features/friends/message_providers.dart';
import '../features/help/help_screen.dart';
import '../features/highlights/discover_screen.dart';
import '../features/help/map_tour.dart' show NavCoach;
import '../features/map/map_screen.dart';
import '../features/profile/avatar_editor_screen.dart';
import '../features/profile/profile_screen.dart';
import '../features/profile/dev_screen.dart';
import '../features/garmin/watch_shelf_actions.dart' show WatchShelfScreen;
import '../features/offline_areas/areas_screen.dart';
import '../features/garmin/new_watch_rides.dart';
import '../features/rides/airtime_providers.dart' show AirtimeSyncTrigger;
import '../features/rides/rides_screen.dart';
import '../features/routing/nav_providers.dart' show navigationProvider;
import '../features/routing/loop_planner_controller.dart';
import '../features/routing/map_panel.dart';
import '../features/trails/still_valid_screen.dart';
import '../features/trails/merge_proposal_card.dart';
import '../features/trails/outbox_trigger.dart';
import '../features/trails/trail_import_screen.dart';
import '../features/trails/trail_providers.dart' show mapFocusTrailProvider;
import '../features/trails/trails_screen.dart';
import '../l10n/l10n.dart';
import 'app_colors.dart';
import 'picture_in_picture.dart';
import 'router_branches.dart';
import 'widgets/keyboard_inset_below_bar.dart';

/// Stößt den Router-Redirect an, sobald sich der Auth-Zustand ändert.
class _AuthRefresh extends ChangeNotifier {
  _AuthRefresh(Stream<dynamic> stream) {
    _subscription = stream.listen((_) => notifyListeners());
  }

  late final StreamSubscription<dynamic> _subscription;

  @override
  void dispose() {
    _subscription.cancel();
    super.dispose();
  }
}

final _mapPopupOpenProvider = StateProvider<bool>((ref) => false);

class _MapPopupObserver extends NavigatorObserver {
  _MapPopupObserver(this.changed);
  final void Function(bool) changed;
  final Set<Route<dynamic>> _popups = {};

  void _publish() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      changed(_popups.isNotEmpty);
    });
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is PopupRoute) {
      _popups.add(route);
      _publish();
    }
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (_popups.remove(route)) _publish();
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (_popups.remove(route)) _publish();
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    final removed = _popups.remove(oldRoute);
    if (newRoute is PopupRoute) _popups.add(newRoute);
    if (removed || newRoute is PopupRoute) _publish();
  }
}

final routerProvider = Provider<GoRouter>((ref) {
  var disposed = false;
  ref.onDispose(() => disposed = true);
  final authRepository = ref.watch(authRepositoryProvider);
  // `passwordRecovery` bewusst nicht durchlassen: Ein eingelöster
  // Reset-Code erzeugt eine gültige Sitzung, BEVOR das neue Passwort
  // gesetzt ist. Würde der Router darauf reagieren, läge die Karte
  // mitten im Reset offen und die Nutzerin wäre angemeldet, ohne ihr
  // Passwort zu kennen. Der Login-Screen bleibt deshalb stehen, bis
  // `updateUser` das Passwort wirklich geändert hat — dessen
  // `userUpdated`-Ereignis öffnet die App dann (siehe
  // AuthRepository.resetPasswordWithCode).
  final refresh = _AuthRefresh(
    authRepository.onAuthStateChange.where(
      (state) => state.event != AuthChangeEvent.passwordRecovery,
    ),
  );
  ref.onDispose(refresh.dispose);

  final router = GoRouter(
    initialLocation: '/',
    refreshListenable: refresh,
    redirect: (context, state) {
      final loggedIn = authRepository.currentSession != null;
      final onAuthPage =
          state.matchedLocation == '/login' ||
          state.matchedLocation == '/signup';
      if (!loggedIn) return onAuthPage ? null : '/login';
      // Ein gescannter QR (#502): Wer schon angemeldet ist, landet bei den
      // Buddys; wer erst loginen muss, kommt nach der Anmeldung dort an —
      // der Name bleibt solange liegen, bis ihn `FriendsScreen` holt.
      if (ref.read(inviteProvider) != null &&
          state.matchedLocation != '/friends') {
        return '/friends';
      }
      if (onAuthPage) return '/';
      return null;
    },
    routes: [
      GoRoute(path: '/login', builder: (context, state) => const LoginScreen()),
      // Das Ziel einer Push-Benachrichtigung (#34, `push_routes.dart`):
      // KEINE eigene Seite — der Trail liegt auf der Karte. Die Route
      // stellt den Fokus-Wunsch (die Karte holt ihn beim Aufbau oder
      // sobald der Trail geladen ist) und landet auf der Karte. Als Route
      // statt als Aufruf, weil der Web-Worker die App aus dem Nichts
      // unter `#/trail/<id>` öffnet.
      GoRoute(
        path: '/trail/:id',
        redirect: (context, state) {
          ref.read(mapFocusTrailProvider.notifier).state =
              state.pathParameters['id'];
          return '/';
        },
      ),
      GoRoute(
        path: '/signup',
        builder: (context, state) => const SignupScreen(),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) =>
            AppShell(navigationShell: navigationShell),
        branches: [
          StatefulShellBranch(
            observers: [
              _MapPopupObserver((open) {
                if (disposed) return;
                ref.read(_mapPopupOpenProvider.notifier).state = open;
              }),
            ],
            routes: [
              GoRoute(
                path: '/',
                builder: (context, state) => const MapScreen(),
              ),
            ],
          ),
          // Der Reiter „Trails" steht direkt neben der Karte, weil er
          // dieselben Daten zeigt — nur als Liste.
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/trails',
                builder: (context, state) => const TrailsScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/friends',
                builder: (context, state) => const FriendsScreen(),
                // Der Verlauf mit einem Buddy (#34) als Unterroute: Die
                // Reiterleiste bleibt, und der Weg zurück ist der übliche.
                // Der Schlüssel, damit der nächste Verlauf nicht das
                // Element samt Textfeld des vorigen übernimmt.
                routes: [
                  GoRoute(
                    path: 'chat/:id',
                    builder: (context, state) {
                      final id = state.pathParameters['id'] ?? '';
                      return ConversationScreen(key: ValueKey(id), otherId: id);
                    },
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/profile',
                builder: (context, state) => const ProfileScreen(),
                // Unterrouten des Profil-Tabs statt imperativem
                // Navigator.push — die Tab-Leiste bleibt sichtbar, und
                // laufende Vorgänge überleben den Tab-Wechsel.
                routes: [
                  GoRoute(
                    path: 'avatar',
                    builder: (context, state) => const AvatarEditorScreen(),
                  ),
                  GoRoute(
                    path: 'import',
                    builder: (context, state) => const TrailImportScreen(),
                  ),
                  GoRoute(
                    path: 'rides',
                    builder: (context, state) => const RidesScreen(),
                  ),
                  GoRoute(
                    path: 'still-valid',
                    builder: (context, state) => const StillValidScreen(),
                  ),
                  GoRoute(
                    path: 'merge-proposals',
                    builder: (context, state) => const MergeProposalsScreen(),
                  ),
                  GoRoute(
                    path: 'areas',
                    builder: (context, state) => const AreasScreen(),
                  ),
                  GoRoute(
                    path: 'changelog',
                    builder: (context, state) => const ChangelogScreen(),
                  ),
                  GoRoute(
                    path: 'account',
                    builder: (context, state) => const AccountScreen(),
                  ),
                  GoRoute(
                    path: 'notifications',
                    builder: (context, state) => const NotificationsScreen(),
                  ),
                  GoRoute(
                    path: 'rider',
                    builder: (context, state) => const RiderProfileScreen(),
                  ),
                  GoRoute(
                    path: 'navigation',
                    builder: (context, state) =>
                        const NavigationSettingsScreen(),
                  ),
                  GoRoute(
                    path: 'watch',
                    builder: (context, state) => const WatchShelfScreen(),
                  ),
                  GoRoute(
                    path: 'appearance',
                    builder: (context, state) => const AppearanceScreen(),
                  ),
                  GoRoute(
                    path: 'language',
                    builder: (context, state) => const LanguageScreen(),
                  ),
                  GoRoute(
                    path: 'blocked',
                    builder: (context, state) => const BlockedUsersScreen(),
                  ),
                  GoRoute(
                    path: 'about',
                    builder: (context, state) => const AboutScreen(),
                  ),
                  // „Entwicklung" (#596 H7): nur Dev-App und Web-Vorschau
                  // zeigen die Zeile; die Route steht überall.
                  GoRoute(
                    path: 'dev',
                    builder: (context, state) => const DevScreen(),
                  ),
                  // Die Kurzanleitung (#131). Unter dem Profil, weil sie
                  // dort als Zeile steht; die Leerzustände der anderen
                  // Reiter springen mit `push` hierher.
                  GoRoute(
                    path: 'help',
                    builder: (context, state) => const HelpScreen(),
                  ),
                  // „Entdecken" (#135): alle Funktionen und Tipps.
                  GoRoute(
                    path: 'discover',
                    builder: (context, state) => const DiscoverScreen(),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    ],
  );

  // Die Einladung kann auch unterwegs ankommen: die App läuft schon, und
  // jemand scannt den QR. Beim ersten Aufbau sorgt der Redirect oben dafür,
  // dass Buddys offen ist; hier geht es um jeden Scan danach.
  ref.listen(inviteProvider, (previous, next) {
    if (next != null && next != previous) router.go('/friends');
  });

  return router;
});

class AppShell extends ConsumerWidget {
  const AppShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Zurück nach Hierarchie (#175): Blätter, Dialoge und Unterseiten
    // schließt der Navigator ihres Reiters zuerst; an der Wurzel eines
    // anderen Reiters führt Zurück auf die Karte, erst dort verlässt es
    // die App — und das legt sie in den Hintergrund (`popSystemNavigator`
    // in `MainActivity.kt`), statt sie zu beenden. go_router fragt den
    // Navigator des Reiters VOR diesem hier; was dort noch zu schließen
    // ist, kommt also nie bis hierher.
    final onMap = navigationShell.currentIndex == kMapBranchIndex;
    final reserveBar =
        ref.watch(_mapPopupOpenProvider) ||
        ref.watch(loopPlannerProvider.select((s) => s.open)) ||
        ref.watch(mapPanelInsetProvider) > 0;
    // Die Namenswahl nach einer Anmeldung über einen Anbieter (#422) liegt
    // vor der GANZEN Hülle: keine Reiterleiste, keine Karte, keine Tour.
    return UsernameGate(
      child: PopScope(
        canPop: onMap,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) navigationShell.goBranch(kMapBranchIndex);
        },
        child: Scaffold(
          // Nur auf der Karte liegt die Reiterleiste über dem Kartenbild.
          // Mit Blättern oder Planer endet der Reiter über der Leiste: Sein
          // Navigator und die Blätter dürfen nicht unter ihr bedienbar sein.
          // extendBody bleibt konstant: Umschalten baut Flutters zusätzliche
          // Layout-Hülle um und hängt den Navigator samt Semantikbaum um.
          // Der Builder unten reserviert stattdessen den Platz der Leiste.
          extendBody: true,
          // Die Tastatur ÜBERLAGERT, sie schiebt nicht (PilzBuddy #397).
          //
          // Ab Werk schrumpft ein Scaffold seinen Body um `viewInsets.bottom`.
          // Hier heißt das: Karte, Knopfspalte UND die Reiterleiste wandern
          // hoch, sobald irgendwo ein Textfeld den Fokus bekommt — obwohl in
          // dieser Hülle gar kein Eingabefeld liegt. Die Felder stecken alle
          // in eigenen Routen (Blätter, Dialoge), und die rechnen ihr
          // `viewInsets` selbst ein; ein Reiter mit eigenem Scaffold weicht
          // weiter aus.
          //
          // Der eigentliche Anlass ist der seltene Fall aus dem Feld: Bleibt
          // das Inset nach dem Schließen der Tastatur stehen, schrumpft der
          // Scaffold WEITER — und was man dann sieht, ist das untere Drittel
          // in `colorScheme.surface`, also weiß. Diese Zeile nimmt dem
          // hängenden Inset die sichtbare Wirkung, und zwar strukturell: Was
          // nicht schrumpft, kann keinen Streifen hinterlassen.
          resizeToAvoidBottomInset: false,
          // Und weil sie nicht ausweicht, liegt ihr Body schon eine
          // Leistenhöhe über dem Rand — ein Reiter-Scaffold darf nur um den
          // Rest der Tastatur schrumpfen.
          // Der Ausgangskorb (#30) hört in der Hülle, nicht in einem Reiter
          // — der Browser startet nach dem Neuladen auf dem Reiter der URL.
          body: OutboxTrigger(
            child: AirtimeSyncTrigger(
              child: Builder(
                builder: (context) {
                  final media = MediaQuery.of(context);
                  final bottom = !onMap || reserveBar
                      ? media.padding.bottom
                      : 0.0;
                  return Padding(
                    padding: EdgeInsets.only(bottom: bottom),
                    child: MediaQuery(
                      data: media.copyWith(
                        padding: media.padding.copyWith(
                          bottom: media.padding.bottom - bottom,
                        ),
                      ),
                      child: KeyboardInsetBelowBar(child: navigationShell),
                    ),
                  );
                },
              ),
            ),
          ),
          // Im Bild-im-Bild (#232, 9.6) ist die App nur noch Karte: keine
          // Reiterleiste, die das kleine Fenster zur Hälfte füllte. Und
          // solange navigiert wird, ist die Karte Vollbild (#312, Design 13):
          // Die Leiste käme unter das Routenband, und wer fährt, wechselt
          // keinen Reiter — „Beenden" bringt sie zurück.
          bottomNavigationBar:
              ref.watch(pipModeProvider) ||
                  ref.watch(navigationProvider) != null
              ? null
              : CoachAnchor(
                  id: NavCoach.bar,
                  child: NavigationBar(
                    backgroundColor: onMap
                        ? AppPalette.of(context).ground.withValues(alpha: 0.86)
                        : null,
                    selectedIndex: navigationShell.currentIndex,
                    onDestinationSelected: (index) => navigationShell.goBranch(
                      index,
                      initialLocation: index == navigationShell.currentIndex,
                    ),
                    // Die Anker der Karten-Tour (#132): Sie nennt die Bereiche zum
                    // Schluss, der Ring liegt je Bereich.
                    destinations: [
                      CoachAnchor(
                        id: NavCoach.map,
                        child: NavigationDestination(
                          icon: const Icon(Icons.map_outlined),
                          selectedIcon: const Icon(Icons.map),
                          label: context.l10n.tabMap,
                        ),
                      ),
                      CoachAnchor(
                        id: NavCoach.trails,
                        child: NavigationDestination(
                          icon: const Icon(Icons.route_outlined),
                          selectedIcon: const Icon(Icons.route),
                          label: context.l10n.tabTrails,
                        ),
                      ),
                      CoachAnchor(
                        id: NavCoach.buddys,
                        child: NavigationDestination(
                          icon: const BuddysNavIcon(selected: false),
                          selectedIcon: const BuddysNavIcon(selected: true),
                          label: context.l10n.tabBuddys,
                        ),
                      ),
                      CoachAnchor(
                        id: NavCoach.profile,
                        child: NavigationDestination(
                          icon: const ProfileNavIcon(selected: false),
                          selectedIcon: const ProfileNavIcon(selected: true),
                          label: context.l10n.tabProfile,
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

/// Das Symbol des Reiters „Profil" — mit der Zahl der Fahrten, die in
/// dieser Sitzung von der Uhr kamen und noch niemand in „Meine Fahrten"
/// gesehen hat (#677), wie die Nachrichten am Reiter „Buddys".
class ProfileNavIcon extends ConsumerWidget {
  const ProfileNavIcon({super.key, required this.selected});

  final bool selected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unseen = ref.watch(newWatchRidesProvider).unseen;
    final icon = Icon(selected ? Icons.person : Icons.person_outline);
    if (unseen == 0) return icon;
    return Badge(
      key: const Key('profile-new-rides-badge'),
      label: Text('$unseen'),
      child: icon,
    );
  }
}

/// Das Symbol des Reiters „Buddys" — mit der Zahl ungelesener Nachrichten
/// (#34). Zugleich die Stelle, an der die Nachrichten schon beim Start
/// geholt werden; eine Zeile je Nachricht aus 30 Tagen, und ohne sie gäbe
/// es die Zahl nicht.
class BuddysNavIcon extends ConsumerWidget {
  const BuddysNavIcon({super.key, required this.selected});

  final bool selected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unread = ref
        .watch(unreadMessagesProvider)
        .values
        .fold(0, (a, b) => a + b);
    final icon = Icon(selected ? Icons.group : Icons.group_outlined);
    if (unread == 0) return icon;
    return Badge(
      key: const Key('buddys-unread-badge'),
      label: Text('$unread'),
      child: icon,
    );
  }
}
