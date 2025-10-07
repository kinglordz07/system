import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class CollaborationScreen extends StatefulWidget {
  const CollaborationScreen({super.key});

  @override
  State<CollaborationScreen> createState() => _CollaborationScreenState();
}

class _CollaborationScreenState extends State<CollaborationScreen> {
  final TextEditingController _messageController = TextEditingController();
  final SupabaseClient _supabase = Supabase.instance.client;

  List<Map<String, dynamic>> _messages = [];
  List<Map<String, dynamic>> _collaborators = [];
  bool _isLoading = false;
  bool isInCollaboration = false;
  String? currentRoomId;
  String? currentRoomName;

  @override
  void initState() {
    super.initState();
    _checkActiveCollaboration();
  }

  Future<void> _checkActiveCollaboration() async {
    try {
      final user = _supabase.auth.currentUser;
      if (user == null) return;

      // Simple check: get the most recent active room for the user
      final response = await _supabase
          .from('collaboration_members')
          .select('room_id')
          .eq('user_id', user.id)
          .limit(1);

      if (response.isNotEmpty) {
        final roomId = response.first['room_id'] as String;
        await _loadRoomData(roomId);
      }
    } catch (error) {
      print('Error checking active collaboration: $error');
    }
  }

  Future<void> _loadRoomData(String roomId) async {
    try {
      setState(() {
        _isLoading = true;
      });

      // Load room details
      final room = await _supabase
          .from('collaboration_rooms')
          .select()
          .eq('id', roomId)
          .single();

      // Load messages
      final messages = await _supabase
          .from('collaboration_messages')
          .select()
          .eq('room_id', roomId)
          .order('sent_at', ascending: true);

      // Load collaborators
      final collaborators = await _supabase
          .from('collaboration_members')
          .select('user_id')
          .eq('room_id', roomId);

      // Get usernames for collaborators
      final collaboratorsWithNames = await Future.wait(
        collaborators.map((collab) async {
          try {
            final profile = await _supabase
                .from('profiles')
                .select('username')
                .eq('id', collab['user_id'])
                .single();
            return {
              'user_id': collab['user_id'],
              'username': profile['username'] ?? 'Unknown',
            };
          } catch (e) {
            return {
              'user_id': collab['user_id'],
              'username': 'Unknown',
            };
          }
        }),
      );

      // Get usernames for messages
      final messagesWithNames = await Future.wait(
        messages.map((message) async {
          try {
            final profile = await _supabase
                .from('profiles')
                .select('username')
                .eq('id', message['sender_id'])
                .single();
            return {
              ...message,
              'username': profile['username'] ?? 'Unknown',
            };
          } catch (e) {
            return {
              ...message,
              'username': 'Unknown',
            };
          }
        }),
      );

      if (mounted) {
        setState(() {
          currentRoomId = roomId;
          currentRoomName = room['name'];
          _messages = List<Map<String, dynamic>>.from(messagesWithNames);
          _collaborators = List<Map<String, dynamic>>.from(collaboratorsWithNames);
          isInCollaboration = true;
          _isLoading = false;
        });
      }

      // Set up real-time for new messages
      _setupRealtime(roomId);

    } catch (error) {
      print('Error loading room data: $error');
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  void _setupRealtime(String roomId) {
    _supabase
        .from('collaboration_messages')
        .stream(primaryKey: ['id'])
        .eq('room_id', roomId)
        .listen((List<Map<String, dynamic>> newMessages) async {
      // Get usernames for new messages
      final newMessagesWithNames = await Future.wait(
        newMessages.map((message) async {
          try {
            final profile = await _supabase
                .from('profiles')
                .select('username')
                .eq('id', message['sender_id'])
                .single();
            return {
              ...message,
              'username': profile['username'] ?? 'Unknown',
            };
          } catch (e) {
            return {
              ...message,
              'username': 'Unknown',
            };
          }
        }),
      );

      if (mounted) {
        setState(() {
          _messages = newMessagesWithNames;
        });
      }
    });
  }

  Future<void> _startCollaboration() async {
    try {
      final user = _supabase.auth.currentUser;
      if (user == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Please login to start collaboration')),
        );
        return;
      }

      // Create new room
      final room = await _supabase
          .from('collaboration_rooms')
          .insert({
            'name': 'New Collaboration',
            'created_by': user.id,
          })
          .select()
          .single();

      // Add creator as member (this should happen via trigger, but we do it manually to be safe)
      await _supabase
          .from('collaboration_members')
          .insert({
            'room_id': room['id'],
            'user_id': user.id,
          });

      // Load the new room
      await _loadRoomData(room['id']);

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Collaboration session started!')),
      );
    } catch (error) {
      print('Error starting collaboration: $error');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to start: $error')),
      );
    }
  }

  Future<void> _leaveCollaboration() async {
    try {
      final user = _supabase.auth.currentUser;
      if (user != null && currentRoomId != null) {
        // Remove user from members
        await _supabase
            .from('collaboration_members')
            .delete()
            .eq('room_id', currentRoomId!)
            .eq('user_id', user.id);

        // If user is the only member, deactivate the room
        final remainingMembers = await _supabase
            .from('collaboration_members')
            .select()
            .eq('room_id', currentRoomId!);

        if (remainingMembers.isEmpty) {
          await _supabase
              .from('collaboration_rooms')
              .update({'is_active': false})
              .eq('id', currentRoomId!);
        }
      }

      setState(() {
        isInCollaboration = false;
        currentRoomId = null;
        currentRoomName = null;
        _messages.clear();
        _collaborators.clear();
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Left the collaboration')),
      );
    } catch (error) {
      print('Error leaving collaboration: $error');
    }
  }

  Future<void> _sendMessage() async {
    if (_messageController.text.isEmpty || currentRoomId == null) return;

    try {
      final user = _supabase.auth.currentUser;
      if (user == null) return;

      await _supabase
          .from('collaboration_messages')
          .insert({
            'room_id': currentRoomId!,
            'sender_id': user.id,
            'message': _messageController.text,
          });

      _messageController.clear();
    } catch (error) {
      print('Error sending message: $error');
    }
  }

  @override
  void dispose() {
    _messageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(currentRoomName ?? 'Collaboration'),
        backgroundColor: Colors.indigo,
      ),
      body: Column(
        children: [
          // Control Button
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: isInCollaboration
                ? ElevatedButton.icon(
                    onPressed: _leaveCollaboration,
                    icon: const Icon(Icons.exit_to_app),
                    label: const Text('Leave Collaboration'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.red,
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                    ),
                  )
                : ElevatedButton.icon(
                    onPressed: _startCollaboration,
                    icon: const Icon(Icons.group_add),
                    label: const Text('Start Collaboration'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.green,
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                    ),
                  ),
          ),

          if (isInCollaboration) ...[
            // Collaborators Section
            Card(
              margin: const EdgeInsets.all(16),
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.people, color: Colors.indigo),
                        SizedBox(width: 8),
                        Text(
                          'Collaborators',
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (_collaborators.isEmpty)
                      const Center(
                        child: Column(
                          children: [
                            Icon(Icons.people_outline, size: 48, color: Colors.grey),
                            SizedBox(height: 8),
                            Text("No collaborators yet", style: TextStyle(color: Colors.grey)),
                          ],
                        ),
                      )
                    else
                      Column(
                        children: _collaborators.map((collaborator) => ListTile(
                          leading: CircleAvatar(
                            backgroundColor: Colors.indigo,
                            child: Text(
                              collaborator['username'][0],
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                            ),
                          ),
                          title: Text(collaborator['username']),
                        )).toList(),
                      ),
                  ],
                ),
              ),
            ),

            // Chat Section
            Expanded(
              child: Card(
                margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: Column(
                  children: [
                    // Chat Header
                    const Padding(
                      padding: EdgeInsets.all(16.0),
                      child: Row(
                        children: [
                          Icon(Icons.chat, color: Colors.indigo),
                          SizedBox(width: 8),
                          Text(
                            'Collaboration Chat',
                            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                          ),
                          Spacer(),
                        ],
                      ),
                    ),
                    const Divider(height: 1),

                    // Messages
                    Expanded(
                      child: _messages.isEmpty
                          ? const Center(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.chat_bubble_outline, size: 64, color: Colors.grey),
                                  SizedBox(height: 16),
                                  Text("No messages yet", style: TextStyle(color: Colors.grey)),
                                  Text("Start the conversation!", style: TextStyle(color: Colors.grey)),
                                ],
                              ),
                            )
                          : ListView.builder(
                              padding: const EdgeInsets.all(16),
                              itemCount: _messages.length,
                              itemBuilder: (context, index) {
                                final message = _messages[index];
                                final isMe = message['sender_id'] == _supabase.auth.currentUser?.id;
                                
                                return Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 4),
                                  child: Row(
                                    mainAxisAlignment: isMe ? MainAxisAlignment.end : MainAxisAlignment.start,
                                    children: [
                                      if (!isMe) 
                                        CircleAvatar(
                                          radius: 16,
                                          backgroundColor: Colors.green,
                                          child: Text(
                                            message['username'][0],
                                            style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
                                          ),
                                        ),
                                      if (!isMe) const SizedBox(width: 8),
                                      Flexible(
                                        child: Container(
                                          padding: const EdgeInsets.all(12),
                                          decoration: BoxDecoration(
                                            color: isMe ? Colors.indigo : Colors.grey[300],
                                            borderRadius: BorderRadius.circular(12),
                                          ),
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              if (!isMe)
                                                Text(
                                                  message['username'],
                                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                                                ),
                                              Text(message['message']),
                                              const SizedBox(height: 4),
                                              Text(
                                                _formatTime(message['sent_at']),
                                                style: TextStyle(
                                                  fontSize: 10,
                                                  color: isMe ? Colors.white70 : Colors.grey[600],
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                      if (isMe) const SizedBox(width: 8),
                                      if (isMe)
                                        const CircleAvatar(
                                          radius: 16,
                                          backgroundColor: Colors.indigo,
                                          child: Text(
                                            "Y",
                                            style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
                                          ),
                                        ),
                                    ],
                                  ),
                                );
                              },
                            ),
                    ),

                    // Message Input
                    Padding(
                      padding: const EdgeInsets.all(12.0),
                      child: Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _messageController,
                              decoration: InputDecoration(
                                hintText: "Type a message...",
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(24)),
                                contentPadding: const EdgeInsets.symmetric(horizontal: 16),
                              ),
                              onSubmitted: (_) => _sendMessage(),
                            ),
                          ),
                          const SizedBox(width: 8),
                          CircleAvatar(
                            backgroundColor: Colors.indigo,
                            child: IconButton(
                              icon: const Icon(Icons.send, color: Colors.white),
                              onPressed: _sendMessage,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ] else 
            // Welcome Screen
            Expanded(
              child: Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.group_work, size: 100, color: Colors.indigo.withOpacity(0.3)),
                    const SizedBox(height: 24),
                    const Text(
                      'Start Collaborating',
                      style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.indigo),
                    ),
                    const SizedBox(height: 16),
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 32.0),
                      child: Text(
                        'Create a collaboration session to work together with others in real-time.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 16, color: Colors.grey),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  String _formatTime(String timestamp) {
    try {
      final dateTime = DateTime.parse(timestamp);
      return '${dateTime.hour.toString().padLeft(2, '0')}:${dateTime.minute.toString().padLeft(2, '0')}';
    } catch (e) {
      return '';
    }
  }
}