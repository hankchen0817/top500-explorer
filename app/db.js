// Data access: one shared connection pool for the whole application.
const mysql = require('mysql2/promise');

const pool = mysql.createPool({
  host: process.env.DB_HOST || '127.0.0.1',
  port: Number(process.env.DB_PORT || 3306),
  user: process.env.DB_USER || 'top500',
  password: process.env.DB_PASSWORD || 'top500',
  database: process.env.DB_NAME || 'top500',
  connectionLimit: 10,
  allowPublicKeyRetrieval: true, // needed for MySQL 8 logins without TLS; the database is only reachable inside the Docker network
  decimalNumbers: true, // return DECIMAL and AVG() as numbers instead of strings
});

// Run a prepared statement. User input is only ever passed through `params`, never put into the SQL text.
async function query(sql, params = []) {
  const [rows] = await pool.execute(sql, params);
  return rows;
}

module.exports = { pool, query };