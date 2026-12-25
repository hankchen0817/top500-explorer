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