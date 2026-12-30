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
import { HttpError, sendJson, setCorsHeaders } from './utils/http.js';
import { Router } from './utils/router.js';

export function createApp({ dbPath, seed = true } = {}) {
  const db = openDatabase(dbPath);
  if (seed) {
    seedDatabase(db);
  }

  const router = new Router();

  router.get('/api/health', (ctx) => {
    sendJson(ctx.res, 200, {
      status: 'ok',
      service: 'masar-api',
      name: 'مسار',
      version: '2.0.0',
      timestamp: new Date().toISOString(),
    });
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
    if (requiredAppKey && url.pathname !== '/api/health') {
      const providedKey = req.headers['x-masar-app-key'];
      if (providedKey !== requiredAppKey) {
        sendJson(res, 403, { error: 'هذا الخادم مخصص لنسخة تطبيق مسار الرسمية فقط' });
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
