import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'dart:async';

class FriendList extends StatefulWidget {
  const FriendList({super.key});

  @override
  State<FriendList> createState() => _FriendListState();
}

class _FriendListState extends State<FriendList> {
  final SupabaseClient _supabase = Supabase.instance.client;
  final String? _currentUserId = Supabase.instance.client.auth.currentUser?.id;

  List<Map<String, dynamic>> _allFriends = [];
  List<Map<String, dynamic>> _nonFriends = [];
  List<Map<String, dynamic>> _friendRequests = [];

  String _searchQuery = '';
  bool _isLoading = true;
  String? _errorMessage;
  Timer? _searchTimer;
  bool _isSendingRequest = false;
  bool _isProcessingRequest = false;

  @override
  void initState() {
    super.initState();
    _loadFriendData();
  }

  @override
  void dispose() {
    _searchTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadFriendData() async {
    if (_currentUserId == null) {
      setState(() {
        _errorMessage = 'You must be logged in to view friends';
        _isLoading = false;
      });
      return;
    }

    try {
      print('Loading friend data for user: $_currentUserId');
      
      // Load friends
      final friendsResponse = await _supabase
          .from('friends')
          .select('friend_id, status')
          .eq('user_id', _currentUserId)
          .eq('status', 'accepted');

      print('Raw friends response: $friendsResponse');

      // Handle both List and dynamic response types
      List<dynamic> friendsList = [];
      friendsList = friendsResponse;
    
      final friendIds = friendsList
          .map((item) => item['friend_id']?.toString())
          .where((id) => id != null && id.isNotEmpty)
          .cast<String>()
          .toList();

      print('Found ${friendIds.length} friend IDs: $friendIds');

      // Load friend profiles
      if (friendIds.isNotEmpty) {
        List<Map<String, dynamic>> friendsProfiles = [];
        
        // Use a single query to get all friend profiles at once
        final profilesResponse = await _supabase
            .from('profiles')
            .select('id, username, email, avatar_url')
            .inFilter('id', friendIds);

        print('Profiles response: $profilesResponse');

        if (profilesResponse.isNotEmpty) {
          friendsProfiles = List<Map<String, dynamic>>.from(profilesResponse);
        } else {
          // Fallback: load profiles one by one with proper null handling
          for (final friendId in friendIds) {
            try {
              final profile = await _supabase
                  .from('profiles')
                  .select('id, username, email, avatar_url')
                  .eq('id', friendId)
                  .maybeSingle();
              
              if (profile != null && profile.isNotEmpty) {
                friendsProfiles.add(profile);
              } else {
                print('⚠️ Profile not found for friend ID: $friendId');
              }
            } catch (e) {
              print('Error loading profile for $friendId: $e');
            }
          }
        }

        setState(() {
          _allFriends = friendsProfiles;
        });
      } else {
        setState(() {
          _allFriends = [];
        });
      }

      // Load pending friend requests
      final requestsResponse = await _supabase
          .from('friend_requests')
          .select('sender_id, status')
          .eq('receiver_id', _currentUserId)
          .eq('status', 'pending');

      print('Raw requests response: $requestsResponse');

      List<dynamic> requestsList = [];
      requestsList = requestsResponse;
    
      final requestIds = requestsList
          .map((item) => item['sender_id']?.toString())
          .where((id) => id != null && id.isNotEmpty)
          .cast<String>()
          .toList();

      print('Found ${requestIds.length} pending requests: $requestIds');

      // Load request sender profiles
      if (requestIds.isNotEmpty) {
        List<Map<String, dynamic>> requestProfiles = [];
        
        // Use batch loading for request profiles too
        final requestProfilesResponse = await _supabase
            .from('profiles')
            .select('id, username, email, avatar_url')
            .inFilter('id', requestIds);

        if (requestProfilesResponse.isNotEmpty) {
          requestProfiles = List<Map<String, dynamic>>.from(requestProfilesResponse);
        } else {
          // Fallback with proper null handling
          for (final requestId in requestIds) {
            try {
              final profile = await _supabase
                  .from('profiles')
                  .select('id, username, email, avatar_url')
                  .eq('id', requestId)
                  .single();
              
              requestProfiles.add(profile);
            } catch (e) {
              print('Error loading request profile for $requestId: $e');
            }
          }
        }

        setState(() {
          _friendRequests = requestProfiles;
        });
      } else {
        setState(() {
          _friendRequests = [];
        });
      }

      // Load random suggestions
      await _loadRandomSuggestions();

      setState(() {
        _isLoading = false;
        _errorMessage = null;
      });

      print('Final state - Friends: ${_allFriends.length}, Requests: ${_friendRequests.length}, Suggestions: ${_nonFriends.length}');
      
    } catch (e) {
      print('Error in _loadFriendData: $e');
      setState(() {
        _allFriends = [];
        _nonFriends = [];
        _friendRequests = [];
        _isLoading = false;
        _errorMessage = 'Failed to load friend data: ${e.toString()}';
      });
    }
  }

  Future<void> _loadRandomSuggestions() async {
    if (_currentUserId == null) return;

    try {
      // Get ALL users except current user with avatar_url
      final allUsersResponse = await _supabase
          .from('profiles')
          .select('id, username, email, created_at, avatar_url')
          .neq('id', _currentUserId)
          .limit(50);

      if (allUsersResponse.isEmpty) {
        print('❌ No other users found in database');
        return;
      }

      List<dynamic> allUsersList = [];
      allUsersList = allUsersResponse;
    
      final allUsers = allUsersList.cast<Map<String, dynamic>>();
      print('📊 Found ${allUsers.length} potential users');

      // Get exclusion lists
      final friends = await _getFriendIds();
      final pendingRequests = await _getPendingRequestIds();

      print('🚫 Excluding ${friends.length} friends and ${pendingRequests.length} pending requests');

      // Filter available users
      final availableUsers = allUsers.where((user) {
        final userId = user['id'].toString();
        return !friends.contains(userId) && !pendingRequests.contains(userId);
      }).toList();

      print('✅ Available users: ${availableUsers.length}');

      if (availableUsers.isNotEmpty) {
        // Shuffle and take suggestions
        availableUsers.shuffle();
        final suggestions = availableUsers.take(5).toList();
        
        print('🎲 Final suggestions: ${suggestions.length}');
        setState(() {
          _nonFriends = suggestions;
        });
      }
    } catch (e) {
      print('❌ Random suggestions failed: $e');
    }
  }

  Future<List<String>> _getFriendIds() async {
    if (_currentUserId == null) return [];
    
    try {
      final response = await _supabase
          .from('friends')
          .select('friend_id')
          .eq('user_id', _currentUserId)
          .eq('status', 'accepted');

      List<dynamic> responseList = [];
      responseList = response;
    
      return responseList
          .map((item) => item['friend_id']?.toString() ?? '')
          .where((id) => id.isNotEmpty)
          .toList();
    } catch (e) {
      print('Error getting friend IDs: $e');
      return [];
    }
  }

  Future<List<String>> _getPendingRequestIds() async {
    if (_currentUserId == null) return [];
    
    try {
      final response = await _supabase
          .from('friend_requests')
          .select('sender_id, receiver_id')
          .or('sender_id.eq.$_currentUserId,receiver_id.eq.$_currentUserId')
          .eq('status', 'pending');

      List<dynamic> responseList = [];
      responseList = response;
    
      return responseList
          .map((item) {
            if (item['sender_id']?.toString() == _currentUserId) {
              return item['receiver_id']?.toString() ?? '';
            } else {
              return item['sender_id']?.toString() ?? '';
            }
          })
          .where((id) => id.isNotEmpty)
          .toList();
    } catch (e) {
      print('Error getting pending request IDs: $e');
      return [];
    }
  }

  // Communication functions for friends
  Future<void> _sendMessageToFriend(Map<String, dynamic> friend) async {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Send Message'),
        content: Text('Would you like to send a message to ${friend['username']}?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('Message sent to ${friend['username']}!'),
                ),
              );
            },
            child: const Text('Send Message'),
          ),
        ],
      ),
    );
  }

  Future<void> _callFriend(Map<String, dynamic> friend) async {
    // Call function without phone number - can be used for VoIP or other calling methods
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Voice Call'),
        content: Text('Start a voice call with ${friend['username']}?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('Starting voice call with ${friend['username']}...'),
                ),
              );
              // Here you can integrate with VoIP services like:
              // - WebRTC
              // - Agora
              // - Twilio
              // - etc.
            },
            child: const Text('Start Call'),
          ),
        ],
      ),
    );
  }

  Future<void> _videoCallFriend(Map<String, dynamic> friend) async {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Video Call'),
        content: Text('Start a video call with ${friend['username']}?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('Starting video call with ${friend['username']}...'),
                ),
              );
              // Here you can integrate with video calling services
            },
            child: const Text('Start Call'),
          ),
        ],
      ),
    );
  }

  // Updated _buildUserAvatar to use profile pictures from database
  Widget _buildUserAvatar(Map<String, dynamic> user) {
    final avatarUrl = user['avatar_url'];
    final username = user['username']?.toString() ?? '';
    final firstLetter = username.isNotEmpty ? username[0].toUpperCase() : '?';

    if (avatarUrl != null && avatarUrl.toString().isNotEmpty) {
      return CircleAvatar(
        radius: 20,
        backgroundImage: NetworkImage(avatarUrl.toString()),
        onBackgroundImageError: (exception, stackTrace) {
          print('Failed to load avatar image: $exception');
        },
        child: avatarUrl.toString().isEmpty ? Text(firstLetter) : null,
      );
    }

    return CircleAvatar(
      backgroundColor: Colors.blue,
      radius: 20,
      child: Text(
        firstLetter,
        style: const TextStyle(color: Colors.white),
      ),
    );
  }

  Widget _buildEmptyState(String message, {IconData? icon}) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon ?? Icons.people, size: 64, color: Colors.grey.shade300),
          const SizedBox(height: 16),
          Text(
            message,
            style: TextStyle(
              fontSize: 16,
              color: Colors.grey.shade600,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  List<Map<String, dynamic>> get _filteredFriends {
    return _allFriends
        .where(
          (friend) => friend['username']?.toString().toLowerCase().contains(
            _searchQuery.toLowerCase(),
          ) ?? false,
        )
        .toList();
  }

  List<Map<String, dynamic>> get _filteredNonFriends {
    return _nonFriends
        .where(
          (user) => user['username']?.toString().toLowerCase().contains(
            _searchQuery.toLowerCase(),
          ) ?? false,
        )
        .toList();
  }

  void _onSearchChanged(String value) {
    _searchTimer?.cancel();
    _searchTimer = Timer(const Duration(milliseconds: 300), () {
      setState(() => _searchQuery = value);
    });
  }

Future<void> _sendFriendRequest(Map<String, dynamic> user) async {
  if (_currentUserId == null || _isSendingRequest) return;

  setState(() => _isSendingRequest = true);

  try {
    await _supabase.from('friend_requests').insert({
      'sender_id': _currentUserId,
      'receiver_id': user['id'],
      'status': 'pending',
      'created_at': DateTime.now().toIso8601String(),
    });

    setState(() {
      _nonFriends.removeWhere((u) => u['id'] == user['id']);
    });

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Friend request sent to ${user['username']}!')),
      );
    }
  } catch (e) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Failed to send friend request')),
      );
    }
  } finally {
    if (mounted) {
      setState(() => _isSendingRequest = false);
    }
  }
}

  Future<void> _acceptFriendRequest(Map<String, dynamic> request) async {
  if (_currentUserId == null || _isProcessingRequest) return;

  setState(() => _isProcessingRequest = true);

  try {
    await _supabase
        .from('friend_requests')
        .update({'status': 'accepted'})
        .eq('sender_id', request['id'])
        .eq('receiver_id', _currentUserId)
        .eq('status', 'pending');

    await _supabase.from('friends').insert({
      'user_id': _currentUserId,
      'friend_id': request['id'],
      'status': 'accepted',
    });

    await _supabase.from('friends').insert({
      'user_id': request['id'],
      'friend_id': _currentUserId,
      'status': 'accepted',
    });

    setState(() {
      _allFriends.add(request);
      _friendRequests.removeWhere((r) => r['id'] == request['id']);
    });

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${request['username']} is now your friend!')),
      );
    }

  } catch (e) {
    print('Error accepting friend request: $e');
    
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Failed to accept friend request')),
      );
    }
  } finally {
    if (mounted) {
      setState(() => _isProcessingRequest = false);
    }
  }
}

  Future<void> _rejectFriendRequest(Map<String, dynamic> request) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Reject Friend Request'),
      content: Text('Are you sure you want to reject ${request['username']}\'s friend request?'),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Reject'),
        ),
      ],
    ),
  );

  if (confirmed != true || _currentUserId == null) return;

  try {
    await _supabase
        .from('friend_requests')
        .update({'status': 'rejected'})
        .eq('sender_id', request['id'])
        .eq('receiver_id', _currentUserId);

    setState(() {
      _friendRequests.removeWhere((r) => r['id'] == request['id']);
    });

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Friend request from ${request['username']} rejected.'),
        ),
      );
    }
  } catch (e) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Failed to reject friend request')),
      );
    }
  }
}

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Friends & Requests'),
        backgroundColor: Colors.indigo,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _errorMessage != null
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        _errorMessage!,
                        style: const TextStyle(fontSize: 16, color: Colors.red),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 16),
                      ElevatedButton(
                        onPressed: _loadFriendData,
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                )
              : Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                      child: TextField(
                        decoration: InputDecoration(
                          hintText: 'Search friends...',
                          prefixIcon: const Icon(Icons.search),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onChanged: _onSearchChanged,
                      ),
                    ),
                    if (_friendRequests.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.all(16.0),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Friend Requests',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 8),
                            ..._friendRequests.map(
                              (request) => Card(
                                margin: const EdgeInsets.only(bottom: 8),
                                child: ListTile(
                                  leading: _buildUserAvatar(request),
                                  title: Text(request['username'] ?? 'Unknown'),
                                  trailing: _isProcessingRequest
                                      ? const CircularProgressIndicator()
                                      : Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            IconButton(
                                              icon: const Icon(
                                                Icons.check,
                                                color: Colors.green,
                                              ),
                                              tooltip: 'Accept Friend Request',
                                              onPressed: () => _acceptFriendRequest(request),
                                            ),
                                            IconButton(
                                              icon: const Icon(
                                                Icons.close,
                                                color: Colors.red,
                                              ),
                                              tooltip: 'Reject Friend Request',
                                              onPressed: () => _rejectFriendRequest(request),
                                            ),
                                          ],
                                        ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    Expanded(
                      child: RefreshIndicator(
                        onRefresh: _loadFriendData,
                        child: SingleChildScrollView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Padding(
                                padding: const EdgeInsets.all(16.0),
                                child: const Text(
                                  'Your Friends',
                                  style: TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              if (_filteredFriends.isEmpty)
                                _buildEmptyState(
                                  'No friends found. Start adding friends to see them here!',
                                  icon: Icons.people_outline,
                                )
                              else
                                ..._filteredFriends.map(
                                  (friend) => Card(
                                    margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                                    child: ListTile(
                                      leading: _buildUserAvatar(friend),
                                      title: Text(friend['username'] ?? 'Unknown'),
                                      subtitle: const Text('Your friend'),
                                      // All three communication buttons for friends
                                      trailing: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          IconButton(
                                            icon: const Icon(
                                              Icons.message,
                                              color: Colors.blue,
                                              size: 20,
                                            ),
                                            tooltip: 'Send Message',
                                            onPressed: () => _sendMessageToFriend(friend),
                                          ),
                                          IconButton(
                                            icon: const Icon(
                                              Icons.phone,
                                              color: Colors.green,
                                              size: 20,
                                            ),
                                            tooltip: 'Voice Call',
                                            onPressed: () => _callFriend(friend),
                                          ),
                                          IconButton(
                                            icon: const Icon(
                                              Icons.video_call,
                                              color: Colors.purple,
                                              size: 20,
                                            ),
                                            tooltip: 'Video Call',
                                            onPressed: () => _videoCallFriend(friend),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              Padding(
                                padding: const EdgeInsets.all(16.0),
                                child: const Text(
                                  'People You May Know',
                                  style: TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              if (_filteredNonFriends.isEmpty)
                                _buildEmptyState(
                                  'No suggestions available. You might already be friends with everyone!',
                                  icon: Icons.person_add_disabled,
                                )
                              else
                                ..._filteredNonFriends.map(
                                  (user) => Card(
                                    margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                                    child: ListTile(
                                      leading: _buildUserAvatar(user),
                                      title: Text(user['username'] ?? 'Unknown'),
                                      subtitle: const Text('Tap to send friend request'),
                                      trailing: _isSendingRequest
                                          ? const CircularProgressIndicator()
                                          : IconButton(
                                              icon: const Icon(
                                                Icons.person_add,
                                                color: Colors.green,
                                              ),
                                              tooltip: 'Send Friend Request',
                                              onPressed: () => _sendFriendRequest(user),
                                            ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
    );
  }
}