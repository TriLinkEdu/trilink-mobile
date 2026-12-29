import 'dart:convert';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';

/// Central SQLite database for all offline features.
/// Open once via [AppDatabase.instance] and reuse everywhere.
class AppDatabase {
  AppDatabase._();
  static final AppDatabase instance = AppDatabase._();

  Database? _db;

  Future<Database> get database async {
    _db ??= await _open();
    return _db!;
  }

  Future<Database> _open() async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, 'trilink_offline.db');
    return openDatabase(
      path,
      version: 1,
      onCreate: _onCreate,
    );
  }

  Future<void> _onCreate(Database db, int version) async {
    // ── Chat messages (teacher + parent + student) ─────────────────────────
    await db.execute('''
      CREATE TABLE chat_messages (
        id TEXT NOT NULL,
        conversation_id TEXT NOT NULL,
        sender_id TEXT NOT NULL,
        sender_name TEXT NOT NULL DEFAULT '',
        text TEXT NOT NULL DEFAULT '',
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        reply_to_id TEXT,
        reply_to_json TEXT,
        media_file_id TEXT,
        media_type TEXT,
        media_name TEXT,
        media_mime_type TEXT,
        media_size INTEGER,
        reactions_json TEXT NOT NULL DEFAULT '[]',
        is_deleted INTEGER NOT NULL DEFAULT 0,
        is_edited INTEGER NOT NULL DEFAULT 0,
        sender_avatar_file_id TEXT,
        PRIMARY KEY (id, conversation_id)
      )
    ''');
    await db.execute(
      'CREATE INDEX idx_chat_conv ON chat_messages(conversation_id, created_at)',
    );

    // ── Sync queue (outgoing mutations while offline) ─────────────────────
    await db.execute('''
      CREATE TABLE sync_queue (
        id TEXT PRIMARY KEY,
        path TEXT NOT NULL,
        method TEXT NOT NULL,
        body_json TEXT,
        queued_at TEXT NOT NULL,
        retry_count INTEGER NOT NULL DEFAULT 0,
        feature TEXT NOT NULL DEFAULT 'general'
      )
    ''');

    // ── Teacher: class roster ─────────────────────────────────────────────
    await db.execute('''
      CREATE TABLE class_students (
        class_id TEXT NOT NULL,
        student_id TEXT NOT NULL,
        first_name TEXT NOT NULL DEFAULT '',
        last_name TEXT NOT NULL DEFAULT '',
        email TEXT NOT NULL DEFAULT '',
        enrollment_id TEXT NOT NULL DEFAULT '',
        cached_at TEXT NOT NULL,
        PRIMARY KEY (class_id, student_id)
      )
    ''');

    // ── Teacher/Parent/Student: attendance ────────────────────────────────
    await db.execute('''
      CREATE TABLE attendance_records (
        id TEXT NOT NULL,
        owner_id TEXT NOT NULL,
        owner_type TEXT NOT NULL,
        subject_id TEXT NOT NULL DEFAULT '',
        subject_name TEXT NOT NULL DEFAULT '',
        session_date TEXT NOT NULL,
        status TEXT NOT NULL,
        extra_json TEXT,
        cached_at TEXT NOT NULL,
        PRIMARY KEY (id, owner_id)
      )
    ''');
    await db.execute(
      'CREATE INDEX idx_att_owner ON attendance_records(owner_id, session_date)',
    );

    // ── Teacher: offline attendance draft (marks not yet synced) ─────────
    await db.execute('''
      CREATE TABLE attendance_drafts (
        local_id TEXT PRIMARY KEY,
        class_id TEXT NOT NULL,
        session_id TEXT NOT NULL DEFAULT '',
        student_id TEXT NOT NULL,
        status TEXT NOT NULL,
        note TEXT NOT NULL DEFAULT '',
        drafted_at TEXT NOT NULL,
        synced INTEGER NOT NULL DEFAULT 0
      )
    ''');
    await db.execute(
      'CREATE INDEX idx_draft_class ON attendance_drafts(class_id, synced)',
    );

    // ── Teacher: calendar events ──────────────────────────────────────────
    await db.execute('''
      CREATE TABLE calendar_events (
        id TEXT PRIMARY KEY,
        title TEXT NOT NULL DEFAULT '',
        type TEXT NOT NULL DEFAULT '',
        event_date TEXT NOT NULL,
        time TEXT NOT NULL DEFAULT '',
        location TEXT NOT NULL DEFAULT '',
        description TEXT NOT NULL DEFAULT '',
        cached_at TEXT NOT NULL
      )
    ''');

    // ── Parent: weekly report blob ────────────────────────────────────────
    await db.execute('''
      CREATE TABLE weekly_reports (
        student_id TEXT PRIMARY KEY,
        report_json TEXT NOT NULL,
        cached_at TEXT NOT NULL
      )
    ''');

    // ── Student: course resources ─────────────────────────────────────────
    await db.execute('''
      CREATE TABLE course_resources (
        id TEXT PRIMARY KEY,
        subject_id TEXT NOT NULL DEFAULT '',
        title TEXT NOT NULL DEFAULT '',
        type TEXT NOT NULL DEFAULT '',
        url TEXT NOT NULL DEFAULT '',
        extra_json TEXT,
        cached_at TEXT NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX idx_res_subject ON course_resources(subject_id)',
    );
  }

  // ══════════════════════════════════════════════════════════════════════════
  // CHAT MESSAGES
  // ══════════════════════════════════════════════════════════════════════════

  /// Upsert a batch of messages for a conversation. Keeps newest 150 rows.
  Future<void> upsertMessages(
    String conversationId,
    List<Map<String, dynamic>> messages,
  ) async {
    final db = await database;
    final batch = db.batch();
    for (final m in messages) {
      batch.insert(
        'chat_messages',
        {
          'id': m['id']?.toString() ?? '',
          'conversation_id': conversationId,
          'sender_id': m['senderId']?.toString() ?? '',
          'sender_name': m['senderName']?.toString() ?? '',
          'text': m['text']?.toString() ?? '',
          'created_at': m['createdAt']?.toString() ?? '',
          'updated_at': m['updatedAt']?.toString() ?? m['createdAt']?.toString() ?? '',
          'reply_to_id': m['replyToId']?.toString(),
          'reply_to_json': m['replyTo'] != null ? jsonEncode(m['replyTo']) : null,
          'media_file_id': m['mediaFileId']?.toString(),
          'media_type': m['mediaType']?.toString(),
          'media_name': m['mediaName']?.toString(),
          'media_mime_type': m['mediaMimeType']?.toString(),
          'media_size': m['mediaSize'] as int?,
          'reactions_json': jsonEncode(m['reactions'] ?? []),
          'is_deleted': (m['isDeleted'] == true) ? 1 : 0,
          'is_edited': (m['isEdited'] == true) ? 1 : 0,
          'sender_avatar_file_id': m['senderAvatarFileId']?.toString(),
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    await batch.commit(noResult: true);

    // Prune to 150 newest per conversation
    await db.execute('''
      DELETE FROM chat_messages
      WHERE conversation_id = ?
        AND id NOT IN (
          SELECT id FROM chat_messages
          WHERE conversation_id = ?
          ORDER BY created_at DESC
          LIMIT 150
        )
    ''', [conversationId, conversationId]);
  }

  Future<List<Map<String, dynamic>>> getCachedMessages(
    String conversationId, {
    int limit = 50,
  }) async {
    final db = await database;
    final rows = await db.query(
      'chat_messages',
      where: 'conversation_id = ?',
      whereArgs: [conversationId],
      orderBy: 'created_at ASC',
      limit: limit,
    );
    return rows.map(_expandChatRow).toList();
  }

  Map<String, dynamic> _expandChatRow(Map<String, dynamic> row) {
    final m = Map<String, dynamic>.from(row);
    m['senderId'] = m.remove('sender_id');
    m['senderName'] = m.remove('sender_name');
    m['createdAt'] = m.remove('created_at');
    m['updatedAt'] = m.remove('updated_at');
    m['replyToId'] = m.remove('reply_to_id');
    final replyJson = m.remove('reply_to_json');
    m['replyTo'] = replyJson != null ? jsonDecode(replyJson as String) : null;
    m['mediaFileId'] = m.remove('media_file_id');
    m['mediaType'] = m.remove('media_type');
    m['mediaName'] = m.remove('media_name');
    m['mediaMimeType'] = m.remove('media_mime_type');
    m['mediaSize'] = m.remove('media_size');
    final reactionsJson = m.remove('reactions_json') as String? ?? '[]';
    m['reactions'] = jsonDecode(reactionsJson);
    m['isDeleted'] = (m.remove('is_deleted') as int? ?? 0) == 1;
    m['isEdited'] = (m.remove('is_edited') as int? ?? 0) == 1;
    m['senderAvatarFileId'] = m.remove('sender_avatar_file_id');
    m.remove('conversation_id');
    return m;
  }

  // ══════════════════════════════════════════════════════════════════════════
  // SYNC QUEUE
  // ══════════════════════════════════════════════════════════════════════════

  Future<void> enqueueMutation({
    required String path,
    required String method,
    Map<String, dynamic>? body,
    String feature = 'general',
  }) async {
    final db = await database;
    await db.insert('sync_queue', {
      'id': '${DateTime.now().millisecondsSinceEpoch}_${path.hashCode}',
      'path': path,
      'method': method,
      'body_json': body != null ? jsonEncode(body) : null,
      'queued_at': DateTime.now().toIso8601String(),
      'retry_count': 0,
      'feature': feature,
    });
  }

  Future<List<Map<String, dynamic>>> getPendingMutations() async {
    final db = await database;
    return db.query(
      'sync_queue',
      where: 'retry_count < 5',
      orderBy: 'queued_at ASC',
    );
  }

  Future<void> deleteMutation(String id) async {
    final db = await database;
    await db.delete('sync_queue', where: 'id = ?', whereArgs: [id]);
  }

  Future<void> incrementRetry(String id) async {
    final db = await database;
    await db.rawUpdate(
      'UPDATE sync_queue SET retry_count = retry_count + 1 WHERE id = ?',
      [id],
    );
  }

  // ══════════════════════════════════════════════════════════════════════════
  // CLASS STUDENTS (teacher roster)
  // ══════════════════════════════════════════════════════════════════════════

  Future<void> upsertClassStudents(
    String classId,
    List<Map<String, dynamic>> students,
  ) async {
    final db = await database;
    final now = DateTime.now().toIso8601String();
    final batch = db.batch();
    for (final s in students) {
      batch.insert('class_students', {
        'class_id': classId,
        'student_id': s['id']?.toString() ?? '',
        'first_name': s['firstName']?.toString() ?? '',
        'last_name': s['lastName']?.toString() ?? '',
        'email': s['email']?.toString() ?? '',
        'enrollment_id': s['enrollmentId']?.toString() ?? '',
        'cached_at': now,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    }
    await batch.commit(noResult: true);
  }

  Future<List<Map<String, dynamic>>> getCachedClassStudents(
    String classId,
  ) async {
    final db = await database;
    final rows = await db.query(
      'class_students',
      where: 'class_id = ?',
      whereArgs: [classId],
      orderBy: 'first_name ASC',
    );
    return rows.map((r) => {
      'id': r['student_id'],
      'firstName': r['first_name'],
      'lastName': r['last_name'],
      'email': r['email'],
      'enrollmentId': r['enrollment_id'],
    }).toList();
  }

  Future<DateTime?> classStudentsCachedAt(String classId) async {
    final db = await database;
    final rows = await db.query(
      'class_students',
      columns: ['cached_at'],
      where: 'class_id = ?',
      whereArgs: [classId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return DateTime.tryParse(rows.first['cached_at'] as String? ?? '');
  }

  // ══════════════════════════════════════════════════════════════════════════
  // ATTENDANCE DRAFTS (teacher offline marks)
  // ══════════════════════════════════════════════════════════════════════════

  Future<void> upsertAttendanceDraft({
    required String localId,
    required String classId,
    required String studentId,
    required String status,
    String sessionId = '',
    String note = '',
  }) async {
    final db = await database;
    await db.insert('attendance_drafts', {
      'local_id': localId,
      'class_id': classId,
      'session_id': sessionId,
      'student_id': studentId,
      'status': status,
      'note': note,
      'drafted_at': DateTime.now().toIso8601String(),
      'synced': 0,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<List<Map<String, dynamic>>> getUnsynced(String classId) async {
    final db = await database;
    return db.query(
      'attendance_drafts',
      where: 'class_id = ? AND synced = 0',
      whereArgs: [classId],
    );
  }

  Future<void> markDraftSynced(String localId) async {
    final db = await database;
    await db.update(
      'attendance_drafts',
      {'synced': 1},
      where: 'local_id = ?',
      whereArgs: [localId],
    );
  }

  Future<Map<String, String>> getDraftStatusMap(String classId) async {
    final rows = await getUnsynced(classId);
    final map = <String, String>{};
    for (final r in rows) {
      map[r['student_id'] as String] = r['status'] as String;
    }
    return map;
  }

  // ══════════════════════════════════════════════════════════════════════════
  // ATTENDANCE RECORDS (read cache — parent / student)
  // ══════════════════════════════════════════════════════════════════════════

  Future<void> upsertAttendanceRecords(
    String ownerId,
    String ownerType,
    List<Map<String, dynamic>> records,
  ) async {
    final db = await database;
    final now = DateTime.now().toIso8601String();
    final batch = db.batch();
    for (final r in records) {
      batch.insert('attendance_records', {
        'id': r['id']?.toString() ?? '',
        'owner_id': ownerId,
        'owner_type': ownerType,
        'subject_id': r['subjectId']?.toString() ?? '',
        'subject_name': r['subjectName']?.toString() ?? '',
        'session_date': r['sessionDate']?.toString() ?? r['date']?.toString() ?? '',
        'status': r['status']?.toString() ?? '',
        'extra_json': jsonEncode(r),
        'cached_at': now,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    }
    await batch.commit(noResult: true);
  }

  Future<List<Map<String, dynamic>>> getCachedAttendanceRecords(
    String ownerId,
  ) async {
    final db = await database;
    final rows = await db.query(
      'attendance_records',
      where: 'owner_id = ?',
      whereArgs: [ownerId],
      orderBy: 'session_date DESC',
    );
    return rows.map((r) {
      final extra = r['extra_json'] as String?;
      if (extra != null) {
        try {
          return Map<String, dynamic>.from(jsonDecode(extra) as Map);
        } catch (_) {}
      }
      return {
        'id': r['id'],
        'subjectId': r['subject_id'],
        'subjectName': r['subject_name'],
        'sessionDate': r['session_date'],
        'status': r['status'],
      };
    }).toList();
  }

  Future<DateTime?> attendanceCachedAt(String ownerId) async {
    final db = await database;
    final rows = await db.query(
      'attendance_records',
      columns: ['cached_at'],
      where: 'owner_id = ?',
      whereArgs: [ownerId],
      orderBy: 'cached_at DESC',
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return DateTime.tryParse(rows.first['cached_at'] as String? ?? '');
  }

  // ══════════════════════════════════════════════════════════════════════════
  // CALENDAR EVENTS (teacher)
  // ══════════════════════════════════════════════════════════════════════════

  Future<void> upsertCalendarEvents(
    List<Map<String, dynamic>> events,
  ) async {
    final db = await database;
    final now = DateTime.now().toIso8601String();
    final batch = db.batch();
    for (final e in events) {
      batch.insert('calendar_events', {
        'id': e['id']?.toString() ?? '',
        'title': e['title']?.toString() ?? '',
        'type': e['type']?.toString() ?? '',
        'event_date': e['date']?.toString() ?? e['eventDate']?.toString() ?? '',
        'time': e['time']?.toString() ?? '',
        'location': e['location']?.toString() ?? '',
        'description': e['description']?.toString() ?? '',
        'cached_at': now,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    }
    await batch.commit(noResult: true);
  }

  Future<List<Map<String, dynamic>>> getCachedCalendarEvents({
    String? from,
    String? to,
  }) async {
    final db = await database;
    String? where;
    List<Object?>? args;
    if (from != null && to != null) {
      where = 'event_date >= ? AND event_date <= ?';
      args = [from, to];
    }
    final rows = await db.query(
      'calendar_events',
      where: where,
      whereArgs: args,
      orderBy: 'event_date ASC',
    );
    return rows.map((r) => {
      'id': r['id'],
      'title': r['title'],
      'type': r['type'],
      'date': r['event_date'],
      'time': r['time'],
      'location': r['location'],
      'description': r['description'],
    }).toList();
  }

  Future<DateTime?> calendarCachedAt() async {
    final db = await database;
    final rows = await db.query(
      'calendar_events',
      columns: ['cached_at'],
      orderBy: 'cached_at DESC',
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return DateTime.tryParse(rows.first['cached_at'] as String? ?? '');
  }

  // ══════════════════════════════════════════════════════════════════════════
  // WEEKLY REPORT (parent)
  // ══════════════════════════════════════════════════════════════════════════

  Future<void> upsertWeeklyReport(
    String studentId,
    Map<String, dynamic> report,
  ) async {
    final db = await database;
    await db.insert('weekly_reports', {
      'student_id': studentId,
      'report_json': jsonEncode(report),
      'cached_at': DateTime.now().toIso8601String(),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<Map<String, dynamic>?> getCachedWeeklyReport(String studentId) async {
    final db = await database;
    final rows = await db.query(
      'weekly_reports',
      where: 'student_id = ?',
      whereArgs: [studentId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    try {
      return Map<String, dynamic>.from(
        jsonDecode(rows.first['report_json'] as String) as Map,
      );
    } catch (_) {
      return null;
    }
  }

  Future<DateTime?> weeklyReportCachedAt(String studentId) async {
    final db = await database;
    final rows = await db.query(
      'weekly_reports',
      columns: ['cached_at'],
      where: 'student_id = ?',
      whereArgs: [studentId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return DateTime.tryParse(rows.first['cached_at'] as String? ?? '');
  }

  // ══════════════════════════════════════════════════════════════════════════
  // COURSE RESOURCES (student)
  // ══════════════════════════════════════════════════════════════════════════

  Future<void> upsertCourseResources(
    List<Map<String, dynamic>> resources,
  ) async {
    final db = await database;
    final now = DateTime.now().toIso8601String();
    final batch = db.batch();
    for (final r in resources) {
      batch.insert('course_resources', {
        'id': r['id']?.toString() ?? '',
        'subject_id': r['subjectId']?.toString() ?? '',
        'title': r['title']?.toString() ?? '',
        'type': r['type']?.toString() ?? '',
        'url': r['url']?.toString() ?? '',
        'extra_json': jsonEncode(r),
        'cached_at': now,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    }
    await batch.commit(noResult: true);
  }

  Future<List<Map<String, dynamic>>> getCachedCourseResources({
    String? subjectId,
  }) async {
    final db = await database;
    final rows = await db.query(
      'course_resources',
      where: subjectId != null ? 'subject_id = ?' : null,
      whereArgs: subjectId != null ? [subjectId] : null,
      orderBy: 'title ASC',
    );
    return rows.map((r) {
      final extra = r['extra_json'] as String?;
      if (extra != null) {
        try {
          return Map<String, dynamic>.from(jsonDecode(extra) as Map);
        } catch (_) {}
      }
      return {
        'id': r['id'],
        'subjectId': r['subject_id'],
        'title': r['title'],
        'type': r['type'],
        'url': r['url'],
      };
    }).toList();
  }

  Future<DateTime?> courseResourcesCachedAt() async {
    final db = await database;
    final rows = await db.query(
      'course_resources',
      columns: ['cached_at'],
      orderBy: 'cached_at DESC',
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return DateTime.tryParse(rows.first['cached_at'] as String? ?? '');
  }
}
