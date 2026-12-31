import { createNotification } from '../db/database.js';
import { requireAuth, requireRoles } from '../middleware/auth.js';
import { getLicenseStatus } from '../utils/license.js';
import { hasPermission } from '../utils/permissions.js';
import { HttpError, nowIso, readJsonBody, sendJson, setCorsHeaders } from '../utils/http.js';

export const THEME_PRESETS = [
  { id: 'teal', name: 'مسار الأخضر الرسمي', primary: '#0F766E', bg: '#F8FAFC', dark: false },
  { id: 'blue', name: 'الأزرق المؤسسي', primary: '#1D4ED8', bg: '#F1F5F9', dark: false },
  { id: 'dark', name: 'الوضع الداكن المريح', primary: '#14B8A6', bg: '#0F172A', dark: true },
  { id: 'amber', name: 'العنبري الكلاسيكي', primary: '#B45309', bg: '#FFFBEB', dark: false },
];

function esc(value) {
  return String(value ?? '')
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll("'", '&#39;');
}

function sendHtml(res, status, html) {
  setCorsHeaders(res);
  res.writeHead(status, {
    'Content-Type': 'text/html; charset=utf-8',
    'Content-Length': Buffer.byteLength(html, 'utf8'),
  });
  res.end(html);
}

function loadThemeConfig(db) {
  const row = db.prepare("SELECT value_json FROM app_settings WHERE key = 'theme_config'").get();
  const fallback = {
    default_theme: 'teal',
    allowed_themes: ['teal', 'blue', 'dark', 'amber'],
    allow_user_switch: true,
  };
  if (!row) return fallback;
  try {
    const parsed = JSON.parse(row.value_json);
    const validIds = THEME_PRESETS.map((t) => t.id);
    const allowed = Array.isArray(parsed.allowed_themes)
      ? parsed.allowed_themes.filter((id) => validIds.includes(id))
      : fallback.allowed_themes;
    return {
      default_theme: validIds.includes(parsed.default_theme) ? parsed.default_theme : 'teal',
      allowed_themes: allowed.length ? allowed : ['teal'],
      allow_user_switch: parsed.allow_user_switch !== false,
    };
  } catch {
    return fallback;
  }
}

export function registerV219Routes(router) {
  // 1) Orders Monitor / Inspector Overview
  router.get('/api/monitor/overview', requireAuth, (ctx) => {
    const allowed =
      ctx.user.role === 'admin' ||
      ctx.user.role === 'supervisor' ||
      hasPermission(ctx.user, 'monitor_all_orders');
    if (!allowed) {
      throw new HttpError(403, 'هذا القسم متاح لمراقب الطلبات والإدارة فقط');
    }

    const tickets = ctx.db.prepare(`
      SELECT t.id, t.ticket_number, t.title, t.requester_name, t.priority, t.status, t.field_status,
             t.client_branch_name, t.expected_minutes, t.client_rating, t.created_at, t.sla_resolve_due_at,
             e.full_name AS assignee_name, d.name AS department_name
      FROM tickets t
      LEFT JOIN employees e ON e.id = t.assignee_id
      LEFT JOIN departments d ON d.id = t.department_id
      ORDER BY t.id DESC
      LIMIT 120
    `).all();

    const nowMs = Date.now();
    const enriched = tickets.map((t) => {
      const isDone = t.status === 'resolved' || t.status === 'closed';
      const dueMs = t.sla_resolve_due_at ? new Date(t.sla_resolve_due_at).getTime() : 0;
      return {
        ...t,
        is_overdue: !isDone && dueMs > 0 && nowMs > dueMs,
        is_unassigned: !isDone && !t.assignee_name,
      };
    });

    const reports = ctx.db.prepare(`
      SELECT mr.*, t.ticket_number, t.title AS ticket_title, u.full_name AS reporter_name
      FROM monitor_reports mr
      LEFT JOIN tickets t ON t.id = mr.ticket_id
      LEFT JOIN employees u ON u.id = mr.reporter_id
      ORDER BY mr.created_at DESC
      LIMIT 60
    `).all();

    sendJson(ctx.res, 200, {
      summary: {
        total: enriched.length,
        overdue: enriched.filter((t) => t.is_overdue).length,
        unassigned: enriched.filter((t) => t.is_unassigned).length,
        critical: enriched.filter((t) => t.priority === 'critical' && t.status !== 'resolved' && t.status !== 'closed').length,
        reports_count: reports.length,
      },
      orders: enriched,
      reports,
    });
  });

  // Monitor submits a review report / alert to managers for a ticket
  router.post('/api/monitor/reports', requireAuth, async (ctx) => {
    const allowed =
      ctx.user.role === 'admin' ||
      ctx.user.role === 'supervisor' ||
      hasPermission(ctx.user, 'monitor_all_orders');
    if (!allowed) {
      throw new HttpError(403, 'ليس لديك صلاحية إرسال تقارير مراقبة');
    }

    const body = await readJsonBody(ctx.req);
    const ticketId = Number(body.ticket_id || 0);
    const summary = String(body.summary || '').trim();
    const category = String(body.category || 'review').trim();
    const severity = ['normal', 'warning', 'urgent'].includes(body.severity) ? body.severity : 'normal';
    if (!ticketId || !summary) {
      throw new HttpError(400, 'يرجى اختيار المهمة وكتابة ملاحظة المراقبة');
    }

    const ticket = ctx.db.prepare('SELECT id, ticket_number, title FROM tickets WHERE id = ?').get(ticketId);
    if (!ticket) throw new HttpError(404, 'المهمة غير موجودة');

    const now = nowIso();
    const info = ctx.db.prepare(`
      INSERT INTO monitor_reports (ticket_id, reporter_id, category, severity, summary, created_at)
      VALUES (?, ?, ?, ?, ?, ?)
    `).run(ticketId, ctx.user.id, category, severity, summary, now);
    const reportId = Number(info.lastInsertRowid);

    const managers = ctx.db.prepare("SELECT id FROM employees WHERE role IN ('admin', 'supervisor') AND status = 'active'").all();
    const sevLabel = severity === 'urgent' ? 'عاجل' : severity === 'warning' ? 'تنبيه' : 'مراجعة';
    for (const m of managers) {
      createNotification(ctx.db, {
        employeeId: m.id,
        title: `تقرير مراقب (${sevLabel}) — ${ticket.ticket_number}`,
        body: `${ctx.user.full_name}: ${summary}`,
        kind: 'info',
        referenceId: ticketId,
      });
    }

    const created = ctx.db.prepare('SELECT * FROM monitor_reports WHERE id = ?').get(reportId);
    sendJson(ctx.res, 201, {
      report: created,
      notified_managers: managers.length,
      message: `تم إرسال تقرير المراقبة وتنبيه ${managers.length} من المديرين والمشرفين`,
    });
  });

  // 2) Ready-Made UI Theme Presets with Admin Limits
  router.get('/api/ui/themes', (ctx) => {
    const config = loadThemeConfig(ctx.db);
    sendJson(ctx.res, 200, { presets: THEME_PRESETS, config });
  });

  router.put('/api/ui/themes', requireAuth, requireRoles('admin'), async (ctx) => {
    const body = await readJsonBody(ctx.req);
    const validIds = THEME_PRESETS.map((t) => t.id);
    const allowed = Array.isArray(body.allowed_themes)
      ? body.allowed_themes.filter((id) => validIds.includes(id))
      : validIds;
    if (allowed.length === 0) {
      throw new HttpError(400, 'يجب السماح بقالب تصميم واحد على الأقل');
    }
    const defaultTheme = allowed.includes(body.default_theme) ? body.default_theme : allowed[0];
    const config = {
      default_theme: defaultTheme,
      allowed_themes: allowed,
      allow_user_switch: body.allow_user_switch !== false,
    };
    ctx.db.prepare(`
      INSERT INTO app_settings (key, value_json, updated_at)
      VALUES ('theme_config', ?, ?)
      ON CONFLICT(key) DO UPDATE SET value_json = excluded.value_json, updated_at = excluded.updated_at
    `).run(JSON.stringify(config), nowIso());

    sendJson(ctx.res, 200, { config, message: 'تم حفظ إعدادات قوالب التصميم بنجاح' });
  });

  // 3) Thermal Receipt Print HTML (57mm - 79mm / 5.7cm - 7.9cm)
  router.get('/api/tickets/:id/receipt-html', (ctx) => {
    const ticketId = Number(ctx.params.id);
    const rawW = Number(ctx.query.width_mm || 58);
    const widthMm = Math.max(57, Math.min(79, Number.isFinite(rawW) ? rawW : 58));

    const t = ctx.db.prepare(`
      SELECT t.*, e.full_name AS assignee_name
      FROM tickets t
      LEFT JOIN employees e ON e.id = t.assignee_id
      WHERE t.id = ?
    `).get(ticketId);
    if (!t) throw new HttpError(404, 'المهمة غير موجودة');

    const lic = getLicenseStatus(ctx.db);
    const company = lic.company_name || 'مسار — الدعم الفني والصيانة';
    const rating = Number(t.client_rating || 0);
    const stars = rating > 0 ? '★'.repeat(rating) + '☆'.repeat(5 - rating) : '—';

    const html = `<!DOCTYPE html>
<html lang="ar" dir="rtl">
<head>
<meta charset="utf-8" />
<meta name="viewport" content="width=device-width,initial-scale=1" />
<title>إيصال ${esc(t.ticket_number)} (${widthMm}mm)</title>
<style>
  @page { size: ${widthMm}mm auto; margin: 2mm; }
  body { font-family: Tahoma, Arial, sans-serif; margin: 0; padding: 8px; background: #e2e8f0; color: #000; }
  .paper { width: ${widthMm}mm; margin: 0 auto; background: #fff; padding: 4mm; box-sizing: border-box; font-size: 11px; line-height: 1.5; }
  .center { text-align: center; }
  .brand { font-size: 14px; font-weight: 800; }
  .line { border-top: 1px dashed #333; margin: 6px 0; }
  .row { display: flex; justify-content: space-between; gap: 6px; font-size: 10.5px; }
  .qr { border: 1.5px solid #000; padding: 4px 8px; display: inline-block; font-family: monospace; font-size: 10px; margin-top: 6px; }
  .btn { display: block; width: 100%; margin: 8px auto 0; padding: 8px; background: #0f766e; color: #fff; border: 0; border-radius: 6px; font-weight: 700; cursor: pointer; }
  @media print { body { background: #fff; padding: 0; } .btn { display: none; } }
</style>
</head>
<body>
  <div class="paper">
    <div class="center">
      <div class="brand">${esc(company)}</div>
      <div style="font-size:10px;">إيصال خدمة صيانة (${widthMm}mm)</div>
    </div>
    <div class="line"></div>
    <div class="row"><b>رقم الطلب:</b><span>${esc(t.ticket_number)}</span></div>
    <div class="row"><b>التاريخ:</b><span>${esc((t.created_at || '').slice(0, 16).replace('T', ' '))}</span></div>
    <div class="row"><b>العميل:</b><span>${esc(t.requester_name)}</span></div>
    ${t.client_branch_name ? `<div class="row"><b>الفرع:</b><span>${esc(t.client_branch_name)}</span></div>` : ''}
    <div class="row"><b>الفني:</b><span>${esc(t.assignee_name || 'غير معين')}</span></div>
    <div class="row"><b>الحالة:</b><span>${esc(t.status)}</span></div>
    <div class="line"></div>
    <div><b>الخدمة / العطل:</b> ${esc(t.title)}</div>
    <div style="font-size:10px;">${esc(t.description || '')}</div>
    <div class="line"></div>
    <div class="row"><b>التقييم:</b><span>${stars}</span></div>
    ${t.client_signature ? `<div class="row"><b>التوقيع:</b><span>${esc(t.client_signature)}</span></div>` : ''}
    <div class="center">
      <div class="qr">QR: ${esc(t.ticket_number)}</div>
      <div style="font-size:9.5px;margin-top:4px;">شكراً لتعاملكم معنا</div>
    </div>
    <button class="btn" onclick="window.print()">طباعة الإيصال (${widthMm}mm)</button>
  </div>
</body>
</html>`;
    sendHtml(ctx.res, 200, html);
  });

  // 4) Printable Sticker / Label HTML
  router.get('/api/tickets/:id/sticker-html', (ctx) => {
    const ticketId = Number(ctx.params.id);
    const w = Math.max(30, Math.min(100, Number(ctx.query.w || 50)));
    const h = Math.max(20, Math.min(80, Number(ctx.query.h || 30)));
    const showCompany = ctx.query.company !== '0';
    const showClient = ctx.query.client !== '0';
    const showPhone = ctx.query.phone !== '0';
    const showDate = ctx.query.date !== '0';
    const phone = String(ctx.query.support_phone || '').trim();

    const t = ctx.db.prepare('SELECT * FROM tickets WHERE id = ?').get(ticketId);
    if (!t) throw new HttpError(404, 'المهمة غير موجودة');

    const lic = getLicenseStatus(ctx.db);
    const company = lic.company_name || 'مسار';

    const html = `<!DOCTYPE html>
<html lang="ar" dir="rtl">
<head>
<meta charset="utf-8" />
<title>ملصق ${esc(t.ticket_number)} (${w}x${h}mm)</title>
<style>
  @page { size: ${w}mm ${h}mm; margin: 1mm; }
  body { margin: 0; padding: 12px; background: #e2e8f0; font-family: Tahoma, Arial, sans-serif; }
  .label { width: ${w}mm; height: ${h}mm; margin: 0 auto; background: #fff; border: 1.5px solid #000; border-radius: 3px; padding: 2mm; box-sizing: border-box; display: flex; flex-direction: column; justify-content: space-between; font-size: 9px; overflow: hidden; }
  .top { display: flex; justify-content: space-between; align-items: center; border-bottom: 1px solid #000; padding-bottom: 1px; font-weight: 800; }
  .code { font-size: 11px; font-weight: 900; letter-spacing: 0.5px; }
  .btn { display: block; width: 160px; margin: 10px auto; padding: 7px; background: #0f766e; color: #fff; border: 0; border-radius: 6px; font-weight: 700; cursor: pointer; }
  @media print { body { background: #fff; padding: 0; } .label { border-color: #000; } .btn { display: none; } }
</style>
</head>
<body>
  <div class="label">
    <div class="top">
      <span>${showCompany ? esc(company) : ''}</span>
      <span class="code">${esc(t.ticket_number)}</span>
    </div>
    <div style="font-weight:700;white-space:nowrap;overflow:hidden;text-overflow:ellipsis;">${esc(t.title)}</div>
    ${showClient ? `<div>العميل: ${esc(t.requester_name)}</div>` : ''}
    <div style="display:flex;justify-content:space-between;font-size:8px;">
      <span>${showPhone && phone ? `دعم: ${esc(phone)}` : ''}</span>
      <span>${showDate ? esc((t.created_at || '').slice(0, 10)) : ''}</span>
    </div>
  </div>
  <button class="btn" onclick="window.print()">طباعة الملصق (${w}×${h}mm)</button>
</body>
</html>`;
    sendHtml(ctx.res, 200, html);
  });
}
