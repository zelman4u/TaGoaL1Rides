import { useEffect, useMemo, useState } from 'react';
import { AnimatePresence, motion } from 'motion/react';
import {
  AlertTriangle,
  ArrowLeft,
  ArrowLeftRight,
  Bell,
  Bike,
  Calendar,
  Car,
  CheckCircle2,
  CreditCard,
  Download,
  FileText,
  Home,
  LogOut,
  MapPin,
  Moon,
  Phone,
  Plus,
  Search,
  Share2,
  ShieldAlert,
  Sparkles,
  Star,
  Sun,
  User as UserIcon,
  Users,
  Wallet,
  X,
} from 'lucide-react';
import { api, type AuthSession } from '../../lib/api';
import {
  SPRING_PILL,
  modalBackdropVariants,
  modalSheetVariants,
  tabContentVariants,
} from '../../lib/motionPresets';
import { InteractiveMap, type MapMarkerRider } from '../InteractiveMap';
import {
  calculateCancellationFee,
  estimateTravelMinutes,
  haversineDistanceKm,
} from '../../shared/pricing';
import type {
  BookingStatus,
  EnrichedBooking,
  FareRule,
  GeoPoint,
  NearbyDriverOption,
  NotificationRecord,
  PaymentMethod,
  PaymentRecord,
  RideCategory,
  SavedLocation,
  SupportTicket,
  TransactionRecord,
} from '../../shared/types';

interface PassengerPortalProps {
  session: AuthSession;
  categories: RideCategory[];
  fareRule: FareRule;
  locations: GeoPoint[];
  darkMode: boolean;
  onToggleDark: () => void;
  onSessionUpdate: (session: AuthSession) => void;
  onLogout: () => void;
  lastWsEvent: { type: string; payload: unknown } | null;
}

type PassengerTab = 'home' | 'trips' | 'wallet' | 'profile';
type BookingStep = 'form' | 'drivers' | 'active';

const TRIP_STEPS: Array<{ key: BookingStatus; label: string }> = [
  { key: 'searching', label: 'Searching for Rider' },
  { key: 'assigned', label: 'Rider Assigned' },
  { key: 'arriving', label: 'Rider Arriving' },
  { key: 'arrived', label: 'Rider Arrived' },
  { key: 'started', label: 'Trip Started' },
  { key: 'completed', label: 'Trip Completed' },
];

function CategoryIcon({ slug, active }: { slug: RideCategory['slug']; active: boolean }) {
  const cls = `w-5 h-5 ${active ? 'text-white' : 'text-slate-700 dark:text-slate-200'}`;
  if (slug === 'motorcycle' || slug === 'tricycle') return <Bike className={cls} />;
  return <Car className={cls} />;
}

export function PassengerPortal({
  session,
  categories,
  fareRule,
  locations,
  darkMode,
  onToggleDark,
  onSessionUpdate,
  onLogout,
  lastWsEvent,
}: PassengerPortalProps) {
  const [activeTab, setActiveTab] = useState<PassengerTab>('home');
  const [step, setStep] = useState<BookingStep>('form');

  const activeCategories = useMemo(() => categories.filter((c) => c.active), [categories]);
  const [selectedCategoryId, setSelectedCategoryId] = useState<string>(
    activeCategories[0]?.id ?? 'cat_car',
  );
  const [rideMode, setRideMode] = useState<'single' | 'group'>('single');
  const [passengerCount, setPassengerCount] = useState(1);
  const [departDate, setDepartDate] = useState(() => new Date().toISOString().slice(0, 16));
  const [searchQuery, setSearchQuery] = useState('');

  const [pickup, setPickup] = useState<GeoPoint>(locations[0]);
  const [destination, setDestination] = useState<GeoPoint>(locations[1]);
  const [selectingFor, setSelectingFor] = useState<'pickup' | 'destination'>('destination');
  const [paymentMethod, setPaymentMethod] = useState<PaymentMethod>('ewallet');

  const [nearbyDrivers, setNearbyDrivers] = useState<NearbyDriverOption[]>([]);
  const [bookings, setBookings] = useState<EnrichedBooking[]>([]);
  const [payments, setPayments] = useState<PaymentRecord[]>([]);
  const [transactions, setTransactions] = useState<TransactionRecord[]>([]);
  const [notifications, setNotifications] = useState<NotificationRecord[]>([]);
  const [tickets, setTickets] = useState<SupportTicket[]>([]);
  const [liveWsRiderTimes, setLiveWsRiderTimes] = useState<Record<string, number>>({});
  const [wsBreadcrumbs, setWsBreadcrumbs] = useState<
    Array<Pick<GeoPoint, 'mapX' | 'mapY'> & Partial<Pick<GeoPoint, 'lat' | 'lng'>>>
  >([]);

  const [loading, setLoading] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [toast, setToast] = useState<string | null>(null);

  // Modals & Drawers
  const [showNotifs, setShowNotifs] = useState(false);
  const [gatewayModalPayment, setGatewayModalPayment] = useState<PaymentRecord | null>(null);
  const [gwRef, setGwRef] = useState('GW-VISA-884120');
  const [gwAuthCode, setGwAuthCode] = useState('4242');
  const [topupAmount, setTopupAmount] = useState('25');
  const [showTopupModal, setShowTopupModal] = useState(false);
  const [receiptBooking, setReceiptBooking] = useState<EnrichedBooking | null>(null);
  const [contactOpen, setContactOpen] = useState(false);
  const [sosModalOpen, setSosModalOpen] = useState(false);
  const [sosSubject, setSosSubject] = useState('Emergency Assistance');
  const [sosCategory, setSosCategory] = useState<SupportTicket['category']>('sos');
  const [sosDesc, setSosDesc] = useState('');

  // Rating state
  const [rateStars, setRateStars] = useState(5);
  const [rateComment, setRateComment] = useState('');

  // Profile editing
  const [editName, setEditName] = useState(session.user.fullName);
  const [editPhone, setEditPhone] = useState(session.user.phone);

  const selectedCategory =
    activeCategories.find((c) => c.id === selectedCategoryId) ?? activeCategories[0];

  const routeDistanceKm = useMemo(
    () => haversineDistanceKm(pickup, destination),
    [pickup, destination],
  );
  const routeEtaMin = useMemo(
    () => estimateTravelMinutes(routeDistanceKm, selectedCategory?.slug ?? 'car'),
    [routeDistanceKm, selectedCategory],
  );

  const activeBooking = useMemo(
    () =>
      bookings.find((b) =>
        ['searching', 'assigned', 'arriving', 'arrived', 'started'].includes(b.status),
      ) ?? null,
    [bookings],
  );

  const latestCompletedUnpaidOrUnrated = useMemo(
    () =>
      bookings.find(
        (b) => b.status === 'completed' && (b.paymentStatus !== 'paid' || !b.passengerRating),
      ) ?? null,
    [bookings],
  );

  const focusedBooking = activeBooking ?? (step === 'active' ? bookings[0] ?? null : null);

  async function loadAllData() {
    try {
      const [bRes, pRes, nRes, tRes, meRes] = await Promise.all([
        api.getMyBookings(),
        api.getMyPayments(),
        api.getNotifications(),
        api.getMyTickets(),
        api.me(),
      ]);
      setBookings(bRes.bookings);
      setPayments(pRes.payments);
      setTransactions(pRes.transactions);
      setNotifications(nRes.notifications);
      setTickets(tRes.tickets);
      onSessionUpdate({ ...meRes, token: session.token });
    } catch {
      // silent refresh error
    }
  }

  async function refreshNearbyDrivers(catId = selectedCategoryId) {
    try {
      const res = await api.getNearbyDrivers({
        categoryId: catId,
        pickupLat: pickup.lat,
        pickupLng: pickup.lng,
        destLat: destination.lat,
        destLng: destination.lng,
        rideMode,
      });
      setNearbyDrivers(res.options);
    } catch {
      // ignore
    }
  }

  useEffect(() => {
    loadAllData();
  }, []);

  useEffect(() => {
    refreshNearbyDrivers();
  }, [pickup, destination, selectedCategoryId, rideMode]);

  useEffect(() => {
    if (activeBooking) {
      setStep('active');
    }
  }, [activeBooking?.id]);

  // Real-time WebSocket updates
  useEffect(() => {
    if (!lastWsEvent) return;
    if (lastWsEvent.type === 'booking:updated') {
      const updated = lastWsEvent.payload as EnrichedBooking;
      setBookings((prev) => {
        const exists = prev.some((b) => b.id === updated.id);
        if (exists) return prev.map((b) => (b.id === updated.id ? updated : b));
        return [updated, ...prev];
      });
      api.getNotifications().then((r) => setNotifications(r.notifications)).catch(() => {});
    } else if (lastWsEvent.type === 'rider:location') {
      const loc = lastWsEvent.payload as {
        bookingId?: string;
        riderId: string;
        currentLocation: NearbyDriverOption['currentLocation'];
      };
      const updatedAtMs = Date.now();
      setLiveWsRiderTimes((prev) => ({ ...prev, [loc.riderId]: updatedAtMs }));
      if (loc.bookingId) {
        setWsBreadcrumbs((prev) => [
          ...prev.slice(-24),
          {
            lat: loc.currentLocation.lat,
            lng: loc.currentLocation.lng,
            mapX: loc.currentLocation.mapX,
            mapY: loc.currentLocation.mapY,
          },
        ]);
      }
      setBookings((prev) =>
        prev.map((b) =>
          b.id === loc.bookingId && b.rider
            ? { ...b, rider: { ...b.rider, currentLocation: loc.currentLocation } }
            : b,
        ),
      );
      setNearbyDrivers((prev) =>
        prev.map((d) =>
          d.riderId === loc.riderId ? { ...d, currentLocation: loc.currentLocation } : d,
        ),
      );
    } else if (lastWsEvent.type === 'rider:availability') {
      refreshNearbyDrivers();
    }
  }, [lastWsEvent]);

  const showToast = (msg: string) => {
    setToast(msg);
    setTimeout(() => setToast(null), 3500);
  };

  async function handleSearchDrivers() {
    setError(null);
    if (pickup.name === destination.name) {
      setError('Pickup and destination must be different locations.');
      return;
    }
    setLoading(true);
    try {
      const res = await api.getNearbyDrivers({
        categoryId: selectedCategoryId,
        pickupLat: pickup.lat,
        pickupLng: pickup.lng,
        destLat: destination.lat,
        destLng: destination.lng,
        rideMode,
      });
      if (res.options.length === 0) {
        // Fallback to searching all active categories so passenger still sees available drivers
        const allRes = await api.getNearbyDrivers({
          pickupLat: pickup.lat,
          pickupLng: pickup.lng,
          destLat: destination.lat,
          destLng: destination.lng,
          rideMode,
        });
        setNearbyDrivers(allRes.options);
      } else {
        setNearbyDrivers(res.options);
      }
      setStep('drivers');
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Unable to fetch nearby drivers.');
    } finally {
      setLoading(false);
    }
  }

  async function handleBookNow(driver: NearbyDriverOption) {
    setError(null);
    setLoading(true);
    try {
      const booking = await api.createBooking({
        pickup,
        destination,
        categoryId: driver.category.id,
        rideMode,
        passengerCount,
        scheduledFor: departDate,
        paymentMethod,
        preferredRiderId: driver.riderId,
      });
      setBookings((prev) => [booking, ...prev.filter((b) => b.id !== booking.id)]);
      setStep('active');
      showToast('Ride requested! Waiting for an approved rider to accept.');
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Failed to create booking.');
    } finally {
      setLoading(false);
    }
  }

  async function handleCancelBooking(booking: EnrichedBooking) {
    setError(null);
    setLoading(true);
    try {
      const updated = await api.cancelBooking(booking.id, 'Cancelled by passenger');
      setBookings((prev) => prev.map((b) => (b.id === updated.id ? updated : b)));
      showToast('Booking cancelled.');
      await loadAllData();
      setStep('form');
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Could not cancel booking.');
    } finally {
      setLoading(false);
    }
  }

  async function handlePayBooking(booking: EnrichedBooking, method: PaymentMethod) {
    setError(null);
    setLoading(true);
    try {
      const res = await api.payBooking(booking.id, method);
      if (res.requiresGatewayConfirmation && res.payment) {
        setGatewayModalPayment(res.payment);
        setBookings((prev) => prev.map((b) => (b.id === res.booking.id ? res.booking : b)));
        return;
      }
      setBookings((prev) => prev.map((b) => (b.id === res.booking.id ? res.booking : b)));
      await loadAllData();
      showToast(
        method === 'ewallet'
          ? 'Paid via E-Wallet. Digital receipt generated.'
          : 'Cash payment method selected. Pay driver upon arrival.',
      );
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Payment error.');
    } finally {
      setLoading(false);
    }
  }

  async function handleStartTopup() {
    setError(null);
    setLoading(true);
    try {
      const amt = Number(topupAmount);
      const res = await api.topupWallet(amt);
      setShowTopupModal(false);
      setGatewayModalPayment(res.payment);
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Top-up failed.');
    } finally {
      setLoading(false);
    }
  }

  async function handleConfirmGateway() {
    if (!gatewayModalPayment) return;
    setError(null);
    setLoading(true);
    try {
      await api.confirmGatewayPayment(gatewayModalPayment.id, gwRef, gwAuthCode);
      setGatewayModalPayment(null);
      await loadAllData();
      showToast('Verified gateway transaction confirmed.');
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Gateway verification failed.');
    } finally {
      setLoading(false);
    }
  }

  async function handleSubmitRating(bookingId: string) {
    setError(null);
    setLoading(true);
    try {
      const updated = await api.rateBooking(bookingId, rateStars, rateComment);
      setBookings((prev) => prev.map((b) => (b.id === updated.id ? updated : b)));
      setRateComment('');
      showToast('Thank you for rating your rider!');
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Rating failed.');
    } finally {
      setLoading(false);
    }
  }

  async function handleSubmitSupport(e: React.FormEvent) {
    e.preventDefault();
    setError(null);
    setLoading(true);
    try {
      const ticket = await api.createSupportTicket({
        bookingId: focusedBooking?.id,
        category: sosCategory,
        subject: sosSubject,
        description: sosDesc,
      });
      setTickets((prev) => [ticket, ...prev]);
      setSosModalOpen(false);
      setSosDesc('');
      showToast('Safety/support report submitted to Tagoloan Ride Operations.');
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Could not submit report.');
    } finally {
      setLoading(false);
    }
  }

  async function handleSaveLocation(label: SavedLocation['label'], point: GeoPoint) {
    const existing = session.passengerProfile?.savedLocations ?? [];
    const next: SavedLocation[] = [
      ...existing.filter((s) => s.label !== label || s.name !== point.name),
      { ...point, id: `loc_${Date.now()}`, label },
    ];
    try {
      const updated = await api.updateProfile({ savedLocations: next });
      onSessionUpdate({ ...updated, token: session.token });
      showToast(`Saved "${point.name}" as ${label}.`);
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Could not save location.');
    }
  }

  async function handleSaveProfile(e: React.FormEvent) {
    e.preventDefault();
    setLoading(true);
    try {
      const updated = await api.updateProfile({ fullName: editName, phone: editPhone });
      onSessionUpdate({ ...updated, token: session.token });
      showToast('Profile updated.');
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Profile update failed.');
    } finally {
      setLoading(false);
    }
  }

  function downloadReceiptText(b: EnrichedBooking) {
    const text = [
      'TAGOLOAN RIDE — OFFICIAL DIGITAL RECEIPT',
      `Booking ID: ${b.id}`,
      `Date: ${new Date(b.createdAt).toLocaleString()}`,
      `Passenger: ${session.user.fullName}`,
      `Rider: ${b.rider?.fullName ?? 'N/A'} (${b.rider?.vehicle?.makeModel ?? ''} ${b.rider?.vehicle?.plateNumber ?? ''})`,
      `Pickup: ${b.pickup.name} (${b.pickup.district})`,
      `Destination: ${b.destination.name} (${b.destination.district})`,
      `Distance: ${b.distanceKm} km | Est. Time: ${b.estimatedMinutes} mins`,
      '-------------------------------------------',
      `Base Fare:       ₱${b.fareBreakdown.baseFare.toFixed(2)}`,
      `Distance Fare:   ₱${b.fareBreakdown.distanceFare.toFixed(2)}`,
      `Time Fare:       ₱${b.fareBreakdown.timeFare.toFixed(2)}`,
      `Waiting Charge:  ₱${b.fareBreakdown.waitingFare.toFixed(2)}`,
      `TOTAL FARE:      ₱${b.finalFare.toFixed(2)}`,
      `Payment Method:  ${b.paymentMethod.toUpperCase()}`,
      `Payment Status:  ${b.paymentStatus.toUpperCase()}`,
    ].join('\n');
    const blob = new Blob([text], { type: 'text/plain;charset=utf-8' });
    const url = URL.createObjectURL(blob);
    const a = document.createElement('a');
    a.href = url;
    a.download = `Tagoloan-Ride-Receipt-${b.id}.txt`;
    a.click();
    URL.revokeObjectURL(url);
  }

  const unreadCount = notifications.filter((n) => !n.read).length;
  const walletBalance = session.passengerProfile?.walletBalance ?? 0;
  const firstName = session.user.fullName.split(' ')[0];

  const filteredLocations = useMemo(() => {
    const q = searchQuery.trim().toLowerCase();
    if (!q) return locations;
    return locations.filter(
      (l) =>
        l.name.toLowerCase().includes(q) ||
        l.district.toLowerCase().includes(q) ||
        l.address.toLowerCase().includes(q),
    );
  }, [locations, searchQuery]);

  const mapMarkers: MapMarkerRider[] = useMemo(() => {
    if (focusedBooking?.rider) {
      return [
        {
          id: focusedBooking.rider.id,
          label: focusedBooking.rider.fullName,
          lat: focusedBooking.rider.currentLocation.lat,
          lng: focusedBooking.rider.currentLocation.lng,
          mapX: focusedBooking.rider.currentLocation.mapX,
          mapY: focusedBooking.rider.currentLocation.mapY,
          isOnline: true,
          isAssigned: true,
          vehicleSlug: focusedBooking.category?.slug,
          liveUpdatedAt: liveWsRiderTimes[focusedBooking.rider.id] ?? 0,
        },
      ];
    }
    return nearbyDrivers.map((d) => ({
      id: d.riderId,
      label: d.fullName,
      lat: d.currentLocation.lat,
      lng: d.currentLocation.lng,
      mapX: d.currentLocation.mapX,
      mapY: d.currentLocation.mapY,
      isOnline: true,
      vehicleSlug: d.category?.slug,
      liveUpdatedAt: liveWsRiderTimes[d.riderId] ?? 0,
    }));
  }, [focusedBooking, nearbyDrivers, liveWsRiderTimes]);

  return (
    <div className="min-h-screen bg-[#F5F6FA] dark:bg-slate-950 text-slate-900 dark:text-slate-100 pb-24 lg:pb-10">
      {/* Top Bar (3 Zones) */}
      <header className="sticky top-0 z-40 bg-white/90 dark:bg-slate-900/90 backdrop-blur-md border-b border-slate-200/80 dark:border-slate-800">
        <div className="max-w-7xl mx-auto px-3 sm:px-6 h-16 flex items-center justify-between gap-2 sm:gap-4">
          {/* Left: Avatar + Wallet Balance matching reference UI */}
          <div className="flex items-center gap-2 sm:gap-3 min-w-0">
            <img
              src={session.user.avatarUrl}
              alt={session.user.fullName}
              referrerPolicy="no-referrer"
              className="w-9 h-9 sm:w-10 sm:h-10 rounded-full object-cover border border-slate-200 dark:border-slate-700 shrink-0"
            />
            <div className="min-w-0">
              <p className="font-mono text-sm font-bold tabular-nums text-slate-900 dark:text-white leading-tight">
                ₱{walletBalance.toFixed(2)}
              </p>
              <button
                type="button"
                onClick={() => setShowTopupModal(true)}
                className="text-[11px] sm:text-xs font-medium text-[#0F2CD8] dark:text-sky-400 hover:underline flex items-center gap-1 whitespace-nowrap"
              >
                <Wallet className="w-3 h-3 shrink-0" />
                <span>Top up credit</span>
              </button>
            </div>
          </div>

          {/* Center: Desktop Tab Navigation */}
          <nav
            aria-label="Passenger portal navigation"
            className="hidden lg:flex items-center gap-1 p-1 bg-slate-100 dark:bg-slate-800 rounded-xl"
          >
            {[
              { id: 'home', label: 'Home' },
              { id: 'trips', label: 'Trips' },
              { id: 'wallet', label: 'Wallet' },
              { id: 'profile', label: 'Profile' },
            ].map((t) => (
              <button
                key={t.id}
                type="button"
                onClick={() => setActiveTab(t.id as PassengerTab)}
                className={`px-4 py-1.5 text-sm font-semibold rounded-lg transition-colors whitespace-nowrap shrink-0 ${
                  activeTab === t.id
                    ? 'bg-[#0F2CD8] text-white shadow-sm'
                    : 'text-slate-600 dark:text-slate-300 hover:text-slate-900 dark:hover:text-white'
                }`}
              >
                {t.label}
              </button>
            ))}
          </nav>

          {/* Right: Actions */}
          <div className="flex items-center gap-1.5 sm:gap-2 shrink-0">
            <button
              type="button"
              onClick={() => {
                setSosCategory('sos');
                setSosSubject('Emergency SOS Alert');
                setSosModalOpen(true);
              }}
              aria-label="Emergency SOS"
              className="h-9 sm:h-10 px-2.5 sm:px-3 rounded-xl bg-red-50 dark:bg-red-950/60 text-red-600 dark:text-red-400 border border-red-200 dark:border-red-900 text-xs font-bold flex items-center gap-1.5 hover:bg-red-100 transition-colors whitespace-nowrap"
            >
              <ShieldAlert className="w-4 h-4" />
              <span className="hidden sm:inline">SOS</span>
            </button>

            <div className="relative">
              <button
                type="button"
                onClick={() => {
                  setShowNotifs((v) => !v);
                  if (unreadCount > 0) {
                    api.markNotificationsRead().then(() =>
                      setNotifications((prev) => prev.map((n) => ({ ...n, read: true }))),
                    );
                  }
                }}
                aria-label="Notifications"
                className="w-9 h-9 sm:w-10 sm:h-10 rounded-xl bg-slate-100 dark:bg-slate-800 flex items-center justify-center text-slate-700 dark:text-slate-200 hover:bg-slate-200 dark:hover:bg-slate-700 transition-colors relative"
              >
                <Bell className="w-4 h-4" />
                {unreadCount > 0 && (
                  <span className="absolute -top-1 -right-1 w-4 h-4 rounded-full bg-red-500 text-white text-[10px] font-bold flex items-center justify-center">
                    {unreadCount}
                  </span>
                )}
              </button>

              {showNotifs && (
                <div className="absolute right-0 mt-2 w-80 rounded-2xl bg-white dark:bg-slate-900 border border-slate-200 dark:border-slate-800 shadow-xl p-4 z-50">
                  <div className="flex items-center justify-between mb-3">
                    <h3 className="font-display text-sm font-bold">Notifications</h3>
                    <button
                      type="button"
                      onClick={() => setShowNotifs(false)}
                      aria-label="Close notifications"
                      className="text-slate-400 hover:text-slate-600"
                    >
                      <X className="w-4 h-4" />
                    </button>
                  </div>
                  {notifications.length === 0 ? (
                    <p className="text-xs text-slate-500 py-4 text-center">No notifications yet.</p>
                  ) : (
                    <div className="space-y-2.5 max-h-64 overflow-y-auto">
                      {notifications.slice(0, 8).map((n) => (
                        <div
                          key={n.id}
                          className="p-2.5 rounded-xl bg-slate-50 dark:bg-slate-800/70 text-xs"
                        >
                          <p className="font-semibold text-slate-900 dark:text-white">{n.title}</p>
                          <p className="text-slate-600 dark:text-slate-300 mt-0.5">{n.message}</p>
                        </div>
                      ))}
                    </div>
                  )}
                </div>
              )}
            </div>

            <button
              type="button"
              onClick={onToggleDark}
              aria-label={darkMode ? 'Switch to light theme' : 'Switch to dark theme'}
              className="w-10 h-10 rounded-xl bg-slate-100 dark:bg-slate-800 flex items-center justify-center text-slate-700 dark:text-slate-200"
            >
              {darkMode ? <Sun className="w-4 h-4" /> : <Moon className="w-4 h-4" />}
            </button>

            <button
              type="button"
              onClick={onLogout}
              aria-label="Sign out"
              className="h-10 px-3 rounded-xl border border-slate-200 dark:border-slate-700 text-xs font-semibold text-slate-700 dark:text-slate-200 hover:bg-slate-100 dark:hover:bg-slate-800 flex items-center gap-1.5 whitespace-nowrap"
            >
              <LogOut className="w-3.5 h-3.5" />
              <span className="hidden sm:inline">Sign Out</span>
            </button>
          </div>
        </div>
      </header>

      {/* Feedback Banner */}
      <div className="max-w-7xl mx-auto px-4 sm:px-6 pt-4">
        {error && (
          <div
            role="alert"
            className="mb-4 p-3.5 rounded-2xl bg-red-50 dark:bg-red-950/50 border border-red-200 dark:border-red-900 text-red-700 dark:text-red-300 text-sm flex items-center justify-between gap-3"
          >
            <span>{error}</span>
            <button type="button" onClick={() => setError(null)} aria-label="Dismiss error">
              <X className="w-4 h-4" />
            </button>
          </div>
        )}
        {toast && (
          <div
            role="status"
            className="mb-4 p-3.5 rounded-2xl bg-emerald-50 dark:bg-emerald-950/60 border border-emerald-200 dark:border-emerald-900 text-emerald-800 dark:text-emerald-200 text-sm flex items-center gap-2"
          >
            <CheckCircle2 className="w-4 h-4 shrink-0" />
            <span>{toast}</span>
          </div>
        )}
      </div>

      {/* MAIN CONTENT */}
      <main className="max-w-7xl mx-auto px-4 sm:px-6 pt-2">
        <AnimatePresence mode="wait">
          {activeTab === 'home' && (
            <motion.div
              key="passenger-tab-home"
              variants={tabContentVariants}
              initial="initial"
              animate="animate"
              exit="exit"
              className="grid grid-cols-1 lg:grid-cols-12 gap-6 items-start"
            >
              {/* LEFT PANEL: Booking / Driver Selection / Live Tracking */}
              <div className="lg:col-span-5 space-y-5">
                <AnimatePresence mode="wait">
                  {/* STEP 1: BOOKING FORM */}
                  {step === 'form' && (
                    <motion.div
                      key="passenger-step-form"
                      variants={tabContentVariants}
                      initial="initial"
                      animate="animate"
                      exit="exit"
                      className="bg-white dark:bg-slate-900 rounded-3xl border border-slate-200/80 dark:border-slate-800 p-6 shadow-sm space-y-5"
                    >
                  <div>
                    <h1 className="font-display text-3xl font-bold tracking-tight text-slate-900 dark:text-white leading-tight text-balance">
                      Hello {firstName},
                      <span className="block text-[#0F2CD8] dark:text-sky-400">
                        Where to go?
                      </span>
                    </h1>
                  </div>

                  {/* Completed unpaid/unrated reminder */}
                  {latestCompletedUnpaidOrUnrated && (
                    <div className="p-3.5 rounded-2xl bg-[#EFF4FF] dark:bg-blue-950/40 border border-blue-200 dark:border-blue-900 flex items-center justify-between gap-3">
                      <div className="text-xs">
                        <p className="font-bold text-[#0B1A5B] dark:text-sky-300">
                          Recent Trip Action Needed
                        </p>
                        <p className="text-slate-600 dark:text-slate-300">
                          {latestCompletedUnpaidOrUnrated.pickup.name} →{' '}
                          {latestCompletedUnpaidOrUnrated.destination.name}
                        </p>
                      </div>
                      <button
                        type="button"
                        onClick={() => setStep('active')}
                        className="px-3 py-1.5 rounded-xl bg-[#0F2CD8] text-white text-xs font-semibold whitespace-nowrap shrink-0"
                      >
                        {latestCompletedUnpaidOrUnrated.paymentStatus !== 'paid'
                          ? 'Pay Fare'
                          : 'Rate Rider'}
                      </button>
                    </div>
                  )}

                  {/* Destination Search */}
                  <div>
                    <div className="relative">
                      <Search className="w-4 h-4 text-slate-400 absolute left-4 top-1/2 -translate-y-1/2" />
                      <input
                        type="text"
                        aria-label="Enter destination"
                        value={searchQuery}
                        onChange={(e) => setSearchQuery(e.target.value)}
                        placeholder="Enter destination or hub..."
                        className="w-full h-12 pl-11 pr-4 rounded-2xl bg-[#F5F6FA] dark:bg-slate-800 border border-slate-200/70 dark:border-slate-700 text-sm focus:outline-none focus:ring-2 focus:ring-[#0F2CD8]"
                      />
                    </div>
                    {searchQuery.trim().length > 0 && (
                      <div className="mt-2 rounded-2xl border border-slate-200 dark:border-slate-700 bg-white dark:bg-slate-900 divide-y divide-slate-100 dark:divide-slate-800 max-h-44 overflow-y-auto">
                        {filteredLocations.map((loc) => (
                          <button
                            key={loc.name}
                            type="button"
                            onClick={() => {
                              setDestination(loc);
                              setSearchQuery('');
                            }}
                            className="w-full px-4 py-2.5 text-left hover:bg-slate-50 dark:hover:bg-slate-800 flex items-center justify-between text-xs"
                          >
                            <div>
                              <p className="font-semibold text-slate-900 dark:text-white">
                                {loc.name}
                              </p>
                              <p className="text-slate-500">{loc.address}</p>
                            </div>
                            <span className="text-[#0F2CD8] dark:text-sky-400 font-medium">
                              Set To
                            </span>
                          </button>
                        ))}
                      </div>
                    )}
                  </div>

                  {/* Vehicle Category Selector (from Admin Config) */}
                  <div>
                    <div className="grid grid-cols-4 gap-2">
                      {activeCategories.map((cat) => {
                        const isSelected = cat.id === selectedCategory?.id;
                        return (
                          <button
                            key={cat.id}
                            type="button"
                            onClick={() => setSelectedCategoryId(cat.id)}
                            className="flex flex-col items-center gap-1.5 py-1.5 group"
                          >
                            <span
                              className={`w-13 h-13 rounded-full flex items-center justify-center transition-all ${
                                isSelected
                                  ? 'bg-[#0F2CD8] text-white shadow-md shadow-blue-900/20'
                                  : 'bg-[#F5F6FA] dark:bg-slate-800 text-slate-700 dark:text-slate-200 group-hover:bg-slate-200 dark:group-hover:bg-slate-700'
                              }`}
                            >
                              <CategoryIcon slug={cat.slug} active={isSelected} />
                            </span>
                            <span
                              className={`text-[11px] font-semibold text-center leading-tight ${
                                isSelected
                                  ? 'text-[#0F2CD8] dark:text-sky-400'
                                  : 'text-slate-600 dark:text-slate-400'
                              }`}
                            >
                              {cat.name.replace(' Ride', '')}
                            </span>
                          </button>
                        );
                      })}
                    </div>
                  </div>

                  {/* From / To Route Selector with Swap */}
                  <div className="grid grid-cols-[1fr_auto_1fr] items-stretch gap-2">
                    <div className="p-3.5 rounded-2xl bg-[#F5F6FA] dark:bg-slate-800 border border-slate-200/70 dark:border-slate-700">
                      <label
                        htmlFor="pickup-select"
                        className="block text-[11px] font-medium text-slate-500 dark:text-slate-400"
                      >
                        From
                      </label>
                      <select
                        id="pickup-select"
                        value={pickup.name}
                        onChange={(e) => {
                          const found = locations.find((l) => l.name === e.target.value);
                          if (found) setPickup(found);
                        }}
                        className="w-full mt-0.5 bg-transparent font-display text-sm font-bold text-slate-900 dark:text-white focus:outline-none truncate"
                      >
                        {locations.map((loc) => (
                          <option
                            key={loc.name}
                            value={loc.name}
                            className="bg-white dark:bg-slate-900"
                          >
                            {loc.name}
                          </option>
                        ))}
                      </select>
                      <p className="text-[11px] text-slate-500 truncate mt-0.5">
                        {pickup.district}
                      </p>
                    </div>

                    <button
                      type="button"
                      onClick={() => {
                        setPickup(destination);
                        setDestination(pickup);
                      }}
                      aria-label="Swap pickup and destination"
                      className="self-center w-10 h-10 rounded-full bg-white dark:bg-slate-800 border border-slate-200 dark:border-slate-700 shadow-sm flex items-center justify-center text-slate-700 dark:text-slate-200 hover:border-[#0F2CD8] transition-colors"
                    >
                      <ArrowLeftRight className="w-4 h-4" />
                    </button>

                    <div className="p-3.5 rounded-2xl bg-[#F5F6FA] dark:bg-slate-800 border border-slate-200/70 dark:border-slate-700">
                      <label
                        htmlFor="dest-select"
                        className="block text-[11px] font-medium text-slate-500 dark:text-slate-400"
                      >
                        To
                      </label>
                      <select
                        id="dest-select"
                        value={destination.name}
                        onChange={(e) => {
                          const found = locations.find((l) => l.name === e.target.value);
                          if (found) setDestination(found);
                        }}
                        className="w-full mt-0.5 bg-transparent font-display text-sm font-bold text-slate-900 dark:text-white focus:outline-none truncate"
                      >
                        {locations.map((loc) => (
                          <option
                            key={loc.name}
                            value={loc.name}
                            className="bg-white dark:bg-slate-900"
                          >
                            {loc.name}
                          </option>
                        ))}
                      </select>
                      <p className="text-[11px] text-slate-500 truncate mt-0.5">
                        {destination.district}
                      </p>
                    </div>
                  </div>

                  {/* Saved Locations Shortcuts */}
                  {(session.passengerProfile?.savedLocations?.length ?? 0) > 0 && (
                    <div className="flex items-center gap-2 flex-wrap text-xs">
                      <span className="text-slate-400">Saved:</span>
                      {session.passengerProfile!.savedLocations.map((loc) => (
                        <button
                          key={loc.id}
                          type="button"
                          onClick={() => setDestination(loc)}
                          className="px-2.5 py-1 rounded-lg bg-slate-100 dark:bg-slate-800 hover:bg-[#EFF4FF] hover:text-[#0F2CD8] font-medium transition-colors"
                        >
                          {loc.label}: {loc.name}
                        </button>
                      ))}
                    </div>
                  )}

                  {/* Departing On & Ride Mode / Passengers */}
                  <div className="grid grid-cols-2 gap-3">
                    <div className="p-3 rounded-2xl bg-[#F5F6FA] dark:bg-slate-800 border border-slate-200/70 dark:border-slate-700">
                      <label
                        htmlFor="depart-date"
                        className="block text-[11px] font-medium text-slate-500"
                      >
                        Departing on
                      </label>
                      <div className="flex items-center gap-1.5 mt-1">
                        <Calendar className="w-3.5 h-3.5 text-slate-500 shrink-0" />
                        <input
                          id="depart-date"
                          type="datetime-local"
                          value={departDate}
                          onChange={(e) => setDepartDate(e.target.value)}
                          className="w-full bg-transparent text-xs font-semibold text-slate-900 dark:text-white focus:outline-none"
                        />
                      </div>
                    </div>

                    <div className="p-3 rounded-2xl bg-[#F5F6FA] dark:bg-slate-800 border border-slate-200/70 dark:border-slate-700">
                      <label
                        htmlFor="passenger-count"
                        className="block text-[11px] font-medium text-slate-500"
                      >
                        Passengers
                      </label>
                      <div className="flex items-center gap-1.5 mt-1">
                        <Users className="w-3.5 h-3.5 text-slate-500 shrink-0" />
                        <select
                          id="passenger-count"
                          value={passengerCount}
                          onChange={(e) => setPassengerCount(Number(e.target.value))}
                          className="w-full bg-transparent text-xs font-semibold text-slate-900 dark:text-white focus:outline-none"
                        >
                          {Array.from(
                            { length: selectedCategory?.maxPassengers ?? 4 },
                            (_, i) => i + 1,
                          ).map((n) => (
                            <option key={n} value={n} className="bg-white dark:bg-slate-900">
                              {n} {n === 1 ? 'Passenger' : 'Passengers'}
                            </option>
                          ))}
                        </select>
                      </div>
                    </div>
                  </div>

                  {/* Single vs Group Ride toggle matching Screen 2 */}
                  <div className="grid grid-cols-2 gap-2">
                    <button
                      type="button"
                      onClick={() => setRideMode('single')}
                      className={`h-11 rounded-xl border text-xs font-semibold transition-colors ${
                        rideMode === 'single'
                          ? 'border-[#0F2CD8] bg-[#EFF4FF] dark:bg-blue-950/60 text-[#0F2CD8] dark:text-sky-300'
                          : 'border-slate-200 dark:border-slate-700 text-slate-600 dark:text-slate-300'
                      }`}
                    >
                      Single Ride
                    </button>
                    <button
                      type="button"
                      onClick={() => setRideMode('group')}
                      className={`h-11 rounded-xl border text-xs font-semibold transition-colors ${
                        rideMode === 'group'
                          ? 'border-[#0F2CD8] bg-[#EFF4FF] dark:bg-blue-950/60 text-[#0F2CD8] dark:text-sky-300'
                          : 'border-slate-200 dark:border-slate-700 text-slate-600 dark:text-slate-300'
                      }`}
                    >
                      Group Ride (12% Off)
                    </button>
                  </div>

                  {/* Route Estimate Summary */}
                  <div className="flex items-center justify-between text-xs text-slate-600 dark:text-slate-400 px-1">
                    <span>
                      Est. {routeDistanceKm.toFixed(1)} km · {routeEtaMin} mins
                    </span>
                    <span className="font-mono tabular-nums font-semibold text-slate-900 dark:text-white">
                      {nearbyDrivers.length} approved riders nearby
                    </span>
                  </div>

                  {/* Primary CTA matching Screen 1 solid dark Search button */}
                  <button
                    type="button"
                    disabled={loading}
                    onClick={handleSearchDrivers}
                    className="w-full h-13 rounded-2xl bg-slate-900 dark:bg-[#0F2CD8] text-white font-semibold text-sm hover:bg-slate-800 dark:hover:bg-[#0C24B4] transition-colors disabled:opacity-60"
                  >
                    {loading ? 'Finding Available Riders...' : 'Search'}
                  </button>
                </motion.div>
              )}

              {/* STEP 2: CHOOSE A DRIVER (matching Screen 3) */}
              {step === 'drivers' && (
                <motion.div
                  key="passenger-step-drivers"
                  variants={tabContentVariants}
                  initial="initial"
                  animate="animate"
                  exit="exit"
                  className="space-y-4"
                >
                  <div className="flex items-center justify-between">
                    <button
                      type="button"
                      onClick={() => setStep('form')}
                      aria-label="Back to route form"
                      className="w-10 h-10 rounded-xl bg-white dark:bg-slate-900 border border-slate-200 dark:border-slate-800 flex items-center justify-center"
                    >
                      <ArrowLeft className="w-4 h-4" />
                    </button>
                    <h2 className="font-display text-xl font-bold">Choose a driver</h2>
                    <span className="font-mono text-xs tabular-nums text-slate-500">
                      {routeDistanceKm.toFixed(1)} km
                    </span>
                  </div>

                  {/* Payment Method Selector */}
                  <div className="bg-white dark:bg-slate-900 rounded-2xl border border-slate-200 dark:border-slate-800 p-3">
                    <p className="text-xs font-semibold text-slate-500 mb-2">Payment Method</p>
                    <div className="grid grid-cols-3 gap-1.5">
                      {[
                        { id: 'ewallet', label: 'E-Wallet' },
                        { id: 'gateway', label: 'Online Card' },
                        { id: 'cash', label: 'Cash' },
                      ].map((m) => (
                        <button
                          key={m.id}
                          type="button"
                          onClick={() => setPaymentMethod(m.id as PaymentMethod)}
                          className={`py-2 rounded-xl text-xs font-semibold transition-colors ${
                            paymentMethod === m.id
                              ? 'bg-[#0F2CD8] text-white'
                              : 'bg-slate-100 dark:bg-slate-800 text-slate-700 dark:text-slate-300'
                          }`}
                        >
                          {m.label}
                        </button>
                      ))}
                    </div>
                  </div>

                  {nearbyDrivers.length === 0 ? (
                    <div className="bg-white dark:bg-slate-900 rounded-3xl border border-slate-200 dark:border-slate-800 p-8 text-center">
                      <p className="font-semibold text-slate-900 dark:text-white">
                        No online riders available right now
                      </p>
                      <p className="text-xs text-slate-500 mt-1">
                        Try another vehicle category or wait for a driver to come online.
                      </p>
                    </div>
                  ) : (
                    <div className="space-y-4">
                      {nearbyDrivers.map((driver) => (
                        <article
                          key={driver.riderId}
                          className="bg-white dark:bg-slate-900 rounded-3xl border border-slate-200/80 dark:border-slate-800 p-4 shadow-sm space-y-3"
                        >
                          <div className="flex items-center justify-between gap-3">
                            <div className="flex items-center gap-3 min-w-0">
                              <img
                                src={driver.avatarUrl}
                                alt={driver.fullName}
                                referrerPolicy="no-referrer"
                                className="w-11 h-11 rounded-full object-cover border border-slate-200 dark:border-slate-700"
                              />
                              <div className="min-w-0">
                                <h3 className="font-display text-sm font-bold text-slate-900 dark:text-white truncate">
                                  {driver.fullName}
                                </h3>
                                <p className="text-xs text-slate-500 dark:text-slate-400">
                                  {driver.smoothRideScore}% Smooth Ride · {driver.rating.toFixed(2)}{' '}
                                  ★
                                </p>
                              </div>
                            </div>

                            <div className="px-3 py-1.5 rounded-xl bg-[#F5F6FA] dark:bg-slate-800 font-mono text-sm font-bold tabular-nums text-slate-900 dark:text-white shrink-0">
                              ₱{driver.estimatedFare.toFixed(2)}
                            </div>
                          </div>

                          <div className="rounded-2xl overflow-hidden bg-[#EFF4FF] dark:bg-slate-800/80 h-40 flex items-center justify-center">
                            <img
                              src={driver.vehicle.imageUrl}
                              alt={driver.vehicle.makeModel}
                              referrerPolicy="no-referrer"
                              className="w-full h-full object-cover"
                            />
                          </div>

                          <div className="flex items-center justify-between gap-3 pt-1">
                            <div>
                              <p className="font-display text-sm font-bold text-slate-900 dark:text-white">
                                {driver.vehicle.makeModel}
                              </p>
                              <p className="text-xs text-slate-500 dark:text-slate-400 font-mono tabular-nums">
                                {driver.etaMinutes} mins away · {driver.vehicle.plateNumber}
                              </p>
                            </div>
                            <button
                              type="button"
                              disabled={loading}
                              onClick={() => handleBookNow(driver)}
                              className="px-5 h-11 rounded-2xl bg-[#0F2CD8] text-white text-xs font-semibold hover:bg-[#0C24B4] transition-colors whitespace-nowrap shrink-0 disabled:opacity-60"
                            >
                              Book Now
                            </button>
                          </div>
                        </article>
                      ))}
                    </div>
                  )}
                </motion.div>
              )}

              {/* STEP 3: LIVE TRIP TRACKING, PAYMENT & RATING */}
              {step === 'active' && focusedBooking && (
                <motion.div
                  key="passenger-step-active"
                  variants={tabContentVariants}
                  initial="initial"
                  animate="animate"
                  exit="exit"
                  className="bg-white dark:bg-slate-900 rounded-3xl border border-slate-200 dark:border-slate-800 p-6 shadow-sm space-y-5"
                >
                  <div className="flex items-center justify-between gap-3">
                    <div>
                      <p className="text-xs font-medium text-slate-500">
                        Booking {focusedBooking.id}
                      </p>
                      <h2 className="font-display text-xl font-bold text-slate-900 dark:text-white mt-0.5 capitalize">
                        {focusedBooking.status === 'searching'
                          ? 'Searching for Rider'
                          : focusedBooking.status === 'assigned'
                            ? 'Rider Assigned'
                            : focusedBooking.status === 'arriving'
                              ? 'Rider Arriving'
                              : focusedBooking.status === 'arrived'
                                ? 'Rider Arrived'
                                : focusedBooking.status === 'started'
                                  ? 'Trip Started'
                                  : focusedBooking.status === 'completed'
                                    ? 'Trip Completed'
                                    : 'Trip Cancelled'}
                      </h2>
                    </div>

                    {focusedBooking.status === 'completed' ||
                    focusedBooking.status === 'cancelled' ? (
                      <button
                        type="button"
                        onClick={() => setStep('form')}
                        className="px-3.5 py-2 rounded-xl bg-slate-100 dark:bg-slate-800 text-xs font-semibold"
                      >
                        New Ride
                      </button>
                    ) : null}
                  </div>

                  {/* 6-step Progress Timeline */}
                  {focusedBooking.status !== 'cancelled' && (
                    <div className="grid grid-cols-3 sm:grid-cols-6 gap-1.5">
                      {TRIP_STEPS.map((st, idx) => {
                        const currentIdx = TRIP_STEPS.findIndex(
                          (x) => x.key === focusedBooking.status,
                        );
                        const done = idx <= currentIdx;
                        return (
                          <div key={st.key} className="space-y-1">
                            <div
                              className={`h-1.5 rounded-full ${
                                done ? 'bg-[#0F2CD8]' : 'bg-slate-200 dark:bg-slate-800'
                              }`}
                            />
                            <p
                              className={`text-[10px] leading-tight ${
                                done
                                  ? 'font-semibold text-[#0F2CD8] dark:text-sky-400'
                                  : 'text-slate-400'
                              }`}
                            >
                              {st.label}
                            </p>
                          </div>
                        );
                      })}
                    </div>
                  )}

                  {/* Route Summary */}
                  <div className="p-4 rounded-2xl bg-[#F5F6FA] dark:bg-slate-800 space-y-2 text-xs">
                    <div className="flex justify-between">
                      <span className="text-slate-500">Pickup</span>
                      <span className="font-semibold text-slate-900 dark:text-white">
                        {focusedBooking.pickup.name}
                      </span>
                    </div>
                    <div className="flex justify-between">
                      <span className="text-slate-500">Destination</span>
                      <span className="font-semibold text-slate-900 dark:text-white">
                        {focusedBooking.destination.name}
                      </span>
                    </div>
                    <div className="flex justify-between pt-2 border-t border-slate-200 dark:border-slate-700">
                      <span className="text-slate-500">Fare Breakdown</span>
                      <span className="font-mono font-bold tabular-nums text-sm">
                        ₱{focusedBooking.finalFare.toFixed(2)}
                      </span>
                    </div>
                  </div>

                  {/* Assigned Rider Info */}
                  {focusedBooking.rider ? (
                    <div className="p-4 rounded-2xl border border-slate-200 dark:border-slate-700 flex items-center justify-between gap-3">
                      <div className="flex items-center gap-3">
                        <img
                          src={focusedBooking.rider.avatarUrl}
                          alt={focusedBooking.rider.fullName}
                          referrerPolicy="no-referrer"
                          className="w-12 h-12 rounded-full object-cover"
                        />
                        <div>
                          <p className="font-display text-sm font-bold">
                            {focusedBooking.rider.fullName}
                          </p>
                          <p className="text-xs text-slate-500">
                            {focusedBooking.rider.rating.toFixed(2)} ★ ·{' '}
                            {focusedBooking.rider.vehicle?.makeModel} ·{' '}
                            <span className="font-mono">
                              {focusedBooking.rider.vehicle?.plateNumber}
                            </span>
                          </p>
                        </div>
                      </div>
                      <button
                        type="button"
                        onClick={() => setContactOpen(true)}
                        aria-label="Contact driver"
                        className="w-11 h-11 rounded-xl bg-[#EFF4FF] dark:bg-blue-950 text-[#0F2CD8] dark:text-sky-300 flex items-center justify-center"
                      >
                        <Phone className="w-4 h-4" />
                      </button>
                    </div>
                  ) : (
                    <div className="p-4 rounded-2xl border border-dashed border-slate-300 dark:border-slate-700 text-center text-xs text-slate-500">
                      Broadcast sent to approved online riders. Waiting for driver acceptance...
                    </div>
                  )}

                  {/* Actions while trip is active */}
                  {!['completed', 'cancelled'].includes(focusedBooking.status) && (
                    <div className="flex flex-wrap gap-2">
                      <button
                        type="button"
                        onClick={() => {
                          navigator.clipboard?.writeText(
                            `Tagoloan Ride Live Trip ${focusedBooking.id}: ${focusedBooking.pickup.name} -> ${focusedBooking.destination.name}`,
                          );
                          showToast('Live trip details copied to share.');
                        }}
                        className="flex-1 h-11 px-3 rounded-xl border border-slate-200 dark:border-slate-700 text-xs font-semibold flex items-center justify-center gap-1.5"
                      >
                        <Share2 className="w-3.5 h-3.5" />
                        <span>Share Trip</span>
                      </button>

                      {['searching', 'assigned', 'arriving', 'arrived'].includes(
                        focusedBooking.status,
                      ) && (
                        <button
                          type="button"
                          onClick={() => handleCancelBooking(focusedBooking)}
                          className="flex-1 h-11 px-3 rounded-xl border border-red-200 dark:border-red-900 text-red-600 dark:text-red-400 text-xs font-semibold"
                        >
                          Cancel (
                          {calculateCancellationFee({
                            status: focusedBooking.status,
                            fareRule,
                            elapsedSinceAssignedSec: 0,
                            cancelledBy: 'passenger',
                          }).fee > 0
                            ? `₱${fareRule.cancellationFee.toFixed(2)} fee`
                            : 'Free'}
                          )
                        </button>
                      )}
                    </div>
                  )}

                  {/* Payment Panel when completed & unpaid */}
                  {focusedBooking.status === 'completed' &&
                    focusedBooking.paymentStatus !== 'paid' && (
                      <div className="p-4 rounded-2xl bg-[#EFF4FF] dark:bg-blue-950/40 border border-blue-200 dark:border-blue-900 space-y-3">
                        <div className="flex items-center justify-between">
                          <h3 className="font-display text-sm font-bold text-[#0B1A5B] dark:text-sky-300">
                            Complete Trip Payment
                          </h3>
                          <span className="font-mono text-sm font-bold tabular-nums">
                            ₱{focusedBooking.finalFare.toFixed(2)}
                          </span>
                        </div>
                        <div className="grid grid-cols-3 gap-2">
                          <button
                            type="button"
                            disabled={loading}
                            onClick={() => handlePayBooking(focusedBooking, 'ewallet')}
                            className="h-10 rounded-xl bg-[#0F2CD8] text-white text-xs font-semibold"
                          >
                            Pay E-Wallet
                          </button>
                          <button
                            type="button"
                            disabled={loading}
                            onClick={() => handlePayBooking(focusedBooking, 'gateway')}
                            className="h-10 rounded-xl bg-slate-900 text-white text-xs font-semibold"
                          >
                            Online Card
                          </button>
                          <button
                            type="button"
                            disabled={loading}
                            onClick={() => handlePayBooking(focusedBooking, 'cash')}
                            className="h-10 rounded-xl border border-slate-300 dark:border-slate-700 bg-white dark:bg-slate-900 text-xs font-semibold"
                          >
                            Cash
                          </button>
                        </div>
                      </div>
                    )}

                  {/* Receipt + Rating after completion */}
                  {focusedBooking.status === 'completed' && (
                    <div className="space-y-4 pt-2 border-t border-slate-100 dark:border-slate-800">
                      <div className="flex items-center justify-between">
                        <span className="text-xs font-medium text-emerald-700 dark:text-emerald-400">
                          Payment Status: {focusedBooking.paymentStatus.toUpperCase()}
                        </span>
                        <div className="flex items-center gap-2">
                          <button
                            type="button"
                            onClick={() => setReceiptBooking(focusedBooking)}
                            className="text-xs font-semibold text-[#0F2CD8] dark:text-sky-400 flex items-center gap-1"
                          >
                            <FileText className="w-3.5 h-3.5" />
                            <span>Receipt</span>
                          </button>
                          <button
                            type="button"
                            onClick={() => {
                              setSosCategory('lost_item');
                              setSosSubject('Lost Item / Driver Report');
                              setSosModalOpen(true);
                            }}
                            className="text-xs font-semibold text-slate-500 hover:text-red-600"
                          >
                            Report / Lost Item
                          </button>
                        </div>
                      </div>

                      {!focusedBooking.passengerRating ? (
                        <div className="p-4 rounded-2xl bg-slate-50 dark:bg-slate-800/60 space-y-3">
                          <p className="text-xs font-bold">Rate your driver</p>
                          <div className="flex items-center gap-1.5">
                            {[1, 2, 3, 4, 5].map((n) => (
                              <button
                                key={n}
                                type="button"
                                aria-label={`Rate ${n} stars`}
                                onClick={() => setRateStars(n)}
                                className="w-9 h-9 rounded-lg flex items-center justify-center"
                              >
                                <Star
                                  className={`w-5 h-5 ${
                                    n <= rateStars
                                      ? 'fill-amber-400 text-amber-400'
                                      : 'text-slate-300'
                                  }`}
                                />
                              </button>
                            ))}
                          </div>
                          <input
                            type="text"
                            value={rateComment}
                            onChange={(e) => setRateComment(e.target.value)}
                            placeholder="Optional ride feedback..."
                            className="w-full h-10 px-3 rounded-xl border border-slate-200 dark:border-slate-700 bg-white dark:bg-slate-900 text-xs"
                          />
                          <button
                            type="button"
                            disabled={loading}
                            onClick={() => handleSubmitRating(focusedBooking.id)}
                            className="w-full h-10 rounded-xl bg-[#0F2CD8] text-white text-xs font-semibold"
                          >
                            Submit Rating
                          </button>
                        </div>
                      ) : (
                        <p className="text-xs text-slate-500">
                          You rated this trip {focusedBooking.passengerRating.stars} ★
                        </p>
                      )}
                    </div>
                  )}
                </motion.div>
              )}
                </AnimatePresence>
            </div>

            {/* RIGHT PANEL: Full Interactive Isometric Map */}
            <div className="lg:col-span-7 space-y-4">
              <div className="flex flex-wrap items-center justify-between gap-2 px-1">
                <div className="text-xs text-slate-500 dark:text-slate-400">
                  Click any landmark pin to set{' '}
                  <span className="font-semibold text-slate-900 dark:text-white">
                    {selectingFor === 'pickup' ? 'Pickup' : 'Destination'}
                  </span>
                </div>
                <div className="flex items-center gap-1 p-1 bg-white dark:bg-slate-900 border border-slate-200 dark:border-slate-800 rounded-xl text-xs shrink-0">
                  <button
                    type="button"
                    onClick={() => setSelectingFor('pickup')}
                    className={`px-2.5 py-1 rounded-lg font-medium whitespace-nowrap shrink-0 ${
                      selectingFor === 'pickup'
                        ? 'bg-[#0F2CD8] text-white'
                        : 'text-slate-600 dark:text-slate-300'
                    }`}
                  >
                    Pin Pickup
                  </button>
                  <button
                    type="button"
                    onClick={() => setSelectingFor('destination')}
                    className={`px-2.5 py-1 rounded-lg font-medium whitespace-nowrap shrink-0 ${
                      selectingFor === 'destination'
                        ? 'bg-[#0F2CD8] text-white'
                        : 'text-slate-600 dark:text-slate-300'
                    }`}
                  >
                    Pin Drop-off
                  </button>
                </div>
              </div>

              <InteractiveMap
                pickup={focusedBooking?.pickup ?? pickup}
                destination={focusedBooking?.destination ?? destination}
                riders={mapMarkers}
                presets={locations}
                onSelectLocation={(loc) => {
                  if (selectingFor === 'pickup') setPickup(loc);
                  else setDestination(loc);
                }}
                onLocateMe={() => {
                  setPickup(locations[0]);
                  showToast(`Current GPS locked to ${locations[0].name}.`);
                }}
                routeDistanceKm={focusedBooking?.distanceKm ?? routeDistanceKm}
                routeEtaMin={focusedBooking?.estimatedMinutes ?? routeEtaMin}
                trackingStatus={focusedBooking?.status ?? null}
                assignedRiderLabel={focusedBooking?.rider?.fullName}
                liveTrailPoints={wsBreadcrumbs}
              />
            </div>
          </motion.div>
        )}

        {/* TRIPS HISTORY TAB */}
        {activeTab === 'trips' && (
          <motion.section
            key="passenger-tab-trips"
            variants={tabContentVariants}
            initial="initial"
            animate="animate"
            exit="exit"
            className="bg-white dark:bg-slate-900 rounded-3xl border border-slate-200 dark:border-slate-800 p-6"
          >
            <h2 className="font-display text-xl font-bold mb-4">Ride History</h2>
            {bookings.length === 0 ? (
              <p className="text-sm text-slate-500 py-8 text-center">No rides recorded yet.</p>
            ) : (
              <div className="divide-y divide-slate-100 dark:divide-slate-800">
                {bookings.map((b) => (
                  <div
                    key={b.id}
                    className="py-4 flex flex-col sm:flex-row sm:items-center justify-between gap-3"
                  >
                    <div>
                      <p className="font-display text-sm font-bold text-slate-900 dark:text-white">
                        {b.pickup.name} → {b.destination.name}
                      </p>
                      <p className="text-xs text-slate-500 mt-0.5">
                        {new Date(b.createdAt).toLocaleString()} · {b.category?.name ?? 'Ride'} ·{' '}
                        <span className="capitalize font-medium">{b.status}</span> ·{' '}
                        {b.paymentStatus.toUpperCase()}
                      </p>
                    </div>
                    <div className="flex items-center gap-3">
                      <span className="font-mono text-sm font-bold tabular-nums">
                        ₱{b.finalFare.toFixed(2)}
                      </span>
                      <button
                        type="button"
                        onClick={() => setReceiptBooking(b)}
                        className="px-3 py-1.5 rounded-xl border border-slate-200 dark:border-slate-700 text-xs font-semibold"
                      >
                        Receipt
                      </button>
                      <button
                        type="button"
                        onClick={() => {
                          setActiveTab('home');
                          setStep('active');
                        }}
                        className="px-3 py-1.5 rounded-xl bg-[#EFF4FF] dark:bg-blue-950 text-[#0F2CD8] dark:text-sky-300 text-xs font-semibold"
                      >
                        Details
                      </button>
                    </div>
                  </div>
                ))}
              </div>
            )}
          </motion.section>
        )}

        {/* WALLET & PAYMENTS TAB */}
        {activeTab === 'wallet' && (
          <motion.div
            key="passenger-tab-wallet"
            variants={tabContentVariants}
            initial="initial"
            animate="animate"
            exit="exit"
            className="grid grid-cols-1 lg:grid-cols-12 gap-6"
          >
            <section className="lg:col-span-5 bg-[#0B1A5B] text-white rounded-3xl p-6 space-y-5">
              <div>
                <p className="text-xs text-sky-300 font-medium">Available E-Wallet Balance</p>
                <p className="font-mono text-4xl font-bold tabular-nums mt-1">
                  ₱{walletBalance.toFixed(2)}
                </p>
              </div>
              <div className="flex gap-2">
                <button
                  type="button"
                  onClick={() => setShowTopupModal(true)}
                  className="px-4 h-11 rounded-xl bg-white text-[#0B1A5B] text-xs font-bold flex items-center gap-1.5"
                >
                  <Plus className="w-4 h-4" />
                  <span>Top Up via Gateway</span>
                </button>
              </div>
              <div className="pt-4 border-t border-white/15 text-xs text-slate-300 space-y-1">
                <p>Online payments use verified gateway confirmation before crediting.</p>
                <p>E-wallet fares settle instantaneously upon confirmation.</p>
              </div>
            </section>

            <section className="lg:col-span-7 bg-white dark:bg-slate-900 rounded-3xl border border-slate-200 dark:border-slate-800 p-6">
              <h2 className="font-display text-lg font-bold mb-4">Transaction & Receipt History</h2>
              {transactions.length === 0 ? (
                <p className="text-sm text-slate-500 py-6 text-center">No transactions yet.</p>
              ) : (
                <div className="divide-y divide-slate-100 dark:divide-slate-800">
                  {transactions.map((tx) => (
                    <div key={tx.id} className="py-3 flex items-center justify-between gap-3 text-xs">
                      <div>
                        <p className="font-semibold text-slate-900 dark:text-white">
                          {tx.description}
                        </p>
                        <p className="text-slate-500 mt-0.5">
                          {new Date(tx.createdAt).toLocaleString()} · {tx.category}
                        </p>
                      </div>
                      <span
                        className={`font-mono font-bold tabular-nums ${
                          tx.direction === 'credit'
                            ? 'text-emerald-600 dark:text-emerald-400'
                            : 'text-slate-900 dark:text-white'
                        }`}
                      >
                        {tx.direction === 'credit' ? '+' : '-'}₱{tx.amount.toFixed(2)}
                      </span>
                    </div>
                  ))}
                </div>
              )}
            </section>
          </motion.div>
        )}

        {/* PROFILE & SUPPORT TAB */}
        {activeTab === 'profile' && (
          <motion.div
            key="passenger-tab-profile"
            variants={tabContentVariants}
            initial="initial"
            animate="animate"
            exit="exit"
            className="grid grid-cols-1 lg:grid-cols-12 gap-6"
          >
            <section className="lg:col-span-6 bg-white dark:bg-slate-900 rounded-3xl border border-slate-200 dark:border-slate-800 p-6 space-y-4">
              <h2 className="font-display text-lg font-bold">Passenger Profile & Saved Places</h2>
              <form onSubmit={handleSaveProfile} className="space-y-3">
                <div>
                  <label className="block text-xs font-semibold mb-1">Full Name</label>
                  <input
                    type="text"
                    value={editName}
                    onChange={(e) => setEditName(e.target.value)}
                    className="w-full h-10 px-3 rounded-xl border border-slate-200 dark:border-slate-700 bg-slate-50 dark:bg-slate-800 text-sm"
                  />
                </div>
                <div>
                  <label className="block text-xs font-semibold mb-1">Phone Number</label>
                  <input
                    type="text"
                    value={editPhone}
                    onChange={(e) => setEditPhone(e.target.value)}
                    className="w-full h-10 px-3 rounded-xl border border-slate-200 dark:border-slate-700 bg-slate-50 dark:bg-slate-800 text-sm"
                  />
                </div>
                <button
                  type="submit"
                  disabled={loading}
                  className="px-4 h-10 rounded-xl bg-[#0F2CD8] text-white text-xs font-semibold"
                >
                  Save Changes
                </button>
              </form>

              <div className="pt-4 border-t border-slate-100 dark:border-slate-800 space-y-2">
                <p className="text-xs font-bold">Quick Save Current Destination</p>
                <div className="flex gap-2">
                  {(['Home', 'Work', 'Favorite'] as const).map((lbl) => (
                    <button
                      key={lbl}
                      type="button"
                      onClick={() => handleSaveLocation(lbl, destination)}
                      className="px-3 py-1.5 rounded-xl bg-slate-100 dark:bg-slate-800 text-xs font-semibold hover:bg-[#EFF4FF] hover:text-[#0F2CD8]"
                    >
                      Set {destination.name} as {lbl}
                    </button>
                  ))}
                </div>
              </div>
            </section>

            <section className="lg:col-span-6 bg-white dark:bg-slate-900 rounded-3xl border border-slate-200 dark:border-slate-800 p-6 space-y-4">
              <div className="flex items-center justify-between">
                <h2 className="font-display text-lg font-bold">Help, Safety & Support</h2>
                <button
                  type="button"
                  onClick={() => {
                    setSosCategory('general');
                    setSosSubject('Customer Support Inquiry');
                    setSosModalOpen(true);
                  }}
                  className="px-3 py-1.5 rounded-xl bg-[#0F2CD8] text-white text-xs font-semibold"
                >
                  New Ticket
                </button>
              </div>
              {tickets.length === 0 ? (
                <p className="text-xs text-slate-500 py-4">No support tickets submitted.</p>
              ) : (
                <div className="space-y-2.5">
                  {tickets.map((t) => (
                    <div
                      key={t.id}
                      className="p-3 rounded-2xl border border-slate-200 dark:border-slate-700 text-xs"
                    >
                      <div className="flex justify-between font-semibold">
                        <span>{t.subject}</span>
                        <span className="capitalize text-[#0F2CD8] dark:text-sky-400">
                          {t.status}
                        </span>
                      </div>
                      <p className="text-slate-500 mt-1">{t.description}</p>
                    </div>
                  ))}
                </div>
              )}
            </section>
          </motion.div>
        )}
        </AnimatePresence>
      </main>

      {/* FLOATING PILL BOTTOM NAVIGATION (Mobile — matching reference mockup) */}
      <nav
        aria-label="Mobile passenger navigation"
        className="lg:hidden fixed bottom-3 left-1/2 -translate-x-1/2 z-40 w-[min(92vw,380px)] h-14 px-2 rounded-full bg-white/95 dark:bg-slate-900/95 backdrop-blur-md border border-slate-200 dark:border-slate-700 shadow-xl flex items-center justify-between"
      >
        {[
          { id: 'home', label: 'Home', icon: Home },
          { id: 'trips', label: 'Trips', icon: FileText },
          { id: 'wallet', label: 'Wallet', icon: CreditCard },
          { id: 'profile', label: 'Profile', icon: UserIcon },
        ].map((item) => {
          const Icon = item.icon;
          const active = activeTab === item.id;
          return (
            <button
              key={item.id}
              type="button"
              onClick={() => setActiveTab(item.id as PassengerTab)}
              className={`relative h-10 px-4 rounded-full flex items-center gap-1.5 text-xs font-semibold transition-colors z-10 ${
                active
                  ? 'text-white'
                  : 'text-slate-600 dark:text-slate-300'
              }`}
            >
              {active && (
                <motion.span
                  layoutId="passenger-nav-pill"
                  transition={SPRING_PILL}
                  className="absolute inset-0 rounded-full bg-[#0F2CD8] shadow-sm -z-10"
                />
              )}
              <Icon className="w-4 h-4 shrink-0" />
              {active && <span>{item.label}</span>}
            </button>
          );
        })}
      </nav>

      {/* MODAL: TOP UP WALLET */}
      <AnimatePresence>
      {showTopupModal && (
        <motion.div
          key="modal-topup"
          variants={modalBackdropVariants}
          initial="initial"
          animate="animate"
          exit="exit"
          className="fixed inset-0 z-50 bg-black/50 backdrop-blur-sm flex items-center justify-center p-4"
        >
          <motion.div
            variants={modalSheetVariants}
            className="w-full max-w-md bg-white dark:bg-slate-900 rounded-3xl p-6 border border-slate-200 dark:border-slate-800 space-y-4"
          >
            <div className="flex items-center justify-between">
              <h3 className="font-display text-lg font-bold">Top Up E-Wallet</h3>
              <button type="button" onClick={() => setShowTopupModal(false)} aria-label="Close">
                <X className="w-5 h-5" />
              </button>
            </div>
            <p className="text-xs text-slate-500">
              Creates a verified payment gateway checkout session before crediting your balance.
            </p>
            <div className="grid grid-cols-3 gap-2">
              {['50', '100', '250'].map((amt) => (
                <button
                  key={amt}
                  type="button"
                  onClick={() => setTopupAmount(amt)}
                  className={`h-10 rounded-xl font-mono text-sm font-bold border ${
                    topupAmount === amt
                      ? 'border-[#0F2CD8] bg-[#EFF4FF] text-[#0F2CD8]'
                      : 'border-slate-200 dark:border-slate-700'
                  }`}
                >
                  ₱{amt}
                </button>
              ))}
            </div>
            <input
              type="number"
              min={5}
              max={1000}
              value={topupAmount}
              onChange={(e) => setTopupAmount(e.target.value)}
              aria-label="Custom top-up amount"
              className="w-full h-11 px-4 rounded-xl border border-slate-200 dark:border-slate-700 bg-slate-50 dark:bg-slate-800 font-mono text-sm"
            />
            <button
              type="button"
              disabled={loading}
              onClick={handleStartTopup}
              className="w-full h-11 rounded-xl bg-[#0F2CD8] text-white text-sm font-semibold"
            >
              Proceed to Gateway Verification
            </button>
          </motion.div>
        </motion.div>
      )}
      </AnimatePresence>

      {/* MODAL: VERIFIED PAYMENT GATEWAY CONFIRMATION */}
      <AnimatePresence>
      {gatewayModalPayment && (
        <motion.div
          key="modal-gateway"
          variants={modalBackdropVariants}
          initial="initial"
          animate="animate"
          exit="exit"
          className="fixed inset-0 z-50 bg-black/50 backdrop-blur-sm flex items-center justify-center p-4"
        >
          <motion.div
            variants={modalSheetVariants}
            className="w-full max-w-md bg-white dark:bg-slate-900 rounded-3xl p-6 border border-slate-200 dark:border-slate-800 space-y-4"
          >
            <div className="flex items-center justify-between">
              <h3 className="font-display text-lg font-bold">Gateway Payment Confirmation</h3>
              <button
                type="button"
                onClick={() => setGatewayModalPayment(null)}
                aria-label="Close gateway modal"
              >
                <X className="w-5 h-5" />
              </button>
            </div>
            <div className="p-3.5 rounded-2xl bg-[#F5F6FA] dark:bg-slate-800 text-xs space-y-1">
              <p>
                Session: <span className="font-mono">{gatewayModalPayment.gatewaySessionId}</span>
              </p>
              <p>
                Amount:{' '}
                <span className="font-mono font-bold">
                  ₱{gatewayModalPayment.amount.toFixed(2)}
                </span>
              </p>
              <p className="text-slate-500">
                Status remains pending_gateway until verified authorization is confirmed.
              </p>
            </div>
            <div>
              <label className="block text-xs font-semibold mb-1">Gateway Transaction Ref</label>
              <input
                type="text"
                value={gwRef}
                onChange={(e) => setGwRef(e.target.value)}
                className="w-full h-10 px-3 rounded-xl border border-slate-200 dark:border-slate-700 bg-slate-50 dark:bg-slate-800 font-mono text-xs"
              />
            </div>
            <div>
              <label className="block text-xs font-semibold mb-1">Card / 3DS Auth Code</label>
              <input
                type="text"
                value={gwAuthCode}
                onChange={(e) => setGwAuthCode(e.target.value)}
                className="w-full h-10 px-3 rounded-xl border border-slate-200 dark:border-slate-700 bg-slate-50 dark:bg-slate-800 font-mono text-xs"
              />
            </div>
            <button
              type="button"
              disabled={loading}
              onClick={handleConfirmGateway}
              className="w-full h-11 rounded-xl bg-emerald-600 text-white text-sm font-semibold hover:bg-emerald-700"
            >
              Confirm Verified Payment
            </button>
          </motion.div>
        </motion.div>
      )}
      </AnimatePresence>

      {/* MODAL: DIGITAL RECEIPT */}
      <AnimatePresence>
      {receiptBooking && (
        <motion.div
          key="modal-receipt"
          variants={modalBackdropVariants}
          initial="initial"
          animate="animate"
          exit="exit"
          className="fixed inset-0 z-50 bg-black/50 backdrop-blur-sm flex items-center justify-center p-4"
        >
          <motion.div
            variants={modalSheetVariants}
            className="w-full max-w-md bg-white dark:bg-slate-900 rounded-3xl p-6 border border-slate-200 dark:border-slate-800 space-y-4"
          >
            <div className="flex items-center justify-between">
              <h3 className="font-display text-lg font-bold">Digital Trip Receipt</h3>
              <button type="button" onClick={() => setReceiptBooking(null)} aria-label="Close">
                <X className="w-5 h-5" />
              </button>
            </div>
            <div className="p-4 rounded-2xl bg-[#F5F6FA] dark:bg-slate-800 text-xs space-y-2">
              <div className="flex justify-between">
                <span className="text-slate-500">Route</span>
                <span className="font-semibold">
                  {receiptBooking.pickup.name} → {receiptBooking.destination.name}
                </span>
              </div>
              <div className="flex justify-between">
                <span className="text-slate-500">Base Fare</span>
                <span className="font-mono tabular-nums">
                  ₱{receiptBooking.fareBreakdown.baseFare.toFixed(2)}
                </span>
              </div>
              <div className="flex justify-between">
                <span className="text-slate-500">Distance ({receiptBooking.distanceKm} km)</span>
                <span className="font-mono tabular-nums">
                  ₱{receiptBooking.fareBreakdown.distanceFare.toFixed(2)}
                </span>
              </div>
              <div className="flex justify-between">
                <span className="text-slate-500">
                  Duration ({receiptBooking.estimatedMinutes} mins)
                </span>
                <span className="font-mono tabular-nums">
                  ₱{receiptBooking.fareBreakdown.timeFare.toFixed(2)}
                </span>
              </div>
              <div className="flex justify-between pt-2 border-t border-slate-200 dark:border-slate-700 font-bold text-sm">
                <span>Total</span>
                <span className="font-mono tabular-nums">
                  ₱{receiptBooking.finalFare.toFixed(2)}
                </span>
              </div>
            </div>
            <button
              type="button"
              onClick={() => downloadReceiptText(receiptBooking)}
              className="w-full h-11 rounded-xl bg-[#0F2CD8] text-white text-sm font-semibold flex items-center justify-center gap-2"
            >
              <Download className="w-4 h-4" />
              <span>Download Receipt</span>
            </button>
          </motion.div>
        </motion.div>
      )}
      </AnimatePresence>

      {/* MODAL: CONTACT DRIVER */}
      <AnimatePresence>
      {contactOpen && focusedBooking?.rider && (
        <motion.div
          key="modal-contact"
          variants={modalBackdropVariants}
          initial="initial"
          animate="animate"
          exit="exit"
          className="fixed inset-0 z-50 bg-black/50 backdrop-blur-sm flex items-center justify-center p-4"
        >
          <motion.div
            variants={modalSheetVariants}
            className="w-full max-w-sm bg-white dark:bg-slate-900 rounded-3xl p-6 border border-slate-200 dark:border-slate-800 space-y-4 text-center"
          >
            <img
              src={focusedBooking.rider.avatarUrl}
              alt={focusedBooking.rider.fullName}
              referrerPolicy="no-referrer"
              className="w-16 h-16 rounded-full mx-auto object-cover"
            />
            <div>
              <h3 className="font-display text-lg font-bold">{focusedBooking.rider.fullName}</h3>
              <p className="font-mono text-sm text-[#0F2CD8] dark:text-sky-400 mt-1">
                {focusedBooking.rider.phone}
              </p>
              <p className="text-xs text-slate-500 mt-1">
                {focusedBooking.rider.vehicle?.makeModel} ·{' '}
                {focusedBooking.rider.vehicle?.plateNumber}
              </p>
            </div>
            <button
              type="button"
              onClick={() => setContactOpen(false)}
              className="w-full h-10 rounded-xl bg-slate-900 text-white text-xs font-semibold"
            >
              Close
            </button>
          </motion.div>
        </motion.div>
      )}
      </AnimatePresence>

      {/* MODAL: SOS / REPORT / SUPPORT */}
      <AnimatePresence>
      {sosModalOpen && (
        <motion.div
          key="modal-sos"
          variants={modalBackdropVariants}
          initial="initial"
          animate="animate"
          exit="exit"
          className="fixed inset-0 z-50 bg-black/50 backdrop-blur-sm flex items-center justify-center p-4"
        >
          <motion.form
            variants={modalSheetVariants}
            onSubmit={handleSubmitSupport}
            className="w-full max-w-md bg-white dark:bg-slate-900 rounded-3xl p-6 border border-slate-200 dark:border-slate-800 space-y-4"
          >
            <div className="flex items-center justify-between">
              <div className="flex items-center gap-2 text-red-600">
                <AlertTriangle className="w-5 h-5" />
                <h3 className="font-display text-lg font-bold text-slate-900 dark:text-white">
                  Safety & Support Center
                </h3>
              </div>
              <button type="button" onClick={() => setSosModalOpen(false)} aria-label="Close">
                <X className="w-5 h-5" />
              </button>
            </div>
            <div>
              <label className="block text-xs font-semibold mb-1">Category</label>
              <select
                value={sosCategory}
                onChange={(e) => setSosCategory(e.target.value as SupportTicket['category'])}
                className="w-full h-10 px-3 rounded-xl border border-slate-200 dark:border-slate-700 bg-slate-50 dark:bg-slate-800 text-sm"
              >
                <option value="sos">Emergency SOS</option>
                <option value="report_rider">Report Rider</option>
                <option value="lost_item">Lost Item</option>
                <option value="payment_issue">Payment Issue</option>
                <option value="general">General Support</option>
              </select>
            </div>
            <div>
              <label className="block text-xs font-semibold mb-1">Subject</label>
              <input
                type="text"
                required
                value={sosSubject}
                onChange={(e) => setSosSubject(e.target.value)}
                className="w-full h-10 px-3 rounded-xl border border-slate-200 dark:border-slate-700 bg-slate-50 dark:bg-slate-800 text-sm"
              />
            </div>
            <div>
              <label className="block text-xs font-semibold mb-1">Details</label>
              <textarea
                required
                rows={3}
                value={sosDesc}
                onChange={(e) => setSosDesc(e.target.value)}
                placeholder="Describe what happened or what item was left behind..."
                className="w-full p-3 rounded-xl border border-slate-200 dark:border-slate-700 bg-slate-50 dark:bg-slate-800 text-sm"
              />
            </div>
            <button
              type="submit"
              disabled={loading}
              className="w-full h-11 rounded-xl bg-red-600 text-white text-sm font-semibold hover:bg-red-700"
            >
              Dispatch Report
            </button>
          </motion.form>
        </motion.div>
      )}
      </AnimatePresence>
    </div>
  );
}
