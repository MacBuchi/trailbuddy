import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:supabase_flutter/supabase_flutter.dart' show AuthException;
import 'package:url_launcher/url_launcher.dart';

import '../garmin/new_watch_rides.dart';
import '../../l10n/l10n.dart';
import '../../core/app_colors.dart';
import '../../core/app_distribution.dart';
import '../../core/app_info.dart';
import '../../core/app_theme.dart';
import '../../core/errors.dart';
import '../../core/update_check.dart';
import '../../core/widgets/form_notice.dart';
import '../../core/widgets/info_button.dart';
import '../../core/widgets/letter_avatar.dart';
import '../../core/widgets/rider_avatar.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/password_field.dart';
import '../../data/auth_repository.dart' show SignInProvider;
import '../../data/providers.dart';
import '../auth/provider_buttons.dart' show SignInProviderLook;
import '../coach/coach.dart';
import '../feedback/feedback_dialog.dart';
import '../help/tab_tours.dart' show ProfileCoach;
import '../highlights/highlight_sheet.dart' show unseenHighlightCountProvider;
import '../../models/avatar_config.dart';
import '../../models/friendship.dart' show BlockedUser;
import '../friends/friend_providers.dart';
import '../offline_areas/area_providers.dart' show storedAreasProvider;
import '../offline_areas/area_store.dart' show visibleAreas;
import '../offline_areas/height_tiles.dart' show kHeightsAttribution;
import '../rides/airtime_providers.dart' show airtimeShareProvider;
import '../rides/ride_providers.dart'
    show
        rideRecordingAvailableProvider,
        ridesProvider,
        sensorLogAvailableProvider,
        sensorLogProvider,
        voiceCuesAvailableProvider,
        voiceCuesProvider;
import '../../core/geo.dart' show formatMeters;
import '../routing/nav_providers.dart'
    show
        kNavLeaveChoices,
        kNavReplanOfferChoices,
        navLeaveDistanceProvider,
        navReplanOfferDistanceProvider;
import '../routing/ride_calibration.dart';
import '../routing/ride_calibrator.dart';
import '../routing/route_profile.dart';
import '../trails/merge_proposal_card.dart' show mergeProposalsProvider;
import '../trails/trail_providers.dart'
    show stillValidQuestionsProvider, trailCacheProvider, trailsProvider;
import '../nearby/nearby_widgets.dart' show NearbySection;
import '../garmin/watch_shelf.dart' show watchShelfProvider;
import '../garmin/watch_shelf_actions.dart' show watchShelfAvailableProvider;
import '../map/host_requests.dart' show devToolsVisibleProvider;
import 'account_dialogs.dart';
import 'avatar_editor_screen.dart';
import 'profile_providers.dart';
import 'push_providers.dart';

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  late final VoidCallback _unregisterAvatarScene;

  @override
  void initState() {
    super.initState();
    _unregisterAvatarScene = ref.read(coachRegistryProvider).registerScene(
      ProfileCoach.avatarEditor,
      () async {
        if (!mounted) return () {};
        final router = GoRouter.of(context);
        router.go(avatarEditorPath);
        return () {
          if (router.routerDelegate.currentConfiguration.uri.path ==
              avatarEditorPath) {
            router.go('/profile');
          }
        };
      },
    );
  }

  @override
  void dispose() {
    _unregisterAvatarScene();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final profileAsync = ref.watch(myProfileProvider);
    final profile = profileAsync.valueOrNull;
    final palette = AppPalette.of(context);
    final theme = Theme.of(context);
    final version = ref.watch(appVersionProvider).valueOrNull;
    final areas = ref.watch(storedAreasProvider).valueOrNull;
    final push = ref.watch(pushEnabledProvider);
    final mode = ref.watch(appearanceProvider);
    final stillValid = ref.watch(stillValidQuestionsProvider).length;
    final proposals = ref.watch(mergeProposalsProvider).length;
    final blockedCount = ref.watch(blocksProvider).valueOrNull?.length ?? 0;
    final l = context.l10n;

    return Scaffold(
      appBar: AppBar(
        actions: [
          IconButton(
            // Nach dem Abmelden leitet der Router sofort auf /login um —
            // alles, was danach noch `ref` bräuchte, gehört VOR diesen
            // Aufruf.
            onPressed: () async {
              // Eine laufende Tour endet mit dem Konto (#135): Ihre Anker
              // verschwinden, und die Überlagerung läge sonst über dem Login.
              ref.read(coachProvider.notifier).finish();
              // Die Kopie des Netzes (#32) gehört dem Konto, nicht dem
              // Gerät — sie geht mit. Der Ausgangskorb bleibt: Er trägt
              // Originale und ist an die Konto-Kennung gebunden.
              await ref.read(trailCacheProvider).clear();
              await ref.read(authRepositoryProvider).signOut();
            },
            icon: const Icon(Icons.logout),
            tooltip: l.profileSignOut,
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: CoachAnchor(
        id: ProfileCoach.list,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          children: [
            if (profile != null) ...[
              _ProfileHeader(
                username: profile.username,
                avatar: profile.avatar,
              ),
              const SizedBox(height: 16),
              Divider(height: 1, color: palette.line),
              const SizedBox(height: 16),
            ] else if (profileAsync.isLoading)
              const Padding(
                padding: EdgeInsets.all(16),
                child: CenteredTrailLoader(),
              ),
            _ProfileRow(
              id: 'import',
              icon: Icons.file_download_outlined,
              title: l.profileImportTitle,
              value: l.profileImportValue,
              onTap: () => context.push('/profile/import'),
            ),
            _ProfileRow(
              id: 'rides',
              icon: Icons.directions_bike,
              title: l.profileRidesTitle,
              value: l.profileRidesValue,
              // Neue Fahrten von der Uhr in dieser Sitzung (#677).
              badge: ref.watch(newWatchRidesProvider).unseen,
              onTap: () => context.push('/profile/rides'),
            ),
            // #119: eigene Angaben, die älter als 30 Tage sind — nur, wenn
            // es welche gibt; dann sagt der Zähler, wie viele.
            if (stillValid > 0)
              _ProfileRow(
                id: 'still-valid',
                icon: Icons.fact_check_outlined,
                title: l.profileStillValidTitle,
                value: l.profileStillValidValue(stillValid),
                onTap: () => context.push('/profile/still-valid'),
              ),
            // #107: „Sind das dieselben?" — nur, wenn es etwas zu prüfen gibt.
            if (proposals > 0)
              _ProfileRow(
                id: 'merge-proposals',
                icon: Icons.merge_type,
                title: l.profileMergeTitle,
                value: l.profileMergeValue(proposals),
                onTap: () => context.push('/profile/merge-proposals'),
              ),
            _ProfileRow(
              id: 'areas',
              icon: Icons.map_outlined,
              title: l.profileAreasTitle,
              value: switch (areas == null
                  ? null
                  : visibleAreas(areas).length) {
                null || 0 => l.profileAreasValue,
                final n => l.profileAreasValueCount(n),
              },
              onTap: () => context.push('/profile/areas'),
            ),
            _ProfileRow(
              id: 'notifications',
              icon: Icons.notifications_outlined,
              title: l.profileNotificationsTitle,
              value: push ? l.profileOn : l.profileOff,
              onTap: () => context.push('/profile/notifications'),
            ),
            _ProfileRow(
              id: 'rider',
              icon: Icons.pedal_bike_outlined,
              title: l.profileRiderTitle,
              value: ref.watch(riderProfileProvider).label(l),
              onTap: () => context.push('/profile/rider'),
            ),
            _ProfileRow(
              id: 'navigation',
              icon: Icons.alt_route,
              title: l.profileNavigationTitle,
              value: l.profileNavigationValue(
                formatMeters(
                  ref.watch(navReplanOfferDistanceProvider).toDouble(),
                ),
                navLeaveLabel(l, ref.watch(navLeaveDistanceProvider)),
              ),
              onTap: () => context.push('/profile/navigation'),
            ),
            // Die Ablage auf der Uhr (#515) — nur mit einer Garmin-Uhr.
            if (ref.watch(watchShelfAvailableProvider))
              _ProfileRow(
                id: 'watch',
                icon: Icons.watch_outlined,
                title: l.profileWatchTitle,
                value: l.profileWatchValue(
                  ref.watch(watchShelfProvider).shown.length,
                ),
                onTap: () => context.push('/profile/watch'),
              ),
            _ProfileRow(
              id: 'appearance',
              icon: Icons.contrast,
              title: l.profileAppearanceTitle,
              value: switch (mode) {
                ThemeMode.light => l.profileAppearanceLight,
                ThemeMode.dark => l.profileAppearanceDark,
                ThemeMode.system =>
                  theme.brightness == Brightness.dark
                      ? l.profileAppearanceSystemDark
                      : l.profileAppearanceSystemLight,
              },
              onTap: () => context.push('/profile/appearance'),
            ),
            _ProfileRow(
              id: 'language',
              icon: Icons.translate,
              title: l.profileLanguageTitle,
              value: switch (ref.watch(languageProvider)) {
                AppLanguage.system => l.profileLanguageSystemValue(
                  languageName(Localizations.localeOf(context)),
                ),
                final chosen => languageName(chosen.locale!),
              },
              onTap: () => context.push('/profile/language'),
            ),
            // Blockierte (#584) — nur, wenn es welche gibt; der Weg hierher
            // steht in der Rückfrage vor dem Blockieren.
            if (blockedCount > 0)
              _ProfileRow(
                id: 'blocked',
                icon: Icons.block,
                title: l.safetyBlockedTitle,
                value: l.safetyBlockedSubtitle(blockedCount),
                onTap: () => context.push('/profile/blocked'),
              ),
            _ProfileRow(
              id: 'account',
              icon: Icons.person_outline,
              title: l.profileAccountTitle,
              value: l.profileAccountValue,
              onTap: () => context.push('/profile/account'),
            ),
            // „Entdecken" (#135): alles, was TrailBuddy kann, mit Neu-Punkt.
            _ProfileRow(
              id: 'discover',
              icon: Icons.lightbulb_outline,
              title: l.profileDiscoverTitle,
              value: l.profileDiscoverValue,
              badge: ref.watch(unseenHighlightCountProvider),
              onTap: () => context.push('/profile/discover'),
            ),
            // Über „Über TrailBuddy" (#131): Wer eine Erklärung sucht, landet
            // hier eher als in den Rechtstexten darunter.
            _ProfileRow(
              id: 'help',
              icon: Icons.help_outline,
              title: l.profileHelpTitle,
              value: l.profileHelpValue,
              onTap: () => context.push('/profile/help'),
            ),
            _ProfileRow(
              id: 'about',
              icon: Icons.info_outline,
              title: l.profileAboutTitle,
              value: l.profileAboutValue,
              onTap: () => context.push('/profile/about'),
            ),
            // Messwerkzeuge (#596 H7) — nur Dev-App und Web-Vorschau.
            if (ref.watch(devToolsVisibleProvider))
              _ProfileRow(
                id: 'dev',
                icon: Icons.developer_mode,
                title: l.profileDevTitle,
                value: l.profileDevValue,
                onTap: () => context.push('/profile/dev'),
              ),
            const SizedBox(height: 24),
            Text(
              '${version == null ? '' : 'v$version · '}'
              '${l.profileFooterMapData}',
              key: const ValueKey('profile-footer'),
              style: AppFonts.numbers(
                theme.textTheme.bodySmall,
              ).copyWith(color: palette.muted),
            ),
          ],
        ),
      ),
    );
  }
}

/// Kopf des Profils (Design 1l): Avatar, Name, drei Zahlen — gezählt
/// aus dem, was die App ohnehin geladen hat; eine fehlende Zahl fällt
/// weg, statt als 0 dazustehen.
class _ProfileHeader extends ConsumerWidget {
  const _ProfileHeader({required this.username, required this.avatar});

  final String username;
  final AvatarConfig? avatar;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    final uid = ref.watch(currentUserIdProvider) ?? '';
    final trails = ref.watch(trailsProvider).valueOrNull;
    final friendships = ref.watch(friendshipsProvider).valueOrNull;
    final rides = ref.watch(rideRecordingAvailableProvider)
        ? ref.watch(ridesProvider).valueOrNull
        : null;
    final l = context.l10n;
    final stats = [
      if (trails != null)
        l.profileStatTrails(
          trails
              .where(
                (t) => t.pending || t.recordings.any((r) => r.userId == uid),
              )
              .length,
        ),
      if (friendships != null)
        l.profileStatBuddys(friendships.where((f) => f.isAccepted).length),
      if (rides != null) l.profileStatRides(rides.length),
    ];
    return Row(
      children: [
        RiderAvatar(name: username, config: avatar, size: 64),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Versalien wie die Titel — der Bildschirmleser bekommt den
              // Namen, wie er geschrieben ist.
              Semantics(
                label: username,
                excludeSemantics: true,
                child: Text(
                  username.toUpperCase(),
                  key: const ValueKey('profile-name'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              if (stats.isNotEmpty)
                Text(
                  stats.join(' · '),
                  key: const ValueKey('profile-stats'),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: palette.muted,
                  ),
                ),
              CoachAnchor(
                id: ProfileCoach.avatarEdit,
                child: TextButton.icon(
                  style: TextButton.styleFrom(minimumSize: const Size(44, 44)),
                  onPressed: () => context.push(avatarEditorPath),
                  icon: const Icon(Icons.face_retouching_natural_outlined),
                  label: Text(l.avatarEdit),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Eine Zeile des Profils als Karte: Symbol auf eigener Fläche, Titel,
/// darunter der aktuelle Wert, rechts der Pfeil (Design 1l).
class _ProfileRow extends StatelessWidget {
  const _ProfileRow({
    required this.id,
    required this.icon,
    required this.title,
    required this.value,
    required this.onTap,
    this.badge = 0,
  });

  /// Der Neu-Punkt (#135): wie viele Einträge noch nicht angesehen sind.
  final int badge;
  final String id;
  final IconData icon;
  final String title;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    // Jede Zeile ist ein Anker der Vorführungen (#135), aus ihrer Kennung.
    return CoachAnchor(
      id: ProfileCoach.row(id),
      child: Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Material(
          key: ValueKey('profile-$id'),
          color: palette.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: palette.line),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 8, 12),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: palette.surface2,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(icon, size: 22, color: palette.accentText),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          value,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: palette.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (badge > 0)
                    Container(
                      key: ValueKey('profile-$id-badge'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.brand,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        '$badge',
                        style: AppFonts.numbers(
                          theme.textTheme.labelSmall,
                        ).copyWith(color: AppColors.onBrand),
                      ),
                    ),
                  Icon(Icons.chevron_right, color: palette.muted),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Unterseite des Profils: Titel oben, Inhalt als Liste.
class _ProfilePage extends StatelessWidget {
  const _ProfilePage({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title)),
    body: ListView(padding: const EdgeInsets.all(16), children: children),
  );
}

/// „Konto": Name, E-Mail, Passwort, andere Geräte — und ganz unten,
/// abgesetzt, das Löschen.
class AccountScreen extends ConsumerWidget {
  const AccountScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(myProfileProvider).valueOrNull;
    ref.watch(authStateProvider);
    final external = ref.watch(authRepositoryProvider).externalProvider;
    return _ProfilePage(
      title: context.l10n.profileAccountTitle,
      children: [
        ChangeUsernameTile(username: profile?.username),
        // Ein Konto über Google & Co. (#398) hat kein Passwort — beide
        // Dialoge verlangen das aktuelle und kämen nie durch.
        if (external != null)
          _ExternalProviderTile(provider: external)
        else ...[
          const ChangeEmailTile(),
          const _ChangePasswordTile(),
        ],
        const SignOutOtherDevicesTile(),
        const Divider(height: 40),
        _DeleteAccountTile(username: profile?.username),
      ],
    );
  }
}

class NotificationsScreen extends StatelessWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context) => _ProfilePage(
    title: context.l10n.profileNotificationsTitle,
    children: const [
      _PushSection(),
      Divider(height: 32),
      // Buddy in der Nähe (#526): auch eine Meldung, deshalb hier.
      NearbySection(),
    ],
  );
}

class AppearanceScreen extends StatelessWidget {
  const AppearanceScreen({super.key});

  @override
  Widget build(BuildContext context) => _ProfilePage(
    title: context.l10n.profileAppearanceTitle,
    children: const [_AppearanceSection()],
  );
}

class LanguageScreen extends StatelessWidget {
  const LanguageScreen({super.key});

  @override
  Widget build(BuildContext context) => _ProfilePage(
    title: context.l10n.profileLanguageTitle,
    children: const [_LanguageSection()],
  );
}

/// Wen ich blockiert habe (#584) — mit „Freigeben". Die Verbindung kommt
/// dadurch nicht zurück, dafür braucht es eine neue Anfrage.
class BlockedUsersScreen extends StatelessWidget {
  const BlockedUsersScreen({super.key});

  @override
  Widget build(BuildContext context) => _ProfilePage(
    title: context.l10n.safetyBlockedTitle,
    children: const [_BlockedUsersSection()],
  );
}

class _BlockedUsersSection extends ConsumerWidget {
  const _BlockedUsersSection();

  Future<void> _unblock(
    BuildContext context,
    WidgetRef ref,
    BlockedUser user,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final l = context.l10n;
    try {
      await ref.read(blocksProvider.notifier).unblock(user.id);
      messenger.showSnackBar(
        SnackBar(content: Text(l.safetyUnblocked(user.username))),
      );
    } catch (e, s) {
      logError('Freigeben', e, s);
      messenger.showSnackBar(SnackBar(content: Text(friendlyError(l, e))));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    final async = ref.watch(blocksProvider);
    final blocked = async.valueOrNull ?? const <BlockedUser>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l.safetyBlockedIntro,
          style: theme.textTheme.bodyMedium?.copyWith(color: palette.muted),
        ),
        const SizedBox(height: 12),
        if (async.hasError && blocked.isEmpty)
          Text(friendlyError(l, async.error!))
        else if (async.isLoading && blocked.isEmpty)
          const Center(child: CircularProgressIndicator())
        else if (blocked.isEmpty)
          Text(l.safetyBlockedEmpty)
        else
          for (final user in blocked)
            ListTile(
              key: ValueKey('blocked-${user.id}'),
              contentPadding: EdgeInsets.zero,
              leading: LetterAvatar(name: user.username, colorKey: user.id),
              title: Text(user.username),
              trailing: OutlinedButton(
                onPressed: () => _unblock(context, ref, user),
                child: Text(l.safetyUnblock),
              ),
            ),
      ],
    );
  }
}

class RiderProfileScreen extends StatelessWidget {
  const RiderProfileScreen({super.key});

  @override
  Widget build(BuildContext context) => _ProfilePage(
    title: context.l10n.profileRiderTitle,
    children: const [_RiderProfileSection()],
  );
}

/// Die Schwellen der Navigation (#464): ab wann „Route umplanen" steht
/// und ab wann die Navigation von selbst endet — dazu die Ansagen (#525).
class NavigationSettingsScreen extends StatelessWidget {
  const NavigationSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) => _ProfilePage(
    title: context.l10n.profileNavigationTitle,
    children: const [_NavigationSection()],
  );
}

/// „500 m", „2 km" oder „nie".
String navLeaveLabel(AppLocalizations l, int meters) =>
    meters <= 0 ? l.navSettingsNever : formatMeters(meters.toDouble());

class _NavigationSection extends ConsumerWidget {
  const _NavigationSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final text = Theme.of(context).textTheme;
    final replan = ref.watch(navReplanOfferDistanceProvider);
    final leave = ref.watch(navLeaveDistanceProvider);
    // Ein Ende unter der Schwelle fürs Umplanen hieße: Der Knopf käme nie.
    bool leaveAllowed(int m) => m <= 0 || m > replan;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l.navSettingsReplanTitle, style: text.titleSmall),
        const SizedBox(height: 4),
        Text(l.navSettingsReplanText, style: text.bodySmall),
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          child: SegmentedButton<int>(
            key: const ValueKey('nav-replan-offer'),
            showSelectedIcon: false,
            segments: [
              for (final m in kNavReplanOfferChoices)
                ButtonSegment(
                  value: m,
                  label: FittedBox(child: Text(formatMeters(m.toDouble()))),
                ),
            ],
            selected: {replan},
            onSelectionChanged: (s) {
              final m = s.single;
              ref.read(navReplanOfferDistanceProvider.notifier).set(m);
              if (leave > 0 && leave <= m) {
                ref
                    .read(navLeaveDistanceProvider.notifier)
                    .set(kNavLeaveChoices.firstWhere((c) => c <= 0 || c > m));
              }
            },
          ),
        ),
        const SizedBox(height: 24),
        Text(l.navSettingsLeaveTitle, style: text.titleSmall),
        const SizedBox(height: 4),
        Text(l.navSettingsLeaveText, style: text.bodySmall),
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          child: SegmentedButton<int>(
            key: const ValueKey('nav-leave'),
            showSelectedIcon: false,
            segments: [
              for (final m in kNavLeaveChoices)
                ButtonSegment(
                  value: m,
                  enabled: leaveAllowed(m),
                  label: FittedBox(child: Text(navLeaveLabel(l, m))),
                ),
            ],
            selected: {leave},
            onSelectionChanged: (s) =>
                ref.read(navLeaveDistanceProvider.notifier).set(s.single),
          ),
        ),
        // Ansagen übers Ohr (#525) — auch für die freie Fahrt, deshalb
        // hier und nicht nur im Start der Navigation.
        if (ref.watch(voiceCuesAvailableProvider)) ...[
          const SizedBox(height: 24),
          SwitchListTile(
            key: const ValueKey('nav-voice-setting'),
            contentPadding: EdgeInsets.zero,
            title: Text(l.navSettingsVoiceTitle, style: text.titleSmall),
            subtitle: Text(l.navSettingsVoiceText, style: text.bodySmall),
            value: ref.watch(voiceCuesProvider),
            onChanged: (v) => ref.read(voiceCuesProvider.notifier).set(v),
          ),
        ],
      ],
    );
  }
}

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) => _ProfilePage(
    title: context.l10n.profileAboutTitle,
    children: const [_AboutSection()],
  );
}

/// Statt „E-Mail ändern" und „Passwort ändern": über welchen Anbieter
/// das Konto läuft, die Adresse, und wie man zusätzlich zu einem
/// Passwort kommt (der Reset-Code geht an jede Adresse eines Kontos).
class _ExternalProviderTile extends ConsumerWidget {
  const _ExternalProviderTile({required this.provider});

  final SignInProvider provider;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final email = ref.watch(authRepositoryProvider).currentEmail;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: SvgPicture.asset(
        provider.asset,
        width: 24,
        height: 24,
        colorFilter: provider.monochrome
            ? ColorFilter.mode(
                Theme.of(context).colorScheme.onSurface,
                BlendMode.srcIn,
              )
            : null,
      ),
      title: Text(l.accountProviderTitle(provider.label)),
      subtitle: Text(
        [?email, l.accountProviderSubtitle(provider.label)].join('\n'),
      ),
      isThreeLine: email != null,
    );
  }
}

/// Passwort ändern für Angemeldete. Der Reset-Flow auf dem Login-Screen
/// hilft nur, wer ausgesperrt ist — wer drin ist, braucht diesen Weg.
class _ChangePasswordTile extends ConsumerWidget {
  const _ChangePasswordTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.lock_outline),
      title: Text(context.l10n.accountPasswordTitle),
      subtitle: Text(context.l10n.accountPasswordSubtitle),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => showDialog<void>(
        context: context,
        builder: (_) => const _ChangePasswordDialog(),
      ),
    );
  }
}

class _ChangePasswordDialog extends ConsumerStatefulWidget {
  const _ChangePasswordDialog();

  @override
  ConsumerState<_ChangePasswordDialog> createState() =>
      _ChangePasswordDialogState();
}

class _ChangePasswordDialogState extends ConsumerState<_ChangePasswordDialog> {
  final _currentController = TextEditingController();
  final _newController = TextEditingController();
  final _repeatController = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _currentController.dispose();
    _newController.dispose();
    _repeatController.dispose();
    super.dispose();
  }

  bool get _canSave =>
      _currentController.text.isNotEmpty &&
      _newController.text.length >= minPasswordLength &&
      _newController.text == _repeatController.text;

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final l = context.l10n;
    try {
      await ref
          .read(authRepositoryProvider)
          .changePassword(
            currentPassword: _currentController.text,
            newPassword: _newController.text,
          );
      if (!mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(l.accountPasswordChanged)));
    } on AuthException catch (e) {
      if (mounted) setState(() => _error = changePasswordErrorMessage(l, e));
    } catch (e, stackTrace) {
      logError('Passwort ändern', e, stackTrace);
      if (mounted) setState(() => _error = friendlyError(l, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return AlertDialog(
      title: Text(l.accountPasswordTitle),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PasswordField(
              controller: _currentController,
              label: l.accountCurrentPassword,
              textInputAction: TextInputAction.next,
              autofocus: true,
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            PasswordField(
              controller: _newController,
              label: l.accountPasswordNew(minPasswordLength),
              textInputAction: TextInputAction.next,
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            PasswordField(
              controller: _repeatController,
              label: l.accountPasswordRepeat,
              onSubmitted: (_) => (_canSave && !_busy) ? _save() : null,
              onChanged: (_) => setState(() {}),
            ),
            PasswordMatchHint(
              password: _newController.text,
              repeated: _repeatController.text,
            ),
            if (_error != null) ...[
              const SizedBox(height: 16),
              FormNotice(message: _error!, tone: NoticeTone.error),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: Text(l.commonCancel),
        ),
        FilledButton(
          onPressed: (!_canSave || _busy) ? null : _save,
          child: _busy
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(l.commonSave),
        ),
      ],
    );
  }
}

/// Konto endgültig löschen — bewusst ganz unten und optisch abgesetzt.
class _DeleteAccountTile extends ConsumerWidget {
  const _DeleteAccountTile({required this.username});

  final String? username;

  Future<void> _confirmAndDelete(BuildContext context, WidgetRef ref) async {
    final name = username;
    if (name == null) return;
    final confirmed =
        await showDialog<bool>(
          context: context,
          builder: (context) => _DeleteAccountDialog(username: name),
        ) ??
        false;
    if (!confirmed || !context.mounted) return;

    try {
      await ref.read(trailCacheProvider).clear();
      await ref.read(authRepositoryProvider).deleteAccount();
      // Der Router schickt nach dem Abmelden automatisch auf /login.
    } catch (e, stackTrace) {
      logError('Konto löschen', e, stackTrace);
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(friendlyError(context.l10n, e))));
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final error = Theme.of(context).colorScheme.error;
    final l = context.l10n;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      dense: true,
      leading: Icon(Icons.no_accounts_outlined, color: error),
      title: Text(l.accountDeleteTitle, style: TextStyle(color: error)),
      subtitle: Text(l.accountDeleteSubtitle),
      // Ohne geladenes Profil fehlt der Benutzername für die Bestätigung.
      enabled: username != null,
      onTap: () => _confirmAndDelete(context, ref),
    );
  }
}

/// Bestätigung durch Abtippen des Benutzernamens. Ein Ja/Nein-Dialog wäre
/// für eine unwiderrufliche Aktion zu leicht versehentlich zu treffen.
class _DeleteAccountDialog extends StatefulWidget {
  const _DeleteAccountDialog({required this.username});

  final String username;

  @override
  State<_DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends State<_DeleteAccountDialog> {
  final _controller = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  bool get _matches => _controller.text.trim() == widget.username;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return AlertDialog(
      title: Text(l.accountDeleteDialogTitle),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l.accountDeleteWhat),
            const SizedBox(height: 12),
            Text(l.accountDeleteBuddys),
            const SizedBox(height: 12),
            Text(
              l.accountDeleteFeedback,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 16),
            Text(l.accountDeleteTypeName(widget.username)),
            const SizedBox(height: 8),
            TextField(
              controller: _controller,
              autofocus: true,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(
                labelText: l.accountUsernameLabel,
                border: const OutlineInputBorder(),
              ),
              onChanged: (_) => setState(() {}),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
          child: Text(l.commonCancel),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
          onPressed: (!_matches || _busy)
              ? null
              : () {
                  setState(() => _busy = true);
                  Navigator.of(context).pop(true);
                },
          child: Text(l.accountDeleteConfirm),
        ),
      ],
    );
  }
}

/// „Erscheinungsbild": wie das System, hell oder dunkel. Gerätelokal —
/// das Zweitgerät darf anders aussehen.
class _AppearanceSection extends ConsumerWidget {
  const _AppearanceSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(appearanceProvider);
    final l = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: double.infinity,
          child: SegmentedButton<ThemeMode>(
            key: const ValueKey('appearance'),
            showSelectedIcon: false,
            segments: [
              ButtonSegment(
                value: ThemeMode.system,
                icon: const Icon(Icons.brightness_auto_outlined),
                label: Text(l.profileAppearanceSystem),
              ),
              ButtonSegment(
                value: ThemeMode.light,
                icon: const Icon(Icons.light_mode_outlined),
                label: Text(l.profileAppearanceLight),
              ),
              ButtonSegment(
                value: ThemeMode.dark,
                icon: const Icon(Icons.dark_mode_outlined),
                label: Text(l.profileAppearanceDark),
              ),
            ],
            selected: {mode},
            onSelectionChanged: (s) =>
                ref.read(appearanceProvider.notifier).set(s.single),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          l.profileAppearanceDeviceOnly,
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }
}

/// „Sprache" (#209): wie das Gerät, Deutsch oder Englisch. Gerätelokal
/// wie das Erscheinungsbild; der Dienst liest dieselbe Einstellung.
class _LanguageSection extends ConsumerWidget {
  const _LanguageSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final language = ref.watch(languageProvider);
    final l = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: double.infinity,
          child: SegmentedButton<AppLanguage>(
            key: const ValueKey('language'),
            showSelectedIcon: false,
            segments: [
              for (final option in AppLanguage.values)
                ButtonSegment(
                  value: option,
                  label: Text(
                    option.locale == null
                        ? l.profileLanguageSystem
                        : languageName(option.locale!),
                  ),
                ),
            ],
            selected: {language},
            onSelectionChanged: (s) =>
                ref.read(languageProvider.notifier).set(s.single),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          l.profileLanguageNote,
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }
}

/// Das Fahrerprofil (Konzept-Routing 2.1): Bio-Bike oder E-Bike, mit
/// den Zahlen, die es ändert — und nur denen. Gerätelokal; die
/// Routenplanung liest es, jede Fahrt merkt es sich beim Start.
class _RiderProfileSection extends ConsumerStatefulWidget {
  const _RiderProfileSection();

  @override
  ConsumerState<_RiderProfileSection> createState() =>
      _RiderProfileSectionState();
}

class _RiderProfileSectionState extends ConsumerState<_RiderProfileSection> {
  bool _learning = false;

  /// Aus den eigenen Fahrten lernen (Schritt 6) — auf Knopfdruck, mit
  /// einem Satz danach, der sagt, was gezählt hat.
  Future<void> _learn() async {
    final messenger = ScaffoldMessenger.of(context);
    final l10n = context.l10n;
    setState(() => _learning = true);
    String text;
    try {
      text = learnResultText(
        l10n,
        await ref.read(riderCalibrationsProvider.notifier).learn(),
      );
    } catch (e, s) {
      logError('Aus Fahrten lernen', e, s);
      text = l10n.importLearnFailed;
    } finally {
      if (mounted) setState(() => _learning = false);
    }
    if (!mounted) return;
    messenger.showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(riderProfileProvider);
    final text = Theme.of(context).textTheme;
    final calibrations = ref.watch(riderCalibrationsProvider);
    final params = ref.watch(calibratedRiderProvider(profile));
    final cal = calibrations.of(profile);
    final l = context.l10n;
    String learned(double? v) => v == null ? '' : l.riderProfileLearnedMark;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: double.infinity,
          child: SegmentedButton<RiderProfile>(
            key: const ValueKey('rider-profile'),
            showSelectedIcon: false,
            segments: [
              ButtonSegment(
                value: RiderProfile.bio,
                icon: const Icon(Icons.pedal_bike_outlined),
                label: Text(RiderProfile.bio.label(l)),
              ),
              ButtonSegment(
                value: RiderProfile.ebike,
                icon: const Icon(Icons.electric_bike_outlined),
                label: Text(RiderProfile.ebike.label(l)),
              ),
            ],
            selected: {profile},
            onSelectionChanged: (s) =>
                ref.read(riderProfileProvider.notifier).set(s.single),
          ),
        ),
        const SizedBox(height: 12),
        Text(l.riderProfileIntro, style: text.bodyMedium),
        const SizedBox(height: 12),
        Text(
          '${l.riderProfileClimbLine('${params.climbTrackMPerH.round()}', learned(cal.climbTrackMPerH), '${params.climbPathMPerH.round()}', learned(cal.climbPathMPerH), '${params.pushRateMPerH.round()}', learned(cal.pushRateMPerH))}\n'
          '${l.riderProfileFlatLine('${params.vFlatKmh.round()}', learned(cal.vFlatKmh), '${profile.pathUpFactor}', '${profile.budgetClimbM.round()}')}',
          key: const ValueKey('rider-profile-numbers'),
          style: text.bodySmall,
        ),
        const SizedBox(height: 8),
        Text(l.riderProfileDeviceOnly, style: text.bodySmall),
        const SizedBox(height: 16),
        Text(l.riderProfileLearnedTitle, style: text.titleMedium),
        const SizedBox(height: 4),
        for (final p in RiderProfile.values)
          Text(
            _calibLine(p, calibrations.of(p)),
            key: ValueKey('rider-calib-${p.name}'),
            style: text.bodySmall,
          ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            FilledButton.tonalIcon(
              key: const ValueKey('rider-learn'),
              onPressed: _learning ? null : _learn,
              icon: _learning
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.school_outlined),
              label: Text(l.riderProfileLearn),
            ),
            if (!cal.isEmpty)
              TextButton(
                key: const ValueKey('rider-reset'),
                onPressed: () =>
                    ref.read(riderCalibrationsProvider.notifier).reset(profile),
                child: Text(l.riderProfileReset(profile.label(l))),
              ),
          ],
        ),
        const SizedBox(height: 4),
        Text(l.riderProfileLearnExplain, style: text.bodySmall),
      ],
    );
  }

  /// „Bio-Bike: Forstweg 520 hm/h · flach 14 km/h — aus 14 Fahrten (31
  /// Aufstiege), Stand 1.10.2026" oder „Bio-Bike: Vorgaben".
  String _calibLine(RiderProfile p, RiderCalibration c) {
    final l = context.l10n;
    if (c.isEmpty) return l.riderProfileCalibDefaults(p.label(l));
    final values = [
      if (c.climbTrackMPerH != null)
        l.riderProfileCalibTrack('${c.climbTrackMPerH!.round()}'),
      if (c.climbPathMPerH != null)
        l.riderProfileCalibPath('${c.climbPathMPerH!.round()}'),
      if (c.pushRateMPerH != null)
        l.riderProfileCalibPush('${c.pushRateMPerH!.round()}'),
      if (c.vFlatKmh != null) l.riderProfileCalibFlat('${c.vFlatKmh!.round()}'),
    ].join(' · ');
    final rides = l.riderProfileCalibRides(c.rides);
    final climbs = l.riderProfileCalibClimbs(c.sections);
    final at = c.at?.toLocal();
    return at == null
        ? l.riderProfileCalibLine(p.label(l), values, rides, climbs)
        : l.riderProfileCalibLineAsOf(
            p.label(l),
            values,
            rides,
            climbs,
            DateFormat.yMd(l.localeName).format(at),
          );
  }
}

/// Benachrichtigungen (#34). Die Systemberechtigung wird ERST hier
/// erfragt, nicht beim Start: Ein Dialog, bevor die Karte auch nur zu
/// sehen war, ist die zuverlässigste Art, ein „Nein für immer" zu
/// bekommen. Der Schalter zeigt das Ergebnis, nicht den Wunsch — wer
/// ablehnt, sieht ihn zurückspringen.
class _PushSection extends ConsumerWidget {
  const _PushSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final enabled = ref.watch(pushEnabledProvider);
    final l = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          secondary: const Icon(Icons.notifications_outlined),
          title: Text(l.profileNotificationsTitle),
          subtitle: Text(l.pushSubtitle),
          value: enabled,
          onChanged: (value) async {
            final problem = await ref
                .read(pushEnabledProvider.notifier)
                .set(l, value);
            if (!context.mounted || problem == null) return;
            ScaffoldMessenger.of(
              context,
            ).showSnackBar(SnackBar(content: Text(problem)));
          },
        ),
        if (enabled)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.send_outlined),
            title: Text(l.pushTestTitle),
            subtitle: Text(l.pushTestSubtitle),
            onTap: () async {
              final problem = await ref
                  .read(pushEnabledProvider.notifier)
                  .sendTest(l);
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text(problem ?? l.pushTestSent)),
              );
            },
          ),
      ],
    );
  }
}

/// „Über TrailBuddy": Version, Update-Status und die öffentlichen Links
/// der App.
class _AboutSection extends ConsumerWidget {
  const _AboutSection();

  Future<void> _open(String url) =>
      launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final version = ref.watch(appVersionProvider).valueOrNull ?? '–';
    final updateInfo = ref.watch(updateInfoProvider).valueOrNull;
    final l = context.l10n;
    final updateStatus = kIsWeb
        ? l.aboutWebAlwaysCurrent
        : AppDistribution.isDevBuild
        // Dev-App (#356): kommt per Kabel vom Rechner, prüft nichts.
        ? l.aboutDevBuild
        : !AppDistribution.showsUpdateHints
        // Play-Build: der Store aktualisiert selbst, die App prüft nichts.
        ? l.aboutPlayStore
        : updateInfo != null
        ? l.aboutNewestVersion(updateInfo.latestVersion)
        : l.aboutUpToDate;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l.aboutVersionLine(version, updateStatus),
          style: Theme.of(context).textTheme.bodySmall,
        ),
        // Nur wo der Update-Weg überhaupt läuft. Im Web und im Play-Build
        // zeigte der Schalter auf nichts; der Provider hält denselben
        // Riegel, hier steht er gegen einen Schalter, den man sonst
        // umlegen könnte, ohne dass je etwas passiert.
        if (updateChecksApply)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            secondary: const Icon(Icons.science_outlined),
            title: Text(l.aboutPrereleaseTitle),
            subtitle: Text(l.aboutPrereleaseSubtitle),
            value: ref.watch(prereleaseUpdatesProvider),
            onChanged: (value) =>
                ref.read(prereleaseUpdatesProvider.notifier).set(value),
          ),
        // Mess-Werkzeug der Dev-App (#36, Airtime-Messplan 8.1): gilt ab
        // der nächsten Fahrt, die laufende schreibt so weiter, wie sie
        // begann.
        if (ref.watch(sensorLogAvailableProvider))
          SwitchListTile(
            key: const ValueKey('sensor-log-switch'),
            contentPadding: EdgeInsets.zero,
            dense: true,
            secondary: const Icon(Icons.sensors),
            title: Text(l.aboutSensorLogTitle),
            // Der Satz zum Risiko (Konzept Airtime 1.3, A10: gesagt, nicht
            // gesperrt) — seit die Werte auf dem Trail stehen (#36 Schritt 5).
            subtitle: Text(
              '${l.aboutSensorLogSubtitle}\n${l.aboutSensorLogRisk}',
            ),
            value: ref.watch(sensorLogProvider),
            onChanged: (value) =>
                ref.read(sensorLogProvider.notifier).set(value),
          ),
        // Airtime mit Buddys teilen (#36 Schritt 6): nur unter der
        // eingeschalteten Erkennung, ab Werk aus. Ausschalten löscht auf
        // dem Server und scheitert ohne Netz sichtbar.
        if (ref.watch(sensorLogAvailableProvider) &&
            ref.watch(sensorLogProvider))
          SwitchListTile(
            key: const ValueKey('airtime-share-switch'),
            contentPadding: EdgeInsets.zero,
            dense: true,
            secondary: const Icon(Icons.flight_takeoff),
            title: Text(l.aboutAirtimeShareTitle),
            subtitle: Text(l.aboutAirtimeShareSubtitle),
            value: ref.watch(airtimeShareProvider),
            onChanged: (value) async {
              final messenger = ScaffoldMessenger.of(context);
              try {
                await ref.read(airtimeShareProvider.notifier).set(value);
              } catch (e, s) {
                logError('Airtime-Teilen umschalten', e, s);
                messenger.showSnackBar(
                  SnackBar(content: Text(l.aboutAirtimeShareOffFailed)),
                );
              }
            },
          ),
        // Der Web-Gegenpart zu „Vorabversionen erhalten" — aber bewusst
        // KEIN Schalter: Die Vorschau liegt auf einem eigenen Origin, der
        // Wechsel ist also eine Navigation und keine Einstellung. Und weil
        // damit ein eigener `localStorage` gilt, muss der Text die
        // Neuanmeldung ansagen; sonst sieht sie aus wie ein Fehler.
        if (ref.watch(webChannelProvider) == WebChannel.stable)
          ListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            leading: const Icon(Icons.science_outlined),
            title: Text(l.aboutPreviewTitle),
            subtitle: Text(l.aboutPreviewSubtitle),
            trailing: const Icon(Icons.open_in_new, size: 18),
            onTap: () => _open(AppInfo.previewAppUrl),
          ),
        // Und der Rückweg. Er steht nur in der Vorschau, dafür an
        // derselben Stelle — wer hierher gefunden hat, soll auch wieder
        // hinausfinden.
        if (ref.watch(webChannelProvider) == WebChannel.preview)
          ListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            leading: const Icon(Icons.verified_outlined),
            title: Text(l.aboutStableTitle),
            subtitle: Text(l.aboutStableSubtitle),
            trailing: const Icon(Icons.open_in_new, size: 18),
            onTap: () => _open(AppInfo.webAppUrl),
          ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          leading: const Icon(Icons.lightbulb_outline),
          title: Text(l.aboutFeedbackTitle),
          subtitle: Text(l.aboutFeedbackSubtitle),
          onTap: () => showFeedbackFlow(context, ref),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          leading: const Icon(Icons.auto_stories_outlined),
          title: Text(l.aboutChangelogTitle),
          subtitle: Text(l.aboutChangelogSubtitle),
          onTap: () => context.push('/profile/changelog'),
        ),
        // Der Hinweis vom ersten Start, dauerhaft nachlesbar (#131) — als
        // Dialog über `showInfoText`, nicht als eigene Seite: ein Absatz.
        ListTile(
          key: const ValueKey('about-safety-note'),
          contentPadding: EdgeInsets.zero,
          dense: true,
          leading: const Icon(Icons.warning_amber_outlined),
          title: Text(l.safetyNoteTitle),
          subtitle: Text(l.aboutSafetySubtitle),
          onTap: () => showInfoText(
            context,
            title: l.safetyNoteTitle,
            text: l.safetyNote,
          ),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          leading: const Icon(Icons.code),
          title: Text(l.aboutGithubTitle),
          subtitle: const Text(AppInfo.githubUrl),
          onTap: () => _open(AppInfo.githubUrl),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          leading: const Icon(Icons.public),
          title: Text(l.aboutWebAppTitle),
          subtitle: const Text(AppInfo.webAppUrl),
          onTap: () => _open(AppInfo.webAppUrl),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          leading: const Icon(Icons.privacy_tip_outlined),
          title: Text(l.aboutPrivacyTitle),
          subtitle: Text(l.aboutPrivacySubtitle),
          onTap: () =>
              _open(AppInfo.privacyUrlFor(Localizations.localeOf(context))),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          leading: const Icon(Icons.info_outline),
          title: Text(l.aboutImpressumTitle),
          subtitle: Text(l.aboutImpressumSubtitle),
          onTap: () =>
              _open(AppInfo.impressumUrlFor(Localizations.localeOf(context))),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          leading: const Icon(Icons.description_outlined),
          title: Text(l.aboutLicensesTitle),
          subtitle: Text(l.aboutLicensesSubtitle),
          onTap: () => showLicensePage(
            context: context,
            applicationName: 'TrailBuddy',
            applicationVersion: version,
            // Das Pseudonym wie in LICENSE: Der Klarname steht nur, wo er
            // Pflicht ist — Impressum und Datenschutzerklärung.
            applicationLegalese: l.aboutLegalese,
          ),
        ),
        const SizedBox(height: 8),
        Text(l.aboutMapData, style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 4),
        Text(
          l.aboutHeightData(kHeightsAttribution),
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }
}
