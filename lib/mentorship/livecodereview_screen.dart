// ignore_for_file: deprecated_member_use, use_build_context_synchronously, unused_element, unused_field

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:codexhub01/mentorship/mentee_model.dart';

class LiveCodeReviewScreen extends StatefulWidget {
  final Mentee mentee;
  const LiveCodeReviewScreen({super.key, required this.mentee});

  @override
  State<LiveCodeReviewScreen> createState() => _LiveCodeReviewScreenState();
}

class _LiveCodeReviewScreenState extends State<LiveCodeReviewScreen> {
  final SupabaseClient supabase = Supabase.instance.client;
  final String sampleCode = """
void main() {
  print('Hello, CodeXHub!');
  
  // TODO: Add error handling
  var result = calculateSum(5, 10);
  print('Result: \$result');
  
  // Potential issue here
  var data = fetchData();
  processData(data);
}

int calculateSum(int a, int b) {
  return a + b;
}

String fetchData() {
  return "sample data";
}

void processData(String data) {
  if (data == null) {
    print("No data to process");
  }
  print("Processing: \$data");
}
""";

  final TextEditingController feedbackController = TextEditingController();
  final List<CodeReviewComment> reviewComments = [];
  
  // Selection state
  TextSelection? _selectedText;
  int? _startLine;
  int? _endLine;
  String? _selectedCodeSnippet;
  
  // Feedback state
  CommentType _selectedCommentType = CommentType.suggestion;
  bool _isAddingComment = false;
  bool _isLoadingComments = true;

  @override
  void initState() {
    super.initState();
    _loadReviewComments();
  }

  Future<void> _loadReviewComments() async {
    try {
      setState(() {
        _isLoadingComments = true;
      });

      final currentUser = supabase.auth.currentUser;
      if (currentUser == null) return;

      // Load existing code review comments from database
      final response = await supabase
          .from('code_review_comments')
          .select('''
            *,
            mentor:mentor_id (
              id,
              full_name,
              email
            )
          ''')
          .eq('mentee_id', widget.mentee.id)
          .order('created_at', ascending: false);

      if (response.isNotEmpty) {
        final List<CodeReviewComment> loadedComments = [];
        
        for (final item in response) {
          final mentorData = item['mentor'];
          loadedComments.add(CodeReviewComment(
            id: item['id']?.toString() ?? '',
            startLine: item['start_line'] ?? 0,
            endLine: item['end_line'] ?? 0,
            selectedCode: item['selected_code'] ?? '',
            comment: item['comment'] ?? '',
            type: _parseCommentType(item['comment_type']),
            author: mentorData?['full_name']?.toString() ?? 'Unknown',
            timestamp: DateTime.parse(item['created_at']),
            menteeId: widget.mentee.id,
            mentorId: item['mentor_id']?.toString() ?? '',
            codeRoomId: item['code_room_id']?.toString(),
            resolved: item['resolved'] ?? false,
          ));
        }

        setState(() {
          reviewComments.clear();
          reviewComments.addAll(loadedComments);
        });
      }
    } catch (e) {
      ('Error loading review comments: $e');
    } finally {
      setState(() {
        _isLoadingComments = false;
      });
    }
  }

  CommentType _parseCommentType(String? type) {
    switch (type?.toLowerCase()) {
      case 'error':
        return CommentType.error;
      case 'warning':
        return CommentType.warning;
      case 'suggestion':
        return CommentType.suggestion;
      default:
        return CommentType.suggestion;
    }
  }

  String _commentTypeToString(CommentType type) {
    switch (type) {
      case CommentType.error:
        return 'error';
      case CommentType.warning:
        return 'warning';
      case CommentType.suggestion:
        return 'suggestion';
    }
  }

  Future<void> _submitFeedback() async {
    if (feedbackController.text.trim().isEmpty) return;

    try {
      final currentUser = supabase.auth.currentUser;
      if (currentUser == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("You must be logged in to submit feedback")),
        );
        return;
      }

      // First, get or create a code room
      final roomId = 'review_${widget.mentee.id}_${currentUser.id}';
      final codeRoomResponse = await supabase
          .from('code_rooms')
          .select()
          .eq('room_id', roomId)
          .maybeSingle();

      String codeRoomId;
      if (codeRoomResponse == null) {
        // Create new code room
        final newRoom = await supabase
            .from('code_rooms')
            .insert({
              'room_id': roomId,
              'code': sampleCode,
              'user_id': widget.mentee.id,
              'title': 'Code Review for ${widget.mentee.nickName}',
              'description': 'Live code review session',
              'is_public': false,
            })
            .select()
            .single();
        
        codeRoomId = newRoom['id'].toString();
      } else {
        codeRoomId = codeRoomResponse['id'].toString();
      }

      // Save comment to database
      final newComment = await supabase
          .from('code_review_comments')
          .insert({
            'code_room_id': codeRoomId,
            'mentor_id': currentUser.id,
            'mentee_id': widget.mentee.id,
            'start_line': _startLine!,
            'end_line': _endLine!,
            'selected_code': _selectedCodeSnippet!,
            'comment': feedbackController.text.trim(),
            'comment_type': _commentTypeToString(_selectedCommentType),
            'resolved': false,
          })
          .select()
          .single();

      // Create local comment object
      final localComment = CodeReviewComment(
        id: newComment['id']?.toString() ?? '',
        startLine: _startLine!,
        endLine: _endLine!,
        selectedCode: _selectedCodeSnippet!,
        comment: feedbackController.text.trim(),
        type: _selectedCommentType,
        author: "You", // Since current user is the author
        timestamp: DateTime.now(),
        menteeId: widget.mentee.id,
        mentorId: currentUser.id,
        codeRoomId: codeRoomId,
        resolved: false,
      );

      setState(() {
        reviewComments.insert(0, localComment); // Add to top
        feedbackController.clear();
        _selectedText = null;
        _selectedCodeSnippet = null;
        _isAddingComment = false;
      });

      Navigator.of(context).pop();
      
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Feedback saved successfully!")),
      );

    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("Failed to save feedback: $e")),
      );
    }
  }

  Future<void> _toggleCommentResolved(CodeReviewComment comment) async {
    try {
      await supabase
          .from('code_review_comments')
          .update({'resolved': !comment.resolved})
          .eq('id', comment.id);

      setState(() {
        final index = reviewComments.indexWhere((c) => c.id == comment.id);
        if (index != -1) {
          reviewComments[index] = comment.copyWith(resolved: !comment.resolved);
        }
      });
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("Failed to update comment: $e")),
      );
    }
  }
String _getTypeLabel(CommentType type) {
  switch (type) {
    case CommentType.error:
      return "Error";
    case CommentType.warning:
      return "Warning";
    case CommentType.suggestion:
      return "Suggestion";
  }
}

Color _getTypeColor(CommentType type) {
  switch (type) {
    case CommentType.error:
      return Colors.red;
    case CommentType.warning:
      return Colors.orange;
    case CommentType.suggestion:
      return Colors.blue;
  }
}

IconData _getTypeIcon(CommentType type) {
  switch (type) {
    case CommentType.error:
      return Icons.error_outline;
    case CommentType.warning:
      return Icons.warning_amber;
    case CommentType.suggestion:
      return Icons.lightbulb_outline;
  }
}
  Future<void> _deleteComment(CodeReviewComment comment) async {
    try {
      await supabase
          .from('code_review_comments')
          .delete()
          .eq('id', comment.id);

      setState(() {
        reviewComments.removeWhere((c) => c.id == comment.id);
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Comment deleted")),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("Failed to delete comment: $e")),
      );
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
  // ... (keep all your existing UI methods: _startCodeSelection, _onTextSelectionChanged, 
  // _calculateLineNumbers, _openFeedbackDialog, _cancelFeedback, _buildFeedbackDialog,
  // _getTypeLabel, _getTypeColor, _getTypeIcon, _getCommentsForLine, _clearSelection,
  // _buildSelectableCode, _buildCodeWithHighlights, _formatTime, _getSkillLevelColor)

  // Update the _buildCommentCard method to include database actions:
  Widget _buildCommentCard(CodeReviewComment comment) {
    final currentUser = supabase.auth.currentUser;
    final isCurrentUserAuthor = currentUser?.id == comment.mentorId;

    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4),
      color: comment.resolved ? Colors.grey.shade100 : Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header with type and line info
            Row(
              children: [
                Icon(
                  _getTypeIcon(comment.type),
                  
                  color: _getTypeColor(comment.type),
                  size: 16,
                ),
                const SizedBox(width: 8),
                Text(
                  _getTypeLabel(comment.type),
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: _getTypeColor(comment.type),
                  ),
                ),
                if (comment.resolved) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.green,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: const Text(
                      'Resolved',
                      style: TextStyle(
                        fontSize: 10,
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
                const SizedBox(width: 16),
                Text(
                  "Lines ${comment.startLine}-${comment.endLine}",
                  style: const TextStyle(
                    fontSize: 12,
                    color: Colors.grey,
                  ),
                ),
                const Spacer(),
                Text(
                  _formatTime(comment.timestamp),
                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                ),
                if (isCurrentUserAuthor) ...[
                  const SizedBox(width: 8),
                  PopupMenuButton(
                    icon: const Icon(Icons.more_vert, size: 16),
                    itemBuilder: (context) => [
                      PopupMenuItem(
                        value: 'toggle_resolved',
                        child: ListTile(
                          leading: Icon(
                            comment.resolved ? Icons.close : Icons.check,
                            size: 20,
                          ),
                          title: Text(comment.resolved ? 'Mark Unresolved' : 'Mark Resolved'),
                        ),
                      ),
                      const PopupMenuItem(
                        value: 'delete',
                        child: ListTile(
                          leading: Icon(Icons.delete, size: 20, color: Colors.red),
                          title: Text('Delete', style: TextStyle(color: Colors.red)),
                        ),
                      ),
                    ],
                    onSelected: (value) {
                      switch (value) {
                        case 'toggle_resolved':
                          _toggleCommentResolved(comment);
                          break;
                        case 'delete':
                          _deleteComment(comment);
                          break;
                      }
                    },
                  ),
                ],
              ],
            ),
            const SizedBox(height: 8),

            // Selected code snippet
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.grey.shade50,
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: Colors.grey.shade300),
              ),
              child: Text(
                comment.selectedCode,
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 12,
                ),
              ),
            ),
            const SizedBox(height: 8),

            // Comment
            Text(
              comment.comment,
              style: const TextStyle(fontSize: 14),
            ),
            const SizedBox(height: 4),

            // Author
            Text(
              "By ${comment.author}",
              style: const TextStyle(fontSize: 12, color: Colors.grey, fontStyle: FontStyle.italic),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Live Code Review'),
            Text(
              'Mentee: ${widget.mentee.name}',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.normal),
            ),
          ],
        ),
        backgroundColor: Colors.indigo,
        actions: [
          if (_selectedCodeSnippet != null)
            IconButton(
              icon: const Icon(Icons.clear),
              onPressed: _clearSelection,
              tooltip: "Clear selection",
            ),
          PopupMenuButton(
            itemBuilder: (context) => [
              const PopupMenuItem(
                value: 'viewProfile',
                child: ListTile(
                  leading: Icon(Icons.person),
                  title: Text('View Mentee Profile'),
                ),
              ),
              const PopupMenuItem(
                value: 'viewHistory',
                child: ListTile(
                  leading: Icon(Icons.history),
                  title: Text('Review History'),
                ),
              ),
              const PopupMenuItem(
                value: 'refresh',
                child: ListTile(
                  leading: Icon(Icons.refresh),
                  title: Text('Refresh Comments'),
                ),
              ),
            ],
            onSelected: (value) {
              switch (value) {
                case 'refresh':
                  _loadReviewComments();
                  break;
                case 'viewHistory':
                  // Navigate to review history
                  break;
                case 'viewProfile':
                  // Navigate to mentee profile
                  break;
              }
            },
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Mentee Info Header
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.indigo.shade50,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.indigo.shade100),
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    backgroundColor: Colors.indigo.shade100,
                    child: Text(
                      widget.mentee.avatar,
                      style: const TextStyle(fontSize: 16),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.mentee.name,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                        Text(
                          widget.mentee.currentProject ?? 'No project',
                          style: TextStyle(
                            color: Colors.grey.shade600,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: _getSkillLevelColor(widget.mentee.skillLevel),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      widget.mentee.skillLevel ?? 'Unknown',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Selection Status
            if (_selectedCodeSnippet != null) ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.blue.shade50,
                  border: Border.all(color: Colors.blue),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    Icon(Icons.code, color: Colors.blue.shade700),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            "Code selected (Lines $_startLine-$_endLine)",
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: Colors.blue.shade700,
                            ),
                          ),
                          Text(
                            _selectedCodeSnippet!,
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 12,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton.icon(
                      onPressed: _openFeedbackDialog,
                      icon: const Icon(Icons.add_comment),
                      label: const Text("Add Feedback"),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.green,
                        foregroundColor: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
            ],

            // Instructions
            if (_selectedCodeSnippet == null) ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.orange.shade50,
                  border: Border.all(color: Colors.orange),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    Icon(Icons.info_outline, color: Colors.orange.shade700),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        "Select code to review: Click and drag to highlight code, then click 'Add Feedback'",
                        style: TextStyle(fontSize: 14),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
            ],

            // Code Display with Selection
            const Text(
              "Mentee Code:",
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.grey.shade300),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: _buildSelectableCode(),
              ),
            ),
            const SizedBox(height: 16),

            // Review Comments Section
            const Text(
              "Review Comments:",
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            if (_isLoadingComments)
              const Expanded(
                child: Center(child: CircularProgressIndicator()),
              )
            else if (reviewComments.isNotEmpty)
              Expanded(
                flex: 2,
                child: ListView.builder(
                  itemCount: reviewComments.length,
                  itemBuilder: (context, index) {
                    final comment = reviewComments[index];
                    return _buildCommentCard(comment);
                  },
                ),
              )
            else
              Expanded(
                flex: 2,
                child: Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.comment, size: 64, color: Colors.grey.shade300),
                      const SizedBox(height: 16),
                      const Text(
                        'No Comments Yet',
                        style: TextStyle(fontSize: 16, color: Colors.grey),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Add your first code review comment by selecting code above',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.grey),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
      floatingActionButton: _selectedCodeSnippet != null
          ? FloatingActionButton(
              onPressed: _openFeedbackDialog,
              backgroundColor: Colors.green,
              child: const Icon(Icons.add_comment, color: Colors.white),
            )
          : null,
    );
  }

  // ... (keep all your existing helper methods)

  // Add the missing methods that were referenced but not included in your original code:
  void _startCodeSelection() {
    setState(() {
      _isAddingComment = false;
      _selectedText = null;
      _selectedCodeSnippet = null;
    });
  }

  void _onTextSelectionChanged(TextSelection selection, String selectedText) {
    if (selectedText.trim().isEmpty) return;
    
    setState(() {
      _selectedText = selection;
      _selectedCodeSnippet = selectedText;
      _calculateLineNumbers(selection);
    });
  }

  void _calculateLineNumbers(TextSelection selection) {
    final lines = sampleCode.split('\n');
    int startChar = 0;
    
    for (int i = 0; i < lines.length; i++) {
      final line = lines[i];
      final endChar = startChar + line.length;
      
      if (_startLine == null && selection.start >= startChar && selection.start <= endChar) {
        _startLine = i + 1;
      }
      
      if (_endLine == null && selection.end >= startChar && selection.end <= endChar) {
        _endLine = i + 1;
      }
      
      startChar = endChar + 1; // +1 for newline character
      
      if (_startLine != null && _endLine != null) break;
    }
  }

  void _openFeedbackDialog() {
    if (_selectedCodeSnippet == null || _selectedCodeSnippet!.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Please select code first")),
      );
      return;
    }

    setState(() {
      _isAddingComment = true;
    });

    showDialog(
      context: context,
      builder: (context) => _buildFeedbackDialog(),
    );
  }

  void _cancelFeedback() {
    setState(() {
      _isAddingComment = false;
      feedbackController.clear();
    });
    Navigator.of(context).pop();
  }

  Widget _buildFeedbackDialog() {
    return AlertDialog(
      title: const Text("Add Code Review Feedback"),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Selected Code Preview
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.grey.shade100,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.grey.shade300),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    "Selected Code:",
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _selectedCodeSnippet ?? "",
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 12,
                      color: Colors.blue,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    "Lines $_startLine-$_endLine",
                    style: const TextStyle(fontSize: 10, color: Colors.grey),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Feedback Type
            const Text(
              "Feedback Type:",
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: CommentType.values.map((type) {
                final isSelected = _selectedCommentType == type;
                return ChoiceChip(
                  label: Text(_getTypeLabel(type)),
                  selected: isSelected,
                  onSelected: (_) => setState(() => _selectedCommentType = type),
                  backgroundColor: _getTypeColor(type).withOpacity(0.1),
                  selectedColor: _getTypeColor(type),
                  labelStyle: TextStyle(
                    color: isSelected ? Colors.white : _getTypeColor(type),
                    fontWeight: FontWeight.bold,
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 16),

            // Feedback Input
            TextField(
              controller: feedbackController,
              decoration: InputDecoration(
                labelText: "Feedback comment...",
                border: const OutlineInputBorder(),
                hintText: "Explain the issue and suggest improvements...",
              ),
              maxLines: 4,
              autofocus: true,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _cancelFeedback,
          child: const Text("Cancel"),
        ),
        ElevatedButton(
          onPressed: _submitFeedback,
          style: ElevatedButton.styleFrom(
            backgroundColor: _getTypeColor(_selectedCommentType),
          ),
          child: Text(
            "Add ${_getTypeLabel(_selectedCommentType)}",
            style: const TextStyle(color: Colors.white),
          ),
        ),
      ],
    );
  }

  List<CodeReviewComment> _getCommentsForLine(int lineNumber) {
    return reviewComments.where((comment) {
      return lineNumber >= comment.startLine && lineNumber <= comment.endLine;
    }).toList();
  }

  void _clearSelection() {
    setState(() {
      _selectedText = null;
      _selectedCodeSnippet = null;
      _startLine = null;
      _endLine = null;
    });
  }

  Widget _buildSelectableCode() {
    return Stack(
      children: [
        // Code text with selection support
        SelectableText.rich(
          TextSpan(
            children: _buildCodeWithHighlights(),
          ),
          style: const TextStyle(
            fontFamily: 'monospace',
            fontSize: 14,
            height: 1.4,
          ),
          onSelectionChanged: (selection, cause) {
            if (cause == SelectionChangedCause.longPress || 
                cause == SelectionChangedCause.drag) {
              final selectedText = sampleCode.substring(
                selection.start,
                selection.end,
              );
              _onTextSelectionChanged(selection, selectedText);
            }
          },
        ),

        // Line numbers
        Positioned(
          left: 0,
          top: 0,
          bottom: 0,
          child: Container(
            width: 40,
            color: Colors.grey.shade100,
            child: Column(
              children: List.generate(sampleCode.split('\n').length, (index) {
                final lineNumber = index + 1;
                final hasComment = _getCommentsForLine(lineNumber).isNotEmpty;
                
                return Container(
                  width: 40,
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  decoration: BoxDecoration(
                    border: hasComment ? Border(
                      left: BorderSide(color: Colors.orange, width: 3),
                    ) : null,
                  ),
                  child: Text(
                    '$lineNumber',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      color: hasComment ? Colors.orange : Colors.grey,
                      fontWeight: hasComment ? FontWeight.bold : FontWeight.normal,
                    ),
                  ),
                );
              }),
            ),
          ),
        ),
      ],
    );
  }

  List<TextSpan> _buildCodeWithHighlights() {
    final lines = sampleCode.split('\n');
    final spans = <TextSpan>[];
    
    for (int i = 0; i < lines.length; i++) {
      final line = lines[i];
      final isSelected = _selectedText != null && 
          _startLine != null && 
          _endLine != null &&
          i + 1 >= _startLine! && 
          i + 1 <= _endLine!;
      
      spans.add(TextSpan(
        text: line + (i < lines.length - 1 ? '\n' : ''),
        style: TextStyle(
          backgroundColor: isSelected ? Colors.yellow.withOpacity(0.3) : Colors.transparent,
          color: isSelected ? Colors.black : null,
        ),
      ));
    }
    
    return spans;
  }

  String _formatTime(DateTime timestamp) {
    final now = DateTime.now();
    final difference = now.difference(timestamp);
    
    if (difference.inMinutes < 1) return "Just now";
    if (difference.inMinutes < 60) return "${difference.inMinutes}m ago";
    if (difference.inHours < 24) return "${difference.inHours}h ago";
    return "${difference.inDays}d ago";
  }
}

enum CommentType { error, warning, suggestion }

class CodeReviewComment {
  final String id;
  final int startLine;
  final int endLine;
  final String selectedCode;
  final String comment;
  final CommentType type;
  final String author;
  final DateTime timestamp;
  final String menteeId;
  final String mentorId;
  final String? codeRoomId;
  final bool resolved;

  CodeReviewComment({
    required this.id,
    required this.startLine,
    required this.endLine,
    required this.selectedCode,
    required this.comment,
    required this.type,
    required this.author,
    required this.timestamp,
    required this.menteeId,
    required this.mentorId,
    this.codeRoomId,
    this.resolved = false,
  });

  CodeReviewComment copyWith({
    String? id,
    int? startLine,
    int? endLine,
    String? selectedCode,
    String? comment,
    CommentType? type,
    String? author,
    DateTime? timestamp,
    String? menteeId,
    String? mentorId,
    String? codeRoomId,
    bool? resolved,
  }) {
    return CodeReviewComment(
      id: id ?? this.id,
      startLine: startLine ?? this.startLine,
      endLine: endLine ?? this.endLine,
      selectedCode: selectedCode ?? this.selectedCode,
      comment: comment ?? this.comment,
      type: type ?? this.type,
      author: author ?? this.author,
      timestamp: timestamp ?? this.timestamp,
      menteeId: menteeId ?? this.menteeId,
      mentorId: mentorId ?? this.mentorId,
      codeRoomId: codeRoomId ?? this.codeRoomId,
      resolved: resolved ?? this.resolved,
    );
  }
}