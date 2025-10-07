import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:codexhub01/mentorship/mentee_model.dart';
import 'package:codexhub01/mentorship/livecodereview_screen.dart';

class MenteeSelectionScreen extends StatefulWidget {
  const MenteeSelectionScreen({super.key});

  @override
  State<MenteeSelectionScreen> createState() => _MenteeSelectionScreenState();
}

class _MenteeSelectionScreenState extends State<MenteeSelectionScreen> {
  final SupabaseClient supabase = Supabase.instance.client;
  List<Mentee> mentees = [];
  bool isLoading = true;
  String errorMessage = '';

  @override
  void initState() {
    super.initState();
    _loadMentees();
  }

  Future<void> _loadMentees() async {
    try {
      setState(() {
        isLoading = true;
        errorMessage = '';
      });

      final currentUser = supabase.auth.currentUser;
      if (currentUser == null) {
        setState(() {
          errorMessage = 'User not logged in';
          isLoading = false;
        });
        return;
      }

      // Fetch mentees from friends table
      final response = await supabase
          .from('friends')
          .select('''
            friend_id,
            users:friend_id (
              id, 
              email, 
              full_name,
              avatar_url,
              last_seen,
              current_project,
              skill_level,
              role
            )
          ''')
          .eq('user_id', currentUser.id)
          .eq('relationship_type', 'mentor-mentee')
          .eq('status', 'accepted');

      if (response.isEmpty) {
        setState(() {
          mentees = [];
          isLoading = false;
        });
        return;
      }

      final List<Mentee> loadedMentees = [];
      
      for (final item in response) {
        final userData = item['users'];
        if (userData != null) {
          loadedMentees.add(Mentee.fromJson(userData));
        }
      }

      setState(() {
        mentees = loadedMentees;
        isLoading = false;
      });

    } catch (e) {
      setState(() {
        errorMessage = 'Failed to load mentees: $e';
        isLoading = false;
      });
    }
  }

  String _formatLastSeen(String? lastSeen) {
    if (lastSeen == null) return 'Unknown';
    try {
      final lastSeenDate = DateTime.parse(lastSeen);
      final now = DateTime.now();
      final difference = now.difference(lastSeenDate);
      if (difference.inMinutes < 1) return 'Just now';
      if (difference.inMinutes < 60) return '${difference.inMinutes}m ago';
      if (difference.inHours < 24) return '${difference.inHours}h ago';
      return '${difference.inDays}d ago';
    } catch (e) {
      return 'Unknown';
    }
  }

  Color _getSkillLevelColor(String? level) {
    switch (level?.toLowerCase()) {
      case 'beginner':
        return Colors.green;
      case 'intermediate':
        return Colors.orange;
      case 'advanced':
        return Colors.red;
      default:
        return Colors.blue;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Select Mentee for Code Review'),
        backgroundColor: Colors.indigo,
      ),
      body: Column(
        children: [
          // Header
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Colors.indigo.shade50, Colors.blue.shade50],
              ),
            ),
            child: Column(
              children: [
                const Icon(Icons.groups, size: 48, color: Colors.indigo),
                const SizedBox(height: 8),
                const Text(
                  'Choose a Mentee to Review',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: Colors.indigo,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  isLoading ? 'Loading...' : '${mentees.length} mentees available',
                  style: const TextStyle(color: Colors.indigo),
                ),
              ],
            ),
          ),

          // Error Message
          if (errorMessage.isNotEmpty)
            Padding(
              padding: const EdgeInsets.all(16.0),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.red.shade50,
                  border: Border.all(color: Colors.red),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.error_outline, color: Colors.red),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        errorMessage,
                        style: const TextStyle(color: Colors.red),
                      ),
                    ),
                  ],
                ),
              ),
            ),

          // Loading Indicator or Mentees List
          Expanded(
            child: isLoading
                ? const Center(child: CircularProgressIndicator())
                : mentees.isEmpty
                    ? _buildEmptyState()
                    : ListView.builder(
                        itemCount: mentees.length,
                        itemBuilder: (context, index) {
                          final mentee = mentees[index];
                          return _buildMenteeCard(mentee, context);
                        },
                      ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.group_off, size: 64, color: Colors.grey),
          const SizedBox(height: 16),
          const Text(
            'No Mentees Found',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          const Text(
            'You don\'t have any mentees assigned yet.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.grey),
          ),
        ],
      ),
    );
  }

  Widget _buildMenteeCard(Mentee mentee, BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      elevation: 2,
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: Colors.indigo.shade100,
          child: Text(
            mentee.avatar,
            style: const TextStyle(fontSize: 20),
          ),
        ),
        title: Text(
          mentee.nickName,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(mentee.email),
            const SizedBox(height: 4),
            Row(
              children: [
                Icon(Icons.work_outline, size: 14, color: Colors.grey.shade600),
                const SizedBox(width: 4),
                Text(
                  mentee.currentProject ?? 'No project',
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                ),
              ],
            ),
            const SizedBox(height: 2),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: _getSkillLevelColor(mentee.skillLevel),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    mentee.skillLevel ?? 'Unknown',
                    style: const TextStyle(
                      fontSize: 10,
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const Spacer(),
                Icon(Icons.access_time, size: 12, color: Colors.grey.shade500),
                const SizedBox(width: 4),
                Text(
                  _formatLastSeen(mentee.lastSeen),
                  style: TextStyle(fontSize: 11, color: Colors.grey.shade500),
                ),
              ],
            ),
          ],
        ),
        trailing: const Icon(Icons.arrow_forward_ios, size: 16),
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => LiveCodeReviewScreen(mentee: mentee),
            ),
          );
        },
      ),
    );
  }
}