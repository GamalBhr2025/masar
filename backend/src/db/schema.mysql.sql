-- Masar v2.22.0 Optional MySQL 8+ Schema
-- Use when deploying with DB_CLIENT=mysql (SQLite remains the zero-dependency default).

CREATE DATABASE IF NOT EXISTS masar_db CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
USE masar_db;

CREATE TABLE IF NOT EXISTS app_settings (
  `key` VARCHAR(120) PRIMARY KEY,
  value_json LONGTEXT NOT NULL,
  updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS geofence_zones (
  id INT AUTO_INCREMENT PRIMARY KEY,
  name VARCHAR(255) NOT NULL,
  address VARCHAR(500) DEFAULT '',
  lat DOUBLE NOT NULL,
  lng DOUBLE NOT NULL,
  radius_meters INT NOT NULL DEFAULT 150,
  is_active TINYINT(1) NOT NULL DEFAULT 1,
  updated_at VARCHAR(64) NOT NULL
);

CREATE TABLE IF NOT EXISTS departments (
  id INT AUTO_INCREMENT PRIMARY KEY,
  name VARCHAR(191) NOT NULL UNIQUE,
  description TEXT,
  manager_id INT NULL,
  settings_json LONGTEXT,
  created_at VARCHAR(64) NOT NULL
);

CREATE TABLE IF NOT EXISTS shifts (
  id INT AUTO_INCREMENT PRIMARY KEY,
  name VARCHAR(191) NOT NULL UNIQUE,
  start_time VARCHAR(16) NOT NULL,
  end_time VARCHAR(16) NOT NULL,
  grace_minutes INT NOT NULL DEFAULT 15
);

CREATE TABLE IF NOT EXISTS employees (
  id INT AUTO_INCREMENT PRIMARY KEY,
  employee_code VARCHAR(64) NOT NULL UNIQUE,
  full_name VARCHAR(255) NOT NULL,
  email VARCHAR(191) NOT NULL UNIQUE,
  phone VARCHAR(64) DEFAULT '',
  password_hash TEXT NOT NULL,
  role ENUM('admin','supervisor','agent','client') NOT NULL DEFAULT 'agent',
  job_title VARCHAR(255) DEFAULT '',
  department_id INT NULL,
  shift_id INT NULL,
  status ENUM('active','on_leave','inactive') NOT NULL DEFAULT 'active',
  avatar_color VARCHAR(16) DEFAULT '#0F766E',
  current_lat DOUBLE NULL,
  current_lng DOUBLE NULL,
  location_updated_at VARCHAR(64) NULL,
  permissions_json LONGTEXT,
  created_at VARCHAR(64) NOT NULL
);

CREATE TABLE IF NOT EXISTS clients (
  id INT AUTO_INCREMENT PRIMARY KEY,
  employee_id INT NOT NULL UNIQUE,
  company_name VARCHAR(255) NOT NULL,
  business_type VARCHAR(191) DEFAULT '',
  branch_count INT NOT NULL DEFAULT 1,
  created_at VARCHAR(64) NOT NULL
);

CREATE TABLE IF NOT EXISTS client_branches (
  id INT AUTO_INCREMENT PRIMARY KEY,
  client_id INT NOT NULL,
  name VARCHAR(255) NOT NULL,
  address VARCHAR(500) DEFAULT '',
  lat DOUBLE NULL,
  lng DOUBLE NULL,
  created_at VARCHAR(64) NOT NULL
);

CREATE TABLE IF NOT EXISTS client_contacts (
  id INT AUTO_INCREMENT PRIMARY KEY,
  client_id INT NOT NULL,
  branch_id INT NULL,
  full_name VARCHAR(255) NOT NULL,
  phone VARCHAR(64) DEFAULT '',
  role_label VARCHAR(191) DEFAULT '',
  created_at VARCHAR(64) NOT NULL
);

CREATE TABLE IF NOT EXISTS tickets (
  id INT AUTO_INCREMENT PRIMARY KEY,
  ticket_number VARCHAR(64) NOT NULL UNIQUE,
  title VARCHAR(255) NOT NULL,
  description TEXT,
  category VARCHAR(120) DEFAULT 'دعم تقني',
  priority ENUM('low','medium','high','critical') NOT NULL DEFAULT 'medium',
  status ENUM('open','in_progress','waiting','resolved','closed') NOT NULL DEFAULT 'open',
  field_status VARCHAR(64) DEFAULT 'assigned',
  requester_name VARCHAR(255) NOT NULL,
  requester_contact VARCHAR(191) DEFAULT '',
  client_address VARCHAR(500) DEFAULT '',
  client_branch_name VARCHAR(255) DEFAULT '',
  client_lat DOUBLE NULL,
  client_lng DOUBLE NULL,
  department_id INT NULL,
  supervisor_id INT NULL,
  assignee_id INT NULL,
  leader_id INT NULL,
  assistant_ids_json TEXT,
  expected_minutes INT NOT NULL DEFAULT 60,
  client_rating TINYINT NULL,
  client_feedback TEXT,
  client_signature LONGTEXT,
  signed_at VARCHAR(64) NULL,
  created_by INT NULL,
  sla_response_due_at VARCHAR(64) NULL,
  sla_resolve_due_at VARCHAR(64) NULL,
  started_trip_at VARCHAR(64) NULL,
  arrived_at VARCHAR(64) NULL,
  work_started_at VARCHAR(64) NULL,
  completed_at VARCHAR(64) NULL,
  departed_at VARCHAR(64) NULL,
  resolved_at VARCHAR(64) NULL,
  created_at VARCHAR(64) NOT NULL,
  updated_at VARCHAR(64) NOT NULL
);

CREATE TABLE IF NOT EXISTS inventory_items (
  id INT AUTO_INCREMENT PRIMARY KEY,
  sku VARCHAR(64) NOT NULL UNIQUE,
  name VARCHAR(255) NOT NULL,
  category VARCHAR(120) DEFAULT 'قطع غيار',
  quantity INT NOT NULL DEFAULT 0,
  min_quantity INT NOT NULL DEFAULT 3,
  unit_price DOUBLE NOT NULL DEFAULT 0,
  unit_label VARCHAR(64) DEFAULT 'قطعة',
  updated_at VARCHAR(64) NOT NULL
);

CREATE TABLE IF NOT EXISTS task_spare_parts (
  id INT AUTO_INCREMENT PRIMARY KEY,
  ticket_id INT NOT NULL,
  inventory_item_id INT NOT NULL,
  assigned_to INT NULL,
  dispatched_qty INT NOT NULL,
  used_qty INT NOT NULL DEFAULT 0,
  returned_qty INT NOT NULL DEFAULT 0,
  return_approved TINYINT(1) NOT NULL DEFAULT 0,
  approved_by INT NULL,
  approved_at VARCHAR(64) NULL,
  note TEXT,
  created_at VARCHAR(64) NOT NULL
);

CREATE TABLE IF NOT EXISTS task_visits (
  id INT AUTO_INCREMENT PRIMARY KEY,
  ticket_id INT NOT NULL,
  employee_id INT NULL,
  visit_number INT NOT NULL DEFAULT 1,
  started_trip_at VARCHAR(64) NULL,
  arrived_at VARCHAR(64) NULL,
  work_started_at VARCHAR(64) NULL,
  completed_at VARCHAR(64) NULL,
  departed_at VARCHAR(64) NULL,
  duration_minutes INT NOT NULL DEFAULT 0,
  outcome VARCHAR(32) NOT NULL DEFAULT 'continue_later',
  postpone_reason TEXT,
  next_visit_at VARCHAR(120) DEFAULT '',
  created_at VARCHAR(64) NOT NULL
);

CREATE TABLE IF NOT EXISTS monitor_reports (
  id INT AUTO_INCREMENT PRIMARY KEY,
  ticket_id INT NOT NULL,
  reporter_id INT NULL,
  category VARCHAR(64) DEFAULT 'review',
  severity VARCHAR(32) DEFAULT 'normal',
  summary TEXT NOT NULL,
  created_at VARCHAR(64) NOT NULL
);

CREATE TABLE IF NOT EXISTS device_tokens (
  id INT AUTO_INCREMENT PRIMARY KEY,
  employee_id INT NOT NULL,
  token VARCHAR(255) NOT NULL UNIQUE,
  platform VARCHAR(32) DEFAULT 'android',
  updated_at VARCHAR(64) NOT NULL
);
