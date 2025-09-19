import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_chat_app/core/models.dart';
import 'package:supabase_chat_app/features/auth/screens/login_screen.dart';
import 'package:supabase_chat_app/features/chat/screens/chat_room_screen.dart';
import 'package:supabase_chat_app/features/rooms/screens/create_room_screen.dart';
import 'package:supabase_chat_app/features/rooms/screens/join_room_screen.dart';
import 'package:supabase_chat_app/features/rooms/screens/rooms_list_screen.dart';
import 'package:supabase_chat_app/main.dart';

/// A class that converts a stream into a listenable for GoRouter.
/// This will automatically refresh the router when the stream emits a value.
class GoRouterRefreshStream extends ChangeNotifier {
  GoRouterRefreshStream(Stream<dynamic> stream) {
    notifyListeners();
    _subscription = stream.asBroadcastStream().listen(
          (dynamic _) => notifyListeners(),
        );
  }

  late final StreamSubscription<dynamic> _subscription;

  @override
  void dispose() {
    _subscription.cancel();
    super.dispose();
  }
}

final routerProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: '/',
    routes: [
      GoRoute(
        path: '/',
        builder: (context, state) {
          final session = supabase.auth.currentSession;
          return session == null
              ? const LoginScreen()
              : const RoomsListScreen();
        },
      ),
      GoRoute(
        path: '/rooms',
        builder: (context, state) => const RoomsListScreen(),
      ),
      GoRoute(
        path: '/create-room',
        builder: (context, state) => const CreateRoomScreen(),
      ),
      GoRoute(
        path: '/join-room',
        builder: (context, state) => const JoinRoomScreen(),
      ),
      GoRoute(
        path: '/chat/:roomId',
        builder: (context, state) {
          final roomId = state.pathParameters['roomId']!;
          // Pass the whole room object for easy access
          final room = state.extra as Room?;
          return ChatRoomScreen(
            roomId: roomId,
            room: room,
          );
        },
      ),
    ],
    // Redirect logic to protect routes
    redirect: (context, state) {
      final session = supabase.auth.currentSession;
      final isLoggingIn = state.matchedLocation == '/';

      if (session == null) {
        // If not logged in, force to login screen
        return isLoggingIn ? null : '/';
      }

      if (isLoggingIn) {
        // If logged in and trying to go to login, redirect to rooms
        return '/rooms';
      }

      return null;
    },
    // Refresh the router when auth state changes
    refreshListenable:
        GoRouterRefreshStream(supabase.auth.onAuthStateChange),
  );
});
