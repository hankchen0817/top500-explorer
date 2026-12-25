// Application tier: receives requests from the browser, queries MySQL and renders HTML.
const fs = require('node:fs');
const path = require('node:path');
const express = require('express');
const { pool } = require('./db');

const app = express();
app.set('view engine', 'ejs');
app.set('views', path.join(__dirname, 'views'));
app.use(express.static(path.join(__dirname, 'public')));
app.use('/vendor', express.static(path.dirname(require.resolve('htmx.org/dist/htmx.min.js'))));

// Every file in ./features is one page: { slug, title, description, load(query) }.
// The page is served at /<slug> and rendered with views/<slug>.ejs.
const featureDir = path.join(__dirname, 'features');
const features = fs.existsSync(featureDir)
  ? fs.readdirSync(featureDir).filter((f) => f.endsWith('.js')).sort()
      .map((f) => require(path.join(featureDir, f)))
  : [];

// Values that every view can use.
app.locals.features = features;
app.locals.current = null;
app.locals.number = (n, digits = 0) => (n === null || n === undefined
  ? '–'
  : Number(n).toLocaleString('en-US', { minimumFractionDigits: digits, maximumFractionDigits: digits }));

app.get('/', (req, res) => res.render('home'));

for (const feature of features) {
  app.get(`/${feature.slug}`, async (req, res) => {
    res.render(feature.slug, { current: feature, ...(await feature.load(req.query)) });
  });
}

app.use((req, res) => res.status(404).render('error', { message: 'This page does not exist.' }));

app.use((err, req, res, next) => {
  const status = err.status || 500;
  if (status >= 500) console.error(err);
  res.status(status).render('error', {
    message: status >= 500 ? 'The data could not be loaded. Is the database running?' : err.message,
  });
});

const port = Number(process.env.PORT || 3000);
const server = app.listen(port, () => console.log(`TOP500 Explorer: http://localhost:${port}`));

// Stop cleanly when Docker stops the container.
process.on('SIGTERM', () => server.close(() => pool.end()));