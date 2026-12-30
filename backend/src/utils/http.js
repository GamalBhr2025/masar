export class HttpError extends Error {
  constructor(status, message, details = null) {
    super(message);
    this.status = status;
    this.details = details;
  }
}

export function setCorsHeaders(res) {
  res.setHeader('Access-Control-Allow-Origin', '*');
  res.setHeader('Access-Control-Allow-Methods', 'GET, POST, PUT, PATCH, DELETE, OPTIONS');
  res.setHeader('Access-Control-Allow-Headers', 'Content-Type, Authorization, X-Masar-App-Key');
}

export function sendJson(res, status, data) {
  setCorsHeaders(res);
  const payload = JSON.stringify(data);
  res.writeHead(status, {
    'Content-Type': 'application/json; charset=utf-8',
    'Content-Length': Buffer.byteLength(payload),
  });
  res.end(payload);
}

export async function readJsonBody(req, maxBytes = 1024 * 1024) {
  return new Promise((resolve, reject) => {
    let raw = '';
    let size = 0;

    req.on('data', (chunk) => {
      size += chunk.length;
      if (size > maxBytes) {
        reject(new HttpError(413, 'حجم البيانات المرسلة كبير جداً'));
        req.destroy();
        return;
      }
      raw += chunk.toString('utf8');
    });

    req.on('end', () => {
      if (!raw.trim()) {
        resolve({});
        return;
      }
      try {
        resolve(JSON.parse(raw));
      } catch {
        reject(new HttpError(400, 'صيغة JSON غير صالحة'));
      }
    });

    req.on('error', (err) => reject(err));
  });
}

export function requireFields(obj, fields) {
  const missing = [];
  for (const field of fields) {
    const val = obj?.[field];
    if (val === undefined || val === null || (typeof val === 'string' && !val.trim())) {
      missing.push(field);
    }
  }
  if (missing.length > 0) {
    throw new HttpError(400, 'يرجى تعبئة جميع الحقول المطلوبة', { missing });
  }
}

export function todayIsoDate() {
  return new Date().toISOString().slice(0, 10);
}

export function nowIso() {
  return new Date().toISOString();
}
