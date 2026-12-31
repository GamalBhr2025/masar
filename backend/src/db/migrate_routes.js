import fs from 'node:fs';
import path from 'node:path';
import { migrate } from './database.js';
import { requireAuth, requireRoles } from '../middleware/auth.js';
import { HttpError, nowIso, readJsonBody, sendJson } from '../utils/http.js';

function resolveMainDbFile(db) {
  try {
    const rows = db.prepare('PRAGMA database_list').all();
    return rows.find((r) => r.name === 'main')?.file || '';
  } catch {
    return '';
  }
}

export function registerDbAdminRoutes(router) {
  router.get('/api/admin/db-status', requireAuth, requireRoles('admin'), (ctx) => {
    const dbClient = (process.env.DB_CLIENT || 'sqlite').toLowerCase();
    const dbFile = resolveMainDbFile(ctx.db);
    const tables = ctx.db
      .prepare("SELECT name FROM sqlite_master WHERE type = 'table' AND name NOT LIKE 'sqlite_%' ORDER BY name ASC")
      .all()
      .map((r) => r.name);

    sendJson(ctx.res, 200, {
      db_client: dbClient,
      mysql_schema_available: true,
      auto_migrate: process.env.DB_AUTO_MIGRATE !== 'false',
      db_file: dbFile || 'in-memory',
      tables_count: tables.length,
      tables,
      current_schema_version: '2.22.0',
    });
  });

  // Safe confirmed migration endpoint: creates automatic pre-update backup before running migrate()
  router.post('/api/admin/db-migrate', requireAuth, requireRoles('admin'), async (ctx) => {
    const body = await readJsonBody(ctx.req);
    if (body.confirm !== true) {
      throw new HttpError(400, 'يجب تأكيد تنفيذ التحديث (confirm: true) قبل تعديل قاعدة البيانات');
    }

    const dbFile = resolveMainDbFile(ctx.db);
    let backupFilename = null;
    if (dbFile && fs.existsSync(dbFile)) {
      const backupDir = path.join(path.dirname(dbFile), 'backups');
      fs.mkdirSync(backupDir, { recursive: true });
      const stamp = nowIso().replace(/[:.]/g, '-');
      backupFilename = `pre-migrate-${stamp}.db`;
      fs.copyFileSync(dbFile, path.join(backupDir, backupFilename));
    }

    migrate(ctx.db);
    ctx.db.prepare(`
      INSERT INTO app_settings (key, value_json, updated_at)
      VALUES ('schema_version', ?, ?)
      ON CONFLICT(key) DO UPDATE SET value_json = excluded.value_json, updated_at = excluded.updated_at
    `).run(JSON.stringify({ version: '2.22.0', migrated_at: nowIso(), backup: backupFilename }), nowIso());

    sendJson(ctx.res, 200, {
      migrated: true,
      schema_version: '2.22.0',
      pre_migration_backup: backupFilename,
      message: backupFilename
        ? `تم أخذ نسخة احتياطية (${backupFilename}) وتطبيق تحديثات قاعدة البيانات بأمان`
        : 'تم تطبيق تحديثات قاعدة البيانات بأمان',
    });
  });
}
