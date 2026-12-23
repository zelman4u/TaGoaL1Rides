import 'dotenv/config';
import express from 'express';
import fs from 'node:fs';
import http from 'node:http';
import path from 'node:path';
import { RiderStore, resolveUploadsDir } from './server/store';
import { RealtimeHub } from './server/realtime';
import { createApiRouter } from './server/routes';
import { WeatherService } from './server/weather';

export function createRiderApp(customDbPath?: string) {
  const app = express();
  app.use((req, res, next) => {
    const origin = req.headers.origin;
    if (origin) {
      res.setHeader('Access-Control-Allow-Origin', origin);
      res.setHeader('Vary', 'Origin');
    } else {
      res.setHeader('Access-Control-Allow-Origin', '*');
    }
    res.setHeader(
      'Access-Control-Allow-Methods',
      'GET,POST,PUT,PATCH,DELETE,OPTIONS',
    );
    res.setHeader(
      'Access-Control-Allow-Headers',
      'Content-Type,Authorization',
    );
    if (req.method === 'OPTIONS') {
      res.status(204).end();
      return;
    }
    next();
  });
  app.use(
    express.json({
      limit: '12mb',
      verify: (req, _res, buf) => {
        (req as express.Request & { rawBody?: string }).rawBody = buf.toString('utf8');
      },
    }),
  );

  const uploadsDir = resolveUploadsDir();
  if (!fs.existsSync(uploadsDir)) {
    fs.mkdirSync(uploadsDir, { recursive: true });
  }
  app.use('/uploads', express.static(uploadsDir));

  // Public downloadable Android APK directory
  const downloadsDir = path.resolve(process.cwd(), 'public', 'downloads');
  if (!fs.existsSync(downloadsDir)) {
    fs.mkdirSync(downloadsDir, { recursive: true });
  }
  app.use(
    '/downloads',
    express.static(downloadsDir, {
      setHeaders: (res, filePath) => {
        res.setHeader('Cache-Control', 'no-cache, no-store, must-revalidate');
        if (filePath.toLowerCase().endsWith('.apk')) {
          res.setHeader(
            'Content-Type',
            'application/vnd.android.package-archive',
          );
          res.setHeader(
            'Content-Disposition',
            `attachment; filename="${path.basename(filePath)}"`,
          );
        }
      },
    }),
  );

  const store = new RiderStore(customDbPath);
  const hub = new RealtimeHub();

  app.get('/api/health', (_req, res) => {
    res.json({
      ok: true,
      service: 'rider-api',
      mode: process.env.NODE_ENV === 'production' ? 'production' : 'development',
    });
  });

  app.use('/api', createApiRouter(store, hub));

  return { app, store, hub };
}

async function startServer() {
  const { app, store, hub } = createRiderApp();
  // Immediately purge any riders whose 4-day compliance window expired, then sweep every 60 seconds
  store.purgeExpiredUnverifiedRiders();
  setInterval(() => {
    const purged = store.purgeExpiredUnverifiedRiders();
    if (purged.length > 0) {
      console.log(`Compliance enforcer auto-deleted ${purged.length} expired unverified rider(s).`);
    }
  }, 60 * 1000).unref();

  // Consistent 1.2s real-GPS fleet & transaction snapshot broadcaster (never fabricates movement)
  setInterval(() => {
    const snapshot = store.tickLiveFleet();
    hub.sendToRole('admin', 'fleet:live_tick', snapshot);
    for (const tx of snapshot.activeTransactions) {
      hub.sendToUser(tx.passengerId, 'transaction:live_tick', tx);
      if (tx.riderId) {
        hub.sendToUser(tx.riderId, 'transaction:live_tick', tx);
      }
    }
  }, 1200).unref();

  // Live Tagoloan weather broadcaster every 5 minutes (pushes weather:updated + alerts on rain/sunny/midnight shifts)
  const weatherBroadcaster = new WeatherService(store, hub);
  weatherBroadcaster.getCurrentWeather(true).catch(() => {});
  setInterval(() => {
    weatherBroadcaster.getCurrentWeather(true).catch(() => {});
  }, 5 * 60 * 1000).unref();

  const server = http.createServer(app);
  hub.attach(server);

  const adminDir = path.resolve(process.cwd(), 'public', 'admin');
  const landingDir = path.resolve(process.cwd(), 'public', 'landing');

  // 1. Live Admin-Only Web Portal at /admin (strictly Admin scope; Passenger/Rider blocked on live web)
  app.use((req, res, next) => {
    if (req.method === 'GET' && req.originalUrl === '/admin') {
      res.redirect(301, '/admin/');
      return;
    }
    next();
  });
  if (fs.existsSync(adminDir)) {
    app.use(
      '/admin',
      express.static(adminDir, {
        setHeaders: (res, filePath) => {
          if (
            filePath.endsWith('index.html') ||
            filePath.endsWith('flutter_bootstrap.js') ||
            filePath.endsWith('main.dart.js') ||
            filePath.endsWith('flutter_service_worker.js')
          ) {
            res.setHeader('Cache-Control', 'no-store, no-cache, must-revalidate');
          }
        },
      }),
    );
    app.get('/admin/*', (_req, res) => {
      const idx = path.join(adminDir, 'index.html');
      if (fs.existsSync(idx)) {
        res.setHeader('Cache-Control', 'no-store, no-cache, must-revalidate');
        res.sendFile(idx);
        return;
      }
      res.status(503).send('Admin portal bundle is not built yet.');
    });
  }

  // 2. Live Server Advertisement Landing Page + APK Download (Mobile Passenger/Rider portals never start on live web)
  const isProd = process.env.NODE_ENV === 'production';
  const useViteDev = !isProd && process.env.ENABLE_VITE_DEV === 'true';

  if (useViteDev) {
    const { createServer: createViteServer } = await import('vite');
    const vite = await createViteServer({
      server: { middlewareMode: true },
      appType: 'spa',
    });
    app.use(vite.middlewares);
  } else if (fs.existsSync(landingDir)) {
    app.use(
      express.static(landingDir, {
        setHeaders: (res, filePath) => {
          if (filePath.endsWith('index.html')) {
            res.setHeader('Cache-Control', 'no-store, no-cache, must-revalidate');
          }
        },
      }),
    );
    app.get('*', (req, res, next) => {
      if (
        req.path.startsWith('/api') ||
        req.path.startsWith('/uploads') ||
        req.path.startsWith('/downloads') ||
        req.path.startsWith('/admin')
      ) {
        next();
        return;
      }
      res.setHeader('Cache-Control', 'no-store, no-cache, must-revalidate');
      res.sendFile(path.join(landingDir, 'index.html'));
    });
  } else if (isProd) {
    const distPath = path.resolve(process.cwd(), 'dist');
    if (fs.existsSync(distPath)) {
      app.use(express.static(distPath));
      app.get('*', (_req, res) => {
        res.sendFile(path.join(distPath, 'index.html'));
      });
    }
  }

  const PORT = Number(process.env.PORT ?? 3000);
  server.listen(PORT, '0.0.0.0', () => {
    console.log(`Tagoloan Rides server listening on http://0.0.0.0:${PORT}`);
    console.log(`  Landing & APK Download : http://0.0.0.0:${PORT}/`);
    console.log(`  Admin Command Center   : http://0.0.0.0:${PORT}/admin/`);
    console.log(`  API Health Check       : http://0.0.0.0:${PORT}/api/health`);
  });
}

const isDirectRun =
  process.argv[1] && path.resolve(process.argv[1]) === path.resolve('server.ts');

if (isDirectRun) {
  startServer().catch((err) => {
    console.error('Failed to start RIDER server:', err);
    process.exit(1);
  });
}
