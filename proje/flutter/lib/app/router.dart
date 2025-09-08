import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter/material.dart';

import 'package:trans_bridge/views/app_view.dart';
import 'package:trans_bridge/views/home_view/home_view.dart';
import 'package:trans_bridge/views/past_view/past_view.dart';
import 'package:trans_bridge/views/profile_view/profile_view.dart';
import 'package:trans_bridge/features/live_support/live_support_page.dart';
import 'package:trans_bridge/features/live_support/live_video_call_page.dart';
import 'package:trans_bridge/views/login_view.dart';
import 'package:trans_bridge/views/register_view.dart';
import 'package:trans_bridge/views/forgot_password_view.dart';
import 'package:trans_bridge/speech_to_text_page.dart'; // Yolun doğru olduğundan emin olun

final _routerKey = GlobalKey<NavigatorState>();

class AppRoutes {
  AppRoutes._();

  static const String home = '/';
  static const String past = '/past';
  static const String livesupport = '/livesupport';
  static const String profile = '/profile';
  static const String liveVideoCall = 'call';
  static const String login = '/login';
  static const String register = '/register';
  static const String forgotPassword = '/forgot-password';
  static const String speechToText = '/speech-to-text';
}

class AppRouter {
  static final GoRouter router = GoRouter(
    navigatorKey: _routerKey,
    initialLocation: AppRoutes.login,
    routes: [
      GoRoute(
        path: AppRoutes.login,
        builder: (context, state) => const LoginView(),
      ),
      GoRoute(
        path: AppRoutes.register,
        builder: (context, state) => const RegisterView(),
      ),
      GoRoute(
        path: AppRoutes.forgotPassword,
        builder: (context, state) => const ForgotPasswordView(),
      ),
      GoRoute(
        path: AppRoutes.speechToText,
        builder: (context, state) => SpeechToTextPage(), // const'u kaldırın
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) =>
            AppView(navigationShell: navigationShell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.home,
                builder: (context, state) => const HomeView(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.past,
                builder: (context, state) => const PastView(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.livesupport,
                builder: (context, state) => const LiveSupportPage(),
                routes: [
                  GoRoute(
                    path: AppRoutes.liveVideoCall + '/:volunteerName',
                    builder: (BuildContext context, GoRouterState state) {
                      final volunteerName = state.pathParameters['volunteerName']!;
                      return LiveVideoCallPage(volunteerName: volunteerName);
                    },
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.profile,
                builder: (context, state) => const ProfileView(),
              ),
            ],
          ),
        ],
      ),
    ],
  );
}

