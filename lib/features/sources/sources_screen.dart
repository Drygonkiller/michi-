import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/app_controller.dart';
import '../../core/reminder_service.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';
import '../../shared/localized_text.dart';
import '../../shared/ad_privacy_options.dart';

const independenceDisclaimer =
    'This is an independent educational preparation application. It is not an official application of the Japan Foundation, Japan Educational Exchanges and Services, the JPT examination organizer, the Immigration Services Agency of Japan, or the Government of Japan. Exam structures, schedules, requirements and policies may change. Users should verify important information using the linked official sources.';

class SourcesScreen extends ConsumerStatefulWidget {
  const SourcesScreen({super.key, this.exam});
  final String? exam;
  @override
  ConsumerState<SourcesScreen> createState() => _SourcesState();
}

class _SourcesState extends ConsumerState<SourcesScreen> {
  List<Map<String, dynamic>> sources = [], schedules = [];
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final app = ref.read(appProvider);
    sources = app.items('sources');
    if (app.gateway.configured) {
      try {
        final cloud = await app.gateway.sources();
        if (cloud.isNotEmpty) sources = cloud;
        schedules = await app.gateway.schedules();
      } catch (_) {}
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const LocalizedText('Official information & sources'),
      ),
      body: PageBody(
        children: [
          LocalizedText(
            'Know where\nthe facts come from.',
            style: Theme.of(context).textTheme.headlineLarge,
          ),
          const SizedBox(height: 16),
          const Text(independenceDisclaimer, style: TextStyle(fontSize: 13)),
          SectionTitle('Verify with the organizers'),
          ...sources
              .where((s) => widget.exam == null || s['exam'] == widget.exam)
              .map(
                (s) => Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: SurfaceCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Pill(examLabel(s['exam'] as String? ?? '')),
                        const SizedBox(height: 12),
                        Text(
                          '${s['title']}',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 6),
                        Text('${s['organization']}'),
                        const SizedBox(height: 10),
                        Text(
                          'Last checked: ${s['lastChecked'] ?? s['lastVerified'] ?? 'Not yet verified'}',
                          style: const TextStyle(
                            fontSize: 11,
                            color: MichiColors.muted,
                          ),
                        ),
                        if (s['notes'] != null) ...[
                          const SizedBox(height: 8),
                          Text(
                            '${s['notes']}',
                            style: const TextStyle(fontSize: 12),
                          ),
                        ],
                        const SizedBox(height: 14),
                        OutlinedButton.icon(
                          onPressed: () async {
                            final uri = Uri.tryParse('${s['url']}');
                            if (uri == null || uri.scheme != 'https') {
                              showMessage(
                                context,
                                'This source link is invalid.',
                              );
                              return;
                            }
                            if (!await launchUrl(
                                  uri,
                                  mode: LaunchMode.externalApplication,
                                ) &&
                                context.mounted) {
                              showMessage(
                                context,
                                'Could not open this source.',
                              );
                            }
                          },
                          icon: const Icon(Icons.open_in_new, size: 18),
                          label: const LocalizedText('View Official Source'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          SectionTitle('Published schedules'),
          if (schedules.isEmpty)
            const SurfaceCard(
              child: LocalizedText(
                'No verified schedules have been published to your connected project. Check the organizer links above. Your planner uses the exam date you choose.',
              ),
            )
          else
            ...schedules.map(
              (s) => Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: SurfaceCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${s['title']}',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Text(
                        'Exam date: ${s['examDate'] ?? 'See official source'}',
                      ),
                      Text(
                        'Last verified: ${s['lastVerified'] ?? 'Not verified'}',
                      ),
                      Text('Source: ${s['sourceName'] ?? ''}'),
                      TextButton(
                        onPressed: () async {
                          final uri = Uri.tryParse('${s['sourceLink']}');
                          if (uri != null && uri.scheme == 'https') {
                            await launchUrl(
                              uri,
                              mode: LaunchMode.externalApplication,
                            );
                          }
                        },
                        child: const LocalizedText('View Official Source'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});
  @override
  ConsumerState<NotificationsScreen> createState() => _NotificationsState();
}

class _NotificationsState extends ConsumerState<NotificationsScreen> {
  final reminders = ReminderService();
  List<Map<String, dynamic>> announcements = [];
  bool busy = false;
  @override
  void initState() {
    super.initState();
    final app = ref.read(appProvider);
    if (app.gateway.configured) {
      app.gateway
          .announcements()
          .then((items) {
            if (mounted) setState(() => announcements = items);
          })
          .catchError((_) {});
    }
  }

  Future<void> reminder(bool enabled) async {
    final app = ref.read(appProvider);
    setState(() => busy = true);
    try {
      await reminders.daily(
        enabled: enabled,
        hour: app.prefs.getInt('reminderHour') ?? 19,
        minute: app.prefs.getInt('reminderMinute') ?? 0,
      );
      await app.set('dailyReminder', enabled);
    } catch (e) {
      if (mounted) showMessage(context, e.toString());
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> push(String key, bool value) async {
    final app = ref.read(appProvider);
    if (!app.gateway.configured || app.gateway.user == null) {
      showMessage(
        context,
        'Sign in to a connected Firebase project to enable cloud notifications.',
      );
      return;
    }
    try {
      await app.gateway.configureNotifications(
        content: key == 'notifyContent'
            ? value
            : app.prefs.getBool('notifyContent') ?? false,
        exam: key == 'notifyExam'
            ? value
            : app.prefs.getBool('notifyExam') ?? false,
        study: key == 'notifyStudy'
            ? value
            : app.prefs.getBool('notifyStudy') ?? false,
      );
      await app.set(key, value);
    } catch (e) {
      if (mounted) {
        showMessage(context, 'Could not update notification consent: $e');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(appProvider);
    final hour = app.prefs.getInt('reminderHour') ?? 19;
    final minute = app.prefs.getInt('reminderMinute') ?? 0;
    return Scaffold(
      appBar: AppBar(title: Text(app.t('Notifications'))),
      body: PageBody(
        children: [
          LocalizedText(
            'A gentle nudge\ntoward your goal.',
            style: Theme.of(context).textTheme.headlineLarge,
          ),
          SectionTitle('Your reminders'),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const LocalizedText('Daily study reminder'),
            subtitle: const LocalizedText(
              'Optional device notification. You can turn it off anytime.',
            ),
            value: app.prefs.getBool('dailyReminder') ?? false,
            onChanged: busy ? null : reminder,
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const LocalizedText('Reminder time'),
            trailing: Text(
              '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}',
            ),
            onTap: () async {
              final t = await showTimePicker(
                context: context,
                initialTime: TimeOfDay(hour: hour, minute: minute),
              );
              if (t != null) {
                await app.set('reminderHour', t.hour);
                await app.set('reminderMinute', t.minute);
                if (app.prefs.getBool('dailyReminder') ?? false) {
                  await reminder(true);
                }
              }
            },
          ),
          SectionTitle('Cloud notifications'),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const LocalizedText('New study content'),
            value: app.prefs.getBool('notifyContent') ?? false,
            onChanged: (v) => push('notifyContent', v),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const LocalizedText('Verified exam updates'),
            value: app.prefs.getBool('notifyExam') ?? false,
            onChanged: (v) => push('notifyExam', v),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const LocalizedText('Study & review updates'),
            value: app.prefs.getBool('notifyStudy') ?? false,
            onChanged: (v) => push('notifyStudy', v),
          ),
          SectionTitle('Announcements'),
          if (announcements.isEmpty)
            const SurfaceCard(
              child: LocalizedText(
                'You are all caught up. Published announcements will appear here.',
              ),
            )
          else
            ...announcements.map(
              (a) => Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: SurfaceCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${a['title']}',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 8),
                      Text('${a['body'] ?? a['message'] ?? ''}'),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class InformationScreen extends ConsumerWidget {
  const InformationScreen({super.key, required this.kind});
  final String kind;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(appProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(kind == 'privacy' ? 'Privacy & your data' : 'About Michi'),
      ),
      body: PageBody(
        children: kind == 'privacy'
            ? [
                LocalizedText(
                  'Your learning\nbelongs to you.',
                  style: Theme.of(context).textTheme.headlineLarge,
                ),
                SectionTitle('Guest learning'),
                LocalizedText(
                  app.requireInternet
                      ? 'Internet access is required. Questions and lessons come from the online library. Your current session and study records are also saved on this device so a lost connection does not erase them.'
                      : 'Guest answers, downloaded content, bookmarks, review schedules and notes are stored locally on your device. No account is required. Clearing app storage removes this data.',
                ),
                SectionTitle('Optional cloud account'),
                const LocalizedText(
                  'Signing in with Google connects your selected account. Email and password sign-in is also available. Your study activity, notes, bookmarks and preferences sync to your private account.',
                ),
                SectionTitle('Notifications & diagnostics'),
                const LocalizedText(
                  'Notifications and diagnostics are opt-in. Notification tokens are stored only with your consent. Usage events contain counts and study categories, never freeform note text. Crash diagnostics are disabled by default.',
                ),
                SectionTitle('Advertising'),
                const LocalizedText(
                  'Google AdMob provides banner ads on Home. Ads are requested without personalization. Google may process device identifiers, IP address, ad interactions and diagnostics to deliver ads and prevent fraud. Michi does not add your study answers or notes to ad requests.',
                ),
                const AdPrivacyOptions(),
                TextButton.icon(
                  onPressed: () async {
                    await launchUrl(
                      Uri.parse('https://policies.google.com/technologies/ads'),
                      mode: LaunchMode.externalApplication,
                    );
                  },
                  icon: const Icon(Icons.open_in_new, size: 18),
                  label: const LocalizedText('Google advertising privacy'),
                ),
                SectionTitle('Delete your data'),
                const LocalizedText(
                  'You can clear study records saved on this device in Settings. Cloud account deletion is not available in this pilot.',
                ),
                const SizedBox(height: 18),
                OutlinedButton(
                  onPressed: () => context.push('/settings'),
                  child: const LocalizedText('Manage local data'),
                ),
                const SizedBox(height: 22),
                const LocalizedText(
                  'Before public release, the app owner must publish a hosted privacy policy naming the legal operator, retention policy, contact and applicable data-rights procedure.',
                  style: TextStyle(fontSize: 12, color: MichiColors.muted),
                ),
              ]
            : [
                const SizedBox(height: 20),
                const LocalizedText(
                  'michi 道',
                  style: TextStyle(
                    fontSize: 44,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -2,
                  ),
                ),
                const SizedBox(height: 14),
                const LocalizedText(
                  'Small steps. A world of possibility.',
                  style: TextStyle(fontSize: 20),
                ),
                SectionTitle('One place for your preparation'),
                LocalizedText(
                  app.requireInternet
                      ? 'Online study tools for JLPT N5–N1, JPT, JFT-Basic and workplace Japanese for SSW. Original practice questions, clear explanations and a pace you choose.'
                      : 'Independent study tools for JLPT N5–N1, JPT, JFT-Basic and workplace Japanese for SSW. Original starter questions, local practice, clear explanations and a pace you choose.',
                ),
                SectionTitle('Independent by design'),
                const Text(independenceDisclaimer),
                SectionTitle('A transparent start'),
                const LocalizedText(
                  'The starter collection contains original sample material, not actual exam questions. Recorded listening and full-length mock question banks require additional reviewed packs. Practice estimates do not reproduce official JLPT or JPT scoring.',
                ),
                TextButton(
                  style: TextButton.styleFrom(alignment: Alignment.centerLeft),
                  onPressed: () async {
                    await launchUrl(
                      Uri.parse('https://github.com/evanclan/OpenJLPT'),
                      mode: LaunchMode.externalApplication,
                    );
                  },
                  child: const Text(
                    'Vocabulary and kanji data: OpenJLPT (https://github.com/evanclan/OpenJLPT), CC BY-SA 4.0',
                  ),
                ),
                TextButton(
                  style: TextButton.styleFrom(alignment: Alignment.centerLeft),
                  onPressed: () async {
                    await launchUrl(
                      Uri.parse(
                        'https://creativecommons.org/licenses/by-sa/4.0/',
                      ),
                      mode: LaunchMode.externalApplication,
                    );
                  },
                  child: const Text('View the CC BY-SA 4.0 license'),
                ),
                const SizedBox(height: 20),
                Text(
                  'Version 1.0.0 · ${app.target}',
                  style: const TextStyle(color: MichiColors.muted),
                ),
              ],
      ),
    );
  }
}

class LeaderboardScreen extends ConsumerWidget {
  const LeaderboardScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(appProvider);
    return Scaffold(
      appBar: AppBar(title: const LocalizedText('Weekly community')),
      body: !app.gateway.configured
          ? const EmptyState(
              'Your community awaits',
              'Connect Firebase to enable the optional weekly leaderboard. Local progress works independently.',
              icon: Icons.emoji_events_outlined,
            )
          : FutureBuilder<List<Map<String, dynamic>>>(
              future: app.gateway.leaderboard(),
              builder: (context, s) {
                if (s.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (s.hasError) {
                  return const EmptyState(
                    'Leaderboard unavailable',
                    'Your study progress is still saved. Try again when connected.',
                  );
                }
                final rows = s.data ?? [];
                return PageBody(
                  children: [
                    const LocalizedText(
                      'Daily points are capped. Rankings use server-validated study activity.',
                      style: TextStyle(fontSize: 12),
                    ),
                    const SizedBox(height: 20),
                    if (rows.isEmpty)
                      const EmptyState(
                        'A fresh week',
                        'No ranked activity has been published yet.',
                      )
                    else
                      ...rows.asMap().entries.map(
                        (e) => ListTile(
                          leading: Pill('${e.key + 1}'),
                          title: Text('${e.value['displayName'] ?? 'Learner'}'),
                          trailing: Text(
                            '${e.value['xp'] ?? e.value['points'] ?? 0} XP',
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
    );
  }
}
