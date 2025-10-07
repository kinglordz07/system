import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AuthService {
  final SupabaseClient _supabase = Supabase.instance.client;

  // --- Current User & Session ---
  User? get currentUser => _supabase.auth.currentUser;
  bool get isLoggedIn => _supabase.auth.currentSession != null;

  // --- PRIVATE: Fetch role from profiles table ---
  Future<String> _fetchUserRole(User user) async {
    try {
      final profile =
          await _supabase
              .from('profiles')
              .select('role')
              .eq('id', user.id)
              .maybeSingle();
      return profile?['role'] ?? 'user';
    } catch (e) {
      debugPrint('❌ Error fetching user role: $e');
      return 'user';
    }
  }

  // --- PUBLIC: Get current user's role ---
  Future<String> getCurrentUserRole() async {
    final user = currentUser;
    if (user == null) return 'user';
    return await _fetchUserRole(user);
  }

  // --- SIGN UP ---
  Future<Map<String, dynamic>> signUp(
    String email,
    String password,
    String username, {
    String role = 'user',
  }) async {
    try {
      final response = await _supabase.auth.signUp(
        email: email,
        password: password,
      );

      final user = response.user;
      if (user == null) {
        return {'success': false, 'error': 'Sign up failed: user is null'};
      }

      // ✅ Upsert profile (respecting RLS policies)
      final profileData = {
        'id': user.id,
        'username': username.isEmpty ? email.split('@')[0] : username,
        'email': email,
        'role': role,
      };

      final upsertResponse =
          await _supabase
              .from('profiles')
              .upsert(profileData)
              .select()
              .maybeSingle();

      debugPrint("📝 Profile upserted: $upsertResponse");

      return {'success': true, 'role': role, 'profile': upsertResponse};
    } catch (e) {
      debugPrint("❌ SignUp error: $e");
      return {'success': false, 'error': e.toString()};
    }
  }

  // --- SIGN IN ---
  Future<Map<String, dynamic>> signIn(String email, String password) async {
    try {
      final response = await _supabase.auth.signInWithPassword(
        email: email,
        password: password,
      );

      final user = response.user;
      if (user != null) {
        final role = await _fetchUserRole(user);
        debugPrint("✅ Login success, role: $role");
        return {'success': true, 'role': role};
      } else {
        return {'success': false, 'error': 'Login failed'};
      }
    } catch (e) {
      debugPrint("❌ SignIn error: $e");
      return {'success': false, 'error': e.toString()};
    }
  }

  // --- SIGN OUT ---
  Future<void> signOut() async {
    await _supabase.auth.signOut();
    debugPrint("✅ User signed out");
  }
}