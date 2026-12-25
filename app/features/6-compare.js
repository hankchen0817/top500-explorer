// Additional feature: compare the development of up to four countries over all lists in a line chart.
const { query } = require('../db');
const { countries, choose } = require('../lookups');

const metrics = [
  { id: 'systems', name: 'Number of systems', column: 'systems', digits: 0, unit: 'systems' },
  { id: 'rpeak', name: 'Total Rpeak (PFlop/s)', column: 'rpeak_pflops', digits: 1, unit: 'PFlop/s' },
  { id: 'share', name: 'Share of the total Rpeak of the list (%)', column: 'rpeak_share', digits: 1, unit: '%' },
];
const defaultCountries = ['United States', 'China', 'Japan', 'Taiwan'];

// Drawing area of the SVG in pixels.
const box = { width: 860, height: 360, left: 64, right: 130, top: 16, bottom: 36 };

// Smallest "round" step (1, 2 or 5 times a power of ten) that needs at most five grid lines.
function niceStep(max) {
  const rough = max / 5;
  const power = 10 ** Math.floor(Math.log10(rough));
  return [1, 2, 5, 10].map((f) => f * power).find((s) => s >= rough);
}

function buildChart(series, labels) {
  const max = Math.max(...series.flatMap((s) => s.values));
  const step = max > 0 ? niceStep(max) : 1;
  const top = Math.max(step, Math.ceil(max / step - 1e-9) * step);
  const right = box.width - box.right;
  const bottom = box.height - box.bottom;
  const x = (i) => box.left + (labels.length > 1 ? i / (labels.length - 1) : 0) * (right - box.left);
  const y = (v) => bottom - (v / top) * (bottom - box.top);

  // Labels at the line ends: move them apart so that they never overlap.
  const ends = series.map((s) => ({ s, y: y(s.values.at(-1)) })).sort((a, b) => a.y - b.y);
  ends.forEach((e, i) => { if (i > 0) e.y = Math.max(e.y, ends[i - 1].y + 16); });
  const overflow = ends.length ? Math.max(0, ends.at(-1).y - bottom) : 0;
  for (let i = ends.length - 1, limit = bottom; overflow && i >= 0; i -= 1) {
    ends[i].y = Math.min(ends[i].y, limit);
    limit = ends[i].y - 16;
  }

  return {
    ...box,
    plotRight: right,
    plotBottom: bottom,
    ticks: Array.from({ length: Math.round(top / step) + 1 }, (_, i) => ({ value: i * step, y: y(i * step) })),
    tickDigits: step < 1 ? Math.ceil(-Math.log10(step)) : 0,
    xLabels: labels.map((text, i) => ({ text, x: x(i) }))
      .filter((_, i) => (labels.length - 1 - i) % Math.ceil(labels.length / 9) === 0),
    lines: series.map((s) => ({
      ...s,
      points: s.values.map((value, i) => ({ x: x(i), y: y(value), value, label: labels[i] })),
      labelY: ends.find((e) => e.s === s).y,
    })),
  };
}

module.exports = {
  slug: 'compare',
  title: 'Compare countries',
  description: 'Compare how up to four countries developed over all lists.',

  async load(q) {
    const countryOptions = await countries();
    const metric = choose(metrics, q.metric);

    // Four slots. A country keeps the color of its slot when another slot changes.
    const slots = defaultCountries.map((name, i) => {
      const value = q[`c${i + 1}`];
      if (value === '') return null; // "none" was selected
      return choose(countryOptions, value, countryOptions.find((c) => c.name === name) ?? null);
    });
    const selected = slots.map((c, i) => ({ country: c, slot: i + 1 }))
      .filter((s, i, all) => s.country && all.findIndex((o) => o.country?.id === s.country.id) === i);

    // One row per list and country, also when a country has no system in a list.
    const rows = selected.length === 0 ? [] : await query(
      `SELECT l.list_id, CONCAT(l.year, '-', LPAD(l.month, 2, '0')) AS label, c.country_id,
              COUNT(e.system_id)                         AS systems,
              COALESCE(SUM(e.rpeak), 0) / 1000000        AS rpeak_pflops,
              COALESCE(SUM(e.rpeak), 0) / a.total * 100  AS rpeak_share
       FROM top500_list l
       CROSS JOIN country c
       JOIN (SELECT list_id, SUM(rpeak) AS total FROM ranking GROUP BY list_id) a ON a.list_id = l.list_id
       LEFT JOIN (SELECT k.list_id, k.system_id, k.rpeak, t.country_id
                  FROM ranking k
                  JOIN supercomputer s ON s.system_id = k.system_id
                  JOIN site          t ON t.site_id   = s.site_id) e
              ON e.list_id = l.list_id AND e.country_id = c.country_id
       WHERE c.country_id IN (${selected.map(() => '?').join(', ')})
       GROUP BY l.list_id, l.year, l.month, c.country_id, a.total
       ORDER BY l.year, l.month`,
      selected.map((s) => s.country.id));

    const labels = [...new Set(rows.map((r) => r.label))];
    const series = selected.map((s) => ({
      name: s.country.name,
      slot: s.slot,
      values: rows.filter((r) => r.country_id === s.country.id).map((r) => Number(r[metric.column])),
    }));
    return {
      metrics, metric, countryOptions, slots, labels, series,
      chart: labels.length ? buildChart(series, labels) : null,
    };
  },
};