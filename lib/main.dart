import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/app_controller.dart';
import 'core/ads/ads_controller.dart';
import 'core/content_bank.dart';
import 'core/firebase/firebase_gateway.dart';
import 'core/study_repository.dart';
import 'core/theme/app_theme.dart';
import 'features/admin/admin_screen.dart';
import 'features/exam_bank/exam_bank_screen.dart';
import 'features/home/home_screen.dart';
import 'features/jpt/jpt_entry.dart';
import 'features/learn/learn_screen.dart';
import 'features/practice/practice_screen.dart';
import 'features/practice/session_screen.dart';
import 'features/progress/progress_screen.dart';
import 'features/profile/onboarding_screen.dart';
import 'features/profile/profile_screen.dart';
import 'features/downloads/downloads_screen.dart';
import 'features/downloads/online_library_screen.dart';
import 'features/sources/sources_screen.dart';
import 'shared/app_shell.dart';
import 'shared/online_gate.dart';
import 'shared/widgets.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const Bootstrap());
}

class Bootstrap extends StatefulWidget {
  const Bootstrap({super.key});
  @override
  State<Bootstrap> createState() => _BootstrapState();
}

class _BootstrapState extends State<Bootstrap> {
  AppController? controller;
  String? error;
  @override
  void initState() {
    super.initState();
    initialize();
  }

  Future<void> initialize() async {
    setState(() => error = null);
    try {
      final prefs = await SharedPreferences.getInstance();
      final repository = StudyRepository(preserveExistingLibrary: true);
      await repository.initialize();
      final app = AppController(
        repository,
        FirebaseGateway(repository, remoteQuestionContentEnabled: false),
        prefs,
        useBundledQuestions: true,
      );
      await app.load();
      if (!mounted) return;
      setState(() => controller = app);
      unawaited(app.connectCloud());
    } catch (e) {
      if (mounted) {
        setState(
          () => error =
              'Your study library could not be opened. Please retry.\n$e',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (controller != null) {
      return ProviderScope(
        overrides: [
          appProvider.overrideWith((ref) => controller!),
          adsProvider.overrideWith((ref) => AdsController(enabled: true)),
        ],
        child: const MichiApp(),
      );
    }
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: michiTheme(Brightness.light),
      home: Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'michi 道',
                  style: TextStyle(
                    fontFamily: 'MichiSans',
                    fontSize: 40,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -2,
                  ),
                ),
                const SizedBox(height: 24),
                if (error == null)
                  const CircularProgressIndicator()
                else ...[
                  Text(error!, textAlign: TextAlign.center),
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: initialize,
                    child: const Text('Retry'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class MichiApp extends ConsumerStatefulWidget {
  const MichiApp({super.key});
  @override
  ConsumerState<MichiApp> createState() => _MichiAppState();
}

class _MichiAppState extends ConsumerState<MichiApp>
    with WidgetsBindingObserver {
  late final GoRouter router;
  late final AppController _app;
  late final AdsController _ads;
  bool _adsStartedForConnection = false;

  void _prepareAds() {
    final app = _app;
    if (!app.onlineReady ||
        (app.useBundledQuestions && !app.networkAvailable) ||
        !app.onboarded) {
      _adsStartedForConnection = false;
      return;
    }
    if (_adsStartedForConnection) return;
    _adsStartedForConnection = true;
    unawaited(_ads.initialize());
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final app = _app = ref.read(appProvider);
    _ads = ref.read(adsProvider);
    app.addListener(_prepareAds);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _prepareAds();
    });
    router = GoRouter(
      initialLocation: '/home',
      refreshListenable: app,
      redirect: (context, state) {
        if (!app.onboarded && !state.uri.path.startsWith('/admin')) {
          return state.uri.path == '/onboarding' ? null : '/onboarding';
        }
        if (app.onboarded && state.uri.path == '/onboarding') return '/home';
        return null;
      },
      routes: [
        GoRoute(
          path: '/onboarding',
          builder: (context, state) => const OnboardingScreen(),
        ),
        ShellRoute(
          builder: (context, state, child) =>
              AppShell(location: state.uri.path, child: child),
          routes: [
            GoRoute(
              path: '/home',
              builder: (context, state) => const HomeScreen(),
            ),
            GoRoute(
              path: '/learn',
              builder: (context, state) => const LearnScreen(),
            ),
            GoRoute(
              path: '/practice',
              builder: (context, state) => const PracticeScreen(),
            ),
            GoRoute(
              path: '/progress',
              builder: (context, state) => const ProgressScreen(),
            ),
            GoRoute(
              path: '/profile',
              builder: (context, state) => const ProfileScreen(),
            ),
          ],
        ),
        GoRoute(
          path: '/jpt',
          redirect: (context, state) =>
              app.useBundledQuestions ? '/study/jpt' : null,
          builder: (context, state) => const JptEntryScreen(),
        ),
        GoRoute(
          path: '/study/:course',
          redirect: (context, state) =>
              BankCourse.values.asNameMap().containsKey(
                state.pathParameters['course'],
              )
              ? null
              : '/downloads',
          builder: (context, state) => ExamBankSectionsScreen(
            key: ValueKey(state.pathParameters['course']),
            course: BankCourse.values.byName(state.pathParameters['course']!),
          ),
        ),
        GoRoute(
          path: '/exam/:exam',
          redirect: (context, state) => app.useBundledQuestions
              ? _bundledExamRoute(app, state.pathParameters['exam']!)
              : null,
          builder: (context, state) => state.pathParameters['exam'] == 'jpt'
              ? const JptEntryScreen()
              : ExamScreen(exam: state.pathParameters['exam']!),
        ),
        GoRoute(
          path: '/exam/:exam/:field',
          redirect: (context, state) => app.useBundledQuestions
              ? _bundledExamRoute(app, state.pathParameters['exam']!)
              : null,
          builder: (context, state) => ExamScreen(
            exam: state.pathParameters['exam']!,
            fieldId: state.pathParameters['field'],
          ),
        ),
        GoRoute(
          path: '/lesson/:id',
          builder: (context, state) =>
              LessonScreen(id: state.pathParameters['id']!),
        ),
        GoRoute(
          path: '/session',
          builder: (context, state) => const SessionScreen(),
        ),
        GoRoute(
          path: '/results/:id',
          builder: (context, state) =>
              ResultsScreen(id: state.pathParameters['id']!),
        ),
        GoRoute(
          path: '/mock-setup',
          builder: (context, state) => const MockSetupScreen(),
        ),
        GoRoute(
          path: '/collection/:kind',
          builder: (context, state) =>
              CollectionScreen(kind: state.pathParameters['kind']!),
        ),
        GoRoute(
          path: '/flashcards',
          builder: (context, state) => FlashcardScreen(
            category: state.uri.queryParameters['category'] ?? 'Vocabulary',
          ),
        ),
        GoRoute(
          path: '/planner',
          builder: (context, state) => const PlannerScreen(),
        ),
        GoRoute(
          path: '/history',
          builder: (context, state) => const HistoryScreen(),
        ),
        GoRoute(
          path: '/search',
          builder: (context, state) => const SearchScreen(),
        ),
        GoRoute(
          path: '/downloads',
          builder: (context, state) {
            if (app.useBundledQuestions) {
              return Scaffold(
                appBar: AppBar(title: Text(app.t('Downloads'))),
                body: PageBody(children: const [ExamCards()]),
              );
            }
            return app.requireInternet
                ? const OnlineLibraryScreen()
                : const DownloadsScreen();
          },
        ),
        GoRoute(
          path: '/notifications',
          builder: (context, state) => const NotificationsScreen(),
        ),
        GoRoute(
          path: '/sources',
          builder: (context, state) =>
              SourcesScreen(exam: state.uri.queryParameters['exam']),
        ),
        GoRoute(
          path: '/about',
          builder: (context, state) => const InformationScreen(kind: 'about'),
        ),
        GoRoute(
          path: '/privacy',
          builder: (context, state) => const InformationScreen(kind: 'privacy'),
        ),
        GoRoute(
          path: '/settings',
          builder: (context, state) => const SettingsScreen(),
        ),
        GoRoute(path: '/auth', builder: (context, state) => const AuthScreen()),
        GoRoute(
          path: '/delete-account',
          builder: (context, state) => const AuthScreen(delete: true),
        ),
        GoRoute(
          path: '/leaderboard',
          builder: (context, state) => const LeaderboardScreen(),
        ),
        GoRoute(
          path: '/admin',
          builder: (context, state) => AdminScreen(gateway: app.gateway),
        ),
      ],
      errorBuilder: (context, state) => Scaffold(
        appBar: AppBar(title: const Text('Page unavailable')),
        body: Center(
          child: FilledButton(
            onPressed: () => context.go('/home'),
            child: const Text('Back to home'),
          ),
        ),
      ),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      final app = ref.read(appProvider);
      if (app.requireInternet || app.useBundledQuestions) {
        unawaited(app.resumeOnlineAccess());
        return;
      }
      unawaited(app.refresh());
      unawaited(app.sync());
      unawaited(app.refreshOnlineCatalog());
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      ref.read(appProvider).pauseOnlineAccess();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _app.removeListener(_prepareAds);
    router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(appProvider);
    return MaterialApp.router(
      title: 'Michi · Japan Prep',
      debugShowCheckedModeBanner: false,
      theme: michiTheme(Brightness.light),
      darkTheme: michiTheme(Brightness.dark),
      themeMode: app.themeMode,
      locale: Locale(app.language),
      supportedLocales: const [
        Locale('en'),
        Locale('ja'),
        Locale('ne'),
        Locale('hi'),
      ],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      routerConfig: router,
      builder: (context, child) =>
          OnlineGate(app: app, child: child ?? const SizedBox.shrink()),
    );
  }
}

String _bundledExamRoute(AppController app, String exam) => switch (exam) {
  'jlpt' => '/study/${app.level.toLowerCase()}',
  'jft' || 'ssw' || 'jpt' => '/study/$exam',
  _ => '/home',
};
