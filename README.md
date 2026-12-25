# TOP500 Explorer

Final exam project: a three-tier web application for exploring the 500 fastest supercomputers in the world.

## Run

```bash
git clone https://github.com/hankchen0817/top500-explorer.git
cd top500-explorer
docker compose up
```

Then open <http://localhost:3000>. On the first start MySQL creates the tables and imports the data, so the application needs a moment before it is ready.
## ER model

Physical data model in third normal form. The many-to-many relationship between lists and supercomputers is resolved by `ranking`.

```mermaid
erDiagram
    continent     ||--o{ country       : "contains"
    region        ||--o{ country       : "groups"
    country       ||--o{ site          : "has"
    site          ||--o{ supercomputer : "hosts"
    supercomputer ||--o{ ranking       : "appears in"
    top500_list   ||--o{ ranking       : "consists of"
    manufacturer  ||--o{ ranking       : "is named in"
    segment       ||--o{ ranking       : "classifies"

    continent {
        SMALLINT continent_id PK
        VARCHAR name UK
    }
    region {
        SMALLINT region_id PK
        VARCHAR name UK
    }
    country {
        SMALLINT country_id PK
        VARCHAR name UK
        SMALLINT region_id FK
        SMALLINT continent_id FK
    }
    site {
        INT site_id PK "SiteID"
        VARCHAR name
        SMALLINT country_id FK
    }
    supercomputer {
        INT system_id PK "SystemID"
        INT site_id FK
    }
    manufacturer {
        SMALLINT manufacturer_id PK
        VARCHAR name UK
    }
    segment {
        TINYINT segment_id PK
        VARCHAR name UK
    }
    top500_list {
        SMALLINT list_id PK "List"
        SMALLINT year UK "unique together with month"
        TINYINT month UK
    }
    ranking {
        SMALLINT list_id PK, FK
        SMALLINT position PK "Rank"
        INT system_id FK "unique within a list"
        SMALLINT manufacturer_id FK
        TINYINT segment_id FK
        VARCHAR computer
        SMALLINT year_appear
        INT total_cores
        DECIMAL rmax
        DECIMAL rpeak
    }
```

### Normalization

- **1NF:** every column holds one atomic value and every table has a primary key.
- **2NF:** only `ranking` has a composite key (`list_id`, `position`). All its other columns depend on the whole key. Year and month depend only on the list, so they are in `top500_list`.
- **3NF:** no column depends on another non-key column. The chain system → site → country → region / continent is split into separate tables.
- **Region does not determine continent:** "Europe and Northern America" covers two continents, so `country` references both tables directly.
- **Manufacturer, segment, description, cores and first year are in `ranking`, not in `supercomputer`.** They change for the same SystemID between lists. For example, systems by Bull are later listed under Atos.
- **Site names and the site of a system use the most recent value.** In the file, 15 sites were renamed (e.g. STJU to Shanghai Jiao Tong University) and 5 systems were assigned to another site. These are corrections of the same fact, and the country never changes, so no result of the application is affected.

## SQL: tables and ETL

Docker Compose runs these files automatically on the first start, in this order. Every statement has a comment that explains it.

What the transformation corrects:

| Problem in the file | Solution |
|---|---|
| The oldest lists (from list 60) store the segment as a number | Replace the number by the name |
| `Korea, South` / `South Korea` and `Czech Republic` / `Czechia` | Use the newer name |
| The region of Taiwan lacks `(UN SDG)` | Add the suffix |
| `Dell EMC` / `DELL EMC` | Merge with a case-insensitive comparison |
| Surrounding spaces and invisible characters | Remove them |
| Rmax and Rpeak are labelled TFlop/s, but the values are GFlop/s | Keep the values and show the correct unit |
### db/01_schema.sql

```sql
-- 01_schema.sql : create the 3NF database described by the ER model in README.md

-- Create the application database (Docker has already created it; IF NOT EXISTS makes the script reusable).
CREATE DATABASE IF NOT EXISTS top500 CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci;

-- Select the application database for all following statements.
USE top500;

-- Continents, e.g. Asia. Each name is stored exactly once.
CREATE TABLE continent (
  continent_id SMALLINT UNSIGNED NOT NULL AUTO_INCREMENT,
  name         VARCHAR(50)       NOT NULL,
  PRIMARY KEY (continent_id),
  UNIQUE KEY uq_continent_name (name)
);

-- UN SDG regions. A region can span two continents (Europe and Northern America), so region does NOT determine continent.
CREATE TABLE region (
  region_id SMALLINT UNSIGNED NOT NULL AUTO_INCREMENT,
  name      VARCHAR(100)      NOT NULL,
  PRIMARY KEY (region_id),
  UNIQUE KEY uq_region_name (name)
);

-- Countries. Region and continent both depend directly on the country, so both foreign keys belong here.
CREATE TABLE country (
  country_id   SMALLINT UNSIGNED NOT NULL AUTO_INCREMENT,
  name         VARCHAR(100)      NOT NULL,
  region_id    SMALLINT UNSIGNED NOT NULL,
  continent_id SMALLINT UNSIGNED NOT NULL,
  PRIMARY KEY (country_id),
  UNIQUE KEY uq_country_name (name),
  CONSTRAINT fk_country_region    FOREIGN KEY (region_id)    REFERENCES region (region_id),
  CONSTRAINT fk_country_continent FOREIGN KEY (continent_id) REFERENCES continent (continent_id)
);

-- Sites that host supercomputers. site_id is the SiteID of the source; the name is not unique (e.g. "Government").
CREATE TABLE site (
  site_id    INT UNSIGNED      NOT NULL,
  name       VARCHAR(255)      NOT NULL,
  country_id SMALLINT UNSIGNED NOT NULL,
  PRIMARY KEY (site_id),
  CONSTRAINT fk_site_country FOREIGN KEY (country_id) REFERENCES country (country_id)
);

-- Supercomputers. system_id is the SystemID of the source. A system belongs to one site (its most recent one);
-- everything that develops from list to list is stored in ranking.
CREATE TABLE supercomputer (
  system_id INT UNSIGNED NOT NULL,
  site_id   INT UNSIGNED NOT NULL,
  PRIMARY KEY (system_id),
  CONSTRAINT fk_supercomputer_site FOREIGN KEY (site_id) REFERENCES site (site_id)
);

-- Manufacturers, e.g. IBM or Cray/HPE.
CREATE TABLE manufacturer (
  manufacturer_id SMALLINT UNSIGNED NOT NULL AUTO_INCREMENT,
  name            VARCHAR(150)      NOT NULL,
  PRIMARY KEY (manufacturer_id),
  UNIQUE KEY uq_manufacturer_name (name)
);

-- Market segments, e.g. Research or Industry.
CREATE TABLE segment (
  segment_id TINYINT UNSIGNED NOT NULL AUTO_INCREMENT,
  name       VARCHAR(50)      NOT NULL,
  PRIMARY KEY (segment_id),
  UNIQUE KEY uq_segment_name (name)
);

-- The published TOP500 lists. Year and month depend only on the list number.
CREATE TABLE top500_list (
  list_id SMALLINT UNSIGNED NOT NULL,
  year    SMALLINT UNSIGNED NOT NULL,
  month   TINYINT UNSIGNED  NOT NULL,
  PRIMARY KEY (list_id),
  UNIQUE KEY uq_list_year_month (year, month)
);

-- One row per position in a list. This table resolves the many-to-many relationship between lists and supercomputers.
-- Manufacturer, description, segment, first year, cores and performance are here because they can change
-- for the same system from one list to the next (e.g. Bull became Atos).
CREATE TABLE ranking (
  list_id         SMALLINT UNSIGNED NOT NULL,
  position        SMALLINT UNSIGNED NOT NULL,
  system_id       INT UNSIGNED      NOT NULL,
  manufacturer_id SMALLINT UNSIGNED NOT NULL,
  segment_id      TINYINT UNSIGNED  NOT NULL,
  computer        VARCHAR(500)      NOT NULL,
  year_appear     SMALLINT UNSIGNED NULL,
  total_cores     INT UNSIGNED      NULL,
  rmax            DECIMAL(16,3)     NULL,
  rpeak           DECIMAL(16,3)     NULL,
  PRIMARY KEY (list_id, position),
  UNIQUE KEY uq_ranking_list_system (list_id, system_id),
  CONSTRAINT fk_ranking_list         FOREIGN KEY (list_id)         REFERENCES top500_list (list_id),
  CONSTRAINT fk_ranking_system       FOREIGN KEY (system_id)       REFERENCES supercomputer (system_id),
  CONSTRAINT fk_ranking_manufacturer FOREIGN KEY (manufacturer_id) REFERENCES manufacturer (manufacturer_id),
  CONSTRAINT fk_ranking_segment      FOREIGN KEY (segment_id)      REFERENCES segment (segment_id)
);
```

### db/02_etl.sql

```sql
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
```

### db/03_verify.sql

```sql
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
```
## Application

| Tier | Technology | Location |
|---|---|---|
| Presentation | HTML, CSS and [htmx](https://htmx.org) in the browser | `app/views`, `app/public` |
| Application | Express (Node.js) with EJS templates | `app/server.js`, `app/features` |
| Data | MySQL 8.4 | `db` |

| Page | Requirement |
|---|---|
| `/rpeak-average` | 1. Ordered average Rpeak for different regions and lists |
| `/continents` | 2. Number of supercomputers per continent in a list, in descending order |
| `/countries` | 3. Countries of a continent |
| `/segments` | 4. Segments of a country in a list with their total cores, in order |
| `/rank-range` | 5. Computers of a list between a minimum and a maximum rank |
| `/compare` | Additional feature: compare up to four countries over all lists in a line chart |

Each feature is one file in `app/features`. The server finds these files itself. In the container the project folder is `/app`.