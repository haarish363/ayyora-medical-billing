'use strict';

const crypto = require('crypto');
const { promisify } = require('util');
const { Pool } = require('pg');
const nodemailer = require('nodemailer');

let pool = null;
let schemaPromise = null;

const scryptAsync = promisify(crypto.scrypt);

// Ayyora multi-store settings.
// Old single-store rows (created before `store_code` existed) are deleted on
// upgrade, as requested: every store now starts with fresh data.
const STORE_CODE_ALPHABET = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
const OTP_TTL_SECONDS = 300; // OTP expires in 5 minutes.
const OTP_RESEND_SECONDS = 30; // Minimum wait between two OTP emails.
const OTP_MAX_ATTEMPTS = 5;
const PASSWORD_MIN_LENGTH = 8;
const SESSION_DAYS_REMEMBER = 90;
const SESSION_HOURS_DEFAULT = 24;
const RESET_TTL_SECONDS = 15 * 60;

class HttpError extends Error {
  constructor(status, message, code, extra) {
    super(message);
    this.status = status;
    this.code = code || null;
    this.extra = extra || null;
  }
}

function getPool() {
  if (pool) return pool;
  const connectionString = process.env.DATABASE_URL;
  if (!connectionString) {
    throw new HttpError(
      500,
      'DATABASE_URL is not set. Add it in Netlify under Site configuration -> Environment variables.',
    );
  }
  // Managed Postgres (Prisma Postgres, Aiven, ...) requires SSL. `sslmode` in
  // the URI would make pg verify the CA bundle, so drop it and enforce SSL
  // explicitly below.
  let url;
  try {
    url = new URL(connectionString);
  } catch (_) {
    throw new HttpError(500, 'DATABASE_URL is not a valid Postgres connection URI');
  }
  url.searchParams.delete('sslmode');
  pool = new Pool({
    connectionString: url.toString(),
    ssl: { rejectUnauthorized: false },
    max: 3,
    idleTimeoutMillis: 10000,
    connectionTimeoutMillis: 15000,
  });
  pool.on('error', (error) => {
    console.error('Postgres pool error:', error.message);
  });
  return pool;
}

// ------------------------------------------------------------------- schema
// Every store owns its own rows in the billing tables through `store_code`
// (the store's indexing code). Rows left over from the old single-store
// version have an empty store_code and are removed on upgrade so all stores
// start clean.

const SCHEMA = [
  `CREATE TABLE IF NOT EXISTS stores (
    id SERIAL PRIMARY KEY,
    store_code TEXT NOT NULL UNIQUE,
    medical_name TEXT NOT NULL,
    user_name TEXT NOT NULL DEFAULT '',
    phone TEXT NOT NULL DEFAULT '',
    email TEXT NOT NULL DEFAULT '',
    license_number TEXT NOT NULL DEFAULT '',
    password_hash TEXT NOT NULL,
    email_verified BOOLEAN NOT NULL DEFAULT FALSE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
  )`,
  `CREATE TABLE IF NOT EXISTS email_otps (
    id SERIAL PRIMARY KEY,
    store_id INTEGER NOT NULL REFERENCES stores(id) ON DELETE CASCADE,
    purpose TEXT NOT NULL DEFAULT 'register',
    code_hash TEXT NOT NULL,
    attempts INTEGER NOT NULL DEFAULT 0,
    expires_at TIMESTAMPTZ NOT NULL,
    consumed_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
  )`,
  `CREATE TABLE IF NOT EXISTS store_sessions (
    id SERIAL PRIMARY KEY,
    store_id INTEGER NOT NULL REFERENCES stores(id) ON DELETE CASCADE,
    token_hash TEXT NOT NULL UNIQUE,
    remember_me BOOLEAN NOT NULL DEFAULT FALSE,
    expires_at TIMESTAMPTZ NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    last_used_at TIMESTAMPTZ NOT NULL DEFAULT now()
  )`,
  `CREATE TABLE IF NOT EXISTS password_resets (
    id SERIAL PRIMARY KEY,
    store_id INTEGER NOT NULL REFERENCES stores(id) ON DELETE CASCADE,
    token_hash TEXT NOT NULL UNIQUE,
    expires_at TIMESTAMPTZ NOT NULL,
    used_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
  )`,
  `CREATE TABLE IF NOT EXISTS bill_templates (
    id SERIAL PRIMARY KEY,
    store_code TEXT NOT NULL DEFAULT '',
    name TEXT NOT NULL,
    shop_name TEXT NOT NULL DEFAULT '',
    address TEXT NOT NULL DEFAULT '',
    phone TEXT NOT NULL DEFAULT '',
    gstin TEXT NOT NULL DEFAULT '',
    footer_note TEXT NOT NULL DEFAULT '',
    terms TEXT NOT NULL DEFAULT '',
    thank_you TEXT NOT NULL DEFAULT '',
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
  )`,
  `CREATE TABLE IF NOT EXISTS customers (
    id SERIAL PRIMARY KEY,
    store_code TEXT NOT NULL DEFAULT '',
    name TEXT NOT NULL,
    phone TEXT NOT NULL DEFAULT '',
    address TEXT NOT NULL DEFAULT '',
    template_id INTEGER REFERENCES bill_templates(id) ON DELETE SET NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
  )`,
  `CREATE TABLE IF NOT EXISTS products (
    id SERIAL PRIMARY KEY,
    store_code TEXT NOT NULL DEFAULT '',
    name TEXT NOT NULL,
    code TEXT NOT NULL DEFAULT '',
    batch TEXT NOT NULL DEFAULT '',
    hsn TEXT NOT NULL DEFAULT '',
    gst NUMERIC(5,2) NOT NULL DEFAULT 0,
    price NUMERIC(12,2) NOT NULL DEFAULT 0,
    stock INTEGER NOT NULL DEFAULT 0,
    expiry TEXT,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
  )`,
  `CREATE TABLE IF NOT EXISTS invoices (
    id SERIAL PRIMARY KEY,
    store_code TEXT NOT NULL DEFAULT '',
    invoice_no TEXT NOT NULL,
    customer_id INTEGER REFERENCES customers(id) ON DELETE SET NULL,
    customer_name TEXT NOT NULL,
    customer_phone TEXT NOT NULL DEFAULT '',
    subtotal NUMERIC(12,2) NOT NULL DEFAULT 0,
    discount NUMERIC(12,2) NOT NULL DEFAULT 0,
    total NUMERIC(12,2) NOT NULL DEFAULT 0,
    template_id INTEGER REFERENCES bill_templates(id) ON DELETE SET NULL,
    note TEXT NOT NULL DEFAULT '',
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
  )`,
  `CREATE TABLE IF NOT EXISTS invoice_items (
    id SERIAL PRIMARY KEY,
    store_code TEXT NOT NULL DEFAULT '',
    invoice_id INTEGER NOT NULL REFERENCES invoices(id) ON DELETE CASCADE,
    product_id INTEGER REFERENCES products(id) ON DELETE SET NULL,
    product_name TEXT NOT NULL,
    qty INTEGER NOT NULL,
    price NUMERIC(12,2) NOT NULL DEFAULT 0,
    total NUMERIC(12,2) NOT NULL DEFAULT 0,
    morning INTEGER NOT NULL DEFAULT 0,
    evening INTEGER NOT NULL DEFAULT 0,
    night INTEGER NOT NULL DEFAULT 0
  )`,
];

const MIGRATIONS = [
  // Store scoping columns (idempotent).
  "ALTER TABLE bill_templates ADD COLUMN IF NOT EXISTS store_code TEXT NOT NULL DEFAULT ''",
  "ALTER TABLE customers ADD COLUMN IF NOT EXISTS store_code TEXT NOT NULL DEFAULT ''",
  "ALTER TABLE products ADD COLUMN IF NOT EXISTS store_code TEXT NOT NULL DEFAULT ''",
  "ALTER TABLE invoices ADD COLUMN IF NOT EXISTS store_code TEXT NOT NULL DEFAULT ''",
  "ALTER TABLE invoice_items ADD COLUMN IF NOT EXISTS store_code TEXT NOT NULL DEFAULT ''",
  'ALTER TABLE products ADD COLUMN IF NOT EXISTS code TEXT NOT NULL DEFAULT \'\'',
  "ALTER TABLE products ADD COLUMN IF NOT EXISTS hsn TEXT NOT NULL DEFAULT ''",
  'ALTER TABLE products ADD COLUMN IF NOT EXISTS gst NUMERIC(5,2) NOT NULL DEFAULT 0',
  'ALTER TABLE invoice_items ADD COLUMN IF NOT EXISTS morning INTEGER NOT NULL DEFAULT 0',
  'ALTER TABLE invoice_items ADD COLUMN IF NOT EXISTS evening INTEGER NOT NULL DEFAULT 0',
  'ALTER TABLE invoice_items ADD COLUMN IF NOT EXISTS night INTEGER NOT NULL DEFAULT 0',
  // Remove the old single-store data (PDF/demo rows without a store_code).
  // Deleting first clears the old demo numbers; the new multi-store data is
  // entered fresh from each registered store.
  "DELETE FROM invoice_items WHERE store_code = ''",
  "DELETE FROM invoices WHERE store_code = ''",
  "DELETE FROM customers WHERE store_code = ''",
  "DELETE FROM products WHERE store_code = ''",
  "DELETE FROM bill_templates WHERE store_code = ''",
  // Old global indexes / constraints must go: names and invoice numbers are
  // only unique inside one store now.
  'DROP INDEX IF EXISTS products_name_lower_idx',
  'DROP INDEX IF EXISTS products_code_lower_idx',
  'DROP INDEX IF EXISTS customers_phone_idx',
  'DROP INDEX IF EXISTS customers_name_lower_idx',
  'DROP INDEX IF EXISTS invoices_created_at_idx',
  'DROP INDEX IF EXISTS invoices_customer_phone_idx',
  'ALTER TABLE invoices DROP CONSTRAINT IF EXISTS invoices_invoice_no_key',
];

const INDEXES = [
  'CREATE UNIQUE INDEX IF NOT EXISTS stores_medical_name_verified_idx ON stores (lower(medical_name)) WHERE email_verified',
  "CREATE UNIQUE INDEX IF NOT EXISTS stores_email_verified_idx ON stores (lower(email)) WHERE email_verified AND email <> ''",
  'CREATE INDEX IF NOT EXISTS email_otps_store_idx ON email_otps (store_id, purpose, created_at DESC)',
  'CREATE INDEX IF NOT EXISTS store_sessions_store_idx ON store_sessions (store_id)',
  'CREATE INDEX IF NOT EXISTS password_resets_store_idx ON password_resets (store_id)',
  'CREATE INDEX IF NOT EXISTS bill_templates_store_idx ON bill_templates (store_code)',
  'CREATE INDEX IF NOT EXISTS customers_store_phone_idx ON customers (store_code, phone)',
  'CREATE INDEX IF NOT EXISTS customers_store_name_lower_idx ON customers (store_code, lower(name))',
  'CREATE UNIQUE INDEX IF NOT EXISTS products_store_name_lower_idx ON products (store_code, lower(name))',
  "CREATE INDEX IF NOT EXISTS products_store_code_lower_idx ON products (store_code, lower(code)) WHERE code <> ''",
  'CREATE UNIQUE INDEX IF NOT EXISTS invoices_store_invoice_no_idx ON invoices (store_code, invoice_no)',
  'CREATE INDEX IF NOT EXISTS invoices_store_created_at_idx ON invoices (store_code, created_at DESC)',
  'CREATE INDEX IF NOT EXISTS invoices_store_customer_phone_idx ON invoices (store_code, customer_phone)',
  'CREATE INDEX IF NOT EXISTS invoice_items_invoice_idx ON invoice_items (invoice_id)',
  'CREATE INDEX IF NOT EXISTS invoice_items_store_idx ON invoice_items (store_code)',
];

async function runSchema(db) {
  // All DDL is idempotent; send it in one round trip so cold starts stay fast.
  await db.query([...SCHEMA, ...MIGRATIONS, ...INDEXES].join(';\n'));
}

function ensureSchema() {
  if (!schemaPromise) {
    schemaPromise = runSchema(getPool()).catch((error) => {
      schemaPromise = null;
      throw error;
    });
  }
  return schemaPromise;
}

// ----------------------------------------------------------------- helpers

function str(value) {
  return value == null ? '' : String(value).trim();
}

function cleanText(value) {
  return str(value).replace(/\s+/g, ' ');
}

function toInt(value) {
  const parsed = Number.parseInt(value, 10);
  return Number.isFinite(parsed) ? parsed : 0;
}

// Returns null when GST is not given (keep the stored value), a number
// between 0 and 100, or NaN when the input is invalid.
function gstPercent(value) {
  if (value == null) return null;
  if (typeof value === 'string' && value.trim() === '') return null;
  const parsed = Number(value);
  if (!Number.isFinite(parsed) || parsed < 0 || parsed > 100) return NaN;
  return Math.round(parsed * 100) / 100;
}

function toId(value, label = 'id') {
  const parsed = Number.parseInt(value, 10);
  if (!Number.isFinite(parsed) || parsed <= 0) {
    throw new HttpError(400, `Invalid ${label}`);
  }
  return parsed;
}

function toDose(value) {
  const n = toInt(value);
  return n < 0 ? 0 : n > 99 ? 99 : n;
}

function toOptionalId(value) {
  if (value == null || value === '' || value === 0) return null;
  return toId(value);
}

function parseBody(event) {
  if (!event.body) return {};
  let raw = event.body;
  if (event.isBase64Encoded) {
    raw = Buffer.from(raw, 'base64').toString('utf8');
  }
  try {
    const parsed = JSON.parse(raw);
    return parsed && typeof parsed === 'object' ? parsed : {};
  } catch (_) {
    throw new HttpError(400, 'Invalid JSON body');
  }
}

function headerValue(event, name) {
  const headers = (event && event.headers) || {};
  const target = name.toLowerCase();
  for (const [key, value] of Object.entries(headers)) {
    if (key.toLowerCase() === target) return Array.isArray(value) ? value.join(',') : String(value || '');
  }
  return '';
}

function bearerToken(event) {
  const raw = headerValue(event, 'authorization').trim();
  const match = /^Bearer\s+(.+)$/i.exec(raw);
  return match ? match[1].trim() : '';
}

const CORS_HEADERS = {
  'access-control-allow-origin': '*',
  'access-control-allow-methods': 'GET, POST, PUT, DELETE, OPTIONS',
  'access-control-allow-headers': 'Content-Type, Authorization',
};

function respond(statusCode, payload) {
  if (statusCode === 204 || payload == null) {
    return { statusCode, headers: CORS_HEADERS, body: '' };
  }
  return {
    statusCode,
    headers: { ...CORS_HEADERS, 'content-type': 'application/json; charset=utf-8' },
    body: JSON.stringify(payload),
  };
}

function normalizePath(rawPath) {
  let path = rawPath || '/';
  for (const prefix of ['/.netlify/functions/api', '/api']) {
    if (path === prefix) {
      path = '/';
      break;
    }
    if (path.startsWith(prefix + '/')) {
      path = path.slice(prefix.length);
      break;
    }
  }
  if (!path.startsWith('/')) path = '/' + path;
  if (path.length > 1 && path.endsWith('/')) path = path.slice(0, -1);
  return path;
}

// ----------------------------------------------------------- crypto helpers

function sha256Hex(value) {
  return crypto.createHash('sha256').update(String(value)).digest('hex');
}

function newToken() {
  return crypto.randomBytes(32).toString('base64url');
}

async function deriveKey(secret, saltHex, keyLength) {
  return scryptAsync(String(secret), saltHex, keyLength);
}

async function hashPassword(password) {
  const salt = crypto.randomBytes(16).toString('hex');
  const derived = await deriveKey(password, salt, 64);
  return `scrypt$${salt}$${derived.toString('hex')}`;
}

async function verifyPassword(password, stored) {
  const parts = String(stored || '').split('$');
  if (parts.length !== 3 || parts[0] !== 'scrypt') return false;
  try {
    const derived = await deriveKey(password, parts[1], 64);
    const expected = Buffer.from(parts[2], 'hex');
    return expected.length === derived.length && crypto.timingSafeEqual(expected, derived);
  } catch (_) {
    return false;
  }
}

async function hashOtp(code) {
  const salt = crypto.randomBytes(16).toString('hex');
  const derived = await deriveKey(code, salt, 32);
  return `${salt}$${derived.toString('hex')}`;
}

async function verifyOtpHash(code, stored) {
  const parts = String(stored || '').split('$');
  if (parts.length !== 2) return false;
  try {
    const derived = await deriveKey(code, parts[0], 32);
    const expected = Buffer.from(parts[1], 'hex');
    return expected.length === derived.length && crypto.timingSafeEqual(expected, derived);
  } catch (_) {
    return false;
  }
}

function randomStoreCode() {
  let out = '';
  for (let i = 0; i < 6; i++) {
    out += STORE_CODE_ALPHABET[crypto.randomInt(0, STORE_CODE_ALPHABET.length)];
  }
  return `AYY-${out}`;
}

async function generateUniqueStoreCode(db) {
  for (let attempt = 0; attempt < 15; attempt++) {
    const code = randomStoreCode();
    const existing = await db.query('SELECT 1 FROM stores WHERE store_code = $1', [code]);
    if (existing.rowCount === 0) return code;
  }
  throw new HttpError(500, 'Could not allocate a store index code. Please try again.');
}

// ------------------------------------------------------------ validation

function validEmail(value) {
  return value.length <= 254 && /^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/.test(value);
}

function validPhone(value) {
  const digits = value.replace(/\D/g, '');
  return digits.length >= 10 && digits.length <= 15;
}

function checkPassword(password) {
  if (typeof password !== 'string' || password.length < PASSWORD_MIN_LENGTH) {
    throw new HttpError(
      400,
      `Password must be at least ${PASSWORD_MIN_LENGTH} characters`,
      'INVALID_PASSWORD',
    );
  }
  if (password.length > 128) {
    throw new HttpError(400, 'Password is too long (maximum 128 characters)', 'INVALID_PASSWORD');
  }
}

// Original "Medic Billing" + fallback password hash (never matches a real
// password). Keeps response timing similar for unknown medical names.
const DUMMY_PASSWORD_HASH =
  'scrypt$00112233445566778899aabbccddeeff$' + '0'.repeat(128);

// --------------------------------------------------------------- email

function isDevOtpMode() {
  return ['1', 'true', 'yes', 'on'].includes(str(process.env.OTP_DEV_MODE).toLowerCase());
}

function hasResend() {
  return str(process.env.RESEND_API_KEY) !== '';
}

function smtpSettings() {
  const user = str(process.env.SMTP_USER) || str(process.env.GMAIL_USER);
  const pass = str(process.env.SMTP_PASS) || str(process.env.GMAIL_APP_PASSWORD);
  if (!user || !pass) return null;
  const host = str(process.env.SMTP_HOST) || 'smtp.gmail.com';
  const port = toInt(process.env.SMTP_PORT) || (host === 'smtp.gmail.com' ? 465 : 587);
  return {
    host,
    port,
    secure: port === 465,
    auth: { user, pass },
  };
}

function mailMode() {
  if (isDevOtpMode()) return 'dev';
  if (hasResend()) return 'resend';
  if (smtpSettings()) return 'smtp';
  return null;
}

function assertMailReady() {
  if (mailMode()) return;
  throw new HttpError(
    503,
    'Email sending is not set up yet. Add GMAIL_USER and GMAIL_APP_PASSWORD (Gmail app password) in the server environment variables, then try again.',
    'EMAIL_NOT_CONFIGURED',
  );
}

function mailFromAddress() {
  return (
    str(process.env.MAIL_FROM) ||
    str(process.env.GMAIL_USER) ||
    str(process.env.SMTP_USER) ||
    'Ayyora Medical Billing <no-reply@ayyora.app>'
  );
}

function escapeHtml(value) {
  return String(value == null ? '' : value)
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&#39;');
}

function otpEmailContent({ code, purpose, medicalName, userName }) {
  const name = escapeHtml(userName || medicalName || 'there');
  const action = purpose === 'reset' ? 'reset your Ayyora password' : 'verify your Gmail address';
  const subject =
    purpose === 'reset'
      ? `Ayyora password reset code: ${code}`
      : `Ayyora verification code: ${code}`;
  const text = [
    `Ayyora - Medical Billing Application`,
    '',
    `Hello ${userName || medicalName || 'there'},`,
    '',
    `Use this 6-digit code to ${action}: ${code}`,
    `The code expires in ${OTP_TTL_SECONDS / 60} minutes.`,
    '',
    'If you did not request this code, you can ignore this email. Never share this OTP with anyone.',
  ].join('\n');
  const html = `<!doctype html>
<html><body style="margin:0;padding:0;background:#f2f7ff;font-family:'Segoe UI',Roboto,Arial,sans-serif;">
  <div style="padding:28px 14px;">
    <div style="max-width:520px;margin:0 auto;background:#ffffff;border:1px solid #dbe9fb;border-radius:20px;overflow:hidden;">
      <div style="background:linear-gradient(135deg,#0a4aa6 0%,#1565c0 55%,#2389e8 100%);padding:26px 30px;color:#ffffff;">
        <div style="font-size:26px;font-weight:800;letter-spacing:-0.6px;">Ayyora</div>
        <div style="font-size:12px;opacity:0.92;margin-top:2px;">Medical Billing Application</div>
      </div>
      <div style="padding:28px 30px 30px;">
        <div style="font-size:18px;font-weight:800;color:#0b2550;margin-bottom:8px;">Verify Your Email</div>
        <p style="margin:0 0 20px;font-size:14px;line-height:1.65;color:#4b5f7a;">
          Hello ${name}, enter this 6-digit OTP to ${escapeHtml(action)}. It is valid for ${OTP_TTL_SECONDS / 60} minutes.
        </p>
        <div style="background:#eef5ff;border:1px dashed #a9c9f2;border-radius:16px;padding:18px 10px 18px 22px;text-align:center;font-size:34px;font-weight:800;letter-spacing:10px;color:#0b4fa8;">${escapeHtml(code)}</div>
        <p style="margin:20px 0 0;font-size:12px;line-height:1.6;color:#6b7f99;">
          If you did not request this code, you can safely ignore this email. Never share this OTP with anyone.
        </p>
      </div>
    </div>
    <div style="max-width:520px;margin:14px auto 0;text-align:center;font-size:11px;color:#8aa0bb;">Ayyora &middot; Secure Registration</div>
  </div>
</body></html>`;
  return { subject, text, html };
}

async function sendOtpEmail({ to, code, purpose, medicalName, userName }) {
  const mode = mailMode();
  if (!mode) assertMailReady(); // throws EMAIL_NOT_CONFIGURED
  if (mode === 'dev') {
    console.log(`[Ayyora OTP · dev mode] ${purpose} code for ${to}: ${code}`);
    return { dev: true };
  }

  const { subject, text, html } = otpEmailContent({ code, purpose, medicalName, userName });
  const from = mailFromAddress();

  if (mode === 'resend') {
    try {
      const response = await fetch('https://api.resend.com/emails', {
        method: 'POST',
        headers: {
          Authorization: `Bearer ${str(process.env.RESEND_API_KEY)}`,
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({ from, to: [to], subject, text, html }),
      });
      if (!response.ok) {
        const detail = await response.text().catch(() => '');
        console.error('Resend email failed:', response.status, detail);
        throw new HttpError(
          502,
          'Could not send the OTP email right now. Please try again in a moment.',
          'EMAIL_SEND_FAILED',
        );
      }
      return { dev: false };
    } catch (error) {
      if (error instanceof HttpError) throw error;
      console.error('Resend request error:', error.message);
      throw new HttpError(
        502,
        'Could not send the OTP email right now. Please try again in a moment.',
        'EMAIL_SEND_FAILED',
      );
    }
  }

  const settings = smtpSettings();
  const transporter = nodemailer.createTransport({
    host: settings.host,
    port: settings.port,
    secure: settings.secure,
    auth: settings.auth,
    connectionTimeout: 15000,
    greetingTimeout: 15000,
    socketTimeout: 20000,
  });
  try {
    await transporter.sendMail({ from, to, subject, text, html });
    return { dev: false };
  } catch (error) {
    console.error('SMTP email failed:', error.message);
    throw new HttpError(
      502,
      'Could not send the OTP email right now. Check the Gmail / SMTP settings and try again.',
      'EMAIL_SEND_FAILED',
    );
  } finally {
    try {
      transporter.close();
    } catch (_) {}
  }
}

// ------------------------------------------------------------- auth core

function storeProfile(row) {
  return {
    id: row.id,
    store_code: row.store_code,
    medical_name: row.medical_name,
    user_name: row.user_name,
    phone: row.phone,
    email: row.email,
    license_number: row.license_number,
    email_verified: row.email_verified === true,
    created_at: row.created_at,
  };
}

async function issueSession(db, storeId, rememberMe) {
  await db.query('DELETE FROM store_sessions WHERE expires_at < now()');
  const token = newToken();
  const ttlSeconds = rememberMe
    ? SESSION_DAYS_REMEMBER * 24 * 3600
    : SESSION_HOURS_DEFAULT * 3600;
  const result = await db.query(
    `INSERT INTO store_sessions (store_id, token_hash, remember_me, expires_at)
     VALUES ($1, $2, $3, now() + ($4::int * interval '1 second'))
     RETURNING expires_at`,
    [storeId, sha256Hex(token), rememberMe, ttlSeconds],
  );
  return { token, expires_at: result.rows[0].expires_at };
}

async function requireStore(db, event) {
  const token = bearerToken(event);
  if (!token) throw new HttpError(401, 'Please login to continue.', 'UNAUTHORIZED');
  const result = await db.query(
    `SELECT s.* FROM store_sessions ss
     JOIN stores s ON s.id = ss.store_id
     WHERE ss.token_hash = $1 AND ss.expires_at > now() AND s.email_verified
     LIMIT 1`,
    [sha256Hex(token)],
  );
  if (result.rowCount === 0) {
    throw new HttpError(401, 'Your session has expired. Please login again.', 'UNAUTHORIZED');
  }
  return result.rows[0];
}

async function issueOtp(db, store, purpose) {
  assertMailReady();
  const recent = await db.query(
    `SELECT GREATEST(0, CEIL(EXTRACT(EPOCH FROM (created_at + ($3::int * interval '1 second') - now()))))::int AS wait_seconds
     FROM email_otps
     WHERE store_id = $1 AND purpose = $2
     ORDER BY id DESC LIMIT 1`,
    [store.id, purpose, OTP_RESEND_SECONDS],
  );
  const waitSeconds = recent.rowCount > 0 ? Number(recent.rows[0].wait_seconds) || 0 : 0;
  if (waitSeconds > 0) {
    throw new HttpError(
      429,
      `Please wait ${waitSeconds} second${waitSeconds === 1 ? '' : 's'} before requesting a new OTP.`,
      'OTP_COOLDOWN',
      { retry_after_seconds: waitSeconds },
    );
  }

  const code = String(crypto.randomInt(0, 1000000)).padStart(6, '0');
  // Send the email first so a delivery failure never starts the resend timer.
  const delivery = await sendOtpEmail({
    to: store.email,
    code,
    purpose,
    medicalName: store.medical_name,
    userName: store.user_name,
  });

  const codeHash = await hashOtp(code);
  await db.query(
    'UPDATE email_otps SET consumed_at = now() WHERE store_id = $1 AND purpose = $2 AND consumed_at IS NULL',
    [store.id, purpose],
  );
  await db.query(
    `INSERT INTO email_otps (store_id, purpose, code_hash, expires_at)
     VALUES ($1, $2, $3, now() + ($4::int * interval '1 second'))`,
    [store.id, purpose, codeHash, OTP_TTL_SECONDS],
  );

  const payload = {
    ok: true,
    email: store.email,
    expires_in_seconds: OTP_TTL_SECONDS,
    resend_after_seconds: OTP_RESEND_SECONDS,
  };
  if (delivery && delivery.dev) payload.dev_code = code;
  return payload;
}

async function registerStore(db, body) {
  const medicalName = cleanText(body.medical_name);
  const userName = cleanText(body.user_name);
  const phone = str(body.phone);
  const email = str(body.email).toLowerCase();
  const licenseNumber = cleanText(body.license_number);
  const password = body.password == null ? '' : String(body.password);

  if (medicalName.length < 2 || medicalName.length > 80) {
    throw new HttpError(400, 'Medical Name must be between 2 and 80 characters', 'INVALID_INPUT');
  }
  if (userName.length < 2 || userName.length > 80) {
    throw new HttpError(400, 'User Name must be between 2 and 80 characters', 'INVALID_INPUT');
  }
  if (!validPhone(phone)) {
    throw new HttpError(400, 'Enter a valid phone number (10 to 15 digits)', 'INVALID_INPUT');
  }
  if (!validEmail(email)) {
    throw new HttpError(400, 'Enter a valid Gmail ID', 'INVALID_INPUT');
  }
  if (licenseNumber.length < 2 || licenseNumber.length > 80) {
    throw new HttpError(400, 'Shop License Number is required', 'INVALID_INPUT');
  }
  checkPassword(password);
  assertMailReady();

  const verified = await db.query(
    `SELECT id, medical_name, email FROM stores
     WHERE email_verified AND (lower(medical_name) = lower($1) OR lower(email) = lower($2))
     LIMIT 1`,
    [medicalName, email],
  );
  if (verified.rowCount > 0) {
    const clash = verified.rows[0];
    if (clash.medical_name.toLowerCase() === medicalName.toLowerCase()) {
      throw new HttpError(
        409,
        'This Medical Name is already registered. Please login instead.',
        'MEDICAL_NAME_TAKEN',
      );
    }
    throw new HttpError(
      409,
      'This Gmail ID is already registered. Please login instead.',
      'EMAIL_TAKEN',
    );
  }

  // An unverified registration can be replaced by registering again.
  await db.query(
    'DELETE FROM stores WHERE NOT email_verified AND (lower(medical_name) = lower($1) OR lower(email) = lower($2))',
    [medicalName, email],
  );

  const storeCode = await generateUniqueStoreCode(db);
  const passwordHash = await hashPassword(password);
  const inserted = await db.query(
    `INSERT INTO stores (store_code, medical_name, user_name, phone, email, license_number, password_hash, email_verified)
     VALUES ($1, $2, $3, $4, $5, $6, $7, FALSE)
     RETURNING *`,
    [storeCode, medicalName, userName, phone, email, licenseNumber, passwordHash],
  );
  return issueOtp(db, inserted.rows[0], 'register');
}

async function loginStore(db, body) {
  const medicalName = cleanText(body.medical_name);
  const password = body.password == null ? '' : String(body.password);
  const rememberMe = body.remember_me === true || body.remember_me === 'true';
  if (!medicalName || !password) {
    throw new HttpError(400, 'Enter your Medical Name and password', 'INVALID_INPUT');
  }

  const result = await db.query(
    `SELECT * FROM stores WHERE lower(medical_name) = lower($1)
     ORDER BY email_verified DESC, id DESC LIMIT 1`,
    [medicalName],
  );
  const invalid = () => new HttpError(401, 'Invalid Medical Name or password.', 'INVALID_CREDENTIALS');
  if (result.rowCount === 0) {
    await verifyPassword(password, DUMMY_PASSWORD_HASH);
    throw invalid();
  }
  const store = result.rows[0];
  const ok = await verifyPassword(password, store.password_hash);
  if (!ok) throw invalid();

  if (!store.email_verified) {
    const otp = await db.query(
      `SELECT GREATEST(0, CEIL(EXTRACT(EPOCH FROM (expires_at - now()))))::int AS seconds_left
       FROM email_otps
       WHERE store_id = $1 AND purpose = 'register' AND consumed_at IS NULL
       ORDER BY id DESC LIMIT 1`,
      [store.id],
    );
    const secondsLeft = otp.rowCount > 0 ? Math.max(0, Number(otp.rows[0].seconds_left) || 0) : 0;
    throw new HttpError(
      403,
      'Your Gmail ID is not verified yet. Please verify it with the OTP.',
      'EMAIL_NOT_VERIFIED',
      { email: store.email, otp_expires_in_seconds: secondsLeft },
    );
  }

  const session = await issueSession(db, store.id, rememberMe);
  return {
    token: session.token,
    expires_at: session.expires_at,
    store: storeProfile(store),
  };
}

async function resendOtp(db, body) {
  const email = str(body.email).toLowerCase();
  const purpose = body.purpose === 'reset' ? 'reset' : 'register';
  if (!validEmail(email)) throw new HttpError(400, 'Enter a valid Gmail ID', 'INVALID_INPUT');

  const result = await db.query(
    'SELECT * FROM stores WHERE lower(email) = lower($1) ORDER BY email_verified DESC, id DESC LIMIT 1',
    [email],
  );
  if (result.rowCount === 0) {
    throw new HttpError(
      404,
      purpose === 'reset'
        ? 'No account found with this Gmail ID.'
        : 'No registration found for this Gmail ID. Please register first.',
      'STORE_NOT_FOUND',
    );
  }
  const store = result.rows[0];
  if (purpose === 'register' && store.email_verified) {
    throw new HttpError(409, 'This Gmail ID is already verified. Please login.', 'ALREADY_VERIFIED');
  }
  if (purpose === 'reset' && !store.email_verified) {
    throw new HttpError(404, 'No account found with this Gmail ID.', 'STORE_NOT_FOUND');
  }
  return issueOtp(db, store, purpose);
}

async function forgotPassword(db, body) {
  const email = str(body.email).toLowerCase();
  if (!validEmail(email)) throw new HttpError(400, 'Enter a valid Gmail ID', 'INVALID_INPUT');
  const result = await db.query(
    'SELECT * FROM stores WHERE lower(email) = lower($1) AND email_verified LIMIT 1',
    [email],
  );
  if (result.rowCount === 0) {
    throw new HttpError(404, 'No account found with this Gmail ID.', 'STORE_NOT_FOUND');
  }
  return issueOtp(db, result.rows[0], 'reset');
}

async function ensureDefaultTemplate(client, store) {
  const existing = await client.query(
    'SELECT COUNT(*)::int AS c FROM bill_templates WHERE store_code = $1',
    [store.store_code],
  );
  if (existing.rows[0].c > 0) return;
  await client.query(
    `INSERT INTO bill_templates
       (store_code, name, shop_name, address, phone, gstin, footer_note, terms, thank_you)
     VALUES ($1, $2, $3, '', $4, '', '', $5, $6)`,
    [
      store.store_code,
      'Default Bill',
      String(store.medical_name || '').toUpperCase(),
      store.phone || '',
      'Goods once sold will not be taken back.',
      'Thank you! Visit again.',
    ],
  );
}

async function verifyOtp(db, body) {
  const email = str(body.email).toLowerCase();
  const code = str(body.code);
  const purpose = body.purpose === 'reset' ? 'reset' : 'register';
  if (!validEmail(email)) throw new HttpError(400, 'Enter a valid Gmail ID', 'INVALID_INPUT');
  if (!/^\d{6}$/.test(code)) throw new HttpError(400, 'Enter the 6-digit OTP', 'INVALID_OTP');

  const storeResult = await db.query(
    'SELECT * FROM stores WHERE lower(email) = lower($1) ORDER BY email_verified DESC, id DESC LIMIT 1',
    [email],
  );
  if (storeResult.rowCount === 0) {
    throw new HttpError(
      404,
      purpose === 'reset'
        ? 'No account found with this Gmail ID.'
        : 'No registration found for this Gmail ID. Please register again.',
      'STORE_NOT_FOUND',
    );
  }
  const store = storeResult.rows[0];
  if (purpose === 'register' && store.email_verified) {
    throw new HttpError(409, 'This Gmail ID is already verified. Please login.', 'ALREADY_VERIFIED');
  }
  if (purpose === 'reset' && !store.email_verified) {
    throw new HttpError(404, 'No account found with this Gmail ID.', 'STORE_NOT_FOUND');
  }

  const otpResult = await db.query(
    `SELECT id, code_hash, attempts, (expires_at <= now()) AS expired
     FROM email_otps
     WHERE store_id = $1 AND purpose = $2 AND consumed_at IS NULL
     ORDER BY id DESC LIMIT 1`,
    [store.id, purpose],
  );
  if (otpResult.rowCount === 0) {
    throw new HttpError(400, 'OTP not found. Please resend a new OTP.', 'OTP_EXPIRED');
  }
  const otp = otpResult.rows[0];
  if (otp.expired) {
    await db.query('UPDATE email_otps SET consumed_at = now() WHERE id = $1', [otp.id]);
    throw new HttpError(400, 'Your OTP has expired. Please resend a new OTP.', 'OTP_EXPIRED');
  }
  if (otp.attempts >= OTP_MAX_ATTEMPTS) {
    throw new HttpError(429, 'Too many incorrect attempts. Please resend a new OTP.', 'OTP_LOCKED');
  }

  const matches = await verifyOtpHash(code, otp.code_hash);
  if (!matches) {
    const updated = await db.query(
      'UPDATE email_otps SET attempts = attempts + 1 WHERE id = $1 RETURNING attempts',
      [otp.id],
    );
    const left = Math.max(0, OTP_MAX_ATTEMPTS - updated.rows[0].attempts);
    if (left === 0) {
      throw new HttpError(429, 'Too many incorrect attempts. Please resend a new OTP.', 'OTP_LOCKED');
    }
    throw new HttpError(
      400,
      `Incorrect OTP. ${left} attempt${left === 1 ? '' : 's'} left.`,
      'OTP_INVALID',
      { attempts_left: left },
    );
  }

  const client = await db.connect();
  try {
    await client.query('BEGIN');
    await client.query('UPDATE email_otps SET consumed_at = now() WHERE id = $1', [otp.id]);

    if (purpose === 'reset') {
      await client.query(
        'UPDATE password_resets SET used_at = now() WHERE store_id = $1 AND used_at IS NULL',
        [store.id],
      );
      const resetToken = newToken();
      await client.query(
        `INSERT INTO password_resets (store_id, token_hash, expires_at)
         VALUES ($1, $2, now() + ($3::int * interval '1 second'))`,
        [store.id, sha256Hex(resetToken), RESET_TTL_SECONDS],
      );
      await client.query('COMMIT');
      return {
        ok: true,
        purpose: 'reset',
        email: store.email,
        reset_token: resetToken,
        expires_in_seconds: RESET_TTL_SECONDS,
      };
    }

    await client.query('UPDATE stores SET email_verified = TRUE WHERE id = $1', [store.id]);
    await ensureDefaultTemplate(client, store);
    const session = await issueSession(client, store.id, true);
    await client.query('COMMIT');
    return {
      token: session.token,
      expires_at: session.expires_at,
      store: storeProfile({ ...store, email_verified: true }),
    };
  } catch (error) {
    await client.query('ROLLBACK').catch(() => {});
    throw error;
  } finally {
    client.release();
  }
}

async function resetPassword(db, body) {
  const email = str(body.email).toLowerCase();
  const token = str(body.reset_token);
  const password = body.password == null ? '' : String(body.password);
  if (!validEmail(email) || !token) {
    throw new HttpError(400, 'Invalid password reset request', 'INVALID_INPUT');
  }
  checkPassword(password);

  const storeResult = await db.query(
    'SELECT * FROM stores WHERE lower(email) = lower($1) AND email_verified LIMIT 1',
    [email],
  );
  if (storeResult.rowCount === 0) {
    throw new HttpError(404, 'No account found with this Gmail ID.', 'STORE_NOT_FOUND');
  }
  const store = storeResult.rows[0];
  const resetResult = await db.query(
    `SELECT id FROM password_resets
     WHERE store_id = $1 AND token_hash = $2 AND used_at IS NULL AND expires_at > now()
     ORDER BY id DESC LIMIT 1`,
    [store.id, sha256Hex(token)],
  );
  if (resetResult.rowCount === 0) {
    throw new HttpError(400, 'This password reset has expired. Please request a new OTP.', 'RESET_EXPIRED');
  }

  const passwordHash = await hashPassword(password);
  const client = await db.connect();
  try {
    await client.query('BEGIN');
    const used = await client.query(
      'UPDATE password_resets SET used_at = now() WHERE id = $1 AND used_at IS NULL RETURNING id',
      [resetResult.rows[0].id],
    );
    if (used.rowCount === 0) {
      throw new HttpError(400, 'This password reset has expired. Please request a new OTP.', 'RESET_EXPIRED');
    }
    await client.query('UPDATE stores SET password_hash = $1 WHERE id = $2', [passwordHash, store.id]);
    await client.query('DELETE FROM store_sessions WHERE store_id = $1', [store.id]);
    await client.query('COMMIT');
  } catch (error) {
    await client.query('ROLLBACK').catch(() => {});
    throw error;
  } finally {
    client.release();
  }
  return { ok: true };
}

async function logoutStore(db, event) {
  const token = bearerToken(event);
  if (token) {
    await db.query('DELETE FROM store_sessions WHERE token_hash = $1', [sha256Hex(token)]);
  }
  return { ok: true };
}

// ------------------------------------------------------- store-owned data

const CUSTOMER_COLUMNS = 'id, name, phone, address, template_id, created_at';
const TEMPLATE_COLUMNS =
  'id, name, shop_name, address, phone, gstin, footer_note, terms, thank_you';
const INVOICE_COLUMNS =
  'id, invoice_no, customer_id, customer_name, customer_phone, subtotal, discount, total, template_id, note, created_at';
const ITEM_COLUMNS =
  'product_id, product_name, qty, price, total, morning, evening, night';

// ---------------------------------------------------------------- products

const PRODUCT_COLUMNS = 'id, name, code, batch, hsn, gst, price, stock, expiry';

function categoryForProduct(name) {
  const n = String(name || '').toLowerCase();
  if (/(cillin|cycline|azithro|cefix|ceftri|amoxi|antibiotic|clav)/.test(n)) {
    return 'Antibiotics';
  }
  if (/(statin|olol|amlodi|telmis|losar|atenol|cardiac|nitro|metoprol)/.test(n)) {
    return 'Cardiac';
  }
  if (/(cetiriz|loratad|montelu|fexofen|allergy|antihist|levocetir)/.test(n)) {
    return 'Allergy';
  }
  if (/(vitamin|multivit|iron|calcium|b12|d3|zinc|folic|vit )/.test(n)) {
    return 'Vitamins';
  }
  if (/(paracet|dolo|ibuprof|crocin|aspirin|aceclofen|pain|analg|diclofen|nimesulide)/.test(n)) {
    return 'Pain Relief';
  }
  if (/(pantop|omepraz|rantid|digene|antacid|gastro|domperid|ondans)/.test(n)) {
    return 'Gastro';
  }
  return 'Others';
}

async function listProducts(db, storeCode, search) {
  const term = str(search);
  if (!term) {
    const result = await db.query(
      `SELECT ${PRODUCT_COLUMNS} FROM products WHERE store_code = $1 ORDER BY name`,
      [storeCode],
    );
    return result.rows;
  }
  const result = await db.query(
    `SELECT ${PRODUCT_COLUMNS} FROM products
     WHERE store_code = $1 AND (name ILIKE $2 OR code ILIKE $2)
     ORDER BY name LIMIT 200`,
    [storeCode, `%${term}%`],
  );
  return result.rows;
}

async function saveProduct(db, storeCode, id, body) {
  const name = str(body.name);
  const code = str(body.code);
  const batch = str(body.batch);
  // Older app builds do not send hsn/gst when editing a tablet. Keeping
  // them null lets the UPDATE keep the stored values instead of clearing them.
  const hsn = body.hsn === undefined || body.hsn === null ? null : str(body.hsn);
  const gst = gstPercent(body.gst);
  const price = Number(body.price) || 0;
  const stock = toInt(body.stock);
  const expiry = str(body.expiry) || null;

  if (!name) throw new HttpError(400, 'Tablet name is required');
  if (Number.isNaN(gst)) throw new HttpError(400, 'GST % must be between 0 and 100');
  if (price < 0) throw new HttpError(400, 'Price cannot be negative');
  if (stock < 0) throw new HttpError(400, 'Stock cannot be negative');

  const duplicate = await db.query(
    `SELECT id FROM products
     WHERE store_code = $1 AND lower(name) = lower($2) AND ($3::int IS NULL OR id <> $3::int)
     LIMIT 1`,
    [storeCode, name, id],
  );
  if (duplicate.rowCount > 0) {
    throw new HttpError(409, 'A tablet with this name already exists');
  }

  if (id == null) {
    const result = await db.query(
      `INSERT INTO products (store_code, name, code, batch, hsn, gst, price, stock, expiry)
       VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9)
       RETURNING ${PRODUCT_COLUMNS}`,
      [storeCode, name, code, batch, hsn ?? '', gst ?? 0, price, stock, expiry],
    );
    return result.rows[0];
  }
  const result = await db.query(
    `UPDATE products SET
       name = $1, code = $2, batch = $3,
       hsn = COALESCE($4::text, hsn),
       gst = COALESCE($5::numeric, gst),
       price = $6, stock = $7, expiry = $8, updated_at = now()
     WHERE id = $9 AND store_code = $10
     RETURNING ${PRODUCT_COLUMNS}`,
    [name, code, batch, hsn, gst, price, stock, expiry, id, storeCode],
  );
  if (result.rowCount === 0) throw new HttpError(404, 'Tablet not found');
  return result.rows[0];
}

async function deleteProduct(db, storeCode, id) {
  const result = await db.query('DELETE FROM products WHERE id = $1 AND store_code = $2', [
    id,
    storeCode,
  ]);
  if (result.rowCount === 0) throw new HttpError(404, 'Tablet not found');
}

// --------------------------------------------------------------- customers

async function scopedId(db, table, storeCode, id) {
  if (id == null) return null;
  const result = await db.query(
    `SELECT id FROM ${table} WHERE id = $1 AND store_code = $2`,
    [id, storeCode],
  );
  return result.rowCount > 0 ? id : null;
}

async function saveCustomer(db, storeCode, id, body) {
  const name = str(body.name);
  const phone = str(body.phone);
  const address = str(body.address);
  const templateId = await scopedId(
    db,
    'bill_templates',
    storeCode,
    toOptionalId(body.template_id),
  );
  if (!name) throw new HttpError(400, 'Customer name is required');

  if (id == null) {
    const result = await db.query(
      `INSERT INTO customers (store_code, name, phone, address, template_id)
       VALUES ($1, $2, $3, $4, $5)
       RETURNING ${CUSTOMER_COLUMNS}`,
      [storeCode, name, phone, address, templateId],
    );
    return result.rows[0];
  }
  const result = await db.query(
    `UPDATE customers
     SET name = $1, phone = $2, address = $3, template_id = $4
     WHERE id = $5 AND store_code = $6
     RETURNING ${CUSTOMER_COLUMNS}`,
    [name, phone, address, templateId, id, storeCode],
  );
  if (result.rowCount === 0) throw new HttpError(404, 'Customer not found');
  return result.rows[0];
}

// --------------------------------------------------------------- templates

async function saveTemplate(db, storeCode, id, body) {
  const params = [
    storeCode,
    str(body.name),
    str(body.shop_name),
    str(body.address),
    str(body.phone),
    str(body.gstin),
    str(body.footer_note),
    str(body.terms),
    str(body.thank_you),
  ];
  if (!params[1]) throw new HttpError(400, 'Template name is required');

  if (id == null) {
    const result = await db.query(
      `INSERT INTO bill_templates
        (store_code, name, shop_name, address, phone, gstin, footer_note, terms, thank_you)
       VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9)
       RETURNING ${TEMPLATE_COLUMNS}`,
      params,
    );
    return result.rows[0];
  }
  const result = await db.query(
    `UPDATE bill_templates SET
       name = $2, shop_name = $3, address = $4, phone = $5,
       gstin = $6, footer_note = $7, terms = $8, thank_you = $9
     WHERE id = $10 AND store_code = $1
     RETURNING ${TEMPLATE_COLUMNS}`,
    [...params, id],
  );
  if (result.rowCount === 0) throw new HttpError(404, 'Template not found');
  return result.rows[0];
}

// ---------------------------------------------------------------- invoices

async function lockAndPriceLines(client, storeCode, rawLines) {
  if (!Array.isArray(rawLines) || rawLines.length === 0) {
    throw new HttpError(400, 'Add at least one tablet to the bill');
  }
  let subtotal = 0;
  const items = [];
  for (const raw of rawLines) {
    const productId = toId(raw.product_id, 'product id');
    const qty = toInt(raw.qty);
    if (qty < 1) throw new HttpError(400, 'Quantity must be at least 1');
    const stockResult = await client.query(
      'SELECT name, price, stock FROM products WHERE id = $1 AND store_code = $2 FOR UPDATE',
      [productId, storeCode],
    );
    if (stockResult.rowCount === 0) {
      throw new HttpError(400, `${str(raw.name) || 'Tablet'} is no longer available`);
    }
    const row = stockResult.rows[0];
    const stock = Number(row.stock);
    const price = Number(row.price);
    if (qty > stock) {
      throw new HttpError(400, `Only ${stock} left for ${row.name}`);
    }
    const lineTotal = price * qty;
    subtotal += lineTotal;
    items.push({
      productId,
      productName: row.name,
      qty,
      price,
      total: lineTotal,
      morning: toDose(raw.morning),
      evening: toDose(raw.evening),
      night: toDose(raw.night),
    });
  }
  return { subtotal, items };
}

function itemsToJson(items) {
  return items.map((item) => ({
    product_id: item.productId,
    product_name: item.productName,
    qty: item.qty,
    price: item.price,
    total: item.total,
    morning: item.morning,
    evening: item.evening,
    night: item.night,
  }));
}

async function insertItemsAndReduceStock(client, storeCode, invoiceId, items) {
  for (const item of items) {
    await client.query(
      `INSERT INTO invoice_items
        (store_code, invoice_id, product_id, product_name, qty, price, total,
         morning, evening, night)
       VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10)`,
      [
        storeCode,
        invoiceId,
        item.productId,
        item.productName,
        item.qty,
        item.price,
        item.total,
        item.morning,
        item.evening,
        item.night,
      ],
    );
    await client.query(
      'UPDATE products SET stock = stock - $1, updated_at = now() WHERE id = $2 AND store_code = $3',
      [item.qty, item.productId, storeCode],
    );
  }
}

function invoiceHeader(body) {
  return {
    customerId: toOptionalId(body.customer_id),
    customerName: str(body.customer_name) || 'Walk-in customer',
    customerPhone: str(body.customer_phone),
    discount: Math.max(0, Number(body.discount) || 0),
    templateId: toOptionalId(body.template_id),
  };
}

async function resolveInvoiceRefs(db, storeCode, header) {
  header.customerId = await scopedId(db, 'customers', storeCode, header.customerId);
  header.templateId = await scopedId(db, 'bill_templates', storeCode, header.templateId);
  return header;
}

async function createInvoice(db, storeCode, body) {
  const client = await db.connect();
  try {
    await client.query('BEGIN');
    const header = await resolveInvoiceRefs(client, storeCode, invoiceHeader(body));
    const { subtotal, items } = await lockAndPriceLines(client, storeCode, body.lines);
    const safeDiscount = Math.min(header.discount, subtotal);
    const total = subtotal - safeDiscount;

    // Serialise invoice numbering per store so two billing counters never
    // pick the same invoice number.
    await client.query('SELECT pg_advisory_xact_lock(hashtext($1)::bigint)', [
      `${storeCode}:invoice`,
    ]);
    const numberResult = await client.query(
      `SELECT COALESCE(
                (SELECT MAX(CAST(SUBSTRING(invoice_no FROM '([0-9]+)$') AS INTEGER))
                 FROM invoices
                 WHERE store_code = $1
                   AND invoice_no LIKE 'INV-' || EXTRACT(YEAR FROM now())::int || '-%'),
                0
              )::int AS max_no,
              EXTRACT(YEAR FROM now())::int AS year`,
      [storeCode],
    );
    const year = numberResult.rows[0].year;
    const nextNumber = numberResult.rows[0].max_no + 1;
    const invoiceNo = `INV-${year}-${String(nextNumber).padStart(4, '0')}`;

    const insertResult = await client.query(
      `INSERT INTO invoices
        (store_code, invoice_no, customer_id, customer_name, customer_phone,
         subtotal, discount, total, template_id)
       VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9)
       RETURNING ${INVOICE_COLUMNS}`,
      [
        storeCode,
        invoiceNo,
        header.customerId,
        header.customerName,
        header.customerPhone,
        subtotal,
        safeDiscount,
        total,
        header.templateId,
      ],
    );
    const invoice = insertResult.rows[0];
    await insertItemsAndReduceStock(client, storeCode, invoice.id, items);
    await client.query('COMMIT');
    return { invoice, items: itemsToJson(items) };
  } catch (error) {
    await client.query('ROLLBACK').catch(() => {});
    throw error;
  } finally {
    client.release();
  }
}

async function updateInvoice(db, storeCode, invoiceId, body) {
  const client = await db.connect();
  try {
    await client.query('BEGIN');
    const existing = await client.query(
      'SELECT id FROM invoices WHERE id = $1 AND store_code = $2 FOR UPDATE',
      [invoiceId, storeCode],
    );
    if (existing.rowCount === 0) throw new HttpError(404, 'Bill not found');

    const header = await resolveInvoiceRefs(client, storeCode, invoiceHeader(body));

    // Put the old quantities back to stock before validating the new lines.
    const oldItems = await client.query(
      'SELECT product_id, qty FROM invoice_items WHERE invoice_id = $1',
      [invoiceId],
    );
    for (const row of oldItems.rows) {
      if (row.product_id == null) continue;
      await client.query(
        'UPDATE products SET stock = stock + $1, updated_at = now() WHERE id = $2 AND store_code = $3',
        [row.qty, row.product_id, storeCode],
      );
    }
    await client.query('DELETE FROM invoice_items WHERE invoice_id = $1', [invoiceId]);

    const { subtotal, items } = await lockAndPriceLines(client, storeCode, body.lines);
    const safeDiscount = Math.min(header.discount, subtotal);
    const total = subtotal - safeDiscount;

    const updateResult = await client.query(
      `UPDATE invoices SET
         customer_id = $1, customer_name = $2, customer_phone = $3,
         subtotal = $4, discount = $5, total = $6, template_id = $7
       WHERE id = $8 AND store_code = $9
       RETURNING ${INVOICE_COLUMNS}`,
      [
        header.customerId,
        header.customerName,
        header.customerPhone,
        subtotal,
        safeDiscount,
        total,
        header.templateId,
        invoiceId,
        storeCode,
      ],
    );
    if (updateResult.rowCount === 0) throw new HttpError(404, 'Bill not found');
    const invoice = updateResult.rows[0];
    await insertItemsAndReduceStock(client, storeCode, invoiceId, items);
    await client.query('COMMIT');
    return { invoice, items: itemsToJson(items) };
  } catch (error) {
    await client.query('ROLLBACK').catch(() => {});
    throw error;
  } finally {
    client.release();
  }
}

async function invoiceById(db, storeCode, invoiceId) {
  const invoiceResult = await db.query(
    `SELECT ${INVOICE_COLUMNS} FROM invoices WHERE id = $1 AND store_code = $2`,
    [invoiceId, storeCode],
  );
  if (invoiceResult.rowCount === 0) throw new HttpError(404, 'Bill not found');
  const itemsResult = await db.query(
    `SELECT ${ITEM_COLUMNS} FROM invoice_items
     WHERE invoice_id = $1 ORDER BY id`,
    [invoiceId],
  );
  return { invoice: invoiceResult.rows[0], items: itemsResult.rows };
}

async function recentInvoices(db, storeCode, limitParam) {
  const limit = Math.min(Math.max(toInt(limitParam) || 25, 1), 200);
  const result = await db.query(
    `SELECT ${INVOICE_COLUMNS} FROM invoices
     WHERE store_code = $1
     ORDER BY created_at DESC LIMIT $2`,
    [storeCode, limit],
  );
  return result.rows;
}

async function dashboardStats(db, storeCode) {
  const result = await db.query(
    `SELECT
      (SELECT COALESCE(SUM(stock), 0)::int FROM products WHERE store_code = $1) AS tablets,
      (SELECT COUNT(*)::int FROM invoices
        WHERE store_code = $1 AND created_at >= date_trunc('day', now())) AS today_bills,
      (SELECT COALESCE(SUM(total), 0) FROM invoices
        WHERE store_code = $1 AND created_at >= date_trunc('day', now())) AS today_sales,
      (SELECT COUNT(*)::int FROM invoices WHERE store_code = $1) AS total_bills,
      (SELECT COALESCE(SUM(total), 0) FROM invoices WHERE store_code = $1) AS total_earnings`,
    [storeCode],
  );
  return result.rows[0];
}

async function categorySales(db, storeCode) {
  const result = await db.query(
    `SELECT product_name, COALESCE(SUM(total), 0) AS total
     FROM invoice_items WHERE store_code = $1 GROUP BY product_name`,
    [storeCode],
  );
  const totals = new Map();
  for (const row of result.rows) {
    const category = categoryForProduct(row.product_name);
    totals.set(category, (totals.get(category) || 0) + Number(row.total || 0));
  }
  return [...totals.entries()]
    .map(([category, total]) => ({ category, total }))
    .filter((item) => item.total > 0)
    .sort((a, b) => b.total - a.total);
}

// ----------------------------------------------------------------- inward

async function importInward(db, storeCode, body) {
  const rows = Array.isArray(body.rows) ? body.rows : [];
  const errors = [];
  const valid = [];
  for (const row of rows) {
    if (row && row.error) {
      errors.push(`Row ${row.row_number ?? '?'}: ${row.error}`);
    } else if (row) {
      valid.push(row);
    }
  }
  let added = 0;
  let updated = 0;

  if (valid.length > 0) {
    const client = await db.connect();
    try {
      await client.query('BEGIN');
      for (const row of valid) {
        const name = str(row.name);
        const code = str(row.code);
        const batch = str(row.batch);
        const hsn = str(row.hsn);
        const gst = gstPercent(row.gst);
        const price = Number(row.price) || 0;
        const qty = toInt(row.qty);
        const expiry = row.expiry == null || row.expiry === '' ? null : String(row.expiry);
        if (!name) {
          errors.push(`Row ${row.row_number ?? '?'}: Tablet Name is empty`);
          continue;
        }
        if (Number.isNaN(gst)) {
          errors.push(`Row ${row.row_number ?? '?'}: GST % must be between 0 and 100`);
          continue;
        }

        let existing = null;
        if (code) {
          existing = await client.query(
            'SELECT id FROM products WHERE store_code = $1 AND lower(code) = lower($2) LIMIT 1',
            [storeCode, code],
          );
        }
        if (!existing || existing.rowCount === 0) {
          existing = await client.query(
            'SELECT id FROM products WHERE store_code = $1 AND lower(name) = lower($2) LIMIT 1',
            [storeCode, name],
          );
        }

        if (!existing || existing.rowCount === 0) {
          await client.query(
            `INSERT INTO products (store_code, name, code, batch, hsn, gst, price, stock, expiry)
             VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9)`,
            [storeCode, name, code, batch, hsn, gst ?? 0, price, qty, expiry],
          );
          added++;
        } else {
          const id = existing.rows[0].id;
          await client.query(
            `UPDATE products SET
               code = CASE WHEN $3::text = '' THEN code ELSE $3::text END,
               batch = CASE WHEN $4::text = '' THEN batch ELSE $4::text END,
               hsn = CASE WHEN $5::text = '' THEN hsn ELSE $5::text END,
               gst = COALESCE($6::numeric, gst),
               price = CASE WHEN $7::float8 > 0 THEN $7::float8 ELSE price END,
               stock = stock + $8::int,
               expiry = COALESCE($9::text, expiry),
               updated_at = now()
             WHERE id = $1 AND store_code = $2`,
            [id, storeCode, code, batch, hsn, gst, price, qty, expiry],
          );
          updated++;
        }
      }
      await client.query('COMMIT');
    } catch (error) {
      await client.query('ROLLBACK').catch(() => {});
      throw error;
    } finally {
      client.release();
    }
  }
  return { added, updated, errors };
}

// ----------------------------------------------------------------- router

exports.handler = async (event, context) => {
  if (context && typeof context === 'object') {
    context.callbackWaitsForEmptyEventLoop = false;
  }
  const method = (event.httpMethod || 'GET').toUpperCase();
  if (method === 'OPTIONS') return respond(204, null);

  try {
    const path = normalizePath(event.path);
    const segments = path
      .split('/')
      .filter(Boolean)
      .map((part) => decodeURIComponent(part));
    const query = event.queryStringParameters || {};

    if (method === 'GET' && segments.length === 1 && segments[0] === 'health') {
      await ensureSchema();
      const dbInfo = await getPool().query('SELECT current_database() AS name');
      return respond(200, {
        ok: true,
        database: dbInfo.rows[0].name,
        mail: mailMode() || 'not-configured',
      });
    }

    await ensureSchema();
    const db = getPool();

    // ---------------------------------------------------------------- auth
    if (segments[0] === 'auth') {
      if (method === 'POST' && segments.length === 2) {
        const body = parseBody(event);
        switch (segments[1]) {
          case 'register':
            return respond(201, await registerStore(db, body));
          case 'login':
            return respond(200, await loginStore(db, body));
          case 'verify-otp':
            return respond(200, await verifyOtp(db, body));
          case 'resend-otp':
            return respond(200, await resendOtp(db, body));
          case 'forgot-password':
            return respond(200, await forgotPassword(db, body));
          case 'reset-password':
            return respond(200, await resetPassword(db, body));
          case 'logout':
            return respond(200, await logoutStore(db, event));
          default:
            break;
        }
      }
      if (method === 'GET' && segments.length === 2 && segments[1] === 'me') {
        const store = await requireStore(db, event);
        return respond(200, storeProfile(store));
      }
      throw new HttpError(404, `No API route for ${method} ${path}`);
    }

    // Everything below belongs to one store and needs a valid session.
    const store = await requireStore(db, event);
    const storeCode = store.store_code;

    if (segments[0] === 'products') {
      if (method === 'GET' && segments.length === 1) {
        return respond(200, await listProducts(db, storeCode, query.search));
      }
      if (method === 'POST' && segments.length === 1) {
        return respond(201, await saveProduct(db, storeCode, null, parseBody(event)));
      }
      if (method === 'PUT' && segments.length === 2) {
        const id = toId(segments[1]);
        return respond(200, await saveProduct(db, storeCode, id, parseBody(event)));
      }
      if (method === 'DELETE' && segments.length === 2) {
        const id = toId(segments[1]);
        await deleteProduct(db, storeCode, id);
        return respond(200, { ok: true });
      }
    }

    if (segments[0] === 'customers') {
      if (method === 'GET' && segments.length === 1) {
        const result = await db.query(
          `SELECT ${CUSTOMER_COLUMNS} FROM customers WHERE store_code = $1 ORDER BY name`,
          [storeCode],
        );
        return respond(200, result.rows);
      }
      if (method === 'GET' && segments.length === 2 && segments[1] === 'by-phone') {
        const phone = str(query.phone);
        if (!phone) return respond(200, null);
        const result = await db.query(
          `SELECT ${CUSTOMER_COLUMNS} FROM customers
           WHERE store_code = $1 AND phone = $2 ORDER BY id DESC LIMIT 1`,
          [storeCode, phone],
        );
        return respond(200, result.rows[0] ?? null);
      }
      if (method === 'POST' && segments.length === 1) {
        return respond(201, await saveCustomer(db, storeCode, null, parseBody(event)));
      }
      if (method === 'PUT' && segments.length === 2) {
        const id = toId(segments[1]);
        return respond(200, await saveCustomer(db, storeCode, id, parseBody(event)));
      }
      if (method === 'DELETE' && segments.length === 2) {
        const id = toId(segments[1]);
        const result = await db.query(
          'DELETE FROM customers WHERE id = $1 AND store_code = $2',
          [id, storeCode],
        );
        if (result.rowCount === 0) throw new HttpError(404, 'Customer not found');
        return respond(200, { ok: true });
      }
    }

    if (segments[0] === 'templates') {
      if (method === 'GET' && segments.length === 1) {
        const result = await db.query(
          `SELECT ${TEMPLATE_COLUMNS} FROM bill_templates WHERE store_code = $1 ORDER BY id`,
          [storeCode],
        );
        return respond(200, result.rows);
      }
      if (method === 'POST' && segments.length === 1) {
        return respond(201, await saveTemplate(db, storeCode, null, parseBody(event)));
      }
      if (method === 'PUT' && segments.length === 2) {
        const id = toId(segments[1]);
        return respond(200, await saveTemplate(db, storeCode, id, parseBody(event)));
      }
      if (method === 'DELETE' && segments.length === 2) {
        const id = toId(segments[1]);
        const result = await db.query(
          'DELETE FROM bill_templates WHERE id = $1 AND store_code = $2',
          [id, storeCode],
        );
        if (result.rowCount === 0) throw new HttpError(404, 'Template not found');
        return respond(200, { ok: true });
      }
    }

    if (segments[0] === 'invoices') {
      if (method === 'GET' && segments.length === 2 && segments[1] === 'recent') {
        return respond(200, await recentInvoices(db, storeCode, query.limit));
      }
      if (method === 'GET' && segments.length === 2) {
        const id = toId(segments[1]);
        return respond(200, await invoiceById(db, storeCode, id));
      }
      if (method === 'POST' && segments.length === 1) {
        return respond(201, await createInvoice(db, storeCode, parseBody(event)));
      }
      if (method === 'PUT' && segments.length === 2) {
        const id = toId(segments[1]);
        return respond(200, await updateInvoice(db, storeCode, id, parseBody(event)));
      }
    }

    if (segments[0] === 'stats' && method === 'GET') {
      if (segments.length === 1) {
        return respond(200, await dashboardStats(db, storeCode));
      }
      if (segments.length === 2 && segments[1] === 'categories') {
        return respond(200, await categorySales(db, storeCode));
      }
    }

    if (
      segments[0] === 'inward' &&
      segments[1] === 'import' &&
      method === 'POST' &&
      segments.length === 2
    ) {
      return respond(200, await importInward(db, storeCode, parseBody(event)));
    }

    throw new HttpError(404, `No API route for ${method} ${path}`);
  } catch (error) {
    const status = error instanceof HttpError ? error.status : 500;
    if (status >= 500) console.error(error);
    const payload = { error: error.message || 'Server error' };
    if (error instanceof HttpError) {
      if (error.code) payload.code = error.code;
      if (error.extra && typeof error.extra === 'object') Object.assign(payload, error.extra);
    }
    return respond(status, payload);
  }
};
