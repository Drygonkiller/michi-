import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/app_controller.dart';
import '../../core/firebase/firebase_gateway.dart';
import '../../core/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';
import '../../shared/localized_text.dart';
import '../../shared/ad_privacy_options.dart';
import '../progress/progress_screen.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(appProvider);
    return PageBody(
      children: [
        if (app.useBundledQuestions) ...[
          if (app.stats case final stats?) JourneyOverview(stats: stats),
          const SectionTitle('Your profile'),
        ] else ...[
          const SizedBox(height: 14),
          Text(
            app.t('Your own\nway forward.'),
            style: Theme.of(context).textTheme.headlineLarge,
          ),
        ],
        const SizedBox(height: 24),
        SurfaceCard(
          child: Row(
            children: [
              CircleAvatar(
                radius: 30,
                backgroundColor: MichiColors.lime,
                foregroundColor: MichiColors.ink,
                child: Text(
                  app.name.isEmpty
                      ? '道'
                      : app.name.substring(0, 1).toUpperCase(),
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      app.name,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    LocalizedText(
                      app.gateway.user?.email ??
                          'Guest learner · saved on this device',
                      style: const TextStyle(fontSize: 12),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${app.target} · ${app.tf('{minutes} min a day', {'minutes': app.goal})}',
                      style: const TextStyle(
                        color: MichiColors.orange,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (app.gateway.user == null) ...[
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: () => context.push('/auth'),
            icon: const Icon(Icons.cloud_sync_outlined),
            label: Text(app.t('Connect your account')),
          ),
        ],
        SectionTitle('Make it yours'),
        ...[
          ('Study target & daily goal', Icons.flag_outlined, '/planner'),
          ('Settings & language', Icons.tune, '/settings'),
          if (app.useBundledQuestions) ...[
            ('Bookmarks', Icons.bookmark_border, '/collection/bookmarks'),
            ('Practice history', Icons.history, '/history'),
            ('Learn', Icons.auto_stories_outlined, '/learn'),
            ('Practice', Icons.edit_note_outlined, '/practice'),
            ('Progress', Icons.bar_chart_outlined, '/progress'),
          ],
          (
            app.requireInternet ? 'Question library' : 'Downloads',
            app.requireInternet
                ? Icons.cloud_outlined
                : Icons.download_outlined,
            '/downloads',
          ),
          ('Notifications', Icons.notifications_none, '/notifications'),
          (
            'Official information & sources',
            Icons.verified_outlined,
            '/sources',
          ),
          ('Privacy & your data', Icons.shield_outlined, '/privacy'),
          ('About Michi', Icons.info_outline, '/about'),
        ].map(
          (e) => ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 4),
            leading: Icon(e.$2, color: MichiColors.orange),
            title: Text(app.t(e.$1)),
            trailing: const Icon(Icons.chevron_right, size: 19),
            onTap: () => context.push(e.$3),
          ),
        ),
        const SizedBox(height: 16),
        if (app.gateway.user != null) ...[
          OutlinedButton(
            onPressed: () async {
              try {
                final pending = await app.repo.pendingSync();
                if (pending.isNotEmpty) {
                  if (!context.mounted) return;
                  final proceed = await confirm(
                    context,
                    'Sign out with unsynced changes?',
                    'Some study activity or notes are waiting to sync. Signing out removes private data from this device and discards those unsynced changes. Cancel and retry sync while online to keep them.',
                    action: 'Sign out on this device',
                  );
                  if (!proceed) return;
                }
                await app.gateway.signOut();
                await app.refresh();
              } catch (e) {
                if (context.mounted) {
                  showMessage(context, 'Could not sign out: $e');
                }
              }
            },
            child: Text(app.t('Sign out')),
          ),
          const SizedBox(height: 10),
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 4),
            enabled: app.gateway.trustedFunctionsEnabled,
            leading: const Icon(Icons.delete_outline),
            title: const LocalizedText('Delete account'),
            subtitle: LocalizedText(
              app.gateway.trustedFunctionsEnabled
                  ? 'Permanently remove your account and cloud data.'
                  : 'Account deletion is not available yet.',
            ),
            onTap: app.gateway.trustedFunctionsEnabled
                ? () => context.push('/delete-account')
                : null,
          ),
        ],
        const SizedBox(height: 22),
        LocalizedText(
          app.gateway.configured
              ? (app.useBundledQuestions
                        ? app.networkAvailable
                        : app.cloudReachable)
                    ? 'Online · project connected'
                    : 'Offline · downloaded lessons available'
              : 'Guest study · cloud configuration required',
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 11, color: MichiColors.muted),
        ),
        if (app.cloudError != null && app.gateway.configured)
          TextButton(
            onPressed: () async {
              await app.refreshOnlineCatalog(force: true);
              await app.sync();
            },
            child: const LocalizedText('Retry sync'),
          ),
        const SizedBox(height: 10),
        const LocalizedText(
          'michi · 一歩ずつ',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 11, color: MichiColors.muted),
        ),
      ],
    );
  }
}

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(appProvider);
    return Scaffold(
      appBar: AppBar(title: Text(app.t('Settings'))),
      body: PageBody(
        children: [
          SectionTitle('Your profile'),
          TextFormField(
            initialValue: app.name,
            decoration: InputDecoration(labelText: app.t('Display name')),
            maxLength: 40,
            onFieldSubmitted: (v) => app.set('name', v.trim()),
          ),
          const SizedBox(height: 12),
          TextFormField(
            initialValue: app.prefs.getString('country') ?? '',
            decoration: InputDecoration(labelText: app.t('Country (optional)')),
            maxLength: 60,
            onFieldSubmitted: (v) => app.set('country', v.trim()),
          ),
          SectionTitle('Language & display'),
          _SettingDropdown('App language', app.language, {
            'en': 'English',
            'ja': '日本語',
            'ne': 'नेपाली',
            'hi': 'हिन्दी',
          }, (v) => app.set('language', v)),
          const SizedBox(height: 16),
          _SettingDropdown('Explanation language', app.explanationLanguage, {
            'en': 'English',
            'ja': '日本語',
            'ne': 'नेपाली',
            'hi': 'हिन्दी',
          }, (v) => app.set('explanationLanguage', v)),
          const SizedBox(height: 16),
          _SettingDropdown(
            'Appearance',
            app.prefs.getString('theme') ?? 'System',
            {'System': 'System', 'Light': 'Light', 'Dark': 'Dark'},
            (v) => app.set('theme', v),
          ),
          const SizedBox(height: 16),
          _SettingDropdown('Furigana', app.furigana, {
            'Always': 'Always',
            'Learning mode': 'Learning mode',
            'Never': 'Never',
          }, (v) => app.set('furigana', v)),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const LocalizedText('Show translations in study mode'),
            value: app.translations,
            onChanged: (v) => app.set('translations', v),
          ),
          SectionTitle('Privacy preferences'),
          const AdPrivacyOptions(),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const LocalizedText('Anonymous usage & crash diagnostics'),
            subtitle: const LocalizedText(
              'Optional. Freeform notes are never logged.',
            ),
            value: app.analytics,
            onChanged: (v) async {
              await app.set('analytics', v);
              if (app.gateway.configured) {
                await app.gateway.setDiagnosticsEnabled(v);
              }
            },
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: () async {
              if (await confirm(
                context,
                'Clear study data on this device?',
                'This removes your local answers, history, bookmarks and notes. Downloaded educational packs stay installed. Cloud data may return after sign-in.',
                action: 'Clear local data',
              )) {
                await app.repo.clearUserData();
                await app.refresh();
                if (context.mounted) {
                  showMessage(context, 'Local study data cleared.');
                }
              }
            },
            icon: const Icon(Icons.delete_outline),
            label: const LocalizedText('Clear local study data'),
          ),
        ],
      ),
    );
  }
}

class _SettingDropdown extends StatelessWidget {
  const _SettingDropdown(this.label, this.value, this.options, this.onChanged);
  final String label, value;
  final Map<String, String> options;
  final ValueChanged<String> onChanged;
  @override
  Widget build(BuildContext context) => DropdownButtonFormField<String>(
    key: ValueKey('$label$value'),
    initialValue: value,
    decoration: InputDecoration(
      labelText: AppStrings(Localizations.localeOf(context).languageCode)
          .get(label),
    ),
    items: options.entries
        .map(
          (e) => DropdownMenuItem(value: e.key, child: LocalizedText(e.value)),
        )
        .toList(),
    onChanged: (v) => onChanged(v!),
  );
}

class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key, this.delete = false});
  final bool delete;
  @override
  ConsumerState<AuthScreen> createState() => _AuthState();
}

class _AuthState extends ConsumerState<AuthScreen> {
  final email = TextEditingController(),
      password = TextEditingController(),
      name = TextEditingController();
  final form = GlobalKey<FormState>();
  bool register = false, busy = false, obscured = true;
  String? error;
  @override
  void dispose() {
    email.dispose();
    password.dispose();
    name.dispose();
    super.dispose();
  }

  Future<void> action() async {
    final app = ref.read(appProvider);
    if (widget.delete && !app.gateway.trustedFunctionsEnabled) {
      setState(() => error = 'This feature is not available yet.');
      return;
    }
    if (!form.currentState!.validate()) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (widget.delete) {
        final yes = await confirm(
          context,
          'Permanently delete your account?',
          'Your cloud profile, study activity, notes, bookmarks, reports and notification tokens will be removed. This cannot be undone.',
          action: 'Delete permanently',
        );
        if (!yes) {
          if (mounted) setState(() => busy = false);
          return;
        }
        await app.gateway.deleteAccount(password.text);
      } else if (register) {
        await app.gateway.register(
          name.text.trim(),
          email.text.trim(),
          password.text,
        );
      } else {
        await app.gateway.signIn(email.text.trim(), password.text);
      }
      await app.refresh();
      if (mounted) context.go('/profile');
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> googleSignIn() async {
    if (busy) return;
    final app = ref.read(appProvider);
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final connected = await app.gateway.signInWithGoogle();
      if (!connected) return; // Closing Google's chooser keeps guest study.
      await app.refresh();
      if (mounted) context.go('/profile');
    } on GoogleAccountSignInFailure catch (failure) {
      if (failure.accountConnected) {
        await app.refresh();
        if (mounted) {
          context.go('/profile');
          showMessage(context, failure.message);
        }
      } else if (mounted) {
        setState(() => error = app.t(failure.message));
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => error = app.t(
            'Google could not confirm your account. Please try again.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(appProvider);
    return Scaffold(
      appBar: AppBar(
        title: LocalizedText(
          widget.delete
              ? 'Delete account'
              : register
              ? 'Create account'
              : 'Welcome back',
        ),
      ),
      body: PageBody(
        children: [
          LocalizedText(
            widget.delete
                ? 'Your data.\nYour choice.'
                : register
                ? 'Bring your progress\nalong with you.'
                : 'Continue\nyour own path.',
            style: Theme.of(context).textTheme.headlineLarge,
          ),
          const SizedBox(height: 16),
          if (widget.delete && !app.gateway.trustedFunctionsEnabled) ...[
            const EmptyState(
              'Account deletion is not available yet',
              'You can continue using your account and syncing your study progress.',
              icon: Icons.info_outline,
            ),
            FilledButton(
              onPressed: () => context.go('/profile'),
              child: const LocalizedText('Back to profile'),
            ),
          ] else if (!app.gateway.configured) ...[
            const EmptyState(
              'Firebase project is not connected',
              'Guest study is available now. The app owner must add the Firebase configuration described in FIREBASE_SETUP.md to enable accounts.',
              icon: Icons.cloud_off_outlined,
            ),
            FilledButton(
              onPressed: () => context.go('/home'),
              child: const LocalizedText('Continue as guest'),
            ),
          ] else
            Form(
              key: form,
              child: Column(
                children: [
                  const SizedBox(height: 20),
                  if (!widget.delete && app.gateway.googleSignInSupported) ...[
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton(
                        onPressed: busy ? null : googleSignIn,
                        child: LocalizedText(
                          busy ? 'Please wait…' : 'Sign in with Google',
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    const LocalizedText('Or use your email address'),
                    const SizedBox(height: 20),
                  ],
                  if (register && !widget.delete) ...[
                    TextFormField(
                      controller: name,
                      decoration: InputDecoration(
                        labelText: app.t('Display name'),
                      ),
                      validator: (v) => v == null || v.trim().isEmpty
                          ? app.t('Enter a display name')
                          : null,
                    ),
                    const SizedBox(height: 16),
                  ],
                  if (!widget.delete) ...[
                    TextFormField(
                      controller: email,
                      keyboardType: TextInputType.emailAddress,
                      autofillHints: const [AutofillHints.email],
                      decoration: InputDecoration(
                        labelText: app.t('Email address'),
                      ),
                      validator: (v) => v == null || !v.contains('@')
                          ? app.t('Enter a valid email address')
                          : null,
                    ),
                    const SizedBox(height: 16),
                  ],
                  TextFormField(
                    controller: password,
                    obscureText: obscured,
                    autofillHints: [
                      register
                          ? AutofillHints.newPassword
                          : AutofillHints.password,
                    ],
                    decoration: InputDecoration(
                      labelText: app.t(
                        widget.delete
                            ? 'Confirm your current password'
                            : 'Password',
                      ),
                      suffixIcon: IconButton(
                        tooltip: app.t(
                          obscured ? 'Show password' : 'Hide password',
                        ),
                        onPressed: () => setState(() => obscured = !obscured),
                        icon: Icon(
                          obscured
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                        ),
                      ),
                    ),
                    validator: (v) => v == null || v.length < 6
                        ? app.t('Use at least 6 characters')
                        : null,
                  ),
                  const SizedBox(height: 20),
                  if (error != null) ...[
                    LocalizedText(
                      error!,
                      style: const TextStyle(color: MichiColors.orange),
                    ),
                    const SizedBox(height: 16),
                  ],
                  FilledButton(
                    onPressed: busy ? null : action,
                    child: LocalizedText(
                      busy
                          ? 'Please wait…'
                          : widget.delete
                          ? 'Delete my account'
                          : register
                          ? 'Create account'
                          : 'Sign in',
                    ),
                  ),
                  if (!widget.delete) ...[
                    const SizedBox(height: 10),
                    TextButton(
                      onPressed: busy
                          ? null
                          : () => setState(() => register = !register),
                      child: LocalizedText(
                        register
                            ? 'Already have an account? Sign in'
                            : 'New here? Create an account',
                      ),
                    ),
                    TextButton(
                      onPressed: busy
                          ? null
                          : () async {
                              if (email.text.trim().isEmpty) {
                                setState(
                                  () => error = app.t(
                                    'Enter your email address first.',
                                  ),
                                );
                                return;
                              }
                              try {
                                await app.gateway.resetPassword(
                                  email.text.trim(),
                                );
                                if (context.mounted) {
                                  showMessage(
                                    context,
                                    'Password reset requested. Check your email.',
                                  );
                                }
                              } catch (e) {
                                if (mounted) {
                                  setState(() => error = e.toString());
                                }
                              }
                            },
                      child: const LocalizedText('Forgot password?'),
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
