const snowflake = require('snowflake-sdk');

let connection = null;

const CONNECTION_ERRORS = new Set([
  'ECONNRESET', 'ECONNREFUSED', 'ETIMEDOUT', 'EPIPE',
  '390114', // session token expired
  '390100', // connection lost
]);

function isConnectionError(err) {
  if (!err) return false;
  const code = String(err.code || err.sqlState || '');
  const msg  = String(err.message || '').toLowerCase();
  return CONNECTION_ERRORS.has(code) ||
    msg.includes('connection') ||
    msg.includes('session') ||
    msg.includes('network');
}

function createConnection() {
  return snowflake.createConnection({
    account:               process.env.SNOWFLAKE_ACCOUNT,
    username:              process.env.SNOWFLAKE_USER,
    password:              process.env.SNOWFLAKE_PASSWORD,
    warehouse:             process.env.SNOWFLAKE_WAREHOUSE,
    database:              process.env.SNOWFLAKE_DATABASE || 'GCC_ODYSSEY',
    schema:                process.env.SNOWFLAKE_SCHEMA   || 'GOLD',
    role:                  process.env.SNOWFLAKE_ROLE     || 'SYSADMIN',
    clientSessionKeepAlive: true,
  });
}

async function connect() {
  if (connection) return connection;

  const conn = createConnection();

  return new Promise((resolve, reject) => {
    conn.connect((err, c) => {
      if (err) {
        console.error('[Snowflake] Connection failed:', err.message);
        connection = null;
        return reject(err);
      }
      console.log('[Snowflake] Connected successfully');
      connection = c;
      resolve(c);
    });
  });
}

async function query(sqlText, binds = []) {
  const conn = await connect();

  return new Promise((resolve, reject) => {
    conn.execute({
      sqlText,
      binds,
      complete: (err, stmt, rows) => {
        if (err) {
          console.error('[Snowflake] Query failed:', err.message);
          if (isConnectionError(err)) {
            connection = null; // force reconnect on next call
          }
          return reject(err);
        }
        resolve(rows || []);
      },
    });
  });
}

module.exports = { query };
