import { useCallback, useEffect, useRef, useState, type ReactNode } from 'react';
import { APIProvider } from '@vis.gl/react-google-maps';
import { AnimatePresence, MotionConfig, motion } from 'motion/react';
import { api, type AuthSession, type BootstrapConfig } from './lib/api';
import { APP_EASE } from './lib/motionPresets';
import { MotorcycleSplashLoader } from './components/MotorcycleSplashLoader';
import { AuthPortal } from './components/auth/AuthPortal';
import { PassengerPortal } from './components/passenger/PassengerPortal';
import { RiderPortal } from './components/rider/RiderPortal';
import { AdminPortal } from './components/admin/AdminPortal';

const GOOGLE_MAPS_API_KEY =
  (import.meta.env.VITE_GOOGLE_MAPS_API_KEY as string | undefined)?.trim() ?? '';

function MapsShell({ children }: { children: ReactNode }) {
  if (!GOOGLE_MAPS_API_KEY) {
    return <>{children}</>;
  }
  return (
    <APIProvider
      apiKey={GOOGLE_MAPS_API_KEY}
      libraries={['marker', 'routes']}
      language="en"
      region="PH"
    >
      {children}
    </APIProvider>
  );
}

export default function App() {
  const [config, setConfig] = useState<BootstrapConfig | null>(null);
  const [session, setSession] = useState<AuthSession | null>(null);
  const [darkMode, setDarkMode] = useState(false);
  const [splashDone, setSplashDone] = useState(false);
  const [portalTransitioning, setPortalTransitioning] = useState(false);
  const [mapsQuotaExceeded, setMapsQuotaExceeded] = useState(false);
  const [lastWsEvent, setLastWsEvent] = useState<{ type: string; payload: unknown } | null>(null);
  const wsRef = useRef<WebSocket | null>(null);
  const transitionTimerRef = useRef<ReturnType<typeof setTimeout> | null>(null);

  useEffect(() => {
    const onQuotaExceeded = () => setMapsQuotaExceeded(true);
    window.addEventListener('gmp-quota-exceeded', onQuotaExceeded);
    return () => window.removeEventListener('gmp-quota-exceeded', onQuotaExceeded);
  }, []);

  const loadConfig = useCallback(async () => {
    try {
      const cfg = await api.getBootstrapConfig();
      setConfig(cfg);
    } catch {
      // retry silently if server is starting
    }
  }, []);

  useEffect(() => {
    loadConfig();
  }, [loadConfig]);

  useEffect(() => {
    const prefersReduced =
      typeof window !== 'undefined' &&
      window.matchMedia?.('(prefers-reduced-motion: reduce)').matches;
    const timer = setTimeout(() => setSplashDone(true), prefersReduced ? 50 : 850);
    return () => clearTimeout(timer);
  }, []);

  useEffect(() => {
    return () => {
      if (transitionTimerRef.current) clearTimeout(transitionTimerRef.current);
    };
  }, []);

  useEffect(() => {
    document.documentElement.classList.toggle('dark', darkMode);
  }, [darkMode]);

  // Authenticated WebSocket connection with automatic reconnect
  useEffect(() => {
    if (!session?.token) {
      wsRef.current?.close();
      wsRef.current = null;
      return;
    }

    let closedByCleanup = false;
    let reconnectTimer: ReturnType<typeof setTimeout> | null = null;

    const connect = () => {
      const proto = window.location.protocol === 'https:' ? 'wss:' : 'ws:';
      const ws = new WebSocket(`${proto}//${window.location.host}/ws?token=${session.token}`);
      wsRef.current = ws;

      ws.onmessage = (evt) => {
        try {
          const msg = JSON.parse(evt.data) as { type: string; payload: unknown };
          if (msg.type === 'config:updated') {
            loadConfig();
          }
          setLastWsEvent(msg);
        } catch {
          // ignore malformed ws message
        }
      };

      ws.onclose = () => {
        if (!closedByCleanup) {
          reconnectTimer = setTimeout(connect, 2500);
        }
      };
    };

    connect();
    return () => {
      closedByCleanup = true;
      if (reconnectTimer) clearTimeout(reconnectTimer);
      wsRef.current?.close();
    };
  }, [session?.token, loadConfig]);

  const handleAuthenticated = (nextSession: AuthSession) => {
    api.setToken(nextSession.token);
    setSession(nextSession);

    const prefersReduced =
      typeof window !== 'undefined' &&
      window.matchMedia?.('(prefers-reduced-motion: reduce)').matches;
    if (!prefersReduced) {
      setPortalTransitioning(true);
      if (transitionTimerRef.current) clearTimeout(transitionTimerRef.current);
      transitionTimerRef.current = setTimeout(() => {
        setPortalTransitioning(false);
      }, 650);
    }
  };

  const handleLogout = () => {
    api.setToken(null);
    setSession(null);
    setPortalTransitioning(false);
    setLastWsEvent(null);
  };

  const showBootSplash = !config || !splashDone;
  const activeKey = showBootSplash
    ? 'boot-loader'
    : portalTransitioning
      ? 'portal-loader'
      : !session
        ? 'auth-portal'
        : `portal-${session.user.role}`;

  return (
    <MotionConfig reducedMotion="user">
      {mapsQuotaExceeded && (
        <div className="bg-amber-50 border-b border-amber-200 text-amber-900 px-4 py-2.5 text-xs md:text-sm text-center sticky top-0 z-50 shadow-sm">
          <span>
            Google Maps Platform quota reached. If you are the app owner, visit{' '}
            <a
              href="https://developers.google.com/maps/ai/ai-studio?utm_campaign=gmp_mcp_codeassist_v1_aistudio#quota_exceeded_errors"
              target="_blank"
              rel="noopener noreferrer"
              className="underline font-semibold text-amber-950 hover:text-amber-800"
            >
              maps developer site
            </a>{' '}
            for instructions to update your account.
          </span>
        </div>
      )}
      <MapsShell>
        <AnimatePresence mode="wait">
        {showBootSplash && (
          <MotorcycleSplashLoader
            key="boot-loader"
            title="Tagoloan Ride"
            subtitle="Starting your mobile ride experience..."
          />
        )}

        {!showBootSplash && portalTransitioning && (
          <MotorcycleSplashLoader
            key="portal-loader"
            title="Tagoloan Ride"
            subtitle="Preparing your mobile portal..."
          />
        )}

        {!showBootSplash && !portalTransitioning && !session && (
          <motion.div
            key={activeKey}
            initial={{ opacity: 0, y: 10 }}
            animate={{ opacity: 1, y: 0 }}
            exit={{ opacity: 0, y: -8 }}
            transition={{ duration: 0.28, ease: APP_EASE }}
          >
            <AuthPortal
              categories={config.categories}
              fareRule={config.fareRule}
              locations={config.locations}
              darkMode={darkMode}
              onToggleDark={() => setDarkMode((d) => !d)}
              onAuthenticated={handleAuthenticated}
            />
          </motion.div>
        )}

        {!showBootSplash && !portalTransitioning && session?.user.role === 'passenger' && (
          <motion.div
            key={activeKey}
            initial={{ opacity: 0, y: 10 }}
            animate={{ opacity: 1, y: 0 }}
            exit={{ opacity: 0, y: -8 }}
            transition={{ duration: 0.28, ease: APP_EASE }}
          >
            <PassengerPortal
              session={session}
              categories={config.categories}
              fareRule={config.fareRule}
              locations={config.locations}
              darkMode={darkMode}
              onToggleDark={() => setDarkMode((d) => !d)}
              onSessionUpdate={setSession}
              onLogout={handleLogout}
              lastWsEvent={lastWsEvent}
            />
          </motion.div>
        )}

        {!showBootSplash && !portalTransitioning && session?.user.role === 'rider' && (
          <motion.div
            key={activeKey}
            initial={{ opacity: 0, y: 10 }}
            animate={{ opacity: 1, y: 0 }}
            exit={{ opacity: 0, y: -8 }}
            transition={{ duration: 0.28, ease: APP_EASE }}
          >
            <RiderPortal
              session={session}
              darkMode={darkMode}
              onToggleDark={() => setDarkMode((d) => !d)}
              onSessionUpdate={setSession}
              onLogout={handleLogout}
              lastWsEvent={lastWsEvent}
            />
          </motion.div>
        )}

        {!showBootSplash && !portalTransitioning && session?.user.role === 'admin' && (
          <motion.div
            key={activeKey}
            initial={{ opacity: 0, y: 10 }}
            animate={{ opacity: 1, y: 0 }}
            exit={{ opacity: 0, y: -8 }}
            transition={{ duration: 0.28, ease: APP_EASE }}
          >
            <AdminPortal
              session={session}
              darkMode={darkMode}
              onToggleDark={() => setDarkMode((d) => !d)}
              onLogout={handleLogout}
              onConfigChanged={loadConfig}
              lastWsEvent={lastWsEvent}
            />
          </motion.div>
        )}
        </AnimatePresence>
      </MapsShell>
    </MotionConfig>
  );
}
