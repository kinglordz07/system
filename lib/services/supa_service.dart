import 'package:supabase_flutter/supabase_flutter.dart';


class SupabaseService {

  Future<void> ensureSampleData() async {
    try {
      // Check if resources table already has data
      final existingResources = await getResources();
      
      if (existingResources.isEmpty) {
        // Insert sample resources
        final sampleResources = [
          {
            'title': 'Flutter Documentation',
            'category': 'Documentation',
            'description': 'Official Flutter documentation for building cross-platform apps',
            'link': 'https://flutter.dev/docs',
          },
          {
            'title': 'Dart Programming Language',
            'category': 'Programming',
            'description': 'Learn Dart programming language used in Flutter',
            'link': 'https://dart.dev/',
          },
          {
            'title': 'Supabase Documentation',
            'category': 'Backend',
            'description': 'Supabase official documentation for setting up backend',
            'link': 'https://supabase.com/docs',
          },
          {
            'title': 'GitHub Tutorial',
            'category': 'Version Control',
            'description': 'Learn how to use GitHub for version control and collaboration',
            'link': 'https://guides.github.com/',
          },
          {
            'title': 'Clean Code Principles',
            'category': 'Best Practices',
            'description': 'Learn clean code principles for better software development',
            'link': 'https://github.com/ryanmcdermott/clean-code-javascript',
          },
        ];

        // Insert sample resources using your existing method
        for (final resource in sampleResources) {
          await insertResource(Map<String, String>.from(resource));
        }

        ('Sample data inserted successfully');
      } else {
        ('Data already exists, skipping sample data insertion');
      }
    } catch (e) {
      ('Error ensuring sample data: $e');
      // Don't rethrow this error as it's not critical for app functionality
    }
  }
  
  static final SupabaseService _instance = SupabaseService._internal();
  factory SupabaseService() => _instance;
  SupabaseService._internal();

  final SupabaseClient _supabase = Supabase.instance.client;

  // Table name
  static const String tableName = 'resources';

  // Create a new resource
  Future<Map<String, dynamic>> insertResource(Map<String, String> resource) async {
    final response = await _supabase
        .from(tableName)
        .insert(resource)
        .select()
        .single();
    
    return response;
  }

  // Get all resources
  Future<List<Map<String, dynamic>>> getResources() async {
    final response = await _supabase
        .from(tableName)
        .select('*')
        .order('created_at', ascending: false);
    
    return List<Map<String, dynamic>>.from(response);
  }




  // Insert multiple resources
  Future<void> insertMultipleResources(List<Map<String, String>> resources) async {
    await _supabase
        .from(tableName)
        .insert(resources);
  }






  // Delete a resource
  Future<void> deleteResource(String id) async {
    await _supabase
        .from(tableName)
        .delete()
        .eq('id', id);
  }







  // Update a resource
  Future<void> updateResource(String id, Map<String, String> updates) async {
    await _supabase
        .from(tableName)
        .update(updates)
        .eq('id', id);
  }

  // Search resources
  Future<List<Map<String, dynamic>>> searchResources(String query) async {
    final response = await _supabase
        .from(tableName)
        .select('*')
        .or('title.ilike.%$query%,category.ilike.%$query%,description.ilike.%$query%')
        .order('created_at', ascending: false);
    
    return List<Map<String, dynamic>>.from(response);
  }
}



final supabase = Supabase.instance.client;












  /// Delete collaborator
  Future<void> deleteCollaborator(String id) async {
    try {
      await supabase.from('collaborators').delete().eq('id', id);
    } catch (e) {
      throw Exception("Failed to delete collaborator: $e");
    }
  }









  
  



