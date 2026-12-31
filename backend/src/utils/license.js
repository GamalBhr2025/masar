import crypto from 'node:crypto';
import { nowIso } from './http.js';

// Owner Ed25519 PUBLIC KEY ONLY — cannot be used to forge licenses!
const OWNER_PUBLIC_KEY_SPKI_B64 = 'MCowBQYDK2VwAyEAa7g+ACcrxoYsIqejGg97GRge04aCuhRIP6RUcsZH0gU=';

function getPublicKey() {
  return crypto.createPublicKey({
    key: Buffer.from(OWNER_PUBLIC_KEY_SPKI_B64, 'base64'),
    format: 'der',
    type: 'spki',
  });
}

function fromBase64Url(str) {
  const padded = str.replace(/-/g, '+').replace(/_/g, '/');
  return Buffer.from(padded, 'base64');
}

export function getServerId(db) {
  const row = db.prepare("SELECT value_json FROM app_settings WHERE key = 'server_id'").get();
  if (row) {
    try {
      const parsed = JSON.parse(row.value_json);
      if (parsed?.id) return String(parsed.id);
    } catch {
      // regenerate below
    }
  }
  const part1 = crypto.randomBytes(2).toString('hex').toUpperCase();
  const part2 = crypto.randomBytes(2).toString('hex').toUpperCase();
  const id = `MSR-${part1}-${part2}`;
  db.prepare(`
    INSERT INTO app_settings (key, value_json, updated_at)
    VALUES ('server_id', ?, ?)
    ON CONFLICT(key) DO NOTHING
  `).run(JSON.stringify({ id }), nowIso());
  return id;
}

export function verifyLicenseKey(rawKey, serverId) {
  const key = String(rawKey || '').trim();
  if (!key) {
    return { valid: false, expired: false, readOnly: false, reason: 'لا توجد رخصة مفعّلة', payload: null };
  }
  const clean = key.startsWith('MASAR-') ? key.slice(6) : key;
  const parts = clean.split('.');
  if (parts.length !== 2) {
    return { valid: false, expired: false, readOnly: true, reason: 'صيغة كود التفعيل غير صالحة', payload: null };
  }
  const [payloadB64, sigB64] = parts;
  let payloadBuf;
  let sigBuf;
  try {
    payloadBuf = fromBase64Url(payloadB64);
    sigBuf = fromBase64Url(sigB64);
  } catch {
    return { valid: false, expired: false, readOnly: true, reason: 'بيانات كود التفعيل تالفة', payload: null };
  }

  let ok = false;
  try {
    ok = crypto.verify(null, Buffer.from(payloadB64, 'utf8'), getPublicKey(), sigBuf);
  } catch {
    ok = false;
  }
  if (!ok) {
    return { valid: false, expired: false, readOnly: true, reason: 'توقيع الرخصة غير صحيح أو تم التلاعب بها', payload: null };
  }

  let payload;
  try {
    payload = JSON.parse(payloadBuf.toString('utf8'));
  } catch {
    return { valid: false, expired: false, readOnly: true, reason: 'محتوى الرخصة غير صالح', payload: null };
  }

  if (payload.server_id && serverId && payload.server_id !== serverId) {
    return {
      valid: false,
      expired: false,
      readOnly: true,
      reason: `هذه الرخصة مخصصة لسيرفر آخر (${payload.server_id})`,
      payload,
    };
  }

  if (payload.expires_at) {
    const expMs = new Date(payload.expires_at).getTime();
    if (!Number.isNaN(expMs) && Date.now() > expMs) {
      return {
        valid: false,
        expired: true,
        readOnly: true,
        reason: `انتهت صلاحية الاشتراك في ${String(payload.expires_at).slice(0, 10)} — النظام في وضع القراءة فقط`,
        payload,
      };
    }
  }

  return { valid: true, expired: false, readOnly: false, reason: 'رخصة مفعّلة وسارية', payload };
}

export function getLicenseStatus(db) {
  const serverId = getServerId(db);
  const row = db.prepare("SELECT value_json FROM app_settings WHERE key = 'license_key'").get();
  let storedKey = process.env.LICENSE_KEY || '';
  if (row) {
    try {
      const parsed = JSON.parse(row.value_json);
      if (parsed?.key) storedKey = String(parsed.key);
    } catch {
      // ignore
    }
  }

  const requireLicense = process.env.REQUIRE_LICENSE === 'true';
  const requireAccountCode = process.env.REQUIRE_ACCOUNT_CODE === 'true';
  const userRow = db.prepare("SELECT COUNT(*) AS cnt FROM employees WHERE role != 'client' AND status != 'inactive'").get();
  const activeUsers = Number(userRow?.cnt || 0);

  if (!storedKey) {
    return {
      server_id: serverId,
      configured: false,
      valid: !requireLicense,
      expired: false,
      read_only: requireLicense,
      require_account_code: requireAccountCode,
      reason: requireLicense
        ? 'يتطلب السيرفر كود تفعيل صادر من المالك — النظام في وضع القراءة فقط'
        : 'وضع التشغيل بدون اشتراط رخصة (غير مفعّل)',
      company_name: '',
      plan: 'none',
      expires_at: null,
      days_remaining: null,
      max_users: 0,
      active_users: activeUsers,
    };
  }

  const result = verifyLicenseKey(storedKey, serverId);
  let daysRemaining = null;
  if (result.payload?.expires_at) {
    const diffMs = new Date(result.payload.expires_at).getTime() - Date.now();
    daysRemaining = Math.ceil(diffMs / 86_400_000);
  }
  return {
    server_id: serverId,
    configured: true,
    valid: result.valid,
    expired: result.expired,
    read_only: result.readOnly,
    require_account_code: requireAccountCode,
    reason: result.reason,
    company_name: result.payload?.company || '',
    plan: result.payload?.plan || 'custom',
    expires_at: result.payload?.expires_at || null,
    days_remaining: daysRemaining,
    max_users: Number(result.payload?.max_users || 0),
    active_users: activeUsers,
    issued_at: result.payload?.issued_at || null,
  };
}

export function verifyAccountCode(rawKey, expectedEmail = '') {
  const res = verifyLicenseKey(rawKey, null);
  if (!res.valid) return res;
  if (!res.payload?.account) {
    return { valid: false, expired: false, readOnly: false, reason: 'هذا الكود ليس كود تفعيل حساب', payload: null };
  }
  if (expectedEmail && String(res.payload.account).toLowerCase() !== String(expectedEmail).toLowerCase()) {
    return { valid: false, expired: false, readOnly: false, reason: 'كود التفعيل مخصص لحساب آخر', payload: res.payload };
  }
  return res;
}

export function saveLicenseKey(db, rawKey) {
  const serverId = getServerId(db);
  const check = verifyLicenseKey(rawKey, serverId);
  if (!check.valid) {
    return { saved: false, status: { server_id: serverId, valid: false, expired: check.expired, read_only: true, reason: check.reason } };
  }
  db.prepare(`
    INSERT INTO app_settings (key, value_json, updated_at)
    VALUES ('license_key', ?, ?)
    ON CONFLICT(key) DO UPDATE SET value_json = excluded.value_json, updated_at = excluded.updated_at
  `).run(JSON.stringify({ key: String(rawKey).trim() }), nowIso());
  return { saved: true, status: getLicenseStatus(db) };
}

/**
 * Verifies a one-time Ed25519-signed Owner Action Code (prefix OWNER-).
 * Bound to server_id, expectedAction, expires_at (10 min TTL), and unique nonce.
 */
export function verifyOwnerActionCode(db, rawCode, expectedAction, serverId) {
  const code = String(rawCode || '').trim();
  if (!code) {
    return { valid: false, reason: 'يجب إدخال كود موافقة المالك الصادر من تطبيق مفتاح المالك' };
  }
  const clean = code.startsWith('OWNER-') ? code.slice(6) : code;
  const parts = clean.split('.');
  if (parts.length !== 2) {
    return { valid: false, reason: 'صيغة كود موافقة المالك غير صالحة' };
  }
  const [payloadB64, sigB64] = parts;
  let payloadBuf;
  let sigBuf;
  try {
    payloadBuf = fromBase64Url(payloadB64);
    sigBuf = fromBase64Url(sigB64);
  } catch {
    return { valid: false, reason: 'بيانات كود موافقة المالك تالفة' };
  }

  let ok = false;
  try {
    ok = crypto.verify(null, Buffer.from(payloadB64, 'utf8'), getPublicKey(), sigBuf);
  } catch {
    ok = false;
  }
  if (!ok) {
    return { valid: false, reason: 'توقيع المالك غير صحيح أو تم التلاعب بالكود' };
  }

  let payload;
  try {
    payload = JSON.parse(payloadBuf.toString('utf8'));
  } catch {
    return { valid: false, reason: 'محتوى كود موافقة المالك غير صالح' };
  }

  if (payload.type !== 'owner_action') {
    return { valid: false, reason: 'هذا الكود ليس كود موافقة عمليات المالك' };
  }
  if (expectedAction && payload.action !== expectedAction) {
    return { valid: false, reason: `هذا الكود مخصص لعملية (${payload.action}) وليس (${expectedAction})` };
  }
  if (payload.server_id && serverId && payload.server_id !== serverId) {
    return { valid: false, reason: `هذا الكود مخصص لسيرفر آخر (${payload.server_id})` };
  }
  if (!payload.expires_at) {
    return { valid: false, reason: 'كود الموافقة يفتقد تاريخ الانتهاء' };
  }
  const expMs = new Date(payload.expires_at).getTime();
  if (Number.isNaN(expMs) || Date.now() > expMs) {
    return { valid: false, reason: 'انتهت صلاحية كود الموافقة (صالح 10 دقائق فقط) — ولّد كوداً جديداً' };
  }
  const nonce = String(payload.nonce || '').trim();
  if (!nonce || nonce.length < 8) {
    return { valid: false, reason: 'كود الموافقة يفتقد معرّف الاستخدام لمرة واحدة (nonce)' };
  }

  const row = db.prepare("SELECT value_json FROM app_settings WHERE key = 'owner_used_nonces'").get();
  let used = [];
  if (row) {
    try {
      const parsed = JSON.parse(row.value_json);
      if (Array.isArray(parsed)) used = parsed;
    } catch {
      used = [];
    }
  }
  if (used.includes(nonce)) {
    return { valid: false, reason: 'تم استخدام كود الموافقة هذا من قبل — ولّد كوداً جديداً' };
  }

  used.push(nonce);
  if (used.length > 200) used = used.slice(used.length - 200);
  db.prepare(`
    INSERT INTO app_settings (key, value_json, updated_at)
    VALUES ('owner_used_nonces', ?, ?)
    ON CONFLICT(key) DO UPDATE SET value_json = excluded.value_json, updated_at = excluded.updated_at
  `).run(JSON.stringify(used), nowIso());

  return { valid: true, reason: 'تم التحقق من موافقة المالك', payload };
}

