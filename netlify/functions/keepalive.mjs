import { Pool } from 'pg';

let pool = null;

function getPool() {
  if (pool) return pool;
  const connectionString = process.env.DATABASE_URL;
  if (!connectionString) throw new Error('DATABASE_URL is not set');
  const url = new URL(connectionString);
  url.searchParams.delete('sslmode');
  pool = new Pool({
    connectionString: url.toString(),
    ssl: { rejectUnauthorized: false },
    max: 1,
    idleTimeoutMillis: 10000,
    connectionTimeoutMillis: 15000,
  });
  pool.on('error', (error) => {
    console.error('Keep-alive pool error:', error.message);
  });
  return pool;
}

// Runs every 6 hours. A small query keeps the free Aiven Postgres service
// active so it is not powered off for inactivity.
export default async () => {
  try {
    await getPool().query('SELECT 1');
    console.log('Database keep-alive ok at', new Date().toISOString());
    return new Response(JSON.stringify({ ok: true }), {
      headers: { 'content-type': 'application/json' },
    });
  } catch (error) {
    console.error('Database keep-alive failed:', error.message);
    return new Response(JSON.stringify({ ok: false, error: error.message }), {
      status: 500,
      headers: { 'content-type': 'application/json' },
    });
  }
};

export const config = {
  schedule: '0 */6 * * *',
};
