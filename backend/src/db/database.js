import { DatabaseSync } from 'node:sqlite';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const defaultDbPath = path.resolve(__dirname, '../../data/masar.db');

export function openDatabase(dbPath = process.env.DB_PATH || defaultDbPath) {
  if (dbPath !== ':memory:') {
    fs.mkdirSync(path.dirname(dbPath), { recursive: true });
  }
  const db = new DatabaseSync(dbPath);
  db.exec('PRAGMA foreign_keys = ON;');
  if (dbPath !== ':memory:') {
    db.exec('PRAGMA journal_mode = WAL;');
  }
  migrate(db);
  return db;
}

function ensureColumn(db, table, column, definition) {
  const cols = db.prepare(`PRAGMA table_info(${table})`).all();
  if (!cols.some((c) => c.name === column)) {
    db.exec(`ALTER TABLE ${table} ADD COLUMN ${column} ${definition}`);
  }
}

export function migrate(db) {
  db.exec(`
    CREATE TABLE IF NOT EXISTS geofence_zones (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      name TEXT NOT NULL,
      address TEXT DEFAULT '',
      lat REAL NOT NULL,
      lng REAL NOT NULL,
      radius_meters INTEGER NOT NULL DEFAULT 150,
      is_active INTEGER NOT NULL DEFAULT 1,
      updated_at TEXT NOT NULL DEFAULT (datetime('now'))
    );

    CREATE TABLE IF NOT EXISTS app_settings (
      key TEXT PRIMARY KEY,
      value_json TEXT NOT NULL,
      updated_at TEXT NOT NULL DEFAULT (datetime('now'))
    );

    CREATE TABLE IF NOT EXISTS departments (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      name TEXT NOT NULL UNIQUE,
      description TEXT DEFAULT '',
      manager_id INTEGER,
      settings_json TEXT DEFAULT '{}',
      created_at TEXT NOT NULL DEFAULT (datetime('now'))
    );

    CREATE TABLE IF NOT EXISTS shifts (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      name TEXT NOT NULL UNIQUE,
      start_time TEXT NOT NULL,
      end_time TEXT NOT NULL,
      grace_minutes INTEGER NOT NULL DEFAULT 15
    );

    CREATE TABLE IF NOT EXISTS employees (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      employee_code TEXT NOT NULL UNIQUE,
      full_name TEXT NOT NULL,
      email TEXT NOT NULL UNIQUE,
      phone TEXT DEFAULT '',
      password_hash TEXT NOT NULL,
      role TEXT NOT NULL CHECK (role IN ('admin', 'supervisor', 'agent', 'client')),
      job_title TEXT NOT NULL DEFAULT '',
      department_id INTEGER REFERENCES departments(id) ON DELETE SET NULL,
      shift_id INTEGER REFERENCES shifts(id) ON DELETE SET NULL,
      status TEXT NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'on_leave', 'inactive')),
      avatar_color TEXT NOT NULL DEFAULT '#0F766E',
      current_lat REAL,
      current_lng REAL,
      location_updated_at TEXT,
      permissions_json TEXT,
      created_at TEXT NOT NULL DEFAULT (datetime('now'))
    );

    CREATE TABLE IF NOT EXISTS clients (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      employee_id INTEGER NOT NULL UNIQUE REFERENCES employees(id) ON DELETE CASCADE,
      company_name TEXT NOT NULL,
      branch_count INTEGER NOT NULL DEFAULT 1,
      created_at TEXT NOT NULL
    );

    CREATE TABLE IF NOT EXISTS client_branches (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      client_id INTEGER NOT NULL REFERENCES clients(id) ON DELETE CASCADE,
      name TEXT NOT NULL,
      address TEXT DEFAULT '',
      lat REAL,
      lng REAL,
      created_at TEXT NOT NULL
    );

    CREATE TABLE IF NOT EXISTS client_contacts (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      client_id INTEGER NOT NULL REFERENCES clients(id) ON DELETE CASCADE,
      branch_id INTEGER REFERENCES client_branches(id) ON DELETE SET NULL,
      full_name TEXT NOT NULL,
      phone TEXT DEFAULT '',
      role_label TEXT DEFAULT 'مسؤول فرع',
      created_at TEXT NOT NULL
    );

    CREATE TABLE IF NOT EXISTS tickets (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      ticket_number TEXT NOT NULL UNIQUE,
      title TEXT NOT NULL,
      description TEXT NOT NULL,
      category TEXT NOT NULL DEFAULT 'دعم تقني',
      priority TEXT NOT NULL DEFAULT 'medium' CHECK (priority IN ('low', 'medium', 'high', 'critical')),
      status TEXT NOT NULL DEFAULT 'open' CHECK (status IN ('open', 'in_progress', 'waiting', 'resolved', 'closed')),
      field_status TEXT NOT NULL DEFAULT 'assigned',
      requester_name TEXT NOT NULL,
      requester_contact TEXT DEFAULT '',
      client_address TEXT DEFAULT '',
      client_lat REAL,
      client_lng REAL,
      client_branch_name TEXT DEFAULT '',
      client_contact_name TEXT DEFAULT '',
      department_id INTEGER REFERENCES departments(id) ON DELETE SET NULL,
      supervisor_id INTEGER REFERENCES employees(id) ON DELETE SET NULL,
      assignee_id INTEGER REFERENCES employees(id) ON DELETE SET NULL,
      assistant_ids_json TEXT DEFAULT '[]',
      rejection_reason TEXT DEFAULT '',
      rejected_at TEXT,
      transfer_history_json TEXT DEFAULT '[]',
      created_by INTEGER REFERENCES employees(id) ON DELETE SET NULL,
      sla_response_due_at TEXT NOT NULL,
      sla_resolve_due_at TEXT NOT NULL,
      first_responded_at TEXT,
      started_trip_at TEXT,
      arrived_at TEXT,
      work_started_at TEXT,
      completed_at TEXT,
      departed_at TEXT,
      resolved_at TEXT,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL
    );

    CREATE TABLE IF NOT EXISTS task_media (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      ticket_id INTEGER NOT NULL REFERENCES tickets(id) ON DELETE CASCADE,
      client_id INTEGER REFERENCES clients(id) ON DELETE SET NULL,
      branch_name TEXT DEFAULT '',
      uploader_id INTEGER REFERENCES employees(id) ON DELETE SET NULL,
      file_name TEXT NOT NULL,
      mime_type TEXT NOT NULL DEFAULT 'image/jpeg',
      size_bytes INTEGER NOT NULL DEFAULT 0,
      base64_data TEXT DEFAULT '',
      created_at TEXT NOT NULL,
      expires_at TEXT NOT NULL,
      archived_at TEXT,
      deleted_at TEXT
    );

    CREATE TABLE IF NOT EXISTS nearby_alert_logs (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      ticket_id INTEGER NOT NULL REFERENCES tickets(id) ON DELETE CASCADE,
      employee_id INTEGER NOT NULL REFERENCES employees(id) ON DELETE CASCADE,
      distance_km REAL NOT NULL,
      notified_at TEXT NOT NULL
    );

    CREATE TABLE IF NOT EXISTS ticket_notes (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      ticket_id INTEGER NOT NULL REFERENCES tickets(id) ON DELETE CASCADE,
      author_id INTEGER REFERENCES employees(id) ON DELETE SET NULL,
      content TEXT NOT NULL,
      is_internal INTEGER NOT NULL DEFAULT 1,
      created_at TEXT NOT NULL
    );

    CREATE TABLE IF NOT EXISTS task_reports (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      ticket_id INTEGER NOT NULL REFERENCES tickets(id) ON DELETE CASCADE,
      author_id INTEGER REFERENCES employees(id) ON DELETE SET NULL,
      report_stage TEXT NOT NULL DEFAULT 'final',
      summary TEXT NOT NULL,
      parts_used TEXT DEFAULT '',
      recommendations TEXT DEFAULT '',
      duration_minutes INTEGER NOT NULL DEFAULT 0,
      client_status TEXT NOT NULL DEFAULT 'completed',
      created_at TEXT NOT NULL
    );

    CREATE TABLE IF NOT EXISTS task_location_logs (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      ticket_id INTEGER NOT NULL REFERENCES tickets(id) ON DELETE CASCADE,
      employee_id INTEGER NOT NULL REFERENCES employees(id) ON DELETE CASCADE,
      event_type TEXT NOT NULL,
      lat REAL NOT NULL,
      lng REAL NOT NULL,
      accuracy_meters REAL,
      distance_to_client_meters INTEGER,
      recorded_at TEXT NOT NULL
    );

    CREATE TABLE IF NOT EXISTS registration_requests (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      full_name TEXT NOT NULL,
      email TEXT NOT NULL UNIQUE,
      phone TEXT DEFAULT '',
      password_hash TEXT NOT NULL,
      job_title TEXT DEFAULT '',
      requested_department_id INTEGER REFERENCES departments(id) ON DELETE SET NULL,
      account_type TEXT NOT NULL DEFAULT 'employee',
      company_name TEXT DEFAULT '',
      branch_count INTEGER NOT NULL DEFAULT 0,
      branches_json TEXT DEFAULT '[]',
      contacts_json TEXT DEFAULT '[]',
      note TEXT DEFAULT '',
      status TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'approved', 'rejected')),
      reviewed_by INTEGER REFERENCES employees(id) ON DELETE SET NULL,
      review_note TEXT DEFAULT '',
      created_at TEXT NOT NULL,
      reviewed_at TEXT
    );

    CREATE TABLE IF NOT EXISTS task_rejections (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      ticket_id INTEGER NOT NULL REFERENCES tickets(id) ON DELETE CASCADE,
      employee_id INTEGER NOT NULL REFERENCES employees(id) ON DELETE CASCADE,
      supervisor_id INTEGER REFERENCES employees(id) ON DELETE SET NULL,
      reason TEXT NOT NULL,
      created_at TEXT NOT NULL
    );

    CREATE TABLE IF NOT EXISTS ticket_subtasks (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      ticket_id INTEGER NOT NULL REFERENCES tickets(id) ON DELETE CASCADE,
      assignee_id INTEGER REFERENCES employees(id) ON DELETE SET NULL,
      title TEXT NOT NULL,
      checklist_json TEXT NOT NULL DEFAULT '[]',
      created_by INTEGER REFERENCES employees(id) ON DELETE SET NULL,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL
    );

    CREATE TABLE IF NOT EXISTS attendance (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      employee_id INTEGER NOT NULL REFERENCES employees(id) ON DELETE CASCADE,
      work_date TEXT NOT NULL,
      check_in TEXT,
      check_out TEXT,
      status TEXT NOT NULL DEFAULT 'present' CHECK (status IN ('present', 'late', 'absent', 'leave', 'pending_approval')),
      work_minutes INTEGER NOT NULL DEFAULT 0,
      check_in_lat REAL,
      check_in_lng REAL,
      distance_meters INTEGER,
      within_zone INTEGER NOT NULL DEFAULT 1,
      zone_name TEXT DEFAULT '',
      approval_status TEXT NOT NULL DEFAULT 'approved',
      outside_reason TEXT DEFAULT '',
      reviewed_by INTEGER REFERENCES employees(id) ON DELETE SET NULL,
      review_note TEXT DEFAULT '',
      reviewed_at TEXT,
      notes TEXT DEFAULT '',
      UNIQUE(employee_id, work_date)
    );

    CREATE TABLE IF NOT EXISTS leave_requests (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      employee_id INTEGER NOT NULL REFERENCES employees(id) ON DELETE CASCADE,
      leave_type TEXT NOT NULL CHECK (leave_type IN ('annual', 'sick', 'emergency', 'permission')),
      start_date TEXT NOT NULL,
      end_date TEXT NOT NULL,
      reason TEXT NOT NULL,
      status TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'approved', 'rejected')),
      reviewed_by INTEGER REFERENCES employees(id) ON DELETE SET NULL,
      review_note TEXT DEFAULT '',
      created_at TEXT NOT NULL,
      reviewed_at TEXT
    );

    CREATE TABLE IF NOT EXISTS schedule_plans (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      employee_id INTEGER NOT NULL REFERENCES employees(id) ON DELETE CASCADE,
      work_date TEXT NOT NULL,
      plan_status TEXT NOT NULL DEFAULT 'work' CHECK (plan_status IN ('work', 'off', 'leave', 'late_approved', 'absent')),
      shift_start TEXT DEFAULT '',
      note TEXT DEFAULT '',
      updated_by INTEGER REFERENCES employees(id) ON DELETE SET NULL,
      updated_at TEXT NOT NULL,
      UNIQUE(employee_id, work_date)
    );

    CREATE TABLE IF NOT EXISTS schedule_requests (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      employee_id INTEGER NOT NULL REFERENCES employees(id) ON DELETE CASCADE,
      request_type TEXT NOT NULL CHECK (request_type IN ('leave', 'late', 'swap')),
      selected_dates_json TEXT NOT NULL DEFAULT '[]',
      target_employee_id INTEGER REFERENCES employees(id) ON DELETE SET NULL,
      swap_date TEXT DEFAULT '',
      expected_time TEXT DEFAULT '',
      approved_time TEXT DEFAULT '',
      reason TEXT NOT NULL DEFAULT '',
      status TEXT NOT NULL DEFAULT 'pending_manager' CHECK (status IN ('pending_peer', 'pending_manager', 'approved', 'rejected')),
      peer_reviewed_at TEXT,
      peer_note TEXT DEFAULT '',
      reviewed_by INTEGER REFERENCES employees(id) ON DELETE SET NULL,
      review_note TEXT DEFAULT '',
      reviewed_at TEXT,
      created_at TEXT NOT NULL
    );

    CREATE TABLE IF NOT EXISTS internal_requests (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      request_number TEXT NOT NULL UNIQUE,
      title TEXT NOT NULL,
      description TEXT NOT NULL,
      request_type TEXT NOT NULL DEFAULT 'spare_part',
      priority TEXT NOT NULL DEFAULT 'medium' CHECK (priority IN ('low', 'medium', 'high', 'critical')),
      status TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'in_progress', 'transferred', 'fulfilled', 'rejected')),
      from_department_id INTEGER REFERENCES departments(id) ON DELETE SET NULL,
      to_department_id INTEGER REFERENCES departments(id) ON DELETE SET NULL,
      created_by INTEGER REFERENCES employees(id) ON DELETE SET NULL,
      transfer_history_json TEXT DEFAULT '[]',
      resolution_note TEXT DEFAULT '',
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL
    );

    CREATE TABLE IF NOT EXISTS notifications (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      employee_id INTEGER NOT NULL REFERENCES employees(id) ON DELETE CASCADE,
      title TEXT NOT NULL,
      body TEXT NOT NULL,
      kind TEXT NOT NULL DEFAULT 'info' CHECK (kind IN ('ticket', 'sla', 'leave', 'attendance', 'request', 'nearby', 'evaluation', 'info')),
      reference_id INTEGER,
      is_read INTEGER NOT NULL DEFAULT 0,
      created_at TEXT NOT NULL
    );
  `);

  // Safe column upgrades for pre-existing v1/v2 SQLite databases
  ensureColumn(db, 'departments', 'manager_id', 'INTEGER');
  ensureColumn(db, 'departments', 'settings_json', "TEXT DEFAULT '{}'");
  ensureColumn(db, 'employees', 'current_lat', 'REAL');
  ensureColumn(db, 'employees', 'current_lng', 'REAL');
  ensureColumn(db, 'employees', 'location_updated_at', 'TEXT');
  ensureColumn(db, 'employees', 'permissions_json', 'TEXT');
  ensureColumn(db, 'tickets', 'field_status', "TEXT NOT NULL DEFAULT 'assigned'");
  ensureColumn(db, 'tickets', 'client_address', "TEXT DEFAULT ''");
  ensureColumn(db, 'tickets', 'client_lat', 'REAL');
  ensureColumn(db, 'tickets', 'client_lng', 'REAL');
  ensureColumn(db, 'tickets', 'client_branch_name', "TEXT DEFAULT ''");
  ensureColumn(db, 'tickets', 'client_contact_name', "TEXT DEFAULT ''");
  ensureColumn(db, 'tickets', 'preferred_date', "TEXT DEFAULT ''");
  ensureColumn(db, 'tickets', 'preferred_time', "TEXT DEFAULT ''");
  ensureColumn(db, 'tickets', 'appointment_status', "TEXT DEFAULT 'pending'");
  ensureColumn(db, 'tickets', 'appointment_note', "TEXT DEFAULT ''");
  ensureColumn(db, 'tickets', 'supervisor_id', 'INTEGER');
  ensureColumn(db, 'tickets', 'assistant_ids_json', "TEXT DEFAULT '[]'");
  ensureColumn(db, 'tickets', 'rejection_reason', "TEXT DEFAULT ''");
  ensureColumn(db, 'tickets', 'rejected_at', 'TEXT');
  ensureColumn(db, 'tickets', 'transfer_history_json', "TEXT DEFAULT '[]'");
  ensureColumn(db, 'tickets', 'started_trip_at', 'TEXT');
  ensureColumn(db, 'tickets', 'arrived_at', 'TEXT');
  ensureColumn(db, 'tickets', 'work_started_at', 'TEXT');
  ensureColumn(db, 'tickets', 'completed_at', 'TEXT');
  ensureColumn(db, 'tickets', 'departed_at', 'TEXT');
  ensureColumn(db, 'task_reports', 'report_stage', "TEXT NOT NULL DEFAULT 'final'");
  ensureColumn(db, 'registration_requests', 'account_type', "TEXT NOT NULL DEFAULT 'employee'");
  ensureColumn(db, 'registration_requests', 'company_name', "TEXT DEFAULT ''");
  ensureColumn(db, 'registration_requests', 'branch_count', 'INTEGER NOT NULL DEFAULT 0');
  ensureColumn(db, 'registration_requests', 'branches_json', "TEXT DEFAULT '[]'");
  ensureColumn(db, 'registration_requests', 'contacts_json', "TEXT DEFAULT '[]'");
  ensureColumn(db, 'attendance', 'check_in_lat', 'REAL');
  ensureColumn(db, 'attendance', 'check_in_lng', 'REAL');
  ensureColumn(db, 'attendance', 'distance_meters', 'INTEGER');
  ensureColumn(db, 'attendance', 'within_zone', 'INTEGER NOT NULL DEFAULT 1');
  ensureColumn(db, 'attendance', 'zone_name', "TEXT DEFAULT ''");
  ensureColumn(db, 'attendance', 'approval_status', "TEXT NOT NULL DEFAULT 'approved'");
  ensureColumn(db, 'attendance', 'outside_reason', "TEXT DEFAULT ''");
  ensureColumn(db, 'attendance', 'reviewed_by', 'INTEGER');
  ensureColumn(db, 'attendance', 'review_note', "TEXT DEFAULT ''");
  ensureColumn(db, 'attendance', 'reviewed_at', 'TEXT');
  ensureColumn(db, 'leave_requests', 'selected_dates_json', "TEXT DEFAULT '[]'");
  ensureColumn(db, 'internal_requests', 'assigned_to', 'INTEGER');
  ensureColumn(db, 'internal_requests', 'approved_by', 'INTEGER');
  ensureColumn(db, 'internal_requests', 'approved_at', 'TEXT');
  ensureColumn(db, 'internal_requests', 'completed_at', 'TEXT');
  ensureColumn(db, 'internal_requests', 'rejection_reason', "TEXT DEFAULT ''");
  ensureColumn(db, 'internal_requests', 'parent_request_id', 'INTEGER');
  ensureColumn(db, 'tickets', 'expected_minutes', 'INTEGER NOT NULL DEFAULT 60');
  ensureColumn(db, 'tickets', 'next_visit_at', "TEXT DEFAULT ''");
  ensureColumn(db, 'tickets', 'visits_count', 'INTEGER NOT NULL DEFAULT 0');
  ensureColumn(db, 'tickets', 'client_rating', 'INTEGER');
  ensureColumn(db, 'tickets', 'client_feedback', "TEXT DEFAULT ''");
  ensureColumn(db, 'tickets', 'client_signature', "TEXT DEFAULT ''");
  ensureColumn(db, 'tickets', 'signed_at', 'TEXT');
  ensureColumn(db, 'tickets', 'leader_id', 'INTEGER REFERENCES employees(id) ON DELETE SET NULL');
  ensureColumn(db, 'clients', 'business_type', "TEXT DEFAULT ''");
  ensureColumn(db, 'registration_requests', 'business_type', "TEXT DEFAULT ''");
  ensureColumn(db, 'employees', 'is_owner', 'INTEGER NOT NULL DEFAULT 0');
  ensureColumn(db, 'attendance', 'pending_reason_type', "TEXT DEFAULT ''");
  ensureColumn(db, 'attendance', 'check_out_lat', 'REAL');
  ensureColumn(db, 'attendance', 'check_out_lng', 'REAL');
  ensureColumn(db, 'attendance', 'check_out_distance_meters', 'INTEGER');
  ensureColumn(db, 'attendance', 'check_out_within_zone', 'INTEGER NOT NULL DEFAULT 1');
  ensureColumn(db, 'attendance', 'check_out_approval_status', "TEXT NOT NULL DEFAULT 'approved'");
  ensureColumn(db, 'attendance', 'check_out_outside_reason', "TEXT DEFAULT ''");
  ensureColumn(db, 'attendance', 'check_out_pending_reason_type', "TEXT DEFAULT ''");
  ensureColumn(db, 'attendance', 'check_out_review_note', "TEXT DEFAULT ''");
  ensureColumn(db, 'attendance', 'check_out_reviewed_by', 'INTEGER');
  ensureColumn(db, 'attendance', 'check_out_reviewed_at', 'TEXT');
  ensureColumn(db, 'tickets', 'returning_started_at', 'TEXT');
  ensureColumn(db, 'tickets', 'returned_to_company_at', 'TEXT');
  ensureColumn(db, 'tickets', 'return_eta_minutes', 'INTEGER');

  db.exec(`
    CREATE TABLE IF NOT EXISTS task_spare_parts (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      ticket_id INTEGER NOT NULL REFERENCES tickets(id) ON DELETE CASCADE,
      inventory_item_id INTEGER NOT NULL REFERENCES inventory_items(id) ON DELETE CASCADE,
      assigned_to INTEGER REFERENCES employees(id) ON DELETE SET NULL,
      dispatched_qty INTEGER NOT NULL,
      used_qty INTEGER NOT NULL DEFAULT 0,
      returned_qty INTEGER NOT NULL DEFAULT 0,
      return_approved INTEGER NOT NULL DEFAULT 0,
      approved_by INTEGER REFERENCES employees(id) ON DELETE SET NULL,
      approved_at TEXT,
      note TEXT DEFAULT '',
      created_at TEXT NOT NULL
    );

    CREATE TABLE IF NOT EXISTS monitor_reports (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      ticket_id INTEGER NOT NULL REFERENCES tickets(id) ON DELETE CASCADE,
      reporter_id INTEGER REFERENCES employees(id) ON DELETE SET NULL,
      category TEXT NOT NULL DEFAULT 'review',
      severity TEXT NOT NULL DEFAULT 'normal',
      summary TEXT NOT NULL,
      created_at TEXT NOT NULL
    );

    CREATE TABLE IF NOT EXISTS password_reset_requests (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      employee_id INTEGER NOT NULL REFERENCES employees(id) ON DELETE CASCADE,
      email TEXT NOT NULL,
      full_name TEXT NOT NULL DEFAULT '',
      note TEXT DEFAULT '',
      status TEXT NOT NULL DEFAULT 'pending',
      reviewed_by INTEGER REFERENCES employees(id) ON DELETE SET NULL,
      review_note TEXT DEFAULT '',
      created_at TEXT NOT NULL,
      reviewed_at TEXT
    );

    CREATE TABLE IF NOT EXISTS device_tokens (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      employee_id INTEGER NOT NULL REFERENCES employees(id) ON DELETE CASCADE,
      token TEXT NOT NULL UNIQUE,
      platform TEXT NOT NULL DEFAULT 'android',
      updated_at TEXT NOT NULL
    );

    CREATE TABLE IF NOT EXISTS inventory_items (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      sku TEXT NOT NULL UNIQUE,
      name TEXT NOT NULL,
      category TEXT NOT NULL DEFAULT 'قطع غيار',
      quantity INTEGER NOT NULL DEFAULT 0,
      min_quantity INTEGER NOT NULL DEFAULT 3,
      unit_price REAL NOT NULL DEFAULT 0,
      unit_label TEXT NOT NULL DEFAULT 'قطعة',
      updated_at TEXT NOT NULL
    );

    CREATE TABLE IF NOT EXISTS task_visits (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      ticket_id INTEGER NOT NULL REFERENCES tickets(id) ON DELETE CASCADE,
      employee_id INTEGER REFERENCES employees(id) ON DELETE SET NULL,
      visit_number INTEGER NOT NULL DEFAULT 1,
      started_trip_at TEXT,
      arrived_at TEXT,
      work_started_at TEXT,
      completed_at TEXT,
      departed_at TEXT,
      duration_minutes INTEGER NOT NULL DEFAULT 0,
      outcome TEXT NOT NULL DEFAULT 'continue_later' CHECK (outcome IN ('continue_later', 'completed', 'active')),
      postpone_reason TEXT DEFAULT '',
      next_visit_at TEXT DEFAULT '',
      created_at TEXT NOT NULL
    );

    CREATE TABLE IF NOT EXISTS point_penalties (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      employee_id INTEGER NOT NULL REFERENCES employees(id) ON DELETE CASCADE,
      reason_code TEXT NOT NULL,
      reason_label TEXT NOT NULL,
      points_deducted INTEGER NOT NULL,
      repeat_count INTEGER NOT NULL DEFAULT 1,
      note TEXT DEFAULT '',
      parent_penalty_id INTEGER REFERENCES point_penalties(id) ON DELETE SET NULL,
      issued_by INTEGER REFERENCES employees(id) ON DELETE SET NULL,
      period_month TEXT NOT NULL,
      created_at TEXT NOT NULL
    );

    CREATE INDEX IF NOT EXISTS idx_employees_dept ON employees(department_id);
    CREATE INDEX IF NOT EXISTS idx_employees_role ON employees(role);
    CREATE INDEX IF NOT EXISTS idx_tickets_status ON tickets(status);
    CREATE INDEX IF NOT EXISTS idx_tickets_field_status ON tickets(field_status);
    CREATE INDEX IF NOT EXISTS idx_tickets_assignee ON tickets(assignee_id);
    CREATE INDEX IF NOT EXISTS idx_task_visits_ticket ON task_visits(ticket_id);
    CREATE INDEX IF NOT EXISTS idx_point_penalties_emp ON point_penalties(employee_id, reason_code);
    CREATE INDEX IF NOT EXISTS idx_task_loc_ticket ON task_location_logs(ticket_id);
    CREATE INDEX IF NOT EXISTS idx_task_media_ticket ON task_media(ticket_id);
    CREATE INDEX IF NOT EXISTS idx_nearby_log ON nearby_alert_logs(ticket_id, employee_id);
    CREATE INDEX IF NOT EXISTS idx_reg_req_status ON registration_requests(status);
    CREATE INDEX IF NOT EXISTS idx_attendance_date ON attendance(work_date);
    CREATE INDEX IF NOT EXISTS idx_leave_status ON leave_requests(status);
    CREATE INDEX IF NOT EXISTS idx_schedule_plans_date ON schedule_plans(work_date);
    CREATE INDEX IF NOT EXISTS idx_schedule_req_status ON schedule_requests(status);
    CREATE INDEX IF NOT EXISTS idx_internal_req_status ON internal_requests(status);
    CREATE INDEX IF NOT EXISTS idx_notifications_emp ON notifications(employee_id, is_read);
  `);
}

export function createNotification(db, { employeeId, title, body, kind = 'info', referenceId = null }) {
  if (!employeeId) return null;
  const stmt = db.prepare(`
    INSERT INTO notifications (employee_id, title, body, kind, reference_id, is_read, created_at)
    VALUES (?, ?, ?, ?, ?, 0, ?)
  `);
  const info = stmt.run(employeeId, title, body, kind, referenceId, new Date().toISOString());
  return Number(info.lastInsertRowid);
}

export function computeSlaDeadlines(priority, createdAtDate = new Date()) {
  const rules = {
    critical: { responseMin: 15, resolveMin: 120 },
    high: { responseMin: 30, resolveMin: 240 },
    medium: { responseMin: 120, resolveMin: 720 },
    low: { responseMin: 240, resolveMin: 1440 },
  };
  const rule = rules[priority] || rules.medium;
  const responseDue = new Date(createdAtDate.getTime() + rule.responseMin * 60_000);
  const resolveDue = new Date(createdAtDate.getTime() + rule.resolveMin * 60_000);
  return {
    slaResponseDueAt: responseDue.toISOString(),
    slaResolveDueAt: resolveDue.toISOString(),
  };
}
