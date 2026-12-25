-- 03_verify.sql : check the result of the ETL (the output appears in the log of the db container)

-- Row counts: the source file and the ranking table must contain the same number of rows.
SELECT 'rows in file' AS check_name, COUNT(*) AS result FROM staging.raw_top500
UNION ALL
SELECT 'rows in ranking', COUNT(*) FROM top500.ranking;

-- Rules that the queries of the application rely on: every violation count must be 0.
SELECT 'countries with several regions or continents' AS check_name, COUNT(*) AS violations
FROM (SELECT country FROM staging.raw_top500 GROUP BY country
      HAVING COUNT(DISTINCT region) > 1 OR COUNT(DISTINCT continent) > 1) t
UNION ALL
SELECT 'sites in several countries', COUNT(*)
FROM (SELECT site_id FROM staging.raw_top500 GROUP BY site_id HAVING COUNT(DISTINCT country) > 1) t
UNION ALL
SELECT 'systems in several countries', COUNT(*)
FROM (SELECT system_id FROM staging.raw_top500 GROUP BY system_id HAVING COUNT(DISTINCT country) > 1) t;

-- Corrections made by the publisher of the lists. The ETL keeps the most recent value (expected: 15 and 5).
SELECT 'sites that were renamed' AS check_name, COUNT(*) AS corrections
FROM (SELECT site_id FROM staging.raw_top500 GROUP BY site_id HAVING COUNT(DISTINCT site) > 1) t
UNION ALL
SELECT 'systems assigned to another site', COUNT(*)
FROM (SELECT system_id FROM staging.raw_top500 GROUP BY system_id HAVING COUNT(DISTINCT site_id) > 1) t;

-- Lists that do not contain exactly 500 systems (expected: no rows).
SELECT list_id, COUNT(*) AS systems FROM top500.ranking GROUP BY list_id HAVING COUNT(*) <> 500;