# TOP500 Explorer

Final exam project: a three-tier web application for exploring the 500 fastest supercomputers in the world.

## Run

```bash
git clone https://github.com/hankchen0817/top500-explorer.git
cd top500-explorer
docker compose up
```

Then open <http://localhost:3000>. On the first start MySQL creates the tables and imports the data, so the application needs a moment before it is ready.