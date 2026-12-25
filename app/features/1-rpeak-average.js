// Requirement 1: ordered average Rpeak for different regions and different lists.
const { query } = require('../db');
const { lists, regions, choose } = require('../lookups');

module.exports = {
  slug: 'rpeak-average',
  title: 'Average Rpeak',
  description: 'Average Rpeak for every region and list, in order.',

  async load(q) {
    const [listOptions, regionOptions] = await Promise.all([lists(), regions()]);
    const list = choose(listOptions, q.list, null); // null = all lists
    const region = choose(regionOptions, q.region, null); // null = all regions
    const order = q.order === 'asc' ? 'asc' : 'desc'; // only these two values can reach the SQL text

    const rows = await query(
      `SELECT r.name AS region, l.list_id, l.year, l.month,
              COUNT(*) AS systems, AVG(k.rpeak) AS avg_rpeak
       FROM ranking k
       JOIN top500_list   l ON l.list_id    = k.list_id
       JOIN supercomputer s ON s.system_id  = k.system_id
       JOIN site          t ON t.site_id    = s.site_id
       JOIN country       c ON c.country_id = t.country_id
       JOIN region        r ON r.region_id  = c.region_id
       WHERE (? IS NULL OR l.list_id = ?) AND (? IS NULL OR r.region_id = ?)
       GROUP BY r.region_id, r.name, l.list_id, l.year, l.month
       ORDER BY avg_rpeak ${order}, l.list_id, r.name`,
      [list?.id ?? null, list?.id ?? null, region?.id ?? null, region?.id ?? null]);

    return { listOptions, regionOptions, list, region, order, rows };
  },
};