export const DEFAULT_UI_SETTINGS = {
  // الشاشة الرئيسية (لوحة القيادة)
  show_dashboard_sla_header: true,
  show_dashboard_kpis: true,
  show_dashboard_sla_bar: true,
  show_dashboard_urgent_tickets: true,
  show_dashboard_workload: true,

  // شاشات المديرين والمشرفين
  manager_show_map: true,
  manager_show_attendance: true,
  manager_show_departments: true,
  manager_show_requests: true,
  manager_show_evaluations: true,
  manager_show_employees: true,

  // شاشات الموظفين والفنيين
  tech_show_tasks: true,
  tech_show_attendance: true,
  tech_show_attendance_history: true,
  tech_show_leaves: true,
  tech_show_requests: false,

  // إعدادات عامة
  enforce_gps: true,
};

export function loadUiSettings(db) {
  const row = db.prepare("SELECT value_json FROM app_settings WHERE key = 'ui_settings'").get();
  if (!row || !row.value_json) return { ...DEFAULT_UI_SETTINGS };
  try {
    const parsed = JSON.parse(row.value_json);
    const merged = { ...DEFAULT_UI_SETTINGS };
    for (const k of Object.keys(DEFAULT_UI_SETTINGS)) {
      if (typeof parsed[k] === 'boolean') merged[k] = parsed[k];
    }
    return merged;
  } catch {
    return { ...DEFAULT_UI_SETTINGS };
  }
}

export function saveUiSettings(db, incoming) {
  const current = loadUiSettings(db);
  const next = { ...current };
  for (const k of Object.keys(DEFAULT_UI_SETTINGS)) {
    if (typeof incoming?.[k] === 'boolean') next[k] = incoming[k];
  }
  const now = new Date().toISOString();
  db.prepare(`
    INSERT INTO app_settings (key, value_json, updated_at)
    VALUES ('ui_settings', ?, ?)
    ON CONFLICT(key) DO UPDATE SET value_json = excluded.value_json, updated_at = excluded.updated_at
  `).run(JSON.stringify(next), now);
  return next;
}
