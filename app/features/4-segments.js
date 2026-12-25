// Requirement 4: market segments of a country in a list with their total cores, in order.
const { query } = require('../db');
const { lists, countries, choose } = require('../lookups');

module.exports = {
  slug: 'segments',
  title: 'Cores per segment',
  description: 'Select a country and a list and see the total cores of each market segment.',

  async load(q) {
    const [listOptions, countryOptions] = await Promise.all([lists(), countries()]);
    const list = choose(listOptions, q.list);
    const country = choose(countryOptions, q.country);
    const rows = await query(
      `SELECT g.name AS segment, COUNT(*) AS systems, SUM(k.total_cores) AS total_cores
       FROM ranking k
       JOIN segment       g ON g.segment_id = k.segment_id
       JOIN supercomputer s ON s.system_id  = k.system_id
       JOIN site          t ON t.site_id    = s.site_id
       WHERE t.country_id = ? AND k.list_id = ?
       GROUP BY g.segment_id, g.name
       ORDER BY total_cores DESC, g.name`,
      [country?.id ?? null, list?.id ?? null]);
    return { listOptions, countryOptions, list, country, rows };
  },
};