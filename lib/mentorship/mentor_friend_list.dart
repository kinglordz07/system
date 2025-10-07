import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:codexhub01/mentorship/livecodereview_screen.dart';
import 'package:codexhub01/mentorship/mentee_model.dart';

class MentorFriendList extends StatefulWidget {
  const MentorFriendList({super.key});

  @override
  State<MentorFriendList> createState() => _MentorFriendListState();
}

class _MentorFriendListState extends State<MentorFriendList> {
  final SupabaseClient supabase = Supabase.instance.client;
  List<Mentee> mentees = [];
  bool isLoading = true;
  String errorMessage = '';
  String searchQuery = '';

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

      // Fetch mentees from friend list
      final response = await supabase
          .from('friends')
          .select('''
            friend_id,
            users!friend_id (
              id, 
              email, 
              full_name,
              avatar_url,
              last_seen,
              current_project,
              skill_level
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
          // Use the fromJson factory method instead of direct constructor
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

  List<Mentee> get filteredMentees {
    if (searchQuery.isEmpty) return mentees;
    return mentees.where((mentee) {
      return mentee.nickName.toLowerCase().contains(searchQuery.toLowerCase()) ||
             mentee.email.toLowerCase().contains(searchQuery.toLowerCase()) ||
             (mentee.currentProject ?? '').toLowerCase().contains(searchQuery.toLowerCase());
    }).toList();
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
        title: const Text('My Mentees'),
        backgroundColor: Colors.indigo,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: isLoading ? null : _loadMentees,
            tooltip: 'Refresh',
          ),
        ],
      ),
      body: Column(
        children: [
          // Search Bar
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: TextField(
              decoration: InputDecoration(
                hintText: 'Search mentees...',
                prefixIcon: const Icon(Icons.search),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onChanged: (value) {
                setState(() {
                  searchQuery = value;
                });
              },
            ),
          ),

          // Stats Header
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.indigo.shade50,
              border: Border.all(color: Colors.indigo.shade100),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _buildStatItem('Total', mentees.length.toString(), Icons.group),
                _buildStatItem(
                  'Active', 
                  mentees.where((m) => 
                    (_formatLastSeen(m.lastSeen).contains('m') || 
                     _formatLastSeen(m.lastSeen).contains('h'))
                  ).length.toString(), 
                  Icons.online_prediction
                ),
                _buildStatItem(
                  'Beginners', 
                  mentees.where((m) => 
                    (m.skillLevel?.toLowerCase() ?? '') == 'beginner'
                  ).length.toString(), 
                  Icons.school
                ),
              ],
            ),
          ),

          // Error Message
          if (errorMessage.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8),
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
                    IconButton(
                      icon: const Icon(Icons.close, size: 16),
                      onPressed: () {
                        setState(() {
                          errorMessage = '';
                        });
                      },
                    ),
                  ],
                ),
              ),
            ),

          // Loading or Mentees List
          Expanded(
            child: isLoading
                ? const Center(child: CircularProgressIndicator())
                : filteredMentees.isEmpty
                    ? _buildEmptyState()
                    : ListView.builder(
                        itemCount: filteredMentees.length,
                        itemBuilder: (context, index) {
                          final mentee = filteredMentees[index];
                          return _buildMenteeCard(mentee, context);
                        },
                      ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () {
          _showAddMenteeDialog(context);
        },
        backgroundColor: Colors.indigo,
        child: const Icon(Icons.person_add, color: Colors.white),
      ),
    );
  }

  Widget _buildStatItem(String label, String value, IconData icon) {
    return Column(
      children: [
        Icon(icon, size: 24, color: Colors.indigo),
        const SizedBox(height: 4),
        Text(
          value,
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: Colors.indigo,
          ),
        ),
        Text(
          label,
          style: const TextStyle(
            fontSize: 12,
            color: Colors.grey,
          ),
        ),
      ],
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
                Expanded(
                  child: Text(
                    mentee.currentProject ?? 'No project',
                    style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                    overflow: TextOverflow.ellipsis,
                  ),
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
        trailing: PopupMenuButton(
          icon: const Icon(Icons.more_vert),
          itemBuilder: (context) => [
            const PopupMenuItem(
              value: 'review',
              child: ListTile(
                leading: Icon(Icons.code),
                title: Text('Code Review'),
              ),
            ),
          ],
          onSelected: (value) {
            switch (value) {
              case 'review':
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => LiveCodeReviewScreen(mentee: mentee),
                  ),
                );
                break;
            }
          },
        ),
        onTap: () {
          _showMenteeActions(context, mentee);
        },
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
            'No Mentees Yet',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          const Text(
            'Start building your mentorship network by adding mentees',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.grey),
          ),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            onPressed: () {
              _showAddMenteeDialog(context);
            },
            icon: const Icon(Icons.person_add),
            label: const Text('Add Your First Mentee'),
          ),
        ],
      ),
    );
  }

  void _showMenteeActions(BuildContext context, Mentee mentee) {
    showModalBottomSheet(
      context: context,
      builder: (context) {
        return Container(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.code, color: Colors.blue),
                title: const Text('Code Review'),
                onTap: () {
                  Navigator.pop(context);
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => LiveCodeReviewScreen(mentee: mentee),
                    ),
                  );
                },
              ),
              ListTile(
                leading: const Icon(Icons.visibility, color: Colors.purple),
                title: const Text('View Progress'),
                onTap: () {
                  Navigator.pop(context);
                  // Navigate to progress tracker for this mentee
                },
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
            ],
          ),
        );
      },
    );
  }

  void _showAddMenteeDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Add Mentee'),
        content: const Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('To add a mentee, you can:'),
            SizedBox(height: 8),
            ListTile(
              leading: Icon(Icons.person_search),
              title: Text('Search by email'),
              subtitle: Text('Find users by their email address'),
            ),
            ListTile(
              leading: Icon(Icons.qr_code),
              title: Text('Share invite code'),
              subtitle: Text('Generate a unique invite code'),
            ),
            ListTile(
              leading: Icon(Icons.group),
              title: Text('From community'),
              subtitle: Text('Browse community members'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              // Navigate to search users screen
            },
            child: const Text('Search Users'),
          ),
        ],
      ),
    );
  }
}