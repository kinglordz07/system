// ignore_for_file: deprecated_member_use, curly_braces_in_flow_control_structures, unused_element

import 'package:flutter/material.dart';
//import 'package:file_picker/file_picker.dart';
import 'package:share_plus/share_plus.dart';
import 'dart:convert';
import 'package:codexhub01/services/supa_service.dart';




class ResourceLibraryScreen extends StatefulWidget {
  const ResourceLibraryScreen({super.key});

  @override
  State<ResourceLibraryScreen> createState() => _ResourceLibraryScreenState();
}

class _ResourceLibraryScreenState extends State<ResourceLibraryScreen> {
  final SupabaseService _supabaseService = SupabaseService();
  List<Map<String, dynamic>> resources = [];
  bool _isLoading = true;
  final bool _isImporting = false;

  @override
  void initState() {
    super.initState();
    _initializeData();
  }









  Future<void> _initializeData() async {
    try {
      setState(() {
        _isLoading = true;
      });
      
      // Ensure we have sample data if table is empty
      await _supabaseService.ensureSampleData();
      
      // Load resources
      await _loadResources();
    } catch (e) {
      ('Error initializing data: $e');
      setState(() {
        _isLoading = false;
      });
      _showErrorSnackBar('Error loading resources: $e');
    }
  }










  Future<void> _loadResources() async {
    try {
      final loadedResources = await _supabaseService.getResources();
      setState(() {
        resources = loadedResources;
        _isLoading = false;
      });
    } catch (e) {
      setState(() {
        _isLoading = false;
      });
      _showErrorSnackBar('Error loading resources: $e');
    }
  }







 /* Future<void> _exportResources() async {
    try {
      // Convert resources to JSON format for export
      final List<Map<String, String>> exportData = resources.map((resource) {
        return {
          'title': resource['title']?.toString() ?? '',
          'category': resource['category']?.toString() ?? '',
          'description': resource['description']?.toString() ?? '',
          'link': resource['link']?.toString() ?? '',
        };
      }).toList();

      final String resourcesJson = jsonEncode(exportData);
      
      String? outputFile = await FilePicker.platform.saveFile(
        dialogTitle: 'Export Resources',
        fileName: 'learning_resources_${DateTime.now().millisecondsSinceEpoch}.json',
      );

      if (outputFile != null) {
        final File file = File(outputFile);
        await file.writeAsString(resourcesJson);
        
        _showSuccessSnackBar("Resources exported successfully!");
      }
    } catch (e) {
      _showErrorSnackBar("Error exporting resources: $e");
    }
  }
*/









 /* Future<void> _importResources() async {
    try {
      setState(() {
        _isImporting = true;
      });

      FilePickerResult? result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['json', 'csv', 'txt'],
        allowMultiple: false,
      );

      if (result != null && result.files.single.path != null) {
        final File file = File(result.files.single.path!);
        final String fileName = result.files.single.name.toLowerCase();
        final String fileContent = await file.readAsString();

        List<Map<String, String>> importedResources = [];

        if (fileName.endsWith('.json')) {
          importedResources = _parseJsonFile(fileContent);
        } else if (fileName.endsWith('.csv')) {
          importedResources = _parseCsvFile(fileContent);
        } else if (fileName.endsWith('.txt')) {
          importedResources = _parseTxtFile(fileContent);
        } else {
          throw Exception('Unsupported file format: $fileName');
        }

        // Save to Supabase
        await _supabaseService.insertMultipleResources(importedResources);

        // Reload resources
        await _loadResources();

        _showSuccessSnackBar("Successfully imported ${importedResources.length} resources from ${result.files.single.name}");
      }
    } catch (e) {
      _showErrorSnackBar("Error importing resources: $e");
    } finally {
      setState(() {
        _isImporting = false;
      });
    }
  }

*/





  Future<void> _addNewResource() async {
    final result = await showDialog<Map<String, String>>(
      context: context,
      builder: (context) => AddResourceDialog(),
    );

    if (result != null) {
      try {
        await _supabaseService.insertResource(result);
        await _loadResources();
        _showSuccessSnackBar("Resource added successfully!");
      } catch (e) {
        _showErrorSnackBar("Error adding resource: $e");
      }
    }
  }







  Future<void> _deleteResource(String id, String title) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete Resource'),
        content: Text('Are you sure you want to delete "$title"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text('Delete', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      try {
        await _supabaseService.deleteResource(id);
        await _loadResources();
        _showSuccessSnackBar("Resource deleted successfully!");
      } catch (e) {
        _showErrorSnackBar("Error deleting resource: $e");
      }
    }
  }

  List<Map<String, String>> _parseJsonFile(String content) {
    try {
      final List<dynamic> jsonData = jsonDecode(content);
      return jsonData.map<Map<String, String>>((item) {
        return {
          'title': item['title']?.toString() ?? '',
          'category': item['category']?.toString() ?? '',
          'description': item['description']?.toString() ?? '',
          'link': item['link']?.toString() ?? '',
        };
      }).toList();
    } catch (e) {
      throw Exception('Invalid JSON format: $e');
    }
  }

  List<Map<String, String>> _parseCsvFile(String content) {
    List<Map<String, String>> csvResources = [];
    final List<String> lines = content.split('\n');
    
    if (lines.isEmpty) return csvResources;

    final List<String> headers = lines[0].split(',').map((h) => h.trim().toLowerCase()).toList();
    
    for (int i = 1; i < lines.length; i++) {
      if (lines[i].trim().isEmpty) continue;
      
      final List<String> values = lines[i].split(',').map((v) => v.trim()).toList();
      
      if (values.length >= 4) {
        csvResources.add({
          'title': _getValueByHeader(headers, values, 'title'),
          'category': _getValueByHeader(headers, values, 'category'),
          'description': _getValueByHeader(headers, values, 'description'),
          'link': _getValueByHeader(headers, values, 'link'),
        });
      }
    }
    
    return csvResources;
  }

  String _getValueByHeader(List<String> headers, List<String> values, String headerName) {
    final int index = headers.indexWhere((h) => h == headerName.toLowerCase());
    return index >= 0 && index < values.length ? values[index] : '';
  }

  List<Map<String, String>> _parseTxtFile(String content) {
    List<Map<String, String>> txtResources = [];
    final List<String> sections = content.split('---');
    
    for (final section in sections) {
      if (section.trim().isEmpty) continue;
      
      final Map<String, String> resource = {};
      final List<String> lines = section.split('\n');
      
      for (final line in lines) {
        if (line.contains(':')) {
          final int colonIndex = line.indexOf(':');
          final String key = line.substring(0, colonIndex).trim().toLowerCase();
          final String value = line.substring(colonIndex + 1).trim();
          
          if (key == 'title') {
            resource['title'] = value;
          } else if (key == 'category') resource['category'] = value;
          else if (key == 'description') resource['description'] = value;
          else if (key == 'link') resource['link'] = value;
        }
      }
      
      if (resource.containsKey('title') && 
          resource.containsKey('category') && 
          resource.containsKey('description') && 
          resource.containsKey('link')) {
        txtResources.add(resource);
      }
    }
    return txtResources;
  }










  Future<void> _shareSingleResourceWithMentee(Map<String, dynamic> resource) async {
    try {
      final String shareText = '''
🌟 Learning Resource Shared by Your Mentor 🌟

📚 ${resource['title']}
• Category: ${resource['category']}
• Description: ${resource['description']}
• Link: ${resource['link']}

Happy learning! 🚀

- Shared via Mentor App
''';

      await Share.share(
        shareText,
        subject: 'Learning Resource: ${resource['title']}',
      );
    } catch (e) {
      _showErrorSnackBar("Error sharing resource: $e");
    }
  }

  void _openResourceLink(String link, String title) {
    _showInfoSnackBar("Opening $title...");
    // You can use url_launcher package here to actually open the link
  }

  void _showSuccessSnackBar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.green,
      ),
    );
  }

  void _showErrorSnackBar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.red,
      ),
    );
  }

  void _showInfoSnackBar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }









  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Resource Library'),
        backgroundColor: Colors.indigo,
        // Removed all actions - no buttons in top right corner
      ),
      body: _isLoading
          ? Center(child: CircularProgressIndicator())
          : resources.isEmpty
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.book, size: 80, color: Colors.grey),
                      SizedBox(height: 16),
                      Text(
                        'No resources found',
                        style: TextStyle(fontSize: 18, color: Colors.grey),
                      ),
                      SizedBox(height: 8),
                      Text(
                        'Tap the + button to add resources',
                        style: TextStyle(color: Colors.grey),
                      ),
                    ],
                  ),
                )
              : ListView.builder(
                  itemCount: resources.length,
                  itemBuilder: (context, index) {
                    final resource = resources[index];
                    return Card(
                      margin: EdgeInsets.symmetric(vertical: 8, horizontal: 16),
                      elevation: 5,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      child: ListTile(
                        title: Text(
                          resource['title']?.toString() ?? 'Untitled', 
                          style: TextStyle(fontWeight: FontWeight.bold)
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text("Category: ${resource['category'] ?? 'Uncategorized'}"),
                            SizedBox(height: 4),
                            Text(
                              "Description: ${resource['description'] ?? 'No description'}",
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                        leading: Icon(Icons.book, size: 40, color: Colors.indigo),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              icon: Icon(Icons.download_rounded, color: Colors.green),
                              onPressed: () => _openResourceLink(
                                resource['link']?.toString() ?? '', 
                                resource['title']?.toString() ?? ''
                              ),
                              tooltip: 'Open Resource',
                            ),
                            IconButton(
                              icon: Icon(Icons.share, color: Colors.blue),
                              onPressed: () => _shareSingleResourceWithMentee(resource),
                              tooltip: 'Share with Mentee',
                            ),
                            IconButton(
                              icon: Icon(Icons.delete, color: Colors.red),
                              onPressed: () => _deleteResource(
                                resource['id'].toString(), 
                                resource['title']?.toString() ?? 'Unknown'
                              ),
                              tooltip: 'Delete Resource',
                            ),
                          ],
                        ),
                        onTap: () => _openResourceLink(
                          resource['link']?.toString() ?? '', 
                          resource['title']?.toString() ?? ''
                        ),
                      ),
                    );
                  },
                ),
      floatingActionButton: _isImporting
          ? FloatingActionButton(
              onPressed: null,
              backgroundColor: Colors.indigo.withOpacity(0.5),
              child: CircularProgressIndicator(color: Colors.white),
            )
          : FloatingActionButton(
              onPressed: _addNewResource,
              backgroundColor: Colors.indigo,
              tooltip: 'Add New Resource',
              child: Icon(Icons.add),
            ),
    );
  }
}

class AddResourceDialog extends StatefulWidget {
  const AddResourceDialog({super.key});

  @override
  State<AddResourceDialog> createState() => _AddResourceDialogState();
}

class _AddResourceDialogState extends State<AddResourceDialog> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _categoryController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _linkController = TextEditingController();

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Add New Resource'),
      content: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _titleController,
                decoration: InputDecoration(labelText: 'Title*'),
                validator: (value) => value?.isEmpty ?? true ? 'Title is required' : null,
              ),
              TextFormField(
                controller: _categoryController,
                decoration: InputDecoration(labelText: 'Category*'),
                validator: (value) => value?.isEmpty ?? true ? 'Category is required' : null,
              ),
              TextFormField(
                controller: _descriptionController,
                decoration: InputDecoration(labelText: 'Description*'),
                maxLines: 3,
                validator: (value) => value?.isEmpty ?? true ? 'Description is required' : null,
              ),
              TextFormField(
                controller: _linkController,
                decoration: InputDecoration(labelText: 'Link*'),
                validator: (value) {
                  if (value?.isEmpty ?? true) return 'Link is required';
                  if (!value!.startsWith('http')) return 'Please enter a valid URL';
                  return null;
                },
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text('Cancel'),
        ),
        TextButton(
          onPressed: () {
            if (_formKey.currentState!.validate()) {
              Navigator.of(context).pop({
                'title': _titleController.text,
                'category': _categoryController.text,
                'description': _descriptionController.text,
                'link': _linkController.text,
              });
            }
          },
          child: Text('Add Resource'),
        ),
      ],
    );
  }

  @override
  void dispose() {
    _titleController.dispose();
    _categoryController.dispose();
    _descriptionController.dispose();
    _linkController.dispose();
    super.dispose();
  }
}