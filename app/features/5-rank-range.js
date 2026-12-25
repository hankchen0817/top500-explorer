// Requirement 5: computers of a list whose rank is between a minimum and a maximum.
const { query } = require('../db');
const { lists, choose } = require('../lookups');

const isRank = (text) => /^\d{1,3}$/.test(text) && Number(text) >= 1 && Number(text) <= 500;

module.exports = {
  slug: 'rank-range',
  title: 'Search by rank',
  description: 'Select a list and find the computers in a range of ranks.',

  async load(q) {
    const listOptions = await lists();
    const list = choose(listOptions, q.list);
    const min = String(q.min ?? '1').trim();
    const max = String(q.max ?? '10').trim();

    let error = null;
    if (!isRank(min) || !isRank(max)) error = 'Enter whole numbers between 1 and 500.';
    else if (Number(min) > Number(max)) error = 'The minimum rank must not be greater than the maximum rank.';

    const rows = error ? [] : await query(
      `SELECT k.position, k.computer, m.name AS manufacturer, t.name AS site, c.name AS country,
              k.total_cores, k.rmax, k.rpeak
       FROM ranking k
       JOIN manufacturer  m ON m.manufacturer_id = k.manufacturer_id
       JOIN supercomputer s ON s.system_id       = k.system_id
       JOIN site          t ON t.site_id         = s.site_id
       JOIN country       c ON c.country_id      = t.country_id
       WHERE k.list_id = ? AND k.position BETWEEN ? AND ?
       ORDER BY k.position`,
      [list?.id ?? null, Number(min), Number(max)]);
    return { listOptions, list, min, max, error, rows };
  },
};