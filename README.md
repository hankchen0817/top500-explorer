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