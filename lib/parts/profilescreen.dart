// ignore_for_file: unused_field

import 'dart:async';
import 'package:flutter/foundation.dart' show Uint8List;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:codexhub01/parts/log_in.dart';

class ProfileScreen extends StatefulWidget {
  final ValueNotifier<ThemeMode>? themeNotifier;

  const ProfileScreen({super.key, this.themeNotifier});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen>
    with WidgetsBindingObserver {
  bool isDarkMode = false;
  bool notificationsEnabled = false;
  String? profileImageUrl;
  String userName = "";
  String email = "";
  bool _isProfileLoading = true;

  final supabase = Supabase.instance.client;
  final ImagePicker _picker = ImagePicker();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    
    // Set initial state to loading
    setState(() {
      _isProfileLoading = true;
    });
    
    _loadUserProfile();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _loadUserProfile() async {
    try {
      final user = supabase.auth.currentUser;
      if (user == null) {
        if (mounted) {
          setState(() {
            _isProfileLoading = false;
          });
        }
        return;
      }

      final userEmail = user.email ?? "No email available";
      final defaultUsername = user.email?.split('@').first ?? 'User';

      debugPrint("🔄 Loading profile for user: ${user.id}");

      // Get profile including settings from database
      final response = await supabase
          .from('profiles')
          .select('username, email, is_dark_mode, notifications_enabled')
          .eq('id', user.id)
          .maybeSingle()
          .timeout(const Duration(seconds: 10));

      if (!mounted) return;

      if (response != null && response.isNotEmpty) {
        // Profile exists - use database data
        String? avatar;
        
        // Try to get avatar_url separately
        try {
          final avatarResponse = await supabase
              .from('profiles')
              .select('avatar_url')
              .eq('id', user.id)
              .maybeSingle();
          
          avatar = avatarResponse?['avatar_url'] as String?;
          if (avatar != null && avatar.isNotEmpty) {
            avatar = "$avatar?t=${DateTime.now().millisecondsSinceEpoch}";
          }
        } catch (e) {
          debugPrint("ℹ️ avatar_url column might not exist yet: $e");
        }

        debugPrint("✅ Profile loaded: ${response['username']}");

        // FIX: Define the dark mode value before using it
        final bool darkModeValue = response['is_dark_mode'] ?? false;

        setState(() {
          userName = response['username']?.toString() ?? defaultUsername;
          email = response['email']?.toString() ?? userEmail;
          profileImageUrl = avatar;
          isDarkMode = darkModeValue;
          notificationsEnabled = response['notifications_enabled'] ?? true;
          _isProfileLoading = false;
        });

        // Apply the theme - FIX: Use the defined variable
        _applyTheme(darkModeValue);
      } else {
        // No profile exists - create one
        debugPrint("📝 Creating new profile...");
        await _createBasicProfile(user, userEmail);
      }
    } catch (e) {
      debugPrint("❌ Error loading user profile: $e");
      
      // Fallback to basic user data
      final user = supabase.auth.currentUser;
      if (mounted && user != null) {
        setState(() {
          userName = user.email?.split('@').first ?? "User";
          email = user.email ?? "No email";
          _isProfileLoading = false;
        });
      } else if (mounted) {
        setState(() {
          _isProfileLoading = false;
        });
      }
    }
  }

  void _applyTheme(bool isDark) {
    if (widget.themeNotifier != null) {
      widget.themeNotifier!.value = isDark ? ThemeMode.dark : ThemeMode.light;
      debugPrint("🎨 Theme applied: ${isDark ? 'Dark' : 'Light'}");
    } else {
      debugPrint("⚠️ themeNotifier is null - cannot apply theme");
    }
  }

  Future<void> _createBasicProfile(User user, String userEmail) async {
    try {
      final defaultUsername = user.email?.split('@').first ?? 'User';
      
      debugPrint("📝 Inserting new profile for user: ${user.id}");
      
      final basicProfile = {
        'id': user.id,
        'username': defaultUsername,
        'email': userEmail,
        'role': 'user',
        'is_dark_mode': false,
        'notifications_enabled': true,
        'created_at': DateTime.now().toIso8601String(),
      };
      
      await supabase.from('profiles').upsert(basicProfile);

      debugPrint("✅ Profile created successfully");

      if (mounted) {
        setState(() {
          userName = defaultUsername;
          email = userEmail;
          isDarkMode = false;
          notificationsEnabled = true;
          _isProfileLoading = false;
        });
        _applyTheme(false);
      }
    } catch (e) {
      debugPrint("❌ Error creating basic profile: $e");
      
      // Even if creation fails, set basic data
      if (mounted) {
        setState(() {
          userName = user.email?.split('@').first ?? "User";
          email = userEmail;
          isDarkMode = false;
          notificationsEnabled = true;
          _isProfileLoading = false;
        });
      }
    }
  }

  Widget _buildProfileLoading() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 20),
      child: Row(
        children: [
          CircleAvatar(
            radius: 40,
            backgroundColor: Colors.grey[300],
            child: const CircularProgressIndicator(),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 120,
                  height: 24,
                  decoration: BoxDecoration(
                    color: Colors.grey[300],
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  width: 180,
                  height: 16,
                  decoration: BoxDecoration(
                    color: Colors.grey[300],
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _toggleDarkMode(bool value) async {
    final user = supabase.auth.currentUser;
    if (user == null) return;

    try {
      // Update in database
      await supabase
          .from('profiles')
          .update({'is_dark_mode': value})
          .eq('id', user.id);

      if (!mounted) return;
      setState(() => isDarkMode = value);

      // Apply theme change
      _applyTheme(value);
      
    } catch (e) {
      debugPrint("❌ Error updating dark mode: $e");
      _safeShowSnackBar("Error updating dark mode", isError: true);
      if (mounted) {
        setState(() => isDarkMode = !value);
      }
    }
  }

  
  Future<void> _toggleNotifications(bool value) async {
    final user = supabase.auth.currentUser;
    if (user == null) return;

    try {
      // Update in database
      await supabase
          .from('profiles')
          .update({'notifications_enabled': value})
          .eq('id', user.id);

      if (!mounted) return;
      setState(() => notificationsEnabled = value);
      
    } catch (e) {
      debugPrint("❌ Error updating notifications: $e");
      _safeShowSnackBar("Error updating notifications", isError: true);
    }
  }

  void _confirmLogout(BuildContext context) {
    if (!mounted) return;

    showDialog(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          title: const Text("Confirm Logout"),
          content: const Text("Are you sure you want to log out?"),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text("No"),
            ),
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext);
                _logout();
              },
              child: const Text("Yes"),
            ),
          ],
        );
      },
    );
  }

  Future<void> _logout() async {
    await supabase.auth.signOut();

    if (mounted) {
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (context) => const SignIn()),
        (route) => false,
      );
    }
  }

  void _safeShowSnackBar(String message, {bool isError = false}) {
    if (mounted) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(message),
              backgroundColor: isError ? Colors.red : Colors.green,
              duration: const Duration(seconds: 3),
            ),
          );
        }
      });
    }
  }

  void _editProfile() {
    if (!mounted) return;

    showDialog(
      context: context,
      builder:
          (context) => EditProfileDialog(
            currentUsername: userName,
            currentAvatarUrl: profileImageUrl,
            onSave: _handleProfileUpdate,
            currentRole: 'user',
          ),
    );
  }

  Future<void> _handleProfileUpdate({
    required String newUsername,
    required XFile? newAvatar,
  }) async {
    final user = supabase.auth.currentUser;
    if (user == null) return;

    try {
      setState(() {
        _isProfileLoading = true;
      });

      final Map<String, dynamic> updateData = {
        'username': newUsername,
      };

      // Handle avatar upload if a new image was selected
      if (newAvatar != null) {
        try {
          debugPrint("🖼️ Starting avatar upload...");

          final bytes = await newAvatar.readAsBytes();
          final fileExt = newAvatar.path.split('.').last.toLowerCase();
          final fileName = '${user.id}.${fileExt == 'jpg' ? 'jpeg' : fileExt}';

          debugPrint("📁 Uploading file: $fileName");

          // Upload to Supabase Storage
          await supabase.storage
              .from('avatars')
              .uploadBinary(
                fileName,
                bytes,
                fileOptions: const FileOptions(upsert: true),
              );

          // Get public URL
          final publicUrl = supabase.storage
              .from('avatars')
              .getPublicUrl(fileName);

          debugPrint("🔗 Avatar URL: $publicUrl");

          updateData['avatar_url'] = publicUrl;
        } catch (e) {
          debugPrint("❌ Error uploading avatar: $e");
          _safeShowSnackBar("Failed to upload image: $e", isError: true);
        }
      }

      // Update profile in database
      debugPrint("💾 Updating profile in database...");
      await supabase
          .from('profiles')
          .update(updateData)
          .eq('id', user.id);

      debugPrint("✅ Profile updated successfully");

      // Reload profile to reflect changes
      await _loadUserProfile();

      _safeShowSnackBar("Profile updated successfully!");
    } catch (e) {
      debugPrint("❌ Error updating profile: $e");
      _safeShowSnackBar(
        "Error updating profile: ${e.toString()}",
        isError: true,
      );
      
      if (mounted) {
        setState(() {
          _isProfileLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Profile Settings'),
        backgroundColor: Colors.indigo,
        actions: [
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(24.0),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: _isProfileLoading
                  ? _buildProfileLoading()
                  : Row(
                      children: [
                        GestureDetector(
                          onTap: () {
                            if (profileImageUrl != null && mounted) {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder:
                                      (_) => FullScreenProfilePic(
                                        imageUrl: profileImageUrl,
                                      ),
                                ),
                              );
                            }
                          },
                          child: Hero(
                            tag: "profilePicHero",
                            child: CircleAvatar(
                              radius: 40,
                              backgroundColor: Colors.grey[300],
                              backgroundImage:
                                  profileImageUrl != null
                                      ? NetworkImage(profileImageUrl!)
                                      : null,
                              child:
                                  profileImageUrl == null
                                      ? const Icon(
                                        Icons.account_circle,
                                        size: 70,
                                        color: Colors.grey,
                                      )
                                      : null,
                            ),
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                userName.isEmpty ? "User" : userName,
                                style: const TextStyle(
                                  fontSize: 24,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Text(
                                email.isEmpty ? "No email" : email,
                                style: TextStyle(
                                  fontSize: 16,
                                  color: Colors.grey[600],
                                ),
                              ),
                              const SizedBox(height: 4),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
            ),
          ),

          const SizedBox(height: 24),

          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.dark_mode),
                  title: const Text("Dark Mode"),
                  trailing: Switch(
                    value: isDarkMode,
                    onChanged: _toggleDarkMode,
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.notifications),
                  title: const Text("Notifications"),
                  trailing: Switch(
                    value: notificationsEnabled,
                    onChanged: _toggleNotifications,
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.edit),
                  title: const Text("Edit Profile"),
                  trailing: const Icon(Icons.arrow_forward_ios),
                  onTap: _editProfile,
                ),
              ],
            ),
          ),

          const SizedBox(height: 24),

          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: () {
                if (mounted) _confirmLogout(context);
              },
              icon: const Icon(Icons.logout),
              label: const Text("Log Out"),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red[50],
                foregroundColor: Colors.red,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// Keep your EditProfileDialog and FullScreenProfilePic classes as they are
class EditProfileDialog extends StatefulWidget {
  final String currentUsername;
  final String currentRole;
  final String? currentAvatarUrl;
  final Function({required String newUsername, required XFile? newAvatar})
  onSave;

  const EditProfileDialog({
    super.key,
    required this.currentUsername,
    required this.currentRole,
    this.currentAvatarUrl,
    required this.onSave,
  });

  @override
  State<EditProfileDialog> createState() => _EditProfileDialogState();
}

class _EditProfileDialogState extends State<EditProfileDialog> {
  final TextEditingController _usernameController = TextEditingController();
  final ImagePicker _picker = ImagePicker();
  XFile? _selectedAvatar;
  Uint8List? _avatarBytes;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _usernameController.text = widget.currentUsername;
  }

  Future<void> _pickImage() async {
    try {
      final XFile? pickedFile = await _picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 80,
        maxWidth: 800,
        maxHeight: 800,
      );

      if (pickedFile != null && mounted) {
        final bytes = await pickedFile.readAsBytes();
        setState(() {
          _selectedAvatar = pickedFile;
          _avatarBytes = bytes;
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text("Failed to pick image: $e")));
      }
    }
  }

  Future<void> _saveProfile() async {
    final newUsername = _usernameController.text.trim();

    if (newUsername.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Username cannot be empty")),
        );
      }
      return;
    }

    if (mounted) {
      setState(() => _isSaving = true);
    }

    try {
      await widget.onSave(newUsername: newUsername, newAvatar: _selectedAvatar);

      if (mounted) {
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text("Error: ${e.toString()}")));
        setState(() => _isSaving = false);
      }
    }
  }

  ImageProvider? _getAvatarImage() {
    if (_avatarBytes != null) {
      return MemoryImage(_avatarBytes!);
    } else if (widget.currentAvatarUrl != null) {
      return NetworkImage(widget.currentAvatarUrl!);
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text("Edit Profile"),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Avatar Section
            Column(
              children: [
                GestureDetector(
                  onTap: _pickImage,
                  child: CircleAvatar(
                    radius: 50,
                    backgroundColor: Colors.grey[300],
                    backgroundImage: _getAvatarImage(),
                    child:
                        _getAvatarImage() == null
                            ? const Icon(
                              Icons.camera_alt,
                              size: 40,
                              color: Colors.grey,
                            )
                            : null,
                  ),
                ),
                const SizedBox(height: 8),
                TextButton.icon(
                  onPressed: _pickImage,
                  icon: const Icon(Icons.edit),
                  label: const Text("Change Photo"),
                ),
              ],
            ),
            const SizedBox(height: 20),

            // Username Field
            TextField(
              controller: _usernameController,
              decoration: const InputDecoration(
                labelText: "Username",
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.person),
              ),
            ),
            const SizedBox(height: 10),

            // Role Display
            Text(
              "Role: ${widget.currentRole}",
              style: TextStyle(color: Colors.grey[600], fontSize: 14),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.of(context).pop(),
          child: const Text("Cancel"),
        ),
        ElevatedButton(
          onPressed: _isSaving ? null : _saveProfile,
          child:
              _isSaving
                  ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                  : const Text("Save"),
        ),
      ],
    );
  }
}

class FullScreenProfilePic extends StatelessWidget {
  final String? imageUrl;

  const FullScreenProfilePic({super.key, this.imageUrl});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: Center(
        child: Hero(
          tag: "profilePicHero",
          child:
              imageUrl != null
                  ? Image.network(
                    imageUrl!,
                    fit: BoxFit.contain,
                    errorBuilder: (context, error, stackTrace) {
                      return const Icon(
                        Icons.error,
                        size: 100,
                        color: Colors.white54,
                      );
                    },
                  )
                  : const Icon(
                    Icons.account_circle,
                    size: 200,
                    color: Colors.white54,
                  ),
        ),
      ),
    );
  }
}