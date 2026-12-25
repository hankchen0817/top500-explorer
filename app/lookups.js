// Options for the select boxes, shared by several features.
const { query } = require('./db');

const lists = () => query(
  `SELECT list_id AS id, CONCAT('List ', list_id, ' (', year, '-', LPAD(month, 2, '0'), ')') AS name
   FROM top500_list ORDER BY year DESC, month DESC`);

const regions = () => query('SELECT region_id AS id, name FROM region ORDER BY name');
const continents = () => query('SELECT continent_id AS id, name FROM continent ORDER BY name');
const countries = () => query('SELECT country_id AS id, name FROM country ORDER BY name');

// Return the option the user selected, or the default one if nothing was selected.
// An id that does not exist results in "400 Bad Request".
function choose(options, value, fallback = options[0]) {
  if (value === undefined || value === '') return fallback;
  const option = options.find((o) => String(o.id) === String(value));
  if (!option) throw Object.assign(new Error('The selected option does not exist.'), { status: 400 });
  return option;
}

module.exports = { lists, regions, continents, countries, choose };