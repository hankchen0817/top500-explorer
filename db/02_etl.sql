-- 02_etl.sql : extract data.tsv into a staging area, transform it, and load the normalized tables

-- ---------- EXTRACT ----------

-- Create a separate staging database, so the application database only contains normalized tables.
CREATE DATABASE IF NOT EXISTS staging CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci;

-- Create the staging table with the 17 columns of the file. Everything is text, so no value is lost while loading.
CREATE TABLE staging.raw_top500 (
  list_id      VARCHAR(20),
  year         VARCHAR(20),
  month        VARCHAR(20),
  position     VARCHAR(20),
  system_id    VARCHAR(20),
  manufacturer VARCHAR(255),
  computer     VARCHAR(1000),
  rmax         VARCHAR(50),
  rpeak        VARCHAR(50),
  country      VARCHAR(255),
  year_appear  VARCHAR(20),
  total_cores  VARCHAR(20),
  segment      VARCHAR(100),
  site_id      VARCHAR(20),
  site         VARCHAR(500),
  region       VARCHAR(255),
  continent    VARCHAR(255)
);

-- Extract: read the tab-separated file into the staging table and skip the header line.
LOAD DATA INFILE '/import/data.tsv'
INTO TABLE staging.raw_top500
CHARACTER SET utf8mb4
FIELDS TERMINATED BY '\t' ESCAPED BY ''
LINES TERMINATED BY '\n'
IGNORE 1 LINES;

-- ---------- TRANSFORM ----------

-- Remove invisible zero-width characters and turn non-breaking spaces and carriage returns into normal spaces.
UPDATE staging.raw_top500 SET
  manufacturer = REGEXP_REPLACE(REGEXP_REPLACE(manufacturer, '[\\x{200B}-\\x{200F}\\x{2060}\\x{FEFF}]', ''), '[\\x{00A0}\\r]', ' '),
  computer     = REGEXP_REPLACE(REGEXP_REPLACE(computer,     '[\\x{200B}-\\x{200F}\\x{2060}\\x{FEFF}]', ''), '[\\x{00A0}\\r]', ' '),
  site         = REGEXP_REPLACE(REGEXP_REPLACE(site,         '[\\x{200B}-\\x{200F}\\x{2060}\\x{FEFF}]', ''), '[\\x{00A0}\\r]', ' '),
  continent    = REPLACE(continent, '\r', '');

-- Remove leading and trailing spaces (e.g. " IT Service Provider").
UPDATE staging.raw_top500 SET
  manufacturer = TRIM(manufacturer),
  computer     = TRIM(computer),
  country      = TRIM(country),
  segment      = TRIM(segment),
  site         = TRIM(site),
  region       = TRIM(region),
  continent    = TRIM(continent);

-- Decode CSV-style quoting in site names: "JSC ""X""" becomes JSC "X". Names with ordinary quotes are not touched.
UPDATE staging.raw_top500
SET site = REPLACE(SUBSTRING(site, 2, CHAR_LENGTH(site) - 2), '""', '"')
WHERE site REGEXP '^"([^"]|"")*"$';

-- Decode CSV-style quoting in computer descriptions in the same way.
UPDATE staging.raw_top500
SET computer = REPLACE(SUBSTRING(computer, 2, CHAR_LENGTH(computer) - 2), '""', '"')
WHERE computer REGEXP '^"([^"]|"")*"$';

-- Unify region names: some rows (Taiwan) lack the suffix "(UN SDG)" and would otherwise become a separate region.
UPDATE staging.raw_top500
SET region = CONCAT(region, ' (UN SDG)')
WHERE region NOT LIKE '%(UN SDG)';

-- Create a lookup table for the numeric segment codes that older lists use instead of names.
CREATE TABLE staging.segment_code (
  code VARCHAR(10) PRIMARY KEY,
  name VARCHAR(50) NOT NULL
);

-- Fill the lookup table (the codes are the TOP500 segments in alphabetical order).
INSERT INTO staging.segment_code (code, name) VALUES
  ('1', 'Academic'), ('2', 'Classified'), ('3', 'Government'), ('4', 'Industry'),
  ('5', 'Others'), ('6', 'Research'), ('7', 'Vendor');

-- Replace the numeric segment codes by their names.
UPDATE staging.raw_top500 r
JOIN staging.segment_code c ON c.code = r.segment
SET r.segment = c.name;

-- Create a lookup table for countries that are spelled differently in different lists.
CREATE TABLE staging.country_alias (
  alias VARCHAR(100) PRIMARY KEY,
  name  VARCHAR(100) NOT NULL
);

-- Fill the lookup table with the old spelling and the spelling used by the newer lists.
INSERT INTO staging.country_alias (alias, name) VALUES
  ('Korea, South', 'South Korea'), ('Czech Republic', 'Czechia');

-- Replace the alternative country names, so each country exists only once.
UPDATE staging.raw_top500 r
JOIN staging.country_alias a ON a.alias = r.country
SET r.country = a.name;

-- ---------- LOAD ----------

-- Load the distinct continents.
INSERT INTO top500.continent (name)
SELECT DISTINCT continent FROM staging.raw_top500 ORDER BY continent;

-- Load the distinct regions.
INSERT INTO top500.region (name)
SELECT DISTINCT region FROM staging.raw_top500 ORDER BY region;

-- Load each country once, with the region and continent from its most recent list.
INSERT INTO top500.country (name, region_id, continent_id)
SELECT s.country, r.region_id, c.continent_id
FROM (
  SELECT country, region, continent,
         ROW_NUMBER() OVER (PARTITION BY country ORDER BY year + 0 DESC, month + 0 DESC, position + 0) AS rn
  FROM staging.raw_top500
) s
JOIN top500.region    r ON r.name = s.region
JOIN top500.continent c ON c.name = s.continent
WHERE s.rn = 1
ORDER BY s.country;

-- Load each site once, with its most recent name.
INSERT INTO top500.site (site_id, name, country_id)
SELECT s.site_id, s.site, c.country_id
FROM (
  SELECT site_id, site, country,
         ROW_NUMBER() OVER (PARTITION BY site_id ORDER BY year + 0 DESC, month + 0 DESC, position + 0) AS rn
  FROM staging.raw_top500
) s
JOIN top500.country c ON c.name = s.country
WHERE s.rn = 1;

-- Load each supercomputer once, with its most recent site.
INSERT INTO top500.supercomputer (system_id, site_id)
SELECT s.system_id, s.site_id
FROM (
  SELECT system_id, site_id,
         ROW_NUMBER() OVER (PARTITION BY system_id ORDER BY year + 0 DESC, month + 0 DESC, position + 0) AS rn
  FROM staging.raw_top500
) s
WHERE s.rn = 1;

-- Load the manufacturers. The case-insensitive grouping merges spellings such as "Dell EMC" and "DELL EMC".
INSERT INTO top500.manufacturer (name)
SELECT MIN(manufacturer) FROM staging.raw_top500 GROUP BY manufacturer ORDER BY manufacturer;

-- Load the distinct market segments.
INSERT INTO top500.segment (name)
SELECT DISTINCT segment FROM staging.raw_top500 ORDER BY segment;

-- Load the lists with their year and month.
INSERT INTO top500.top500_list (list_id, year, month)
SELECT DISTINCT list_id, year, month FROM staging.raw_top500;

-- Load every position of every list and convert the measurements from text to numbers (empty text becomes NULL).
INSERT INTO top500.ranking
  (list_id, position, system_id, manufacturer_id, segment_id, computer, year_appear, total_cores, rmax, rpeak)
SELECT s.list_id, s.position, s.system_id, m.manufacturer_id, g.segment_id, s.computer,
       NULLIF(s.year_appear, ''), NULLIF(s.total_cores, ''), NULLIF(s.rmax, ''), NULLIF(s.rpeak, '')
FROM staging.raw_top500 s
JOIN top500.manufacturer m ON m.name = s.manufacturer
JOIN top500.segment      g ON g.name = s.segment;