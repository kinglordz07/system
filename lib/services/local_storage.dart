// ignore_for_file: depend_on_referenced_packages

import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';

class LocalStorageService {
  static Database? _database;

  static Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDatabase();
    return _database!;
  }

  static Future<Database> _initDatabase() async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, 'codexhub_offline.db');

    return await openDatabase(
      path,
      version: 1,
      onCreate: _createDatabase,
    );
  }

  static Future<void> _createDatabase(Database db, int version) async {
    // Code Editor table
    await db.execute('''
      CREATE TABLE code_files(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        filename TEXT,
        content TEXT,
        language TEXT,
        last_modified INTEGER,
        created_at INTEGER
      )
    ''');

    // Learning Tools content table
    await db.execute('''
      CREATE TABLE learning_content(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        title TEXT,
        content TEXT,
        category TEXT,
        last_modified INTEGER,
        created_at INTEGER
      )
    ''');

    // Learning Tools progress table
    await db.execute('''
      CREATE TABLE learning_progress(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        content_id INTEGER,
        progress REAL,
        last_accessed INTEGER,
        FOREIGN KEY (content_id) REFERENCES learning_content (id)
      )
    ''');
  }

  // Code Editor methods
  static Future<int> saveCodeFile(String filename, String content, String language) async {
    final db = await database;
    final now = DateTime.now().millisecondsSinceEpoch;

    final existing = await db.query(
      'code_files',
      where: 'filename = ?',
      whereArgs: [filename],
    );

    if (existing.isNotEmpty) {
      return await db.update(
        'code_files',
        {
          'content': content,
          'language': language,
          'last_modified': now,
        },
        where: 'filename = ?',
        whereArgs: [filename],
      );
    } else {
      return await db.insert('code_files', {
        'filename': filename,
        'content': content,
        'language': language,
        'last_modified': now,
        'created_at': now,
      });
    }
  }

  static Future<List<Map<String, dynamic>>> getCodeFiles() async {
    final db = await database;
    return await db.query('code_files', orderBy: 'last_modified DESC');
  }

  static Future<Map<String, dynamic>?> getCodeFile(String filename) async {
    final db = await database;
    final result = await db.query(
      'code_files',
      where: 'filename = ?',
      whereArgs: [filename],
    );
    return result.isNotEmpty ? result.first : null;
  }

  // Learning Tools methods
  static Future<int> saveLearningContent(String title, String content, String category) async {
    final db = await database;
    final now = DateTime.now().millisecondsSinceEpoch;

    final existing = await db.query(
      'learning_content',
      where: 'title = ? AND category = ?',
      whereArgs: [title, category],
    );

    if (existing.isNotEmpty) {
      return await db.update(
        'learning_content',
        {
          'content': content,
          'last_modified': now,
        },
        where: 'title = ? AND category = ?',
        whereArgs: [title, category],
      );
    } else {
      return await db.insert('learning_content', {
        'title': title,
        'content': content,
        'category': category,
        'last_modified': now,
        'created_at': now,
      });
    }
  }

  static Future<List<Map<String, dynamic>>> getLearningContent([String? category]) async {
    final db = await database;
    if (category != null) {
      return await db.query(
        'learning_content',
        where: 'category = ?',
        whereArgs: [category],
        orderBy: 'last_modified DESC',
      );
    }
    return await db.query('learning_content', orderBy: 'last_modified DESC');
  }

  static Future<void> saveLearningProgress(int contentId, double progress) async {
    final db = await database;
    final now = DateTime.now().millisecondsSinceEpoch;

    final existing = await db.query(
      'learning_progress',
      where: 'content_id = ?',
      whereArgs: [contentId],
    );

    if (existing.isNotEmpty) {
      await db.update(
        'learning_progress',
        {
          'progress': progress,
          'last_accessed': now,
        },
        where: 'content_id = ?',
        whereArgs: [contentId],
      );
    } else {
      await db.insert('learning_progress', {
        'content_id': contentId,
        'progress': progress,
        'last_accessed': now,
      });
    }
  }

  static Future<double?> getLearningProgress(int contentId) async {
    final db = await database;
    final result = await db.query(
      'learning_progress',
      where: 'content_id = ?',
      whereArgs: [contentId],
    );
    return result.isNotEmpty ? result.first['progress'] as double? : null;
  }
}