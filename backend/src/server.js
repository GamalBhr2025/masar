import http from 'node:http';
import { openDatabase } from './db/database.js';
import { seedDatabase } from './db/seed.js';
import { registerAuthRoutes } from './routes/auth.js';
import { registerEmployeeRoutes } from './routes/employees.js';
import { registerTicketRoutes } from './routes/tickets.js';
import { registerAttendanceRoutes } from './routes/attendance.js';
import { registerNotificationRoutes } from './routes/notifications.js';
import { registerDashboardRoutes } from './routes/dashboard.js';
import { registerFieldRoutes } from './routes/field.js';
import { registerInternalRequestRoutes } from './routes/requests.js';
import { registerClientRoutes } from './routes/client.js';
import { registerExtrasRoutes } from './routes/extras.js';
import { registerHelpRoutes } from './routes/help.js';
import { registerV219Routes } from './routes/v219.js';
import { registerPwaRoutes } from './routes/pwa.js';
import { registerTaskPartsRoutes } from './routes/task_parts.js';
import { registerDbAdminRoutes } from './db/migrate_routes.js';
import { ensurePrimaryOwner, registerOwnerRoutes } from './routes/owner.js';
import { requireAuth, requireRoles } from './middleware/auth.js';
import { hashPassword } from './utils/crypto.js';
import { getLicenseStatus, saveLicenseKey } from './utils/license.js';
import { HttpError, readJsonBody, sendJson, setCorsHeaders } from './utils/http.js';
import { Router } from './utils/router.js';

function ensureCleanAdmin(db) {
  const existing = db.prepare("SELECT id FROM employees WHERE role = 'admin' LIMIT 1").get();
  if (existing) {
    ensurePrimaryOwner(db);
    return;
  }
  const email = (process.env.OWNER_EMAIL || process.env.INIT_ADMIN_EMAIL || 'admin@masar.local').trim().toLowerCase();
  const password = process.env.INIT_ADMIN_PASSWORD || 'Masar@2026';
  const name = (process.env.INIT_ADMIN_NAME || 'مدير النظام').trim();
  const pwHash = hashPassword(password);
  db.prepare(`
    INSERT INTO employees (employee_code, full_name, email, phone, password_hash, role, job_title, status, avatar_color, is_owner)
    VALUES ('ADM-001', ?, ?, '', ?, 'admin', 'مدير النظام', 'active', '#0F766E', 1)
  `).run(name, email, pwHash);
}

export function createApp({ dbPath, seed = process.env.SEED_DEMO === 'true' } = {}) {
  const db = openDatabase(dbPath);
  if (seed) {
    seedDatabase(db);
  } else {
    ensureCleanAdmin(db);
  }
  ensurePrimaryOwner(db);

  const router = new Router();

  router.get('/api/health', (ctx) => {
    const lic = getLicenseStatus(ctx.db);
    sendJson(ctx.res, 200, {
      status: 'ok',
      service: 'masar-api',
      name: lic.company_name || 'مسار',
      version: '2.27.0',
      license_valid: lic.valid,
      read_only: lic.read_only,
      timestamp: new Date().toISOString(),
    });
  });

  router.get('/api/license/status', (ctx) => {
    sendJson(ctx.res, 200, { license: getLicenseStatus(ctx.db) });
  });

  router.post('/api/license/activate', requireAuth, requireRoles('admin'), async (ctx) => {
    const body = await readJsonBody(ctx.req);
    const saved = saveLicenseKey(ctx.db, body.license_key || body.key || '');
    if (!saved.saved) {
      throw new HttpError(400, saved.status.reason || 'كود التفعيل غير صالح');
    }
    sendJson(ctx.res, 200, { license: saved.status, message: 'تم تفعيل الرخصة بنجاح' });
  });

  registerAuthRoutes(router);
  registerEmployeeRoutes(router);
  registerTicketRoutes(router);
  registerAttendanceRoutes(router);
  registerNotificationRoutes(router);
  registerDashboardRoutes(router);
  registerFieldRoutes(router);
  registerInternalRequestRoutes(router);
  registerClientRoutes(router);
  registerExtrasRoutes(router);
  registerHelpRoutes(router);
  registerV219Routes(router);
  registerPwaRoutes(router);
  registerTaskPartsRoutes(router);
  registerDbAdminRoutes(router);
  registerOwnerRoutes(router);

  const server = http.createServer(async (req, res) => {
    setCorsHeaders(res);

    if (req.method === 'OPTIONS') {
      res.writeHead(204);
      res.end();
      return;
    }

    const url = new URL(req.url || '/', `http://${req.headers.host || 'localhost'}`);
    const match = router.match(req.method || 'GET', url.pathname);

    if (!match) {
      sendJson(res, 404, { error: 'المسار المطلوب غير موجود' });
      return;
    }

    const requiredAppKey = process.env.APP_CLIENT_KEY;
    const isPublicBrowserPath =
      url.pathname === '/api/health' ||
      url.pathname === '/dashboard' ||
      url.pathname === '/app' ||
      url.pathname === '/manifest.webmanifest' ||
      url.pathname === '/sw.js' ||
      url.pathname.endsWith('/report-html') ||
      url.pathname.endsWith('/receipt-html') ||
      url.pathname.endsWith('/sticker-html');
    if (requiredAppKey && !isPublicBrowserPath) {
      const providedKey = req.headers['x-masar-app-key'];
      if (providedKey !== requiredAppKey) {
        sendJson(res, 403, { error: 'هذا الخادم مخصص لنسخة تطبيق مسار الرسمية فقط' });
        return;
      }
    }

    // Read-Only Mode when subscription/license has expired or is missing while required
    const isWriteMethod = ['POST', 'PUT', 'PATCH', 'DELETE'].includes(req.method || '');
    const isExemptWrite = url.pathname === '/api/auth/login' || url.pathname.startsWith('/api/license/');
    if (isWriteMethod && !isExemptWrite) {
      const lic = getLicenseStatus(db);
      if (lic.read_only) {
        sendJson(res, 402, {
          error: lic.reason || 'انتهت صلاحية الاشتراك — النظام في وضع القراءة فقط.',
          read_only: true,
          server_id: lic.server_id,
        });
        return;
      }
    }

    const query = {};
    for (const [k, v] of url.searchParams.entries()) {
      query[k] = v;
    }

    const ctx = {
      req,
      res,
      db,
      params: match.params,
      query,
      user: null,
    };

    try {
      for (const handler of match.handlers) {
        await handler(ctx);
      }
    } catch (err) {
      if (err instanceof HttpError) {
        sendJson(res, err.status, {
          error: err.message,
          ...(err.details ? { details: err.details } : {}),
        });
        return;
      }
      console.error('[Masar API Error]', err);
      sendJson(res, 500, { error: 'حدث خطأ داخلي في الخادم' });
    }
  });

  return { server, db };
}

if (import.meta.url === `file://${process.argv[1]}`) {
  const PORT = Number(process.env.PORT || 4000);
  const HOST = process.env.HOST || '0.0.0.0';
  const { server } = createApp();
  server.listen(PORT, HOST, () => {
    console.log(`Masar API v2 running on http://${HOST}:${PORT}`);
  });
}
