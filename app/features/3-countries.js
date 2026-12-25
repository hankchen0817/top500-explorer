// Requirement 3: countries of a selected continent.
const { query } = require('../db');
const { continents, choose } = require('../lookups');

module.exports = {
  slug: 'countries',
  title: 'Countries of a continent',
  description: 'Select a continent and see its countries.',

  async load(q) {
    const continentOptions = await continents();
    const continent = choose(continentOptions, q.continent);
    const rows = await query(
      `SELECT c.country_id, c.name AS country, r.name AS region
       FROM country c
       JOIN region r ON r.region_id = c.region_id
       WHERE c.continent_id = ?
       ORDER BY c.name`,
      [continent?.id ?? null]);
    return { continentOptions, continent, rows };
  },
};