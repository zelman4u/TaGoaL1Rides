import { useEffect, useMemo, useState } from 'react';
import { AnimatePresence, motion } from 'motion/react';
import {
  AlertTriangle,
  Bell,
  Car,
  CheckCircle2,
  Compass,
  Download,
  FileCheck2,
  History,
  LogOut,
  Moon,
  Navigation,
  Phone,
  Power,
  ShieldAlert,
  Star,
  Sun,
  Upload,
  User as UserIcon,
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
import { InteractiveMap } from '../InteractiveMap';
import type {
  EnrichedBooking,
  NotificationRecord,
  RiderDocument,
  RiderProfile,
  TransactionRecord,
} from '../../shared/types';

interface RiderPortalProps {
  session: AuthSession;
  darkMode: boolean;
  onToggleDark: () => void;
  onSessionUpdate: (session: AuthSession) => void;
  onLogout: () => void;
  lastWsEvent: { type: string; payload: unknown } | null;
}

type RiderTab = 'dispatch' | 'earnings' | 'history' | 'profile';

export function RiderPortal({
  session,
  darkMode,
  onToggleDark,
  onSessionUpdate,
  onLogout,
  lastWsEvent,
}: RiderPortalProps) {
  const [tab, setTab] = useState<RiderTab>('dispatch');
  const [riderProfile, setRiderProfile] = useState<RiderProfile | null>(session.riderProfile);
  const [documents, setDocuments] = useState<RiderDocument[]>(session.documents ?? []);
  const [incomingRequests, setIncomingRequests] = useState<EnrichedBooking[]>([]);
  const [myBookings, setMyBookings] = useState<EnrichedBooking[]>([]);
  const [notifications, setNotifications] = useState<NotificationRecord[]>([]);
  const [earnings, setEarnings] = useState<{
    dailyEarnings: number;
    weeklyEarnings: number;
    monthlyEarnings: number;
    totalGross: number;
    totalCommission: number;
    totalNet: number;
    completedTripCount: number;
    payoutRecords: TransactionRecord[];
  } | null>(null);

  const [loading, setLoading] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [toast, setToast] = useState<string | null>(null);
  const [showNotifs, setShowNotifs] = useState(false);

  // Trip completion validation modal
  const [completeModalBooking, setCompleteModalBooking] = useState<EnrichedBooking | null>(null);
  const [confirmTripCheck, setConfirmTripCheck] = useState(true);
  const [cashCollectedCheck, setCashCollectedCheck] = useState(true);
  const [waitingMinutes, setWaitingMinutes] = useState('0');

  // Cancel / Report modals
  const [cancelReason, setCancelReason] = useState('Traffic obstruction / safety issue');
  const [showCancelModal, setShowCancelModal] = useState<EnrichedBooking | null>(null);
  const [showSosModal, setShowSosModal] = useState(false);
  const [sosSubject, setSosSubject] = useState('Rider Safety / Passenger Report');
  const [sosDesc, setSosDesc] = useState('');

  // Document submission
  const [docType, setDocType] = useState<RiderDocument['docType']>('drivers_license');
  const [docNumber, setDocNumber] = useState('');

  const activeTrip = useMemo(
    () =>
      myBookings.find((b) =>
        ['assigned', 'arriving', 'arrived', 'started'].includes(b.status),
      ) ?? null,
    [myBookings],
  );

  const showToast = (msg: string) => {
    setToast(msg);
    setTimeout(() => setToast(null), 3500);
  };

  async function refreshRiderData() {
    try {
      const [reqRes, earnRes, notifRes, meRes] = await Promise.all([
        api.getRiderRequests(),
        api.getRiderEarnings(),
        api.getNotifications(),
        api.me(),
      ]);
      setIncomingRequests(reqRes.incomingRequests);
      setMyBookings(reqRes.myBookings);
      setEarnings(earnRes);
      setNotifications(notifRes.notifications);
      setRiderProfile(meRes.riderProfile);
      setDocuments(meRes.documents);
      onSessionUpdate({ ...meRes, token: session.token });
    } catch {
      // ignore background error
    }
  }

  useEffect(() => {
    refreshRiderData();
  }, []);

  useEffect(() => {
    if (!lastWsEvent) return;
    if (
      lastWsEvent.type === 'booking:created' ||
      lastWsEvent.type === 'booking:updated' ||
      lastWsEvent.type === 'rider:verification_updated'
    ) {
      refreshRiderData();
    }
  }, [lastWsEvent]);

  async function handleToggleOnline() {
    if (!riderProfile) return;
    setError(null);
    setLoading(true);
    try {
      const res = await api.setRiderAvailability(!riderProfile.isOnline);
      setRiderProfile(res.riderProfile);
      await refreshRiderData();
      showToast(res.isOnline ? 'You are now Online and receiving requests.' : 'You are now Offline.');
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Unable to change availability.');
    } finally {
      setLoading(false);
    }
  }

  async function handleAccept(bookingId: string) {
    setError(null);
    setLoading(true);
    try {
      await api.acceptBooking(bookingId);
      await refreshRiderData();
      showToast('Ride accepted! Navigate to passenger pickup.');
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Could not accept ride.');
      await refreshRiderData();
    } finally {
      setLoading(false);
    }
  }

  async function handleReject(bookingId: string) {
    try {
      await api.rejectBooking(bookingId);
      setIncomingRequests((prev) => prev.filter((b) => b.id !== bookingId));
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Reject failed.');
    }
  }

  async function handleAdvanceStatus(booking: EnrichedBooking, nextStatus: string) {
    setError(null);
    setLoading(true);
    try {
      await api.updateTripStatus(booking.id, { status: nextStatus });
      await refreshRiderData();
      showToast(`Trip status updated to ${nextStatus}.`);
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Could not update trip status.');
    } finally {
      setLoading(false);
    }
  }

  async function handleCompleteTripSubmit() {
    if (!completeModalBooking) return;
    setError(null);
    setLoading(true);
    try {
      await api.updateTripStatus(completeModalBooking.id, {
        status: 'completed',
        confirmCompletion: confirmTripCheck,
        cashCollected: cashCollectedCheck,
        waitingMinutes: Number(waitingMinutes) || 0,
      });
      setCompleteModalBooking(null);
      await refreshRiderData();
      showToast('Trip completed and earnings recorded!');
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Failed to complete trip.');
    } finally {
      setLoading(false);
    }
  }

  async function handleStepGpsTowardDestination() {
    if (!riderProfile) return;
    const target = activeTrip
      ? activeTrip.status === 'started'
        ? activeTrip.destination
        : activeTrip.pickup
      : { mapX: 25, mapY: 44, lat: 8.5394, lng: 124.7538 };

    const nextX = Number(
      (
        riderProfile.currentLocation.mapX +
        (target.mapX - riderProfile.currentLocation.mapX) * 0.45
      ).toFixed(2),
    );
    const nextY = Number(
      (
        riderProfile.currentLocation.mapY +
        (target.mapY - riderProfile.currentLocation.mapY) * 0.45
      ).toFixed(2),
    );
    const nextLat =
      riderProfile.currentLocation.lat + (target.lat - riderProfile.currentLocation.lat) * 0.45;
    const nextLng =
      riderProfile.currentLocation.lng + (target.lng - riderProfile.currentLocation.lng) * 0.45;

    try {
      const res = await api.updateRiderLocation({
        lat: nextLat,
        lng: nextLng,
        mapX: nextX,
        mapY: nextY,
      });
      setRiderProfile({ ...riderProfile, currentLocation: res.currentLocation });
      showToast('Live GPS position broadcast to passenger.');
    } catch {
      // ignore
    }
  }

  async function handleCancelRide() {
    if (!showCancelModal) return;
    setLoading(true);
    try {
      await api.riderCancelBooking(showCancelModal.id, cancelReason);
      setShowCancelModal(null);
      await refreshRiderData();
      showToast('Trip cancelled.');
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Cancellation failed.');
    } finally {
      setLoading(false);
    }
  }

  async function handleUploadDoc(e: React.FormEvent) {
    e.preventDefault();
    setLoading(true);
    setError(null);
    try {
      const res = await api.submitRiderDocument(docType, docNumber);
      setDocuments(res.documents);
      if (riderProfile) {
        setRiderProfile({ ...riderProfile, verificationStatus: res.verificationStatus });
      }
      setDocNumber('');
      showToast('Verification document submitted for admin review.');
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Document upload failed.');
    } finally {
      setLoading(false);
    }
  }

  async function handleSubmitSos(e: React.FormEvent) {
    e.preventDefault();
    setLoading(true);
    try {
      await api.createSupportTicket({
        bookingId: activeTrip?.id,
        category: activeTrip ? 'report_passenger' : 'sos',
        subject: sosSubject,
        description: sosDesc,
      });
      setShowSosModal(false);
      setSosDesc('');
      showToast('Report submitted to Administrator Operations.');
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Failed to submit report.');
    } finally {
      setLoading(false);
    }
  }

  function downloadEarningsCsv() {
    const rows = [
      ['Date', 'Description', 'Category', 'Direction', 'Amount'],
      ...(earnings?.payoutRecords ?? []).map((t) => [
        t.createdAt,
        `"${t.description.replace(/"/g, '""')}"`,
        t.category,
        t.direction,
        t.amount.toFixed(2),
      ]),
    ];
    const csv = rows.map((r) => r.join(',')).join('\n');
    const blob = new Blob([csv], { type: 'text/csv;charset=utf-8' });
    const url = URL.createObjectURL(blob);
    const a = document.createElement('a');
    a.href = url;
    a.download = `Tagoloan-Ride-Earnings-${session.user.fullName.replace(/\s+/g, '-')}.csv`;
    a.click();
    URL.revokeObjectURL(url);
  }

  const unreadCount = notifications.filter((n) => !n.read).length;
  const isApproved = riderProfile?.verificationStatus === 'approved';
  const isOnline = Boolean(riderProfile?.isOnline);

  return (
    <div className="min-h-screen bg-[#F5F6FA] dark:bg-slate-950 text-slate-900 dark:text-slate-100 pb-24 lg:pb-10">
      {/* Rider Operational Header (Deep Navy Identity) */}
      <header className="sticky top-0 z-40 bg-[#0B1A5B] text-white border-b border-white/10">
        <div className="max-w-7xl mx-auto px-4 sm:px-6 h-16 flex items-center justify-between gap-4">
          <div className="flex items-center gap-3 min-w-0">
            <img
              src={session.user.avatarUrl}
              alt={session.user.fullName}
              referrerPolicy="no-referrer"
              className="w-10 h-10 rounded-full object-cover border border-white/25 shrink-0"
            />
            <div className="min-w-0">
              <p className="font-display text-sm font-bold truncate">{session.user.fullName}</p>
              <p className="text-[11px] text-sky-300 truncate">
                Rider Portal · {riderProfile?.rating.toFixed(2) ?? '5.00'} ★ ·{' '}
                {session.vehicle?.plateNumber ?? ''}
              </p>
            </div>
          </div>

          <nav
            aria-label="Rider navigation"
            className="hidden lg:flex items-center gap-1 p-1 bg-white/10 rounded-xl"
          >
            {[
              { id: 'dispatch', label: 'Dispatch' },
              { id: 'earnings', label: 'Earnings' },
              { id: 'history', label: 'Trips' },
              { id: 'profile', label: 'Documents & Profile' },
            ].map((t) => (
              <button
                key={t.id}
                type="button"
                onClick={() => setTab(t.id as RiderTab)}
                className={`px-3.5 py-1.5 text-xs font-semibold rounded-lg transition-colors whitespace-nowrap ${
                  tab === t.id ? 'bg-white text-[#0B1A5B]' : 'text-slate-200 hover:text-white'
                }`}
              >
                {t.label}
              </button>
            ))}
          </nav>

          <div className="flex items-center gap-2 shrink-0">
            <button
              type="button"
              disabled={loading}
              onClick={handleToggleOnline}
              className={`h-10 px-3.5 rounded-xl text-xs font-bold flex items-center gap-1.5 transition-colors whitespace-nowrap ${
                isOnline
                  ? 'bg-emerald-500 text-white hover:bg-emerald-600'
                  : 'bg-white/15 text-white hover:bg-white/25'
              }`}
            >
              <Power className="w-3.5 h-3.5" />
              <span>{isOnline ? 'Online' : 'Offline'}</span>
            </button>

            <button
              type="button"
              onClick={() => setShowSosModal(true)}
              aria-label="Emergency or report passenger"
              className="w-10 h-10 rounded-xl bg-red-500/20 text-red-200 flex items-center justify-center hover:bg-red-500/30"
            >
              <ShieldAlert className="w-4 h-4" />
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
                className="w-10 h-10 rounded-xl bg-white/10 flex items-center justify-center relative"
              >
                <Bell className="w-4 h-4" />
                {unreadCount > 0 && (
                  <span className="absolute -top-1 -right-1 w-4 h-4 rounded-full bg-red-500 text-white text-[10px] font-bold flex items-center justify-center">
                    {unreadCount}
                  </span>
                )}
              </button>
              {showNotifs && (
                <div className="absolute right-0 mt-2 w-72 rounded-2xl bg-white dark:bg-slate-900 text-slate-900 dark:text-white border border-slate-200 dark:border-slate-800 shadow-xl p-4 z-50">
                  <h3 className="font-display text-sm font-bold mb-2">Rider Notifications</h3>
                  <div className="space-y-2 max-h-60 overflow-y-auto text-xs">
                    {notifications.length === 0 ? (
                      <p className="text-slate-500">No notifications.</p>
                    ) : (
                      notifications.slice(0, 6).map((n) => (
                        <div key={n.id} className="p-2 rounded-xl bg-slate-50 dark:bg-slate-800">
                          <p className="font-semibold">{n.title}</p>
                          <p className="text-slate-500 dark:text-slate-400">{n.message}</p>
                        </div>
                      ))
                    )}
                  </div>
                </div>
              )}
            </div>

            <button
              type="button"
              onClick={onToggleDark}
              aria-label="Toggle theme"
              className="w-10 h-10 rounded-xl bg-white/10 flex items-center justify-center"
            >
              {darkMode ? <Sun className="w-4 h-4" /> : <Moon className="w-4 h-4" />}
            </button>

            <button
              type="button"
              onClick={onLogout}
              aria-label="Sign out"
              className="h-10 px-3 rounded-xl bg-white/10 hover:bg-white/20 text-xs font-semibold flex items-center gap-1.5"
            >
              <LogOut className="w-3.5 h-3.5" />
              <span className="hidden sm:inline">Sign Out</span>
            </button>
          </div>
        </div>
      </header>

      <div className="max-w-7xl mx-auto px-4 sm:px-6 pt-4">
        {error && (
          <div
            role="alert"
            className="mb-4 p-3.5 rounded-2xl bg-red-50 dark:bg-red-950/50 border border-red-200 dark:border-red-900 text-red-700 dark:text-red-300 text-sm flex items-center justify-between"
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

        {/* Verification Lock Banner for unapproved riders */}
        {!isApproved && (
          <div className="mb-5 p-5 rounded-3xl bg-amber-50 dark:bg-amber-950/40 border border-amber-200 dark:border-amber-900 flex flex-col sm:flex-row sm:items-center justify-between gap-4">
            <div className="flex items-start gap-3">
              <AlertTriangle className="w-5 h-5 text-amber-600 shrink-0 mt-0.5" />
              <div>
                <h2 className="font-display text-sm font-bold text-amber-950 dark:text-amber-200">
                  Account Verification Status:{' '}
                  <span className="uppercase">{riderProfile?.verificationStatus}</span>
                </h2>
                <p className="text-xs text-amber-800 dark:text-amber-300 mt-1">
                  You cannot go online or accept passenger bookings until an administrator reviews
                  and approves your driver license and vehicle documents.
                  {riderProfile?.verificationNotes
                    ? ` Note: ${riderProfile.verificationNotes}`
                    : ''}
                </p>
              </div>
            </div>
            <button
              type="button"
              onClick={() => setTab('profile')}
              className="px-4 h-10 rounded-xl bg-amber-600 text-white text-xs font-semibold whitespace-nowrap shrink-0"
            >
              View Documents
            </button>
          </div>
        )}
      </div>

      {/* MAIN CONTENT */}
      <main className="max-w-7xl mx-auto px-4 sm:px-6 pt-2">
        <AnimatePresence mode="wait">
        {tab === 'dispatch' && (
          <motion.div
            key="rider-tab-dispatch"
            variants={tabContentVariants}
            initial="initial"
            animate="animate"
            exit="exit"
            className="space-y-6"
          >
            {/* Quick Rider KPI Strip */}
            <div className="grid grid-cols-2 lg:grid-cols-4 gap-4">
              <div className="bg-white dark:bg-slate-900 rounded-2xl border border-slate-200 dark:border-slate-800 p-4">
                <p className="text-xs text-slate-500">Daily Net Earnings</p>
                <p className="font-mono text-2xl font-bold tabular-nums mt-1">
                  ₱{(earnings?.dailyEarnings ?? 0).toFixed(2)}
                </p>
              </div>
              <div className="bg-white dark:bg-slate-900 rounded-2xl border border-slate-200 dark:border-slate-800 p-4">
                <p className="text-xs text-slate-500">Weekly Net Earnings</p>
                <p className="font-mono text-2xl font-bold tabular-nums mt-1">
                  ₱{(earnings?.weeklyEarnings ?? 0).toFixed(2)}
                </p>
              </div>
              <div className="bg-white dark:bg-slate-900 rounded-2xl border border-slate-200 dark:border-slate-800 p-4">
                <p className="text-xs text-slate-500">Completed Trips</p>
                <p className="font-mono text-2xl font-bold tabular-nums mt-1">
                  {riderProfile?.completedTrips ?? 0}
                </p>
              </div>
              <div className="bg-white dark:bg-slate-900 rounded-2xl border border-slate-200 dark:border-slate-800 p-4">
                <p className="text-xs text-slate-500">Rider Rating</p>
                <p className="font-mono text-2xl font-bold tabular-nums mt-1">
                  {(riderProfile?.rating ?? 5).toFixed(2)} ★
                </p>
              </div>
            </div>

            <div className="grid grid-cols-1 lg:grid-cols-12 gap-6 items-start">
              {/* LEFT: Active Trip Execution OR Incoming Requests */}
              <div className="lg:col-span-5 space-y-4">
                {activeTrip ? (
                  <div className="bg-white dark:bg-slate-900 rounded-3xl border border-slate-200 dark:border-slate-800 p-6 shadow-sm space-y-5">
                    <div className="flex items-center justify-between">
                      <div>
                        <p className="text-xs font-medium text-[#0F2CD8] dark:text-sky-400">
                          Active Trip · {activeTrip.id}
                        </p>
                        <h2 className="font-display text-xl font-bold capitalize mt-0.5">
                          Status: {activeTrip.status}
                        </h2>
                      </div>
                      <span className="font-mono text-lg font-bold tabular-nums">
                        ₱{activeTrip.finalFare.toFixed(2)}
                      </span>
                    </div>

                    {/* Passenger Card */}
                    {activeTrip.passenger && (
                      <div className="p-3.5 rounded-2xl bg-[#F5F6FA] dark:bg-slate-800 flex items-center justify-between">
                        <div className="flex items-center gap-3">
                          <img
                            src={activeTrip.passenger.avatarUrl}
                            alt={activeTrip.passenger.fullName}
                            referrerPolicy="no-referrer"
                            className="w-11 h-11 rounded-full object-cover"
                          />
                          <div>
                            <p className="font-display text-sm font-bold">
                              {activeTrip.passenger.fullName}
                            </p>
                            <p className="text-xs text-slate-500 font-mono">
                              {activeTrip.passenger.phone} · {activeTrip.passenger.rating.toFixed(2)}{' '}
                              ★
                            </p>
                          </div>
                        </div>
                        <a
                          href={`tel:${activeTrip.passenger.phone}`}
                          aria-label="Call passenger"
                          className="w-10 h-10 rounded-xl bg-white dark:bg-slate-900 border border-slate-200 dark:border-slate-700 flex items-center justify-center text-[#0F2CD8]"
                        >
                          <Phone className="w-4 h-4" />
                        </a>
                      </div>
                    )}

                    <div className="space-y-2 text-xs">
                      <div className="p-3 rounded-xl border border-slate-200 dark:border-slate-700">
                        <span className="text-slate-500">Pickup:</span>{' '}
                        <span className="font-semibold">{activeTrip.pickup.name}</span> (
                        {activeTrip.pickup.address})
                      </div>
                      <div className="p-3 rounded-xl border border-slate-200 dark:border-slate-700">
                        <span className="text-slate-500">Destination:</span>{' '}
                        <span className="font-semibold">{activeTrip.destination.name}</span> (
                        {activeTrip.destination.address})
                      </div>
                      <p className="text-slate-500">
                        Distance: {activeTrip.distanceKm} km · Payment:{' '}
                        {activeTrip.paymentMethod.toUpperCase()}
                      </p>
                    </div>

                    {/* Execution Stepper Controls */}
                    <div className="space-y-2.5">
                      {activeTrip.status === 'assigned' && (
                        <>
                          <button
                            type="button"
                            disabled={loading}
                            onClick={() => handleAdvanceStatus(activeTrip, 'arriving')}
                            className="w-full h-11 rounded-xl bg-[#0F2CD8] text-white text-sm font-semibold"
                          >
                            Start Pickup Navigation
                          </button>
                          <button
                            type="button"
                            disabled={loading}
                            onClick={() => handleAdvanceStatus(activeTrip, 'arrived')}
                            className="w-full h-11 rounded-xl bg-slate-900 text-white text-sm font-semibold"
                          >
                            Confirm Arrival at Pickup
                          </button>
                        </>
                      )}

                      {activeTrip.status === 'arriving' && (
                        <button
                          type="button"
                          disabled={loading}
                          onClick={() => handleAdvanceStatus(activeTrip, 'arrived')}
                          className="w-full h-12 rounded-xl bg-[#0F2CD8] text-white text-sm font-semibold"
                        >
                          Confirm Arrival at Pickup
                        </button>
                      )}

                      {activeTrip.status === 'arrived' && (
                        <button
                          type="button"
                          disabled={loading}
                          onClick={() => handleAdvanceStatus(activeTrip, 'started')}
                          className="w-full h-12 rounded-xl bg-emerald-600 text-white text-sm font-semibold hover:bg-emerald-700"
                        >
                          Start Trip
                        </button>
                      )}

                      {activeTrip.status === 'started' && (
                        <button
                          type="button"
                          disabled={loading}
                          onClick={() => setCompleteModalBooking(activeTrip)}
                          className="w-full h-12 rounded-xl bg-emerald-600 text-white text-sm font-semibold hover:bg-emerald-700"
                        >
                          Complete Trip & Finalize Fare
                        </button>
                      )}

                      <div className="flex gap-2">
                        <button
                          type="button"
                          onClick={handleStepGpsTowardDestination}
                          className="flex-1 h-10 rounded-xl border border-slate-200 dark:border-slate-700 text-xs font-semibold flex items-center justify-center gap-1.5"
                        >
                          <Navigation className="w-3.5 h-3.5 text-[#0F2CD8]" />
                          <span>Broadcast GPS Step</span>
                        </button>
                        {activeTrip.status !== 'started' && (
                          <button
                            type="button"
                            onClick={() => setShowCancelModal(activeTrip)}
                            className="px-4 h-10 rounded-xl border border-red-200 dark:border-red-900 text-red-600 text-xs font-semibold"
                          >
                            Cancel
                          </button>
                        )}
                      </div>
                    </div>
                  </div>
                ) : (
                  <div className="bg-white dark:bg-slate-900 rounded-3xl border border-slate-200 dark:border-slate-800 p-6 shadow-sm space-y-4">
                    <div className="flex items-center justify-between">
                      <h2 className="font-display text-lg font-bold">Incoming Ride Requests</h2>
                      <span className="font-mono text-xs text-slate-500">
                        {incomingRequests.length} open
                      </span>
                    </div>

                    {!isApproved ? (
                      <p className="text-xs text-slate-500 py-6 text-center">
                        Pending administrator verification. Ride dispatch is locked.
                      </p>
                    ) : !isOnline ? (
                      <div className="py-8 text-center space-y-3">
                        <p className="text-sm font-semibold text-slate-700 dark:text-slate-300">
                          You are currently Offline
                        </p>
                        <button
                          type="button"
                          onClick={handleToggleOnline}
                          className="px-5 h-10 rounded-xl bg-emerald-600 text-white text-xs font-semibold"
                        >
                          Go Online to Receive Rides
                        </button>
                      </div>
                    ) : incomingRequests.length === 0 ? (
                      <p className="text-xs text-slate-500 py-8 text-center">
                        Listening in real time for passenger booking requests...
                      </p>
                    ) : (
                      <div className="space-y-3">
                        {incomingRequests.map((req) => (
                          <article
                            key={req.id}
                            className="p-4 rounded-2xl border border-slate-200 dark:border-slate-700 bg-[#F5F6FA] dark:bg-slate-800 space-y-3"
                          >
                            <div className="flex items-start justify-between gap-2">
                              <div>
                                <p className="font-display text-sm font-bold">
                                  {req.pickup.name} → {req.destination.name}
                                </p>
                                <p className="text-xs text-slate-500 mt-0.5">
                                  {req.passenger?.fullName} · {req.distanceKm} km ·{' '}
                                  {req.estimatedMinutes} mins
                                </p>
                              </div>
                              <span className="font-mono text-sm font-bold tabular-nums text-[#0F2CD8] dark:text-sky-400">
                                ₱{req.finalFare.toFixed(2)}
                              </span>
                            </div>
                            <div className="flex gap-2">
                              <button
                                type="button"
                                disabled={loading}
                                onClick={() => handleAccept(req.id)}
                                className="flex-1 h-10 rounded-xl bg-[#0F2CD8] text-white text-xs font-semibold hover:bg-[#0C24B4]"
                              >
                                Accept Ride
                              </button>
                              <button
                                type="button"
                                onClick={() => handleReject(req.id)}
                                className="px-4 h-10 rounded-xl border border-slate-300 dark:border-slate-600 text-xs font-semibold"
                              >
                                Decline
                              </button>
                            </div>
                          </article>
                        ))}
                      </div>
                    )}
                  </div>
                )}
              </div>

              {/* RIGHT: Live Navigation Map */}
              <div className="lg:col-span-7">
                <InteractiveMap
                  title="Rider Live Navigation & GPS"
                  pickup={activeTrip?.pickup ?? incomingRequests[0]?.pickup ?? null}
                  destination={activeTrip?.destination ?? incomingRequests[0]?.destination ?? null}
                  riders={
                    riderProfile
                      ? [
                          {
                            id: riderProfile.userId,
                            label: session.user.fullName,
                            mapX: riderProfile.currentLocation.mapX,
                            mapY: riderProfile.currentLocation.mapY,
                            isOnline,
                            isAssigned: true,
                          },
                        ]
                      : []
                  }
                  onLocateMe={handleStepGpsTowardDestination}
                  routeDistanceKm={activeTrip?.distanceKm}
                  routeEtaMin={activeTrip?.estimatedMinutes}
                  trackingStatus={activeTrip?.status ?? null}
                  assignedRiderLabel={session.user.fullName}
                />
              </div>
            </div>
          </motion.div>
        )}

        {/* EARNINGS TAB */}
        {tab === 'earnings' && (
          <motion.div
            key="rider-tab-earnings"
            variants={tabContentVariants}
            initial="initial"
            animate="animate"
            exit="exit"
            className="space-y-6"
          >
            <div className="flex items-center justify-between">
              <h2 className="font-display text-xl font-bold">Earnings & Commission Ledger</h2>
              <button
                type="button"
                onClick={downloadEarningsCsv}
                className="px-4 h-10 rounded-xl bg-[#0F2CD8] text-white text-xs font-semibold flex items-center gap-1.5"
              >
                <Download className="w-4 h-4" />
                <span>Download Earnings CSV</span>
              </button>
            </div>

            <div className="grid grid-cols-2 lg:grid-cols-5 gap-4">
              {[
                { label: 'Daily Net', val: `₱${(earnings?.dailyEarnings ?? 0).toFixed(2)}` },
                { label: 'Weekly Net', val: `₱${(earnings?.weeklyEarnings ?? 0).toFixed(2)}` },
                { label: 'Monthly Net', val: `₱${(earnings?.monthlyEarnings ?? 0).toFixed(2)}` },
                { label: 'Gross Fares', val: `₱${(earnings?.totalGross ?? 0).toFixed(2)}` },
                {
                  label: 'Commission Deducted',
                  val: `-₱${(earnings?.totalCommission ?? 0).toFixed(2)}`,
                },
              ].map((card) => (
                <div
                  key={card.label}
                  className="bg-white dark:bg-slate-900 rounded-2xl border border-slate-200 dark:border-slate-800 p-4"
                >
                  <p className="text-xs text-slate-500">{card.label}</p>
                  <p className="font-mono text-xl font-bold tabular-nums mt-1">{card.val}</p>
                </div>
              ))}
            </div>

            <div className="bg-white dark:bg-slate-900 rounded-3xl border border-slate-200 dark:border-slate-800 p-6">
              <h3 className="font-display text-base font-bold mb-4">Payout & Deduction Records</h3>
              {(earnings?.payoutRecords.length ?? 0) === 0 ? (
                <p className="text-xs text-slate-500 py-6 text-center">No earnings recorded yet.</p>
              ) : (
                <div className="divide-y divide-slate-100 dark:divide-slate-800 text-xs">
                  {earnings!.payoutRecords.map((tx) => (
                    <div key={tx.id} className="py-3 flex items-center justify-between gap-3">
                      <div>
                        <p className="font-semibold">{tx.description}</p>
                        <p className="text-slate-500">
                          {new Date(tx.createdAt).toLocaleString()} · {tx.category}
                        </p>
                      </div>
                      <span
                        className={`font-mono font-bold tabular-nums ${
                          tx.direction === 'credit' ? 'text-emerald-600' : 'text-amber-600'
                        }`}
                      >
                        {tx.direction === 'credit' ? '+' : '-'}₱{tx.amount.toFixed(2)}
                      </span>
                    </div>
                  ))}
                </div>
              )}
            </div>
          </motion.div>
        )}

        {/* TRIP HISTORY TAB */}
        {tab === 'history' && (
          <motion.section
            key="rider-tab-history"
            variants={tabContentVariants}
            initial="initial"
            animate="animate"
            exit="exit"
            className="bg-white dark:bg-slate-900 rounded-3xl border border-slate-200 dark:border-slate-800 p-6"
          >
            <h2 className="font-display text-xl font-bold mb-4">Rider Trip History & Ratings</h2>
            {myBookings.length === 0 ? (
              <p className="text-sm text-slate-500 py-6 text-center">No trips completed yet.</p>
            ) : (
              <div className="divide-y divide-slate-100 dark:divide-slate-800 text-xs">
                {myBookings.map((b) => (
                  <div key={b.id} className="py-3.5 flex items-center justify-between gap-4">
                    <div>
                      <p className="font-display text-sm font-bold">
                        {b.pickup.name} → {b.destination.name}
                      </p>
                      <p className="text-slate-500 mt-0.5">
                        {new Date(b.createdAt).toLocaleString()} · Passenger:{' '}
                        {b.passenger?.fullName} · <span className="capitalize">{b.status}</span>
                      </p>
                      {b.passengerRating && (
                        <p className="text-amber-600 mt-1 flex items-center gap-1">
                          <Star className="w-3.5 h-3.5 fill-amber-400 text-amber-400" />
                          <span>
                            {b.passengerRating.stars}/5 — {b.passengerRating.comment}
                          </span>
                        </p>
                      )}
                    </div>
                    <div className="text-right font-mono tabular-nums">
                      <p className="font-bold text-sm">
                        +₱{b.fareBreakdown.riderNetEarnings.toFixed(2)} net
                      </p>
                      <p className="text-slate-500">Gross ₱{b.finalFare.toFixed(2)}</p>
                    </div>
                  </div>
                ))}
              </div>
            )}
          </motion.section>
        )}

        {/* DOCUMENTS & PROFILE TAB */}
        {tab === 'profile' && (
          <motion.div
            key="rider-tab-profile"
            variants={tabContentVariants}
            initial="initial"
            animate="animate"
            exit="exit"
            className="grid grid-cols-1 lg:grid-cols-12 gap-6"
          >
            <section className="lg:col-span-6 bg-white dark:bg-slate-900 rounded-3xl border border-slate-200 dark:border-slate-800 p-6 space-y-4">
              <h2 className="font-display text-lg font-bold">Vehicle & Driver Profile</h2>
              <div className="p-4 rounded-2xl bg-[#EFF4FF] dark:bg-slate-800 flex items-center gap-4">
                {session.vehicle && (
                  <img
                    src={session.vehicle.imageUrl}
                    alt={session.vehicle.makeModel}
                    referrerPolicy="no-referrer"
                    className="w-24 h-16 rounded-xl object-cover"
                  />
                )}
                <div className="text-xs space-y-1">
                  <p className="font-display text-sm font-bold">
                    {session.vehicle?.makeModel ?? 'Vehicle'}
                  </p>
                  <p className="font-mono">Plate: {session.vehicle?.plateNumber}</p>
                  <p>License: {riderProfile?.licenseNumber}</p>
                  <p>Gov ID: {riderProfile?.govIdNumber}</p>
                </div>
              </div>

              <form onSubmit={handleUploadDoc} className="space-y-3 pt-2">
                <h3 className="text-xs font-bold">Upload / Resubmit Verification Document</h3>
                <select
                  value={docType}
                  onChange={(e) => setDocType(e.target.value as RiderDocument['docType'])}
                  className="w-full h-10 px-3 rounded-xl border border-slate-200 dark:border-slate-700 bg-slate-50 dark:bg-slate-800 text-xs"
                >
                  <option value="drivers_license">Driver&apos;s License</option>
                  <option value="government_id">Government ID</option>
                  <option value="vehicle_registration">Vehicle Registration (OR/CR)</option>
                  <option value="vehicle_photo">Vehicle Photo</option>
                  <option value="franchise_permit">Transport Franchise Permit</option>
                </select>
                <input
                  type="text"
                  required
                  value={docNumber}
                  onChange={(e) => setDocNumber(e.target.value)}
                  placeholder="Document / Permit Number"
                  className="w-full h-10 px-3 rounded-xl border border-slate-200 dark:border-slate-700 bg-slate-50 dark:bg-slate-800 text-xs"
                />
                <button
                  type="submit"
                  disabled={loading}
                  className="px-4 h-10 rounded-xl bg-[#0F2CD8] text-white text-xs font-semibold flex items-center gap-1.5"
                >
                  <Upload className="w-3.5 h-3.5" />
                  <span>Submit Document</span>
                </button>
              </form>
            </section>

            <section className="lg:col-span-6 bg-white dark:bg-slate-900 rounded-3xl border border-slate-200 dark:border-slate-800 p-6 space-y-3">
              <h2 className="font-display text-lg font-bold">Submitted Verification Documents</h2>
              {documents.length === 0 ? (
                <p className="text-xs text-slate-500">No documents uploaded.</p>
              ) : (
                <div className="space-y-2.5">
                  {documents.map((doc) => (
                    <div
                      key={doc.id}
                      className="p-3 rounded-2xl border border-slate-200 dark:border-slate-700 flex items-center justify-between text-xs"
                    >
                      <div>
                        <p className="font-semibold capitalize">{doc.docType.replace('_', ' ')}</p>
                        <p className="font-mono text-slate-500">{doc.documentNumber}</p>
                      </div>
                      <span
                        className={`font-semibold capitalize ${
                          doc.status === 'approved'
                            ? 'text-emerald-600'
                            : doc.status === 'rejected'
                              ? 'text-red-600'
                              : 'text-amber-600'
                        }`}
                      >
                        {doc.status}
                      </span>
                    </div>
                  ))}
                </div>
              )}
            </section>
          </motion.div>
        )}
        </AnimatePresence>
      </main>

      {/* Mobile Floating Bottom Nav */}
      <nav
        aria-label="Mobile rider navigation"
        className="lg:hidden fixed bottom-3 left-1/2 -translate-x-1/2 z-40 w-[min(92vw,380px)] h-14 px-2 rounded-full bg-white/95 dark:bg-slate-900/95 backdrop-blur-md border border-slate-200 dark:border-slate-700 shadow-xl flex items-center justify-between"
      >
        {[
          { id: 'dispatch', label: 'Dispatch', icon: Compass },
          { id: 'earnings', label: 'Earnings', icon: Wallet },
          { id: 'history', label: 'Trips', icon: History },
          { id: 'profile', label: 'Docs', icon: FileCheck2 },
        ].map((item) => {
          const Icon = item.icon;
          const active = tab === item.id;
          return (
            <button
              key={item.id}
              type="button"
              onClick={() => setTab(item.id as RiderTab)}
              className={`relative h-10 px-4 rounded-full flex items-center gap-1.5 text-xs font-semibold transition-colors z-10 ${
                active ? 'text-white' : 'text-slate-600 dark:text-slate-300'
              }`}
            >
              {active && (
                <motion.span
                  layoutId="rider-nav-pill"
                  transition={SPRING_PILL}
                  className="absolute inset-0 rounded-full bg-[#0B1A5B] shadow-sm -z-10"
                />
              )}
              <Icon className="w-4 h-4" />
              {active && <span>{item.label}</span>}
            </button>
          );
        })}
      </nav>

      {/* COMPLETE TRIP CONFIRMATION MODAL */}
      <AnimatePresence>
      {completeModalBooking && (
        <motion.div
          key="rider-modal-complete"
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
              <h3 className="font-display text-lg font-bold">Confirm Trip Completion</h3>
              <button type="button" onClick={() => setCompleteModalBooking(null)} aria-label="Close">
                <X className="w-5 h-5" />
              </button>
            </div>
            <div>
              <label className="block text-xs font-semibold mb-1">
                Waiting Time at Pickup (minutes)
              </label>
              <input
                type="number"
                min={0}
                max={60}
                value={waitingMinutes}
                onChange={(e) => setWaitingMinutes(e.target.value)}
                className="w-full h-10 px-3 rounded-xl border border-slate-200 dark:border-slate-700 bg-slate-50 dark:bg-slate-800 font-mono text-sm"
              />
            </div>
            <label className="flex items-center gap-2 text-xs">
              <input
                type="checkbox"
                checked={confirmTripCheck}
                onChange={(e) => setConfirmTripCheck(e.target.checked)}
              />
              <span>I confirm passenger was safely dropped off at destination.</span>
            </label>
            {completeModalBooking.paymentMethod === 'cash' && (
              <label className="flex items-center gap-2 text-xs">
                <input
                  type="checkbox"
                  checked={cashCollectedCheck}
                  onChange={(e) => setCashCollectedCheck(e.target.checked)}
                />
                <span>
                  I collected ₱{completeModalBooking.finalFare.toFixed(2)} cash fare from
                  passenger.
                </span>
              </label>
            )}
            <button
              type="button"
              disabled={loading || !confirmTripCheck}
              onClick={handleCompleteTripSubmit}
              className="w-full h-11 rounded-xl bg-emerald-600 text-white text-sm font-semibold hover:bg-emerald-700 disabled:opacity-50"
            >
              Finalize & Record Trip
            </button>
          </motion.div>
        </motion.div>
      )}
      </AnimatePresence>

      {/* CANCEL WITH REASON MODAL */}
      <AnimatePresence>
      {showCancelModal && (
        <motion.div
          key="rider-modal-cancel"
          variants={modalBackdropVariants}
          initial="initial"
          animate="animate"
          exit="exit"
          className="fixed inset-0 z-50 bg-black/50 backdrop-blur-sm flex items-center justify-center p-4"
        >
          <motion.div
            variants={modalSheetVariants}
            className="w-full max-w-sm bg-white dark:bg-slate-900 rounded-3xl p-6 border border-slate-200 dark:border-slate-800 space-y-4"
          >
            <h3 className="font-display text-lg font-bold">Cancel Assigned Trip</h3>
            <input
              type="text"
              value={cancelReason}
              onChange={(e) => setCancelReason(e.target.value)}
              className="w-full h-10 px-3 rounded-xl border border-slate-200 dark:border-slate-700 bg-slate-50 dark:bg-slate-800 text-xs"
            />
            <div className="flex gap-2">
              <button
                type="button"
                onClick={handleCancelRide}
                className="flex-1 h-10 rounded-xl bg-red-600 text-white text-xs font-semibold"
              >
                Confirm Cancel
              </button>
              <button
                type="button"
                onClick={() => setShowCancelModal(null)}
                className="px-4 h-10 rounded-xl border border-slate-200 dark:border-slate-700 text-xs"
              >
                Keep Trip
              </button>
            </div>
          </motion.div>
        </motion.div>
      )}
      </AnimatePresence>

      {/* SOS / REPORT MODAL */}
      <AnimatePresence>
      {showSosModal && (
        <motion.div
          key="rider-modal-sos"
          variants={modalBackdropVariants}
          initial="initial"
          animate="animate"
          exit="exit"
          className="fixed inset-0 z-50 bg-black/50 backdrop-blur-sm flex items-center justify-center p-4"
        >
          <motion.form
            variants={modalSheetVariants}
            onSubmit={handleSubmitSos}
            className="w-full max-w-md bg-white dark:bg-slate-900 rounded-3xl p-6 border border-slate-200 dark:border-slate-800 space-y-4"
          >
            <div className="flex items-center justify-between">
              <h3 className="font-display text-lg font-bold">Rider Safety & Incident Report</h3>
              <button type="button" onClick={() => setShowSosModal(false)} aria-label="Close">
                <X className="w-5 h-5" />
              </button>
            </div>
            <input
              type="text"
              required
              value={sosSubject}
              onChange={(e) => setSosSubject(e.target.value)}
              className="w-full h-10 px-3 rounded-xl border border-slate-200 dark:border-slate-700 bg-slate-50 dark:bg-slate-800 text-sm"
            />
            <textarea
              required
              rows={3}
              value={sosDesc}
              onChange={(e) => setSosDesc(e.target.value)}
              placeholder="Describe the incident or emergency..."
              className="w-full p-3 rounded-xl border border-slate-200 dark:border-slate-700 bg-slate-50 dark:bg-slate-800 text-sm"
            />
            <button
              type="submit"
              disabled={loading}
              className="w-full h-11 rounded-xl bg-red-600 text-white text-sm font-semibold"
            >
              Send Safety Report
            </button>
          </motion.form>
        </motion.div>
      )}
      </AnimatePresence>
    </div>
  );
}
