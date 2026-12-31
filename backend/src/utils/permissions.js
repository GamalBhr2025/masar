export const PERMISSION_DEFINITIONS = [
  { key: 'manage_geofence', label: 'إدارة نطاق الحضور (النطاق الجغرافي)', group: 'الحضور' },
  { key: 'view_all_attendance', label: 'الاطلاع على حضور وانصراف جميع المستخدمين', group: 'الحضور' },
  { key: 'approve_outside_attendance', label: 'مراجعة والموافقة/الرفض على الحضور خارج النطاق', group: 'الحضور' },
  { key: 'view_map', label: 'متابعة خريطة تحركات الفنيين', group: 'الميدان' },
  { key: 'view_task_routes', label: 'الاطلاع على سجل نقاط ومسار تحركات الفنيين', group: 'الميدان' },
  { key: 'manage_tasks', label: 'إنشاء وتحويل المهام وإسناد المساعدين', group: 'المهام' },
  { key: 'accept_reject_tasks', label: 'قبول/رفض المهام وتحديث الحالة والتقارير', group: 'المهام' },
  { key: 'view_evaluations', label: 'عرض تقييمات الفنيين وأسباب الرفض', group: 'التقارير' },
  { key: 'manage_departments', label: 'إدارة الأقسام وتعيين مديريها', group: 'الإدارة' },
  { key: 'manage_internal_requests', label: 'إدارة وتحويل الطلبات الداخلية بين الأقسام', group: 'الطلبات' },
  { key: 'approve_leaves', label: 'اعتماد ورفض طلبات الإجازة', group: 'الحضور' },
  { key: 'manage_employees', label: 'إضافة وتعديل بيانات الموظفين', group: 'الإدارة' },
  { key: 'manage_permissions', label: 'تعديل صلاحيات الموظفين', group: 'الإدارة' },
  { key: 'approve_registrations', label: 'تفعيل وقبول الحسابات الجديدة (يتحكم بها المالك فقط)', group: 'الإدارة' },
  { key: 'monitor_all_orders', label: 'مراقبة ومراجعة جميع الطلبات والمهام وإرسال تقارير للمديرين', group: 'المراقبة' },
];

export const ALL_PERMISSION_KEYS = PERMISSION_DEFINITIONS.map((p) => p.key);

export function defaultPermissionsForRole(role) {
  if (role === 'admin') {
    const map = Object.fromEntries(ALL_PERMISSION_KEYS.map((k) => [k, true]));
    map.approve_registrations = false;
    return map;
  }
  if (role === 'supervisor') {
    return {
      manage_geofence: false,
      view_all_attendance: true,
      approve_outside_attendance: true,
      view_map: true,
      view_task_routes: true,
      manage_tasks: true,
      accept_reject_tasks: true,
      view_evaluations: true,
      manage_departments: false,
      manage_internal_requests: true,
      approve_leaves: true,
      manage_employees: true,
      manage_permissions: false,
      approve_registrations: false,
      monitor_all_orders: true,
    };
  }
  return {
    manage_geofence: false,
    view_all_attendance: false,
    approve_outside_attendance: false,
    view_map: false,
    view_task_routes: false,
    manage_tasks: false,
    accept_reject_tasks: true,
    view_evaluations: false,
    manage_departments: false,
    manage_internal_requests: true,
    approve_leaves: false,
    manage_employees: false,
    manage_permissions: false,
    approve_registrations: false,
    monitor_all_orders: false,
  };
}

export function parsePermissions(role, permissionsJson) {
  const defaults = defaultPermissionsForRole(role);
  if (!permissionsJson) return defaults;
  try {
    const parsed = typeof permissionsJson === 'string' ? JSON.parse(permissionsJson) : permissionsJson;
    if (!parsed || typeof parsed !== 'object') return defaults;
    const merged = { ...defaults };
    for (const key of ALL_PERMISSION_KEYS) {
      if (typeof parsed[key] === 'boolean') {
        merged[key] = parsed[key];
      }
    }
    return merged;
  } catch {
    return defaults;
  }
}

export function hasPermission(user, permKey) {
  if (!user) return false;
  if (user.is_owner) return true;
  if (permKey === 'approve_registrations') {
    return Boolean(user.permissions && user.permissions.approve_registrations === true);
  }
  if (user.role === 'admin') return true;
  if (user.permissions && typeof user.permissions[permKey] === 'boolean') {
    return user.permissions[permKey];
  }
  return Boolean(defaultPermissionsForRole(user.role)[permKey]);
}
