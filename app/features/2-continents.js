// Requirement 2: number of supercomputers per continent in a selected list, in descending order.
const { query } = require('../db');
const { lists, choose } = require('../lookups');

module.exports = {
  slug: 'continents',
  title: 'Systems per continent',
  description: 'Select a list and see how many supercomputers each continent has.',

  async load(q) {
    const listOptions = await lists();
    const list = choose(listOptions, q.list);
    // The LEFT JOINs keep continents without any system in this list (they get the value 0).
    const rows = await query(
      `SELECT n.name AS continent, COUNT(k.system_id) AS systems
       FROM continent n
       LEFT JOIN country       c ON c.continent_id = n.continent_id
       LEFT JOIN site          t ON t.country_id   = c.country_id
       LEFT JOIN supercomputer s ON s.site_id      = t.site_id
       LEFT JOIN ranking       k ON k.system_id    = s.system_id AND k.list_id = ?
       GROUP BY n.continent_id, n.name
       ORDER BY systems DESC, n.name`,
      [list?.id ?? null]);
    return { listOptions, list, rows };
  },
};