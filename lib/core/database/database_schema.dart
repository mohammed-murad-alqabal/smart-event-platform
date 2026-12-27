import 'package:sqflite/sqflite.dart';

import 'database_constants.dart';

abstract final class DatabaseSchema {
  static Future<void> create(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE ${DatabaseConstants.users} (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        email TEXT NOT NULL UNIQUE,
        role TEXT NOT NULL CHECK (role IN ('participant', 'organizer', 'admin')),
        phone TEXT NOT NULL DEFAULT '',
        created_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE ${DatabaseConstants.localCredentials} (
        user_id TEXT PRIMARY KEY,
        salt TEXT NOT NULL,
        password_hash TEXT NOT NULL,
        created_at TEXT NOT NULL,
        FOREIGN KEY (user_id) REFERENCES ${DatabaseConstants.users}(id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE ${DatabaseConstants.events} (
        id TEXT PRIMARY KEY,
        organizer_id TEXT NOT NULL,
        title TEXT NOT NULL,
        description TEXT NOT NULL DEFAULT '',
        starts_at TEXT NOT NULL,
        ends_at TEXT NOT NULL,
        registration_closes_at TEXT,
        location TEXT NOT NULL,
        latitude REAL,
        longitude REAL,
        organizing_entity TEXT NOT NULL DEFAULT '',
        purpose TEXT NOT NULL DEFAULT '',
        objectives_json TEXT NOT NULL DEFAULT '[]',
        target_audience TEXT NOT NULL DEFAULT '',
        tracks_json TEXT NOT NULL DEFAULT '[]',
        country TEXT NOT NULL DEFAULT '',
        city TEXT NOT NULL DEFAULT '',
        capacity INTEGER NOT NULL CHECK (capacity > 0),
        event_type TEXT NOT NULL DEFAULT 'conference',
        room_count INTEGER NOT NULL DEFAULT 1 CHECK (room_count > 0),
        qr_enabled INTEGER NOT NULL DEFAULT 1 CHECK (qr_enabled IN (0, 1)),
        public_registration_enabled INTEGER NOT NULL DEFAULT 1 CHECK (public_registration_enabled IN (0, 1)),
        registered_count INTEGER NOT NULL DEFAULT 0 CHECK (registered_count >= 0),
        is_published INTEGER NOT NULL DEFAULT 0 CHECK (is_published IN (0, 1)),
        status TEXT NOT NULL CHECK (status IN ('draft', 'active', 'completed', 'archived')),
        created_at TEXT NOT NULL,
        FOREIGN KEY (organizer_id) REFERENCES ${DatabaseConstants.users}(id)
      )
    ''');

    await db.execute('''
      CREATE TABLE ${DatabaseConstants.rooms} (
        id TEXT PRIMARY KEY,
        event_id TEXT NOT NULL,
        name TEXT NOT NULL,
        capacity INTEGER NOT NULL CHECK (capacity > 0),
        FOREIGN KEY (event_id) REFERENCES ${DatabaseConstants.events}(id) ON DELETE CASCADE,
        UNIQUE (event_id, name)
      )
    ''');

    await db.execute('''
      CREATE TABLE ${DatabaseConstants.speakers} (
        id TEXT PRIMARY KEY,
        event_id TEXT NOT NULL,
        name TEXT NOT NULL,
        bio TEXT NOT NULL DEFAULT '',
        FOREIGN KEY (event_id) REFERENCES ${DatabaseConstants.events}(id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE ${DatabaseConstants.sessions} (
        id TEXT PRIMARY KEY,
        event_id TEXT NOT NULL,
        room_id TEXT,
        speaker_id TEXT,
        title TEXT NOT NULL,
        description TEXT NOT NULL DEFAULT '',
        starts_at TEXT NOT NULL,
        ends_at TEXT NOT NULL,
        max_attendees INTEGER,
        FOREIGN KEY (event_id) REFERENCES ${DatabaseConstants.events}(id) ON DELETE CASCADE,
        FOREIGN KEY (room_id) REFERENCES ${DatabaseConstants.rooms}(id) ON DELETE SET NULL,
        FOREIGN KEY (speaker_id) REFERENCES ${DatabaseConstants.speakers}(id) ON DELETE SET NULL
      )
    ''');

    await createSessionAttachments(db);

    await db.execute('''
      CREATE TABLE ${DatabaseConstants.registrations} (
        id TEXT PRIMARY KEY,
        event_id TEXT NOT NULL,
        user_id TEXT NOT NULL,
        created_at TEXT NOT NULL,
        FOREIGN KEY (event_id) REFERENCES ${DatabaseConstants.events}(id) ON DELETE CASCADE,
        FOREIGN KEY (user_id) REFERENCES ${DatabaseConstants.users}(id) ON DELETE CASCADE,
        UNIQUE (event_id, user_id)
      )
    ''');

    await db.execute('''
      CREATE TABLE ${DatabaseConstants.tickets} (
        id TEXT PRIMARY KEY,
        registration_id TEXT NOT NULL UNIQUE,
        qr_nonce TEXT NOT NULL UNIQUE,
        issued_at TEXT NOT NULL,
        status TEXT NOT NULL CHECK (status IN ('issued', 'used', 'expired', 'cancelled')),
        FOREIGN KEY (registration_id) REFERENCES ${DatabaseConstants.registrations}(id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE ${DatabaseConstants.attendance} (
        id TEXT PRIMARY KEY,
        ticket_id TEXT NOT NULL,
        session_id TEXT NOT NULL,
        checked_in_at TEXT NOT NULL,
        FOREIGN KEY (ticket_id) REFERENCES ${DatabaseConstants.tickets}(id) ON DELETE CASCADE,
        FOREIGN KEY (session_id) REFERENCES ${DatabaseConstants.sessions}(id) ON DELETE CASCADE,
        UNIQUE (ticket_id, session_id)
      )
    ''');

    await db.execute('''
      CREATE TABLE ${DatabaseConstants.savedSessions} (
        id TEXT PRIMARY KEY,
        user_id TEXT NOT NULL,
        session_id TEXT NOT NULL,
        saved_at TEXT NOT NULL,
        FOREIGN KEY (user_id) REFERENCES ${DatabaseConstants.users}(id) ON DELETE CASCADE,
        FOREIGN KEY (session_id) REFERENCES ${DatabaseConstants.sessions}(id) ON DELETE CASCADE,
        UNIQUE (user_id, session_id)
      )
    ''');

    await db.execute('''
      CREATE TABLE ${DatabaseConstants.sessionRatings} (
        id TEXT PRIMARY KEY,
        user_id TEXT NOT NULL,
        session_id TEXT NOT NULL,
        stars INTEGER NOT NULL CHECK (stars BETWEEN 1 AND 5),
        rated_at TEXT NOT NULL,
        FOREIGN KEY (user_id) REFERENCES ${DatabaseConstants.users}(id) ON DELETE CASCADE,
        FOREIGN KEY (session_id) REFERENCES ${DatabaseConstants.sessions}(id) ON DELETE CASCADE,
        UNIQUE (user_id, session_id)
      )
    ''');

    await db.execute('''
      CREATE TABLE ${DatabaseConstants.businessContacts} (
        id TEXT PRIMARY KEY,
        owner_id TEXT NOT NULL,
        name TEXT NOT NULL,
        company TEXT NOT NULL DEFAULT '',
        email TEXT NOT NULL DEFAULT '',
        phone TEXT NOT NULL DEFAULT '',
        source TEXT NOT NULL CHECK (source IN ('ocr', 'qr', 'manual')),
        consented_at TEXT NOT NULL,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        FOREIGN KEY (owner_id) REFERENCES ${DatabaseConstants.users}(id) ON DELETE CASCADE
      )
    ''');

    await _createIndexes(db);
    await createDeviceDatabaseImports(db);
    await createAppSettings(db);
  }

  static Future<void> createDeviceDatabaseImports(DatabaseExecutor db) =>
      db.execute('''
        CREATE TABLE ${DatabaseConstants.deviceDatabaseImports} (
          source_name TEXT PRIMARY KEY,
          status TEXT NOT NULL CHECK (status IN ('imported', 'needs_review')),
          details TEXT NOT NULL DEFAULT '',
          imported_at TEXT NOT NULL
        )
      ''');

  static Future<void> createAppSettings(DatabaseExecutor db) => db.execute('''
        CREATE TABLE ${DatabaseConstants.appSettings} (
          key TEXT PRIMARY KEY,
          value TEXT NOT NULL,
          updated_at TEXT NOT NULL
        )
      ''');

  static Future<void> createSessionAttachments(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE ${DatabaseConstants.sessionAttachments} (
        id TEXT PRIMARY KEY,
        session_id TEXT NOT NULL,
        file_name TEXT NOT NULL,
        extension TEXT NOT NULL CHECK (extension IN ('pdf', 'ppt', 'pptx')),
        mime_type TEXT NOT NULL,
        size_bytes INTEGER NOT NULL CHECK (size_bytes BETWEEN 1 AND 26214400),
        sha256 TEXT NOT NULL CHECK (length(sha256) = 64),
        relative_path TEXT NOT NULL UNIQUE,
        status TEXT NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'pending_delete')),
        created_at TEXT NOT NULL,
        FOREIGN KEY (session_id) REFERENCES ${DatabaseConstants.sessions}(id) ON DELETE CASCADE,
        UNIQUE (session_id, sha256)
      )
    ''');
    await db.execute('''
      CREATE INDEX idx_session_attachments_session_created
      ON ${DatabaseConstants.sessionAttachments}(session_id, created_at)
    ''');
  }

  static Future<void> _createIndexes(DatabaseExecutor db) async {
    await db.execute(
      'CREATE INDEX idx_events_organizer ON events(organizer_id)',
    );
    await db.execute(
      'CREATE INDEX idx_events_dates ON events(starts_at, ends_at)',
    );
    await db.execute(
      'CREATE INDEX idx_sessions_event_dates ON sessions(event_id, starts_at)',
    );
    await db.execute(
      'CREATE INDEX idx_registrations_user ON registrations(user_id)',
    );
    await db.execute(
      'CREATE INDEX idx_attendance_session ON attendance(session_id)',
    );
    await db.execute(
      'CREATE INDEX idx_contacts_owner ON business_contacts(owner_id)',
    );
    await createScaleIndexes(db);
  }

  static Future<void> createScaleIndexes(DatabaseExecutor db) async {
    await db.execute(
      'CREATE INDEX idx_registrations_event_created ON registrations(event_id, created_at DESC, id ASC)',
    );
    await db.execute(
      'CREATE INDEX idx_session_ratings_session ON session_ratings(session_id)',
    );
  }
}
