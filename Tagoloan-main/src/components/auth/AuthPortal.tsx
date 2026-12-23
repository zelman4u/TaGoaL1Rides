import { useEffect, useRef, useState, type FormEvent } from 'react';
import { AnimatePresence, motion } from 'motion/react';
import {
  ArrowLeft,
  ArrowRight,
  Car,
  CheckCircle2,
  Eye,
  EyeOff,
  KeyRound,
  Lock,
  Mail,
  Moon,
  Phone,
  ShieldCheck,
  Sun,
  UserCheck,
} from 'lucide-react';
import { api, type AuthSession } from '../../lib/api';
import { APP_EASE, SPRING_PILL, authViewVariants } from '../../lib/motionPresets';
import type { FareRule, GeoPoint, RideCategory } from '../../shared/types';

interface AuthPortalProps {
  categories: RideCategory[];
  fareRule: FareRule;
  locations: GeoPoint[];
  darkMode: boolean;
  onToggleDark: () => void;
  onAuthenticated: (session: AuthSession) => void;
}

type AuthView = 'landing' | 'login' | 'register' | 'otp' | 'forgot' | 'admin-setup';

export function AuthPortal({
  categories,
  fareRule,
  locations,
  darkMode,
  onToggleDark,
  onAuthenticated,
}: AuthPortalProps) {
  const isSetupQuery =
    typeof window !== 'undefined' &&
    new URLSearchParams(window.location.search).get('setup') === 'admin';

  const [view, setView] = useState<AuthView>(isSetupQuery ? 'admin-setup' : 'landing');
  const [envPasscodeConfigured, setEnvPasscodeConfigured] = useState(false);

  const [loading, setLoading] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [notice, setNotice] = useState<string | null>(null);
  const [showPassword, setShowPassword] = useState(false);

  const loginInputRef = useRef<HTMLInputElement | null>(null);

  // Unified Sign-In
  const [identifier, setIdentifier] = useState('');
  const [password, setPassword] = useState('');

  // OTP Sign-In
  const [otpIdentifier, setOtpIdentifier] = useState('');
  const [otpCode, setOtpCode] = useState('');
  const [otpSent, setOtpSent] = useState(false);
  const [devOtpHint, setDevOtpHint] = useState<string | null>(null);

  // Forgot Password
  const [resetIdentifier, setResetIdentifier] = useState('');
  const [resetCode, setResetCode] = useState('');
  const [resetNewPass, setResetNewPass] = useState('');
  const [resetStep, setResetStep] = useState<'request' | 'confirm'>('request');

  // Account Registration
  const [regRole, setRegRole] = useState<'passenger' | 'rider'>('passenger');
  const [regName, setRegName] = useState('');
  const [regEmail, setRegEmail] = useState('');
  const [regPhone, setRegPhone] = useState('');
  const [regPassword, setRegPassword] = useState('');
  const [regLicense, setRegLicense] = useState('');
  const [regGovId, setRegGovId] = useState('');
  const [regVehicleModel, setRegVehicleModel] = useState('');
  const [regPlate, setRegPlate] = useState('');
  const [regColor, setRegColor] = useState('Pearl White');
  const [regCategoryId, setRegCategoryId] = useState(categories[0]?.id ?? 'cat_car');

  // Private Administrator Bootstrap (accessible only via ?setup=admin, never linked in public UI)
  const [adminName, setAdminName] = useState('Platform Administrator');
  const [adminEmail, setAdminEmail] = useState('');
  const [adminPassword, setAdminPassword] = useState('');
  const [adminPasscode, setAdminPasscode] = useState('');

  useEffect(() => {
    if (!isSetupQuery) return;
    api
      .authStatus()
      .then((res) => {
        setEnvPasscodeConfigured(res.envPasscodeConfigured);
        if (res.hasAdmin && !res.envPasscodeConfigured) {
          setView('login');
        }
      })
      .catch(() => setView('login'));
  }, [isSetupQuery]);

  useEffect(() => {
    if (categories.length > 0 && !categories.some((c) => c.id === regCategoryId)) {
      setRegCategoryId(categories[0].id);
    }
  }, [categories, regCategoryId]);

  const switchView = (next: AuthView) => {
    setError(null);
    setNotice(null);
    setView(next);
  };

  async function handleUnifiedLogin(e: FormEvent) {
    e.preventDefault();
    setError(null);
    setNotice(null);
    setLoading(true);
    try {
      const session = await api.login(identifier, password);
      onAuthenticated(session);
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Sign in failed.');
    } finally {
      setLoading(false);
    }
  }

  async function handleRequestOtp(e: FormEvent) {
    e.preventDefault();
    setError(null);
    setNotice(null);
    setLoading(true);
    try {
      const res = await api.requestOtp(otpIdentifier, 'login');
      setOtpSent(true);
      setNotice(res.message);
      if (res.devPreviewCode) setDevOtpHint(res.devPreviewCode);
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Could not send OTP.');
    } finally {
      setLoading(false);
    }
  }

  async function handleVerifyOtp(e: FormEvent) {
    e.preventDefault();
    setError(null);
    setNotice(null);
    setLoading(true);
    try {
      const session = await api.verifyOtp(otpIdentifier, otpCode, 'login');
      onAuthenticated(session);
    } catch (err) {
      setError(err instanceof Error ? err.message : 'OTP verification failed.');
    } finally {
      setLoading(false);
    }
  }

  async function handleForgotSubmit(e: FormEvent) {
    e.preventDefault();
    setError(null);
    setNotice(null);
    setLoading(true);
    try {
      if (resetStep === 'request') {
        const res = await api.requestOtp(resetIdentifier, 'reset');
        setResetStep('confirm');
        setNotice(res.message);
        if (res.devPreviewCode) setDevOtpHint(res.devPreviewCode);
      } else {
        const res = await api.resetPassword(resetIdentifier, resetCode, resetNewPass);
        setNotice(res.message);
        setView('login');
        setIdentifier(resetIdentifier);
        setResetStep('request');
      }
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Password recovery failed.');
    } finally {
      setLoading(false);
    }
  }

  async function handleRegister(e: FormEvent) {
    e.preventDefault();
    setError(null);
    setNotice(null);
    setLoading(true);
    try {
      const session = await api.register({
        role: regRole,
        fullName: regName,
        email: regEmail,
        phone: regPhone,
        password: regPassword,
        ...(regRole === 'rider'
          ? {
              licenseNumber: regLicense,
              govIdNumber: regGovId,
              vehicleMakeModel: regVehicleModel,
              plateNumber: regPlate,
              vehicleColor: regColor,
              categoryId: regCategoryId,
            }
          : {}),
      });
      onAuthenticated(session);
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Registration failed.');
    } finally {
      setLoading(false);
    }
  }

  async function handleAdminBootstrap(e: FormEvent) {
    e.preventDefault();
    setError(null);
    setNotice(null);
    setLoading(true);
    try {
      const session = await api.bootstrapAdmin({
        fullName: adminName,
        email: adminEmail,
        password: adminPassword,
        passcode: adminPasscode || undefined,
      });
      onAuthenticated(session);
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Setup failed.');
    } finally {
      setLoading(false);
    }
  }

  const activeCategories = categories.filter((c) => c.active).slice(0, 4);

  return (
    <div className="min-h-screen bg-[#F5F6FA] dark:bg-slate-950 text-slate-900 dark:text-slate-100 flex flex-col">
      {/* Minimal Mobile App Header */}
      <header className="w-full max-w-6xl mx-auto px-4 sm:px-6 h-16 flex items-center justify-between gap-2">
        <span className="font-display text-xl font-extrabold tracking-tight text-[#0B1A5B] dark:text-white whitespace-nowrap shrink-0">
          Tagoloan Ride
        </span>
        <div className="flex items-center gap-2">
          <button
            type="button"
            onClick={onToggleDark}
            aria-label={darkMode ? 'Switch to light theme' : 'Switch to dark theme'}
            className="min-h-[40px] min-w-[40px] rounded-xl bg-white dark:bg-slate-900 border border-slate-200/80 dark:border-slate-800 flex items-center justify-center text-slate-600 dark:text-slate-300 hover:text-[#0F2CD8] dark:hover:text-white transition-colors"
          >
            {darkMode ? <Sun className="w-4 h-4" /> : <Moon className="w-4 h-4" />}
          </button>
        </div>
      </header>

      {/* Main Mobile-First App Shell */}
      <main className="flex-1 w-full max-w-6xl mx-auto px-4 sm:px-6 pb-10 pt-2 lg:py-6 flex flex-col justify-start lg:justify-center">
        <AnimatePresence mode="wait">
          {view === 'landing' ? (
            /* LANDING PAGE (Default Screen — NO login or registration form shown until clicked) */
            <motion.div
              key="landing-page"
              initial={{ opacity: 0, y: 12 }}
              animate={{ opacity: 1, y: 0 }}
              exit={{ opacity: 0, y: -10 }}
              transition={{ duration: 0.26, ease: APP_EASE }}
              className="space-y-8"
            >
              <div className="grid grid-cols-1 lg:grid-cols-12 gap-6 lg:gap-10 items-center">
                <div className="lg:col-span-6 space-y-5">
                  <p className="text-xs font-semibold tracking-wide text-[#0F2CD8] dark:text-sky-400">
                    Tagoloan, Misamis Oriental · {locations.length} Active Hubs
                  </p>
                  <h1 className="font-display text-3xl sm:text-4xl xl:text-[3.2rem] font-bold tracking-tight leading-[1.08] text-[#0B1A5B] dark:text-white text-balance">
                    Move across Tagoloan on your schedule.
                  </h1>
                  <p className="text-sm sm:text-base text-slate-600 dark:text-slate-300 max-w-lg leading-relaxed">
                    Book trusted rides across Poblacion, Baluarte, Casinglot, Natumolan, and
                    PHIVIDEC, track your vehicle live on the Tagoloan map, and pay transparently in
                    Philippine Peso (₱).
                  </p>

                  <div className="flex flex-col sm:flex-row items-stretch sm:items-center gap-3 pt-1">
                    <button
                      type="button"
                      onClick={() => switchView('login')}
                      className="h-12 px-6 rounded-2xl bg-[#0F2CD8] hover:bg-[#0B1A5B] active:scale-[0.99] text-white font-semibold text-sm flex items-center justify-center gap-2 transition-all shadow-sm"
                    >
                      <span>Sign In</span>
                      <ArrowRight className="w-4 h-4" />
                    </button>
                    <button
                      type="button"
                      onClick={() => switchView('register')}
                      className="h-12 px-6 rounded-2xl bg-white dark:bg-slate-900 border border-slate-200 dark:border-slate-700 hover:border-[#0F2CD8] text-slate-900 dark:text-white font-semibold text-sm flex items-center justify-center gap-2 transition-colors"
                    >
                      <span>Create Account</span>
                    </button>
                  </div>

                  <div className="grid grid-cols-3 gap-3 pt-2">
                    <div className="rounded-2xl bg-white dark:bg-slate-900 border border-slate-200/80 dark:border-slate-800 p-3">
                      <p className="font-mono text-base font-bold text-[#0B1A5B] dark:text-white tabular-nums">
                        From ₱{fareRule.minimumFare.toFixed(0)}
                      </p>
                      <p className="text-[11px] text-slate-500 dark:text-slate-400">Upfront fares</p>
                    </div>
                    <div className="rounded-2xl bg-white dark:bg-slate-900 border border-slate-200/80 dark:border-slate-800 p-3">
                      <p className="font-mono text-base font-bold text-[#0B1A5B] dark:text-white">
                        Live GPS
                      </p>
                      <p className="text-[11px] text-slate-500 dark:text-slate-400">Vehicle tracker</p>
                    </div>
                    <div className="rounded-2xl bg-white dark:bg-slate-900 border border-slate-200/80 dark:border-slate-800 p-3">
                      <p className="font-mono text-base font-bold text-[#0B1A5B] dark:text-white">
                        24/7 SOS
                      </p>
                      <p className="text-[11px] text-slate-500 dark:text-slate-400">Verified fleet</p>
                    </div>
                  </div>
                </div>

                <div className="lg:col-span-6">
                  <div className="rounded-3xl overflow-hidden border border-slate-200/80 dark:border-slate-800 bg-white dark:bg-slate-900 shadow-[0_18px_48px_-16px_rgba(11,26,91,0.12)]">
                    <img
                      src="/src/assets/images/hero_rider_mobility_1796357427452.jpg"
                      alt="Tagoloan Ride city mobility vehicle"
                      referrerPolicy="no-referrer"
                      className="w-full h-52 sm:h-72 lg:h-auto lg:aspect-[16/10] object-cover block"
                    />
                  </div>
                </div>
              </div>

              {/* Ride Options Showcase */}
              <div className="space-y-3">
                <div className="flex items-center justify-between">
                  <p className="text-xs font-semibold text-slate-500 dark:text-slate-400">
                    Available Rides
                  </p>
                  <p className="text-xs text-slate-400 dark:text-slate-500 tabular-nums">
                    From ₱{fareRule.minimumFare.toFixed(2)}
                  </p>
                </div>
                <div className="grid grid-cols-2 sm:grid-cols-4 gap-3">
                  {activeCategories.map((cat) => (
                    <div
                      key={cat.id}
                      className="rounded-2xl bg-white dark:bg-slate-900 border border-slate-200/80 dark:border-slate-800 p-2.5 transition-transform duration-200 hover:-translate-y-0.5"
                    >
                      <div className="rounded-xl bg-[#EFF4FF] dark:bg-slate-800 aspect-[4/3] overflow-hidden mb-2">
                        <img
                          src={cat.defaultImageUrl}
                          alt={cat.name}
                          referrerPolicy="no-referrer"
                          className="w-full h-full object-cover block"
                        />
                      </div>
                      <p className="text-xs font-semibold text-slate-900 dark:text-white truncate">
                        {cat.name}
                      </p>
                      <p className="text-[11px] text-slate-500 dark:text-slate-400 tabular-nums">
                        Up to {cat.maxPassengers} {cat.maxPassengers === 1 ? 'seat' : 'seats'}
                      </p>
                    </div>
                  ))}
                </div>
              </div>
            </motion.div>
          ) : (
            /* AUTH PORTAL SHEET (Shown ONLY when user clicks Sign In or Create Account) */
            <motion.div
              key="auth-portal-sheet"
              initial={{ opacity: 0, y: 14 }}
              animate={{ opacity: 1, y: 0 }}
              exit={{ opacity: 0, y: -10 }}
              transition={{ duration: 0.24, ease: APP_EASE }}
              className="w-full max-w-md mx-auto"
            >
              <button
                type="button"
                onClick={() => switchView('landing')}
                className="mb-3 inline-flex items-center gap-1.5 text-xs font-semibold text-slate-600 dark:text-slate-300 hover:text-[#0F2CD8] dark:hover:text-white min-h-[36px]"
              >
                <ArrowLeft className="w-3.5 h-3.5" />
                <span>Back to Home</span>
              </button>

              <motion.div
                layout="position"
                transition={{ duration: 0.26, ease: APP_EASE }}
                className="bg-white dark:bg-slate-900 rounded-3xl border border-slate-200/90 dark:border-slate-800 p-5 sm:p-8 shadow-[0_18px_48px_-16px_rgba(11,26,91,0.10)] overflow-hidden"
              >
                {/* Consistent Portal Switcher between Sign In & Create Account */}
                {(view === 'login' || view === 'register') && (
                  <div
                    role="tablist"
                    aria-label="Portal authentication mode"
                    className="mb-5 p-1 rounded-2xl bg-slate-100 dark:bg-slate-800/90 grid grid-cols-2 gap-1"
                  >
                    {(
                      [
                        { id: 'login', label: 'Sign In' },
                        { id: 'register', label: 'Create Account' },
                      ] as const
                    ).map((item) => {
                      const active = view === item.id;
                      return (
                        <button
                          key={item.id}
                          role="tab"
                          aria-selected={active}
                          type="button"
                          onClick={() => switchView(item.id)}
                          className={`relative h-10 rounded-xl text-xs font-bold transition-colors z-10 ${
                            active
                              ? 'text-white'
                              : 'text-slate-600 dark:text-slate-300 hover:text-slate-900 dark:hover:text-white'
                          }`}
                        >
                          {active && (
                            <motion.span
                              layoutId="auth-portal-tab"
                              transition={SPRING_PILL}
                              className="absolute inset-0 rounded-xl bg-[#0F2CD8] shadow-sm -z-10"
                            />
                          )}
                          {item.label}
                        </button>
                      );
                    })}
                  </div>
                )}

                <AnimatePresence mode="wait">
                  {error && (
                    <motion.div
                      key="auth-error"
                      initial={{ opacity: 0, y: -6 }}
                      animate={{ opacity: 1, y: 0 }}
                      exit={{ opacity: 0, y: -6 }}
                      transition={{ duration: 0.2, ease: APP_EASE }}
                      role="alert"
                      className="mb-4 p-3.5 rounded-2xl bg-red-50 dark:bg-red-950/50 border border-red-200 dark:border-red-900 text-red-700 dark:text-red-300 text-sm"
                    >
                      {error}
                    </motion.div>
                  )}

                  {notice && (
                    <motion.div
                      key="auth-notice"
                      initial={{ opacity: 0, y: -6 }}
                      animate={{ opacity: 1, y: 0 }}
                      exit={{ opacity: 0, y: -6 }}
                      transition={{ duration: 0.2, ease: APP_EASE }}
                      role="status"
                      className="mb-4 p-3.5 rounded-2xl bg-emerald-50 dark:bg-emerald-950/50 border border-emerald-200 dark:border-emerald-900 text-emerald-800 dark:text-emerald-300 text-sm"
                    >
                      <p>{notice}</p>
                      {devOtpHint && (
                        <p className="mt-1 font-mono text-xs font-semibold tabular-nums">
                          Verification Code: {devOtpHint}
                        </p>
                      )}
                    </motion.div>
                  )}
                </AnimatePresence>

                <AnimatePresence mode="wait">
                  {/* SINGLE UNIFIED LOGIN FORM */}
                  {view === 'login' && (
                    <motion.form
                      key="view-login"
                      variants={authViewVariants}
                      initial="initial"
                      animate="animate"
                      exit="exit"
                      onSubmit={handleUnifiedLogin}
                      className="space-y-4"
                    >
                      <div>
                        <h2 className="font-display text-2xl font-bold text-[#0B1A5B] dark:text-white">
                          Sign in to Tagoloan Ride
                        </h2>
                        <p className="text-sm text-slate-500 dark:text-slate-400 mt-1">
                          Enter your email or phone number to continue.
                        </p>
                      </div>

                  <div>
                    <label
                      htmlFor="login-identifier"
                      className="block text-xs font-semibold text-slate-700 dark:text-slate-300 mb-1.5"
                    >
                      Email or Phone Number
                    </label>
                    <div className="relative">
                      <Mail className="w-4 h-4 text-slate-400 absolute left-3.5 top-1/2 -translate-y-1/2" />
                      <input
                        ref={loginInputRef}
                        id="login-identifier"
                        type="text"
                        required
                        value={identifier}
                        onChange={(e) => setIdentifier(e.target.value)}
                        placeholder="you@domain.com or +63917..."
                        className="w-full h-12 pl-10 pr-4 rounded-2xl border border-slate-200 dark:border-slate-700 bg-slate-50/70 dark:bg-slate-800 text-sm focus:outline-none focus:ring-2 focus:ring-[#0F2CD8]"
                      />
                    </div>
                  </div>

                  <div>
                    <div className="flex items-center justify-between mb-1.5">
                      <label
                        htmlFor="login-password"
                        className="block text-xs font-semibold text-slate-700 dark:text-slate-300"
                      >
                        Password
                      </label>
                      <button
                        type="button"
                        onClick={() => switchView('forgot')}
                        className="text-xs font-medium text-[#0F2CD8] dark:text-sky-400 hover:underline whitespace-nowrap shrink-0 py-1"
                      >
                        Forgot password?
                      </button>
                    </div>
                    <div className="relative">
                      <Lock className="w-4 h-4 text-slate-400 absolute left-3.5 top-1/2 -translate-y-1/2" />
                      <input
                        id="login-password"
                        type={showPassword ? 'text' : 'password'}
                        required
                        value={password}
                        onChange={(e) => setPassword(e.target.value)}
                        placeholder="Enter your password"
                        className="w-full h-12 pl-10 pr-12 rounded-2xl border border-slate-200 dark:border-slate-700 bg-slate-50/70 dark:bg-slate-800 text-sm focus:outline-none focus:ring-2 focus:ring-[#0F2CD8]"
                      />
                      <button
                        type="button"
                        onClick={() => setShowPassword((v) => !v)}
                        aria-label={showPassword ? 'Hide password' : 'Show password'}
                        className="absolute right-1 top-1/2 -translate-y-1/2 w-10 h-10 flex items-center justify-center text-slate-400 hover:text-slate-600 dark:hover:text-slate-200"
                      >
                        {showPassword ? <EyeOff className="w-4 h-4" /> : <Eye className="w-4 h-4" />}
                      </button>
                    </div>
                  </div>

                  <button
                    type="submit"
                    disabled={loading}
                    className="w-full h-12 rounded-2xl bg-[#0F2CD8] hover:bg-[#0B1A5B] active:scale-[0.99] text-white font-semibold text-sm flex items-center justify-center gap-2 transition-all disabled:opacity-60"
                  >
                    <span>{loading ? 'Signing in...' : 'Sign In'}</span>
                    <ArrowRight className="w-4 h-4" />
                  </button>

                  <div className="relative py-1 flex items-center justify-center">
                    <div className="absolute inset-x-0 top-1/2 border-t border-slate-100 dark:border-slate-800" />
                    <span className="relative bg-white dark:bg-slate-900 px-3 text-[11px] text-slate-400">
                      or
                    </span>
                  </div>

                  <button
                    type="button"
                    onClick={() => switchView('otp')}
                    className="w-full h-12 rounded-2xl border border-slate-200 dark:border-slate-700 hover:border-[#0F2CD8] text-slate-800 dark:text-slate-200 font-semibold text-sm flex items-center justify-center gap-2 transition-colors"
                  >
                    <Phone className="w-4 h-4 text-[#0F2CD8] dark:text-sky-400" />
                    <span>Continue with Phone OTP</span>
                  </button>
                </motion.form>
              )}

              {/* PHONE OTP SIGN-IN VIEW */}
              {view === 'otp' && (
                <motion.form
                  key="view-otp"
                  variants={authViewVariants}
                  initial="initial"
                  animate="animate"
                  exit="exit"
                  onSubmit={otpSent ? handleVerifyOtp : handleRequestOtp}
                  className="space-y-4"
                >
                  <button
                    type="button"
                    onClick={() => switchView('login')}
                    className="inline-flex items-center gap-1.5 text-xs font-semibold text-slate-500 hover:text-slate-900 dark:hover:text-white min-h-[36px]"
                  >
                    <ArrowLeft className="w-3.5 h-3.5" />
                    <span>Back to Sign In</span>
                  </button>
                  <div>
                    <h2 className="font-display text-2xl font-bold text-[#0B1A5B] dark:text-white">
                      Phone Verification
                    </h2>
                    <p className="text-sm text-slate-500 dark:text-slate-400 mt-1">
                      Enter your phone number or email to receive a 6-digit code.
                    </p>
                  </div>

                  <div>
                    <label
                      htmlFor="otp-identifier"
                      className="block text-xs font-semibold text-slate-700 dark:text-slate-300 mb-1.5"
                    >
                      Phone Number or Email
                    </label>
                    <div className="relative">
                      <Phone className="w-4 h-4 text-slate-400 absolute left-3.5 top-1/2 -translate-y-1/2" />
                      <input
                        id="otp-identifier"
                        type="text"
                        required
                        value={otpIdentifier}
                        onChange={(e) => setOtpIdentifier(e.target.value)}
                        placeholder="+63917..."
                        className="w-full h-12 pl-10 pr-4 rounded-2xl border border-slate-200 dark:border-slate-700 bg-slate-50/70 dark:bg-slate-800 text-sm"
                      />
                    </div>
                  </div>

                  {otpSent && (
                    <div>
                      <label
                        htmlFor="otp-code"
                        className="block text-xs font-semibold text-slate-700 dark:text-slate-300 mb-1.5"
                      >
                        6-Digit Code
                      </label>
                      <div className="relative">
                        <KeyRound className="w-4 h-4 text-slate-400 absolute left-3.5 top-1/2 -translate-y-1/2" />
                        <input
                          id="otp-code"
                          type="text"
                          required
                          maxLength={6}
                          value={otpCode}
                          onChange={(e) => setOtpCode(e.target.value)}
                          placeholder="000000"
                          className="w-full h-12 pl-10 pr-4 rounded-2xl border border-slate-200 dark:border-slate-700 bg-slate-50/70 dark:bg-slate-800 font-mono text-sm tracking-widest"
                        />
                      </div>
                    </div>
                  )}

                  <button
                    type="submit"
                    disabled={loading}
                    className="w-full h-12 rounded-2xl bg-[#0F2CD8] hover:bg-[#0B1A5B] text-white font-semibold text-sm transition-colors disabled:opacity-60"
                  >
                    {loading
                      ? 'Processing...'
                      : otpSent
                        ? 'Verify & Continue'
                        : 'Send Verification Code'}
                  </button>
                </motion.form>
              )}

              {/* FORGOT PASSWORD VIEW */}
              {view === 'forgot' && (
                <motion.form
                  key="view-forgot"
                  variants={authViewVariants}
                  initial="initial"
                  animate="animate"
                  exit="exit"
                  onSubmit={handleForgotSubmit}
                  className="space-y-4"
                >
                  <button
                    type="button"
                    onClick={() => switchView('login')}
                    className="inline-flex items-center gap-1.5 text-xs font-semibold text-slate-500 hover:text-slate-900 dark:hover:text-white min-h-[36px]"
                  >
                    <ArrowLeft className="w-3.5 h-3.5" />
                    <span>Back to Sign In</span>
                  </button>
                  <div>
                    <h2 className="font-display text-2xl font-bold text-[#0B1A5B] dark:text-white">
                      Reset Password
                    </h2>
                    <p className="text-sm text-slate-500 dark:text-slate-400 mt-1">
                      Verify a one-time code to set a new password.
                    </p>
                  </div>

                  <div>
                    <label
                      htmlFor="reset-identifier"
                      className="block text-xs font-semibold text-slate-700 dark:text-slate-300 mb-1.5"
                    >
                      Account Email or Phone
                    </label>
                    <input
                      id="reset-identifier"
                      type="text"
                      required
                      value={resetIdentifier}
                      onChange={(e) => setResetIdentifier(e.target.value)}
                      placeholder="you@domain.com"
                      className="w-full h-12 px-4 rounded-2xl border border-slate-200 dark:border-slate-700 bg-slate-50/70 dark:bg-slate-800 text-sm"
                    />
                  </div>

                  {resetStep === 'confirm' && (
                    <>
                      <div>
                        <label
                          htmlFor="reset-code"
                          className="block text-xs font-semibold text-slate-700 dark:text-slate-300 mb-1.5"
                        >
                          Recovery Code
                        </label>
                        <input
                          id="reset-code"
                          type="text"
                          required
                          value={resetCode}
                          onChange={(e) => setResetCode(e.target.value)}
                          placeholder="6-digit code"
                          className="w-full h-12 px-4 rounded-2xl border border-slate-200 dark:border-slate-700 bg-slate-50/70 dark:bg-slate-800 font-mono text-sm"
                        />
                      </div>
                      <div>
                        <label
                          htmlFor="reset-password"
                          className="block text-xs font-semibold text-slate-700 dark:text-slate-300 mb-1.5"
                        >
                          New Password (8+ characters)
                        </label>
                        <input
                          id="reset-password"
                          type="password"
                          required
                          minLength={8}
                          value={resetNewPass}
                          onChange={(e) => setResetNewPass(e.target.value)}
                          className="w-full h-12 px-4 rounded-2xl border border-slate-200 dark:border-slate-700 bg-slate-50/70 dark:bg-slate-800 text-sm"
                        />
                      </div>
                    </>
                  )}

                  <button
                    type="submit"
                    disabled={loading}
                    className="w-full h-12 rounded-2xl bg-[#0F2CD8] hover:bg-[#0B1A5B] text-white font-semibold text-sm transition-colors"
                  >
                    {resetStep === 'request' ? 'Send Recovery Code' : 'Update Password'}
                  </button>
                </motion.form>
              )}

              {/* ACCOUNT REGISTRATION VIEW */}
              {view === 'register' && (
                <motion.form
                  key="view-register"
                  variants={authViewVariants}
                  initial="initial"
                  animate="animate"
                  exit="exit"
                  onSubmit={handleRegister}
                  className="space-y-4"
                >
                  <div>
                    <h2 className="font-display text-2xl font-bold text-[#0B1A5B] dark:text-white">
                      Register for Tagoloan Ride
                    </h2>
                    <p className="text-sm text-slate-500 dark:text-slate-400 mt-1">
                      Set up your account to start riding or driving.
                    </p>
                  </div>

                  <div className="grid grid-cols-2 gap-2">
                    <button
                      type="button"
                      onClick={() => setRegRole('passenger')}
                      className={`min-h-[48px] p-3 rounded-2xl border text-left flex items-center gap-2.5 transition-colors ${
                        regRole === 'passenger'
                          ? 'border-[#0F2CD8] bg-[#EFF4FF] dark:bg-blue-950/50 text-[#0F2CD8] dark:text-sky-300'
                          : 'border-slate-200 dark:border-slate-700'
                      }`}
                    >
                      <UserCheck className="w-4 h-4 shrink-0" />
                      <div>
                        <p className="text-xs font-bold">Ride with us</p>
                        <p className="text-[11px] opacity-75">Book trips</p>
                      </div>
                    </button>
                    <button
                      type="button"
                      onClick={() => setRegRole('rider')}
                      className={`min-h-[48px] p-3 rounded-2xl border text-left flex items-center gap-2.5 transition-colors ${
                        regRole === 'rider'
                          ? 'border-[#0F2CD8] bg-[#EFF4FF] dark:bg-blue-950/50 text-[#0F2CD8] dark:text-sky-300'
                          : 'border-slate-200 dark:border-slate-700'
                      }`}
                    >
                      <Car className="w-4 h-4 shrink-0" />
                      <div>
                        <p className="text-xs font-bold">Drive with us</p>
                        <p className="text-[11px] opacity-75">Apply to drive</p>
                      </div>
                    </button>
                  </div>

                  <div className="grid grid-cols-1 sm:grid-cols-2 gap-2.5">
                    <input
                      type="text"
                      required
                      aria-label="Full Name"
                      value={regName}
                      onChange={(e) => setRegName(e.target.value)}
                      placeholder="Full legal name"
                      className="h-11 px-3.5 rounded-xl border border-slate-200 dark:border-slate-700 bg-slate-50/70 dark:bg-slate-800 text-sm"
                    />
                    <input
                      type="tel"
                      required
                      aria-label="Phone Number"
                      value={regPhone}
                      onChange={(e) => setRegPhone(e.target.value)}
                      placeholder="Phone (+63917...)"
                      className="h-11 px-3.5 rounded-xl border border-slate-200 dark:border-slate-700 bg-slate-50/70 dark:bg-slate-800 text-sm"
                    />
                    <input
                      type="email"
                      required
                      aria-label="Email Address"
                      value={regEmail}
                      onChange={(e) => setRegEmail(e.target.value)}
                      placeholder="Email address"
                      className="h-11 px-3.5 rounded-xl border border-slate-200 dark:border-slate-700 bg-slate-50/70 dark:bg-slate-800 text-sm"
                    />
                    <input
                      type="password"
                      required
                      minLength={8}
                      aria-label="Password"
                      value={regPassword}
                      onChange={(e) => setRegPassword(e.target.value)}
                      placeholder="Password (8+ chars)"
                      className="h-11 px-3.5 rounded-xl border border-slate-200 dark:border-slate-700 bg-slate-50/70 dark:bg-slate-800 text-sm"
                    />
                  </div>

                  <AnimatePresence initial={false}>
                    {regRole === 'rider' && (
                      <motion.div
                        key="rider-credentials-drawer"
                        initial={{ opacity: 0, height: 0 }}
                        animate={{ opacity: 1, height: 'auto' }}
                        exit={{ opacity: 0, height: 0 }}
                        transition={{ duration: 0.24, ease: APP_EASE }}
                        className="overflow-hidden"
                      >
                        <div className="p-3.5 rounded-2xl bg-slate-50 dark:bg-slate-800/70 border border-slate-200 dark:border-slate-700 space-y-2.5">
                          <p className="text-xs font-semibold text-slate-800 dark:text-slate-200">
                            Driver & Vehicle Credentials
                          </p>
                          <div className="grid grid-cols-1 sm:grid-cols-2 gap-2">
                            <input
                              type="text"
                              required
                              aria-label="Driver license number"
                              value={regLicense}
                              onChange={(e) => setRegLicense(e.target.value)}
                              placeholder="Driver License No."
                              className="h-10 px-3 rounded-xl border border-slate-200 dark:border-slate-700 bg-white dark:bg-slate-900 text-xs"
                            />
                            <input
                              type="text"
                              required
                              aria-label="Government ID number"
                              value={regGovId}
                              onChange={(e) => setRegGovId(e.target.value)}
                              placeholder="Government ID No."
                              className="h-10 px-3 rounded-xl border border-slate-200 dark:border-slate-700 bg-white dark:bg-slate-900 text-xs"
                            />
                            <select
                              aria-label="Vehicle category"
                              value={regCategoryId}
                              onChange={(e) => setRegCategoryId(e.target.value)}
                              className="h-10 px-3 rounded-xl border border-slate-200 dark:border-slate-700 bg-white dark:bg-slate-900 text-xs"
                            >
                              {categories.map((c) => (
                                <option key={c.id} value={c.id}>
                                  {c.name}
                                </option>
                              ))}
                            </select>
                            <input
                              type="text"
                              required
                              aria-label="Vehicle make and model"
                              value={regVehicleModel}
                              onChange={(e) => setRegVehicleModel(e.target.value)}
                              placeholder="Vehicle Make & Model"
                              className="h-10 px-3 rounded-xl border border-slate-200 dark:border-slate-700 bg-white dark:bg-slate-900 text-xs"
                            />
                            <input
                              type="text"
                              required
                              aria-label="Plate number"
                              value={regPlate}
                              onChange={(e) => setRegPlate(e.target.value)}
                              placeholder="Plate Number"
                              className="h-10 px-3 rounded-xl border border-slate-200 dark:border-slate-700 bg-white dark:bg-slate-900 text-xs"
                            />
                            <input
                              type="text"
                              aria-label="Vehicle color"
                              value={regColor}
                              onChange={(e) => setRegColor(e.target.value)}
                              placeholder="Vehicle Color"
                              className="h-10 px-3 rounded-xl border border-slate-200 dark:border-slate-700 bg-white dark:bg-slate-900 text-xs"
                            />
                          </div>
                        </div>
                      </motion.div>
                    )}
                  </AnimatePresence>

                  <button
                    type="submit"
                    disabled={loading}
                    className="w-full h-12 rounded-2xl bg-[#0F2CD8] hover:bg-[#0B1A5B] active:scale-[0.99] text-white font-semibold text-sm transition-all disabled:opacity-60"
                  >
                    {loading
                      ? 'Creating Account...'
                      : regRole === 'rider'
                        ? 'Submit Application'
                        : 'Create Account'}
                  </button>
                </motion.form>
              )}

              {/* HIDDEN FIRST-RUN SETUP VIEW (only mounted when ?setup=admin is visited directly) */}
              {view === 'admin-setup' && (
                <motion.form
                  key="view-admin-setup"
                  variants={authViewVariants}
                  initial="initial"
                  animate="animate"
                  exit="exit"
                  onSubmit={handleAdminBootstrap}
                  className="space-y-4"
                >
                  <button
                    type="button"
                    onClick={() => switchView('login')}
                    className="inline-flex items-center gap-1.5 text-xs font-semibold text-slate-500 hover:text-slate-900 dark:hover:text-white min-h-[36px]"
                  >
                    <ArrowLeft className="w-3.5 h-3.5" />
                    <span>Back to Sign In</span>
                  </button>

                  <div className="flex items-start gap-3">
                    <div className="w-10 h-10 rounded-xl bg-[#0B1A5B] text-white flex items-center justify-center shrink-0">
                      <ShieldCheck className="w-5 h-5" />
                    </div>
                    <div>
                      <h2 className="font-display text-xl font-bold text-[#0B1A5B] dark:text-white">
                        Initialize Operations Account
                      </h2>
                      <p className="text-xs text-slate-500 dark:text-slate-400 mt-0.5">
                        One-time console setup.
                      </p>
                    </div>
                  </div>

                  <div>
                    <label
                      htmlFor="admin-name"
                      className="block text-xs font-semibold text-slate-700 dark:text-slate-300 mb-1"
                    >
                      Full Name
                    </label>
                    <input
                      id="admin-name"
                      type="text"
                      required
                      value={adminName}
                      onChange={(e) => setAdminName(e.target.value)}
                      className="w-full h-11 px-3.5 rounded-xl border border-slate-200 dark:border-slate-700 bg-slate-50/70 dark:bg-slate-800 text-sm"
                    />
                  </div>

                  <div>
                    <label
                      htmlFor="admin-email"
                      className="block text-xs font-semibold text-slate-700 dark:text-slate-300 mb-1"
                    >
                      Email Address
                    </label>
                    <input
                      id="admin-email"
                      type="email"
                      required
                      value={adminEmail}
                      onChange={(e) => setAdminEmail(e.target.value)}
                      placeholder="admin@rider.app"
                      className="w-full h-11 px-3.5 rounded-xl border border-slate-200 dark:border-slate-700 bg-slate-50/70 dark:bg-slate-800 text-sm"
                    />
                  </div>

                  <div>
                    <label
                      htmlFor="admin-password"
                      className="block text-xs font-semibold text-slate-700 dark:text-slate-300 mb-1"
                    >
                      Password (8+ chars)
                    </label>
                    <input
                      id="admin-password"
                      type="password"
                      required
                      minLength={8}
                      value={adminPassword}
                      onChange={(e) => setAdminPassword(e.target.value)}
                      placeholder="Minimum 8 characters"
                      className="w-full h-11 px-3.5 rounded-xl border border-slate-200 dark:border-slate-700 bg-slate-50/70 dark:bg-slate-800 text-sm"
                    />
                  </div>

                  {envPasscodeConfigured && (
                    <div>
                      <label
                        htmlFor="admin-passcode"
                        className="block text-xs font-semibold text-slate-700 dark:text-slate-300 mb-1"
                      >
                        Setup Passcode
                      </label>
                      <input
                        id="admin-passcode"
                        type="password"
                        required
                        value={adminPasscode}
                        onChange={(e) => setAdminPasscode(e.target.value)}
                        className="w-full h-11 px-3.5 rounded-xl border border-slate-200 dark:border-slate-700 bg-slate-50/70 dark:bg-slate-800 text-sm"
                      />
                    </div>
                  )}

                  <button
                    type="submit"
                    disabled={loading}
                    className="w-full h-12 rounded-2xl bg-[#0B1A5B] hover:bg-[#0F2CD8] text-white font-semibold text-sm flex items-center justify-center gap-2 transition-colors disabled:opacity-60"
                  >
                    <CheckCircle2 className="w-4 h-4" />
                    <span>{loading ? 'Creating...' : 'Create & Continue'}</span>
                  </button>
                </motion.form>
              )}
              </AnimatePresence>
            </motion.div>
            </motion.div>
          )}
        </AnimatePresence>
      </main>
    </div>
  );
}
