// ignore_for_file: use_build_context_synchronously

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:codexhub01/mentorship/mentee_model.dart';

class MenteeMessagingScreen extends StatefulWidget {
  final Mentee? mentee;
  const MenteeMessagingScreen({super.key, this.mentee});

  @override
  MenteeMessagingScreenState createState() => MenteeMessagingScreenState();
}

class MenteeMessagingScreenState extends State<MenteeMessagingScreen> {
  final SupabaseClient supabase = Supabase.instance.client;
  final TextEditingController messageController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  
  List<Message> messages = [];
  bool isLoading = true;
  String errorMessage = '';
  RealtimeChannel? _messageChannel;
  String currentUserId = '';

  @override
  void initState() {
    super.initState();
    _initializeMessaging();
  }

  @override
  void dispose() {
    _messageChannel?.unsubscribe();
    super.dispose();
  }

  Future<void> _initializeMessaging() async {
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

      currentUserId = currentUser.id;
      await _loadMessages();
      _setupRealtimeSubscription();

      setState(() {
        isLoading = false;
      });

    } catch (e) {
      setState(() {
        errorMessage = 'Failed to initialize messaging: $e';
        isLoading = false;
      });
    }
  }

  Future<void> _loadMessages() async {
    try {
      final currentUser = supabase.auth.currentUser;
      if (currentUser == null) return;

      if (widget.mentee != null) {
        // FIXED: Use basic eq methods instead of filter/or
        // Get messages from current user to mentee
        final query1 = supabase
            .from('messages')
            .select('''
              *,
              sender:sender_id (
                id,
                full_name,
                email
              ),
              receiver:receiver_id (
                id,
                full_name,
                email
              )
            ''')
            .eq('sender_id', currentUser.id)
            .eq('receiver_id', widget.mentee!.id)
            .order('created_at', ascending: true);

        // Get messages from mentee to current user  
        final query2 = supabase
            .from('messages')
            .select('''
              *,
              sender:sender_id (
                id,
                full_name,
                email
              ),
              receiver:receiver_id (
                id,
                full_name,
                email
              )
            ''')
            .eq('sender_id', widget.mentee!.id)
            .eq('receiver_id', currentUser.id)
            .order('created_at', ascending: true);

        // FIXED: Remove .execute() - just await the query directly
        final response1 = await query1;
        final response2 = await query2;

        final List<Message> loadedMessages = [];
        
        // Process first query
        if (response1.isNotEmpty) {
          for (final item in response1) {
            final senderData = item['sender'];
            loadedMessages.add(Message(
              id: item['id']?.toString() ?? '',
              senderId: item['sender_id']?.toString() ?? '',
              receiverId: item['receiver_id']?.toString() ?? '',
              message: item['message'] ?? '',
              messageType: item['message_type'] ?? 'text',
              roomId: item['room_id']?.toString(),
              read: item['read'] ?? false,
              timestamp: DateTime.parse(item['created_at']),
              senderName: senderData?['full_name']?.toString() ?? 'Unknown',
            ));
          }
        }

        // Process second query
        if (response2.isNotEmpty) {
          for (final item in response2) {
            final senderData = item['sender'];
            loadedMessages.add(Message(
              id: item['id']?.toString() ?? '',
              senderId: item['sender_id']?.toString() ?? '',
              receiverId: item['receiver_id']?.toString() ?? '',
              message: item['message'] ?? '',
              messageType: item['message_type'] ?? 'text',
              roomId: item['room_id']?.toString(),
              read: item['read'] ?? false,
              timestamp: DateTime.parse(item['created_at']),
              senderName: senderData?['full_name']?.toString() ?? 'Unknown',
            ));
          }
        }

        // Sort by timestamp
        loadedMessages.sort((a, b) => a.timestamp.compareTo(b.timestamp));

        setState(() {
          messages.clear();
          messages.addAll(loadedMessages);
        });

      } else {
        // For all messages view - just get messages where current user is sender
        final response = await supabase
            .from('messages')
            .select('''
              *,
              sender:sender_id (
                id,
                full_name,
                email
              ),
              receiver:receiver_id (
                id,
                full_name,
                email
              )
            ''')
            .eq('sender_id', currentUser.id)
            .order('created_at', ascending: true);

        if (response.isNotEmpty) {
          final List<Message> loadedMessages = [];
          
          for (final item in response) {
            final senderData = item['sender'];
            loadedMessages.add(Message(
              id: item['id']?.toString() ?? '',
              senderId: item['sender_id']?.toString() ?? '',
              receiverId: item['receiver_id']?.toString() ?? '',
              message: item['message'] ?? '',
              messageType: item['message_type'] ?? 'text',
              roomId: item['room_id']?.toString(),
              read: item['read'] ?? false,
              timestamp: DateTime.parse(item['created_at']),
              senderName: senderData?['full_name']?.toString() ?? 'Unknown',
            ));
          }

          setState(() {
            messages.clear();
            messages.addAll(loadedMessages);
          });
        }
      }

      // Scroll to bottom
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scrollController.hasClients) {
          _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
        }
      });
    } catch (e) {
      ('Error loading messages: $e');
    }
  }

  void _setupRealtimeSubscription() {
    final currentUser = supabase.auth.currentUser;
    if (currentUser == null) return;

    _messageChannel = supabase.channel('messages');
    
    _messageChannel!.onPostgresChanges(
      event: PostgresChangeEvent.all,
      schema: 'public',
      table: 'messages',
      callback: (payload) {
        final newMessage = payload.newRecord;
        final String senderId = newMessage['sender_id']?.toString() ?? '';
        final String receiverId = newMessage['receiver_id']?.toString() ?? '';
        
        // Client-side filtering
        if (widget.mentee != null) {
          final bool isFromMenteeToUser = senderId == widget.mentee!.id && receiverId == currentUser.id;
          final bool isFromUserToMentee = senderId == currentUser.id && receiverId == widget.mentee!.id;
          
          if (!isFromMenteeToUser && !isFromUserToMentee) {
            return;
          }
        } else {
          if (senderId != currentUser.id && receiverId != currentUser.id) {
            return;
          }
        }

        final message = Message(
          id: newMessage['id']?.toString() ?? '',
          senderId: senderId,
          receiverId: receiverId,
          message: newMessage['message'] ?? '',
          messageType: newMessage['message_type'] ?? 'text',
          roomId: newMessage['room_id']?.toString(),
          read: newMessage['read'] ?? false,
          timestamp: DateTime.parse(newMessage['created_at']),
          senderName: senderId == currentUser.id ? 'You' : 'Mentor',
        );

        setState(() {
          if (!messages.any((m) => m.id == message.id)) {
            messages.add(message);
            messages.sort((a, b) => a.timestamp.compareTo(b.timestamp));
          }
        });

        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_scrollController.hasClients) {
            _scrollController.animateTo(
              _scrollController.position.maxScrollExtent,
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeOut,
            );
          }
        });

        if (receiverId == currentUser.id) {
          _markMessageAsRead(newMessage['id'].toString());
        }
            },
    );

    _messageChannel!.subscribe();
  }

  Future<void> _markMessageAsRead(String messageId) async {
    try {
      await supabase
          .from('messages')
          .update({'read': true})
          .eq('id', messageId);
    } catch (e) {
      ('Error marking message as read: $e');
    }
  }

  Future<void> _sendMessage() async {
    if (messageController.text.trim().isEmpty) return;

    try {
      final currentUser = supabase.auth.currentUser;
      if (currentUser == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("You must be logged in to send messages")),
        );
        return;
      }

      String? receiverId;
      if (widget.mentee != null) {
        receiverId = widget.mentee!.id;
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Please select a user to message")),
        );
        return;
      }

      String roomId = _getRoomId(currentUser.id, receiverId);

      await supabase
          .from('messages')
          .insert({
            'sender_id': currentUser.id,
            'receiver_id': receiverId,
            'message': messageController.text.trim(),
            'message_type': 'text',
            'room_id': roomId,
            'read': false,
          });

      messageController.clear();

    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("Failed to send message: $e")),
      );
    }
  }

  String _getRoomId(String user1, String user2) {
    List<String> users = [user1, user2]..sort();
    return 'chat_${users[0]}_${users[1]}';
  }

  String _formatTime(DateTime time) {
    return '${time.hour % 12 == 0 ? 12 : time.hour % 12}:${time.minute.toString().padLeft(2, '0')} ${time.hour >= 12 ? 'PM' : 'AM'}';
  }

  void _startVideoCall() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Video Call'),
        content: const Text('Video call functionality would be integrated with a service like WebRTC, Zoom, or Google Meet.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.mentee != null 
          ? 'Chat with ${widget.mentee!.nickName}' 
          : 'Messages'
        ),
        backgroundColor: Colors.indigo,
        actions: [
          IconButton(
            icon: const Icon(Icons.videocam),
            onPressed: _startVideoCall,
            tooltip: 'Start Video Call',
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: isLoading ? null : _loadMessages,
            tooltip: 'Refresh Messages',
          ),
        ],
      ),
      body: Column(
        children: [
          if (errorMessage.isNotEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              color: Colors.red.shade50,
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

          Expanded(
            child: isLoading
                ? const Center(child: CircularProgressIndicator())
                : messages.isEmpty
                    ? _buildEmptyState()
                    : ListView.builder(
                        controller: _scrollController,
                        padding: const EdgeInsets.all(8),
                        itemCount: messages.length,
                        itemBuilder: (context, index) {
                          final message = messages[index];
                          final bool isCurrentUser = message.senderId == currentUserId;
                          
                          return ChatBubble(
                            message: message.message,
                            time: _formatTime(message.timestamp),
                            isCurrentUser: isCurrentUser,
                            isRead: message.read,
                            senderName: message.senderName,
                          );
                        },
                      ),
          ),
          
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.grey[100],
              border: Border(top: BorderSide(color: Colors.grey[300]!)),
            ),
            child: Row(
              children: [
                IconButton(
                  icon: const Icon(Icons.attach_file),
                  onPressed: () {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text("File attachment functionality would be implemented here")),
                    );
                  },
                ),
                Expanded(
                  child: TextField(
                    controller: messageController,
                    decoration: InputDecoration(
                      hintText: "Type a message...",
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                      ),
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
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.chat, size: 64, color: Colors.grey.shade300),
          const SizedBox(height: 16),
          Text(
            widget.mentee != null ? 'No Messages Yet' : 'No Conversations',
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Text(
            widget.mentee != null 
              ? 'Start the conversation by sending a message'
              : 'Select a user to start messaging',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.grey),
          ),
        ],
      ),
    );
  }
}

class ChatBubble extends StatelessWidget {
  final String message;
  final String time;
  final bool isCurrentUser;
  final bool isRead;
  final String senderName;

  const ChatBubble({
    super.key,
    required this.message,
    required this.time,
    required this.isCurrentUser,
    required this.isRead,
    this.senderName = 'User',
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: isCurrentUser ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          if (!isCurrentUser)
            Padding(
              padding: const EdgeInsets.only(left: 8.0, bottom: 4.0),
              child: Text(
                senderName,
                style: const TextStyle(
                  fontSize: 12,
                  color: Colors.grey,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          Row(
            mainAxisAlignment: isCurrentUser ? MainAxisAlignment.end : MainAxisAlignment.start,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (!isCurrentUser)
                const CircleAvatar(
                  radius: 14,
                  backgroundColor: Colors.grey,
                  child: Icon(Icons.person, size: 16, color: Colors.white),
                ),
              if (!isCurrentUser) const SizedBox(width: 6),
              Flexible(
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: isCurrentUser ? Colors.indigo : Colors.grey[300],
                    borderRadius: BorderRadius.only(
                      topLeft: const Radius.circular(16),
                      topRight: const Radius.circular(16),
                      bottomLeft: isCurrentUser ? const Radius.circular(16) : const Radius.circular(4),
                      bottomRight: isCurrentUser ? const Radius.circular(4) : const Radius.circular(16),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        message,
                        style: TextStyle(
                          color: isCurrentUser ? Colors.white : Colors.black,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            time,
                            style: TextStyle(
                              fontSize: 10,
                              color: isCurrentUser ? Colors.white70 : Colors.black54,
                            ),
                          ),
                          if (isCurrentUser && isRead) ...[
                            const SizedBox(width: 4),
                            Icon(
                              Icons.done_all,
                              size: 12,
                              color: Colors.white70,
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              if (isCurrentUser) const SizedBox(width: 6),
              if (isCurrentUser)
                const CircleAvatar(
                  radius: 14,
                  backgroundColor: Colors.indigo,
                  child: Icon(Icons.person, size: 16, color: Colors.white),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class Message {
  final String id;
  final String senderId;
  final String receiverId;
  final String message;
  final String messageType;
  final String? roomId;
  final bool read;
  final DateTime timestamp;
  final String senderName;

  Message({
    required this.id,
    required this.senderId,
    required this.receiverId,
    required this.message,
    required this.messageType,
    this.roomId,
    required this.read,
    required this.timestamp,
    required this.senderName,
  });
}