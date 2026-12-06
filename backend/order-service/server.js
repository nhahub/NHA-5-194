const express = require('express');
const mongoose = require('mongoose');
const cors = require('cors');
const dotenv = require('dotenv');
const client = require('prom-client');

dotenv.config();

const app = express();
const PORT = process.env.PORT || 3004;

const register = new client.Registry();
client.collectDefaultMetrics({ register });

const httpRequestsTotal = new client.Counter({
  name: 'http_requests_total',
  help: 'Total HTTP requests',
  labelNames: ['service', 'method', 'route', 'status'],
  registers: [register],
});

const httpRequestDuration = new client.Histogram({
  name: 'http_request_duration_seconds',
  help: 'HTTP request latency in seconds',
  labelNames: ['service', 'route', 'status'],
  buckets: [0.05, 0.1, 0.3, 0.5, 1, 2, 5],
  registers: [register],
});

app.use(cors());
app.use(express.json());

app.use((req, res, next) => {
  if (req.path === '/metrics' || req.path === '/health') return next();
  const end = httpRequestDuration.startTimer({ service: 'order-service', route: req.path });
  res.on('finish', () => {
    httpRequestsTotal.inc({
      service: 'order-service',
      method: req.method,
      route: req.path,
      status: res.statusCode,
    });
    end({ status: res.statusCode });
  });
  next();
});

mongoose.connect(process.env.MONGODB_URI || 'mongodb://localhost:27017/ecommerce_orders', {
  useNewUrlParser: true,
  useUnifiedTopology: true,
});

app.use('/api/orders', require('./routes/orders'));
app.use('/api/payments', require('./routes/payments'));

app.get('/health', (req, res) => {
  res.json({ service: 'Order Service', status: 'OK', port: PORT });
});

app.get('/metrics', async (req, res) => {
  res.set('Content-Type', register.contentType);
  res.end(await register.metrics());
});

app.listen(PORT, () => {
  console.log(`Order Service running on port ${PORT}`);
});
