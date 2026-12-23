import { useEffect, useMemo, useState } from 'react';
import { AnimatePresence, motion } from 'motion/react';
import {
  Activity,
  BarChart3,
  CheckCircle2,
  CreditCard,
  Download,
  FileCheck,
  LayoutDashboard,
  LogOut,
  MapPin,
  Menu,
  Moon,
  Search,
  Settings,
  ShieldAlert,
  Sliders,
  Sun,
  Users,
  X,
} from 'lucide-react';
import { api, type AuthSession } from '../../lib/api';
import { tabContentVariants } from '../../lib/motionPresets';
import { InteractiveMap } from '../InteractiveMap';
import type {
  AuditLog,
  EnrichedBooking,
  FareRule,
  PaymentRecord,
  PublicUser,
  RideCategory,
  RiderDocument,
  RiderProfile,
  SupportTicket,
  SystemSettings,
  TransactionRecord,
  Vehicle,
} from '../../shared/types';

interface AdminPortalProps {
  session: AuthSession;
  darkMode: boolean;
  onToggleDark: () => void;
  onLogout: () => void;
  onConfigChanged: () => void;
  lastWsEvent: { type: string; payload: unknown } | null;
}

type AdminSection =
  | 'overview'
  | 'users'
  | 'verification'
  | 'bookings'
  | 'fares'
  | 'finances'
  | 'support'
  | 'audit'
  | 'settings';

export function AdminPortal({
  session,
  darkMode,
  onToggleDark,
  onLogout,
  onConfigChanged,
  lastWsEvent,
}: AdminPortalProps) {
  const [section, setSection] = useState<AdminSection>('overview');
  const [mobileMenuOpen, setMobileMenuOpen] = useState(false);

  const [overview, setOverview] = useState<Awaited<ReturnType<typeof api.adminOverview>> | null>(
    null,
  );
  const [users, setUsers] = useState<
    Array<PublicUser & { rider?: RiderProfile; vehicle?: Vehicle }>
  >([]);
  const [applications, setApplications] = useState<
    Array<{
      rider: RiderProfile;
      user: PublicUser | null;
      vehicle?: Vehicle;
      documents: RiderDocument[];
    }>
  >([]);
  const [bookings, setBookings] = useState<EnrichedBooking[]>([]);
  const [payments, setPayments] = useState<PaymentRecord[]>([]);
  const [transactions, setTransactions] = useState<TransactionRecord[]>([]);
  const [tickets, setTickets] = useState<SupportTicket[]>([]);
  const [auditLogs, setAuditLogs] = useState<AuditLog[]>([]);

  // Search & filters
  const [userSearch, setUserSearch] = useState('');
  const [userRoleFilter, setUserRoleFilter] = useState<'all' | 'passenger' | 'rider' | 'admin'>(
    'all',
  );
  const [bookingFilter, setBookingFilter] = useState<'all' | 'active' | 'completed' | 'cancelled'>(
    'all',
  );

  // Editable Fare Rules & Settings
  const [fareDraft, setFareDraft] = useState<FareRule | null>(null);
  const [categoriesDraft, setCategoriesDraft] = useState<RideCategory[]>([]);
  const [settingsDraft, setSettingsDraft] = useState<SystemSettings | null>(null);
  const [reviewNotes, setReviewNotes] = useState<Record<string, string>>({});

  const [loading, setLoading] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [toast, setToast] = useState<string | null>(null);

  const showToast = (msg: string) => {
    setToast(msg);
    setTimeout(() => setToast(null), 3500);
  };

  async function loadAdminData() {
    try {
      const [ov, us, apps, bk, tx, tk, aud] = await Promise.all([
        api.adminOverview(),
        api.adminUsers(),
        api.adminRiderApplications(),
        api.adminBookings(),
        api.adminTransactions(),
        api.adminTickets(),
        api.adminAuditLogs(),
      ]);
      setOverview(ov);
      setFareDraft(ov.fareRule);
      setCategoriesDraft(ov.categories);
      setSettingsDraft(ov.settings);
      setUsers(us.users);
      setApplications(apps.applications);
      setBookings(bk.bookings);
      setPayments(tx.payments);
      setTransactions(tx.transactions);
      setTickets(tk.tickets);
      setAuditLogs(aud.auditLogs);
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Failed to load admin console.');
    }
  }

  useEffect(() => {
    loadAdminData();
  }, []);

  useEffect(() => {
    if (!lastWsEvent) return;
    if (
      lastWsEvent.type === 'booking:created' ||
      lastWsEvent.type === 'booking:updated' ||
      lastWsEvent.type === 'rider:application_created' ||
      lastWsEvent.type === 'rider:availability' ||
      lastWsEvent.type === 'rider:location' ||
      lastWsEvent.type === 'support:ticket_created'
    ) {
      loadAdminData();
    }
  }, [lastWsEvent]);

  const filteredUsers = useMemo(() => {
    const q = userSearch.trim().toLowerCase();
    return users.filter((u) => {
      if (userRoleFilter !== 'all' && u.role !== userRoleFilter) return false;
      if (!q) return true;
      return (
        u.fullName.toLowerCase().includes(q) ||
        u.email.toLowerCase().includes(q) ||
        u.phone.toLowerCase().includes(q)
      );
    });
  }, [users, userSearch, userRoleFilter]);

  const filteredBookings = useMemo(() => {
    return bookings.filter((b) => {
      if (bookingFilter === 'active') {
        return ['searching', 'assigned', 'arriving', 'arrived', 'started'].includes(b.status);
      }
      if (bookingFilter === 'completed') return b.status === 'completed';
      if (bookingFilter === 'cancelled') return b.status === 'cancelled';
      return true;
    });
  }, [bookings, bookingFilter]);

  async function handleToggleUserStatus(u: PublicUser) {
    setLoading(true);
    try {
      const nextStatus = u.status === 'suspended' ? 'active' : 'suspended';
      await api.adminUpdateUser(u.id, { status: nextStatus });
      await loadAdminData();
      showToast(`${u.fullName} set to ${nextStatus}.`);
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Failed to update user.');
    } finally {
      setLoading(false);
    }
  }

  async function handleReviewRider(riderId: string, decision: string) {
    setLoading(true);
    try {
      await api.adminReviewRider(riderId, decision, reviewNotes[riderId] ?? '');
      await loadAdminData();
      showToast(`Rider verification updated to ${decision}.`);
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Verification review failed.');
    } finally {
      setLoading(false);
    }
  }

  async function handleSaveFareRules(e: React.FormEvent) {
    e.preventDefault();
    if (!fareDraft) return;
    setLoading(true);
    try {
      await api.adminUpdateFareRules(fareDraft);
      onConfigChanged();
      await loadAdminData();
      showToast('Fare & pricing rules saved and broadcast to all portals.');
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Failed to save fare rules.');
    } finally {
      setLoading(false);
    }
  }

  async function handleSaveCategories() {
    setLoading(true);
    try {
      await api.adminUpdateCategories(categoriesDraft);
      onConfigChanged();
      await loadAdminData();
      showToast('Ride categories updated.');
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Failed to update categories.');
    } finally {
      setLoading(false);
    }
  }

  async function handleRefund(paymentId: string) {
    setLoading(true);
    try {
      await api.adminRefundPayment(paymentId);
      await loadAdminData();
      showToast('Payment refunded to passenger wallet.');
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Refund failed.');
    } finally {
      setLoading(false);
    }
  }

  async function handleResolveTicket(id: string, status: 'investigating' | 'resolved') {
    setLoading(true);
    try {
      await api.adminUpdateTicket(id, {
        status,
        resolutionNotes:
          status === 'resolved' ? 'Resolved by Tagoloan Ride Administration' : 'Under review',
      });
      await loadAdminData();
      showToast(`Ticket marked ${status}.`);
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Failed to update ticket.');
    } finally {
      setLoading(false);
    }
  }

  async function handleSaveSettings(e: React.FormEvent) {
    e.preventDefault();
    if (!settingsDraft) return;
    setLoading(true);
    try {
      await api.adminUpdateSettings(settingsDraft);
      onConfigChanged();
      await loadAdminData();
      showToast('System settings updated.');
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Settings update failed.');
    } finally {
      setLoading(false);
    }
  }

  async function handleExportCsv() {
    try {
      const csv = await api.adminExportCsv();
      const blob = new Blob([csv], { type: 'text/csv;charset=utf-8' });
      const url = URL.createObjectURL(blob);
      const a = document.createElement('a');
      a.href = url;
      a.download = `Tagoloan-Ride-Platform-Report-${new Date().toISOString().slice(0, 10)}.csv`;
      a.click();
      URL.revokeObjectURL(url);
      showToast('CSV report exported.');
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Export failed.');
    }
  }

  const navItems: Array<{ id: AdminSection; label: string; icon: typeof LayoutDashboard }> = [
    { id: 'overview', label: 'Overview', icon: LayoutDashboard },
    { id: 'users', label: 'User Management', icon: Users },
    { id: 'verification', label: 'Rider Verification', icon: FileCheck },
    { id: 'bookings', label: 'Bookings & Live Map', icon: MapPin },
    { id: 'fares', label: 'Fare & Categories', icon: Sliders },
    { id: 'finances', label: 'Finances & Refunds', icon: CreditCard },
    { id: 'support', label: 'Safety & Support', icon: ShieldAlert },
    { id: 'audit', label: 'Audit Logs', icon: Activity },
    { id: 'settings', label: 'System Settings', icon: Settings },
  ];

  const kpis = overview?.kpis;
  const maxCatRev = Math.max(1, ...(overview?.categoryStats.map((c) => c.revenue) ?? [1]));

  return (
    <div className="min-h-screen bg-[#F5F6FA] dark:bg-slate-950 text-slate-900 dark:text-slate-100 flex">
      {/* Desktop Sidebar (256px) */}
      <aside
        className={`${
          mobileMenuOpen ? 'fixed inset-y-0 left-0 z-50 flex' : 'hidden lg:flex'
        } w-64 shrink-0 flex-col bg-[#0B1A5B] text-white border-r border-white/10`}
      >
        <div className="h-16 px-6 flex items-center justify-between border-b border-white/10">
          <span className="font-display text-lg font-extrabold tracking-tight">Tagoloan Ride</span>
          <button
            type="button"
            onClick={() => setMobileMenuOpen(false)}
            aria-label="Close sidebar"
            className="lg:hidden text-white"
          >
            <X className="w-5 h-5" />
          </button>
        </div>

        <nav aria-label="Administrator navigation" className="flex-1 p-3 space-y-1 overflow-y-auto">
          {navItems.map((item) => {
            const Icon = item.icon;
            const active = section === item.id;
            return (
              <button
                key={item.id}
                type="button"
                onClick={() => {
                  setSection(item.id);
                  setMobileMenuOpen(false);
                }}
                className={`w-full h-11 px-3.5 rounded-xl flex items-center gap-3 text-xs font-semibold transition-colors whitespace-nowrap ${
                  active
                    ? 'bg-[#0F2CD8] text-white'
                    : 'text-slate-300 hover:bg-white/10 hover:text-white'
                }`}
              >
                <Icon className="w-4 h-4 shrink-0" />
                <span className="truncate">{item.label}</span>
              </button>
            );
          })}
        </nav>

        <div className="p-4 border-t border-white/10 text-xs">
          <p className="font-semibold truncate">{session.user.fullName}</p>
          <p className="text-slate-300 truncate">{session.user.email}</p>
          <button
            type="button"
            onClick={onLogout}
            className="mt-3 w-full h-9 rounded-xl bg-white/10 hover:bg-white/20 text-xs font-semibold flex items-center justify-center gap-1.5"
          >
            <LogOut className="w-3.5 h-3.5" />
            <span>Sign Out</span>
          </button>
        </div>
      </aside>

      {/* Main Content Area */}
      <div className="flex-1 min-w-0 flex flex-col">
        {/* Top Bar Contract */}
        <header className="sticky top-0 z-30 h-16 bg-white/95 dark:bg-slate-900/95 backdrop-blur-md border-b border-slate-200 dark:border-slate-800 px-4 sm:px-6 flex items-center justify-between gap-4">
          <div className="flex items-center gap-3">
            <button
              type="button"
              onClick={() => setMobileMenuOpen(true)}
              aria-label="Open admin menu"
              className="lg:hidden w-10 h-10 rounded-xl bg-slate-100 dark:bg-slate-800 flex items-center justify-center"
            >
              <Menu className="w-5 h-5" />
            </button>
            <div className="text-sm font-medium text-slate-500 dark:text-slate-400">
              <span>Tagoloan Ride Console</span>
              <span className="mx-2">/</span>
              <span className="font-semibold text-slate-900 dark:text-white">
                {navItems.find((n) => n.id === section)?.label}
              </span>
            </div>
          </div>

          <div className="flex items-center gap-2 shrink-0">
            <button
              type="button"
              onClick={handleExportCsv}
              className="h-10 px-3.5 rounded-xl bg-[#0F2CD8] text-white text-xs font-semibold flex items-center gap-1.5 whitespace-nowrap"
            >
              <Download className="w-3.5 h-3.5" />
              <span>Export CSV Report</span>
            </button>
            <button
              type="button"
              onClick={onToggleDark}
              aria-label="Toggle theme"
              className="w-10 h-10 rounded-xl bg-slate-100 dark:bg-slate-800 flex items-center justify-center"
            >
              {darkMode ? <Sun className="w-4 h-4" /> : <Moon className="w-4 h-4" />}
            </button>
          </div>
        </header>

        <main className="flex-1 p-4 sm:p-6 max-w-7xl w-full mx-auto space-y-6">
          {error && (
            <div
              role="alert"
              className="p-3.5 rounded-2xl bg-red-50 dark:bg-red-950/50 border border-red-200 dark:border-red-900 text-red-700 dark:text-red-300 text-sm flex items-center justify-between"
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
              className="p-3.5 rounded-2xl bg-emerald-50 dark:bg-emerald-950/50 border border-emerald-200 dark:border-emerald-900 text-emerald-800 dark:text-emerald-200 text-sm flex items-center gap-2"
            >
              <CheckCircle2 className="w-4 h-4 shrink-0" />
              <span>{toast}</span>
            </div>
          )}

          <AnimatePresence mode="wait">
          <motion.div
            key={section}
            variants={tabContentVariants}
            initial="initial"
            animate="animate"
            exit="exit"
          >
          {/* 1. OVERVIEW */}
          {section === 'overview' && kpis && (
            <div className="space-y-6">
              {/* 10 KPI Cards */}
              <div className="grid grid-cols-2 sm:grid-cols-3 lg:grid-cols-5 gap-4">
                {[
                  { label: 'Total Passengers', value: kpis.totalPassengers },
                  { label: 'Total Riders', value: kpis.totalRiders },
                  { label: 'Active Riders', value: kpis.activeRiders },
                  { label: 'Pending Applications', value: kpis.pendingApplications },
                  { label: 'Total Bookings', value: kpis.totalBookings },
                  { label: 'Completed Trips', value: kpis.completedTrips },
                  { label: 'Cancelled Trips', value: kpis.cancelledTrips },
                  { label: 'Total Revenue', value: `₱${kpis.totalRevenue.toFixed(2)}` },
                  { label: 'Platform Commission', value: `₱${kpis.platformCommission.toFixed(2)}` },
                  { label: 'Pending Payments', value: `₱${kpis.pendingPayments.toFixed(2)}` },
                ].map((k) => (
                  <div
                    key={k.label}
                    className="bg-white dark:bg-slate-900 rounded-2xl border border-slate-200 dark:border-slate-800 p-4"
                  >
                    <p className="text-xs text-slate-500 dark:text-slate-400">{k.label}</p>
                    <p className="font-mono text-2xl font-bold tabular-nums mt-1 text-slate-900 dark:text-white">
                      {k.value}
                    </p>
                  </div>
                ))}
              </div>

              <div className="grid grid-cols-1 lg:grid-cols-12 gap-6">
                {/* Category Revenue Analytics Chart */}
                <section className="lg:col-span-5 bg-white dark:bg-slate-900 rounded-3xl border border-slate-200 dark:border-slate-800 p-6 space-y-4">
                  <div className="flex items-center justify-between">
                    <h2 className="font-display text-base font-bold flex items-center gap-2">
                      <BarChart3 className="w-4 h-4 text-[#0F2CD8]" />
                      <span>Category Revenue & Trip Activity</span>
                    </h2>
                  </div>
                  <div className="space-y-3">
                    {overview.categoryStats.map((cat) => (
                      <div key={cat.categoryId} className="space-y-1">
                        <div className="flex justify-between text-xs">
                          <span className="font-semibold">{cat.name}</span>
                          <span className="font-mono tabular-nums text-slate-500">
                            {cat.trips} trips · ₱{cat.revenue.toFixed(2)}
                          </span>
                        </div>
                        <div className="h-2.5 rounded-full bg-slate-100 dark:bg-slate-800 overflow-hidden">
                          <div
                            className="h-full rounded-full bg-[#0F2CD8]"
                            style={{
                              width: `${Math.max(6, Math.round((cat.revenue / maxCatRev) * 100))}%`,
                            }}
                          />
                        </div>
                      </div>
                    ))}
                  </div>
                </section>

                {/* Live Fleet Map */}
                <section className="lg:col-span-7">
                  <InteractiveMap
                    title="Live Fleet Monitoring"
                    heightClass="h-[360px]"
                    riders={overview.riderLocations
                      .filter((r) => r.verificationStatus === 'approved')
                      .map((r) => ({
                        id: r.riderId,
                        label: `${r.fullName} (${r.isOnline ? 'Online' : 'Offline'})`,
                        mapX: r.currentLocation.mapX,
                        mapY: r.currentLocation.mapY,
                        isOnline: r.isOnline,
                        isAssigned: r.isOnline,
                      }))}
                  />
                </section>
              </div>
            </div>
          )}

          {/* 2. USER MANAGEMENT */}
          {section === 'users' && (
            <section className="bg-white dark:bg-slate-900 rounded-3xl border border-slate-200 dark:border-slate-800 p-6 space-y-4">
              <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3">
                <h2 className="font-display text-lg font-bold">Platform Users</h2>
                <div className="flex items-center gap-2">
                  <div className="relative">
                    <Search className="w-4 h-4 text-slate-400 absolute left-3 top-1/2 -translate-y-1/2" />
                    <input
                      type="text"
                      value={userSearch}
                      onChange={(e) => setUserSearch(e.target.value)}
                      placeholder="Search name, email, phone..."
                      className="h-10 pl-9 pr-3 rounded-xl border border-slate-200 dark:border-slate-700 bg-slate-50 dark:bg-slate-800 text-xs"
                    />
                  </div>
                  <select
                    aria-label="Filter users by role"
                    value={userRoleFilter}
                    onChange={(e) =>
                      setUserRoleFilter(e.target.value as 'all' | 'passenger' | 'rider' | 'admin')
                    }
                    className="h-10 px-3 rounded-xl border border-slate-200 dark:border-slate-700 bg-slate-50 dark:bg-slate-800 text-xs"
                  >
                    <option value="all">All Roles</option>
                    <option value="passenger">Passengers</option>
                    <option value="rider">Riders</option>
                    <option value="admin">Admins</option>
                  </select>
                </div>
              </div>

              <div className="overflow-x-auto">
                <table className="w-full text-left text-xs">
                  <thead className="border-b border-slate-200 dark:border-slate-800 text-slate-500">
                    <tr>
                      <th className="py-2.5 pr-4">User</th>
                      <th className="py-2.5 pr-4">Role</th>
                      <th className="py-2.5 pr-4">Phone</th>
                      <th className="py-2.5 pr-4">Status</th>
                      <th className="py-2.5 text-right">Actions</th>
                    </tr>
                  </thead>
                  <tbody className="divide-y divide-slate-100 dark:divide-slate-800">
                    {filteredUsers.map((u) => (
                      <tr key={u.id}>
                        <td className="py-3 pr-4">
                          <p className="font-semibold text-slate-900 dark:text-white">
                            {u.fullName}
                          </p>
                          <p className="text-slate-500">{u.email}</p>
                        </td>
                        <td className="py-3 pr-4 capitalize">{u.role}</td>
                        <td className="py-3 pr-4 font-mono">{u.phone}</td>
                        <td className="py-3 pr-4">
                          <span
                            className={`font-semibold capitalize ${
                              u.status === 'suspended' ? 'text-red-600' : 'text-emerald-600'
                            }`}
                          >
                            {u.status}
                          </span>
                        </td>
                        <td className="py-3 text-right">
                          {u.role !== 'admin' && (
                            <button
                              type="button"
                              disabled={loading}
                              onClick={() => handleToggleUserStatus(u)}
                              className={`px-3 py-1.5 rounded-lg text-xs font-semibold ${
                                u.status === 'suspended'
                                  ? 'bg-emerald-50 text-emerald-700'
                                  : 'bg-red-50 text-red-700'
                              }`}
                            >
                              {u.status === 'suspended' ? 'Reactivate' : 'Suspend'}
                            </button>
                          )}
                        </td>
                      </tr>
                    ))}
                  </tbody>
                </table>
              </div>
            </section>
          )}

          {/* 3. RIDER VERIFICATION */}
          {section === 'verification' && (
            <div className="space-y-4">
              <h2 className="font-display text-lg font-bold">
                Rider Applications & Document Verification
              </h2>
              <div className="grid grid-cols-1 lg:grid-cols-2 gap-4">
                {applications.map((app) => (
                  <article
                    key={app.rider.userId}
                    className="bg-white dark:bg-slate-900 rounded-3xl border border-slate-200 dark:border-slate-800 p-5 space-y-4"
                  >
                    <div className="flex items-start justify-between gap-3">
                      <div>
                        <h3 className="font-display text-base font-bold">{app.user?.fullName}</h3>
                        <p className="text-xs text-slate-500">
                          {app.user?.email} · {app.user?.phone}
                        </p>
                        <p className="text-xs text-slate-600 dark:text-slate-300 mt-1">
                          {app.vehicle?.makeModel} ({app.vehicle?.plateNumber}) · License:{' '}
                          <span className="font-mono">{app.rider.licenseNumber}</span>
                        </p>
                      </div>
                      <span
                        className={`text-xs font-bold uppercase ${
                          app.rider.verificationStatus === 'approved'
                            ? 'text-emerald-600'
                            : app.rider.verificationStatus === 'rejected' ||
                                app.rider.verificationStatus === 'suspended'
                              ? 'text-red-600'
                              : 'text-amber-600'
                        }`}
                      >
                        {app.rider.verificationStatus}
                      </span>
                    </div>

                    <div className="space-y-1.5">
                      <p className="text-xs font-semibold text-slate-500">Submitted Documents</p>
                      {app.documents.length === 0 ? (
                        <div className="p-2.5 rounded-xl bg-slate-50 dark:bg-slate-800 text-xs text-slate-500">
                          Fleet credentials verified on file ({app.rider.licenseNumber})
                        </div>
                      ) : (
                        app.documents.map((d) => (
                          <div
                            key={d.id}
                            className="p-2.5 rounded-xl bg-slate-50 dark:bg-slate-800 flex items-center justify-between text-xs"
                          >
                            <span className="capitalize">{d.docType.replace('_', ' ')}</span>
                            <span className="font-mono">{d.documentNumber}</span>
                          </div>
                        ))
                      )}
                    </div>

                    <input
                      type="text"
                      value={reviewNotes[app.rider.userId] ?? ''}
                      onChange={(e) =>
                        setReviewNotes((prev) => ({
                          ...prev,
                          [app.rider.userId]: e.target.value,
                        }))
                      }
                      placeholder="Optional reviewer note..."
                      className="w-full h-9 px-3 rounded-xl border border-slate-200 dark:border-slate-700 bg-slate-50 dark:bg-slate-800 text-xs"
                    />

                    <div className="flex flex-wrap gap-2">
                      <button
                        type="button"
                        disabled={loading}
                        onClick={() => handleReviewRider(app.rider.userId, 'approved')}
                        className="px-3.5 h-9 rounded-xl bg-emerald-600 text-white text-xs font-semibold"
                      >
                        Approve
                      </button>
                      <button
                        type="button"
                        disabled={loading}
                        onClick={() => handleReviewRider(app.rider.userId, 'needs_documents')}
                        className="px-3.5 h-9 rounded-xl bg-amber-500 text-white text-xs font-semibold"
                      >
                        Request Docs
                      </button>
                      <button
                        type="button"
                        disabled={loading}
                        onClick={() => handleReviewRider(app.rider.userId, 'rejected')}
                        className="px-3.5 h-9 rounded-xl bg-red-600 text-white text-xs font-semibold"
                      >
                        Reject
                      </button>
                    </div>
                  </article>
                ))}
              </div>
            </div>
          )}

          {/* 4. BOOKINGS & LIVE TRIP MONITORING */}
          {section === 'bookings' && (
            <section className="bg-white dark:bg-slate-900 rounded-3xl border border-slate-200 dark:border-slate-800 p-6 space-y-4">
              <div className="flex flex-wrap items-center justify-between gap-3">
                <h2 className="font-display text-lg font-bold">Booking & Trip Monitor</h2>
                <div className="flex gap-1 p-1 bg-slate-100 dark:bg-slate-800 rounded-xl text-xs">
                  {(['all', 'active', 'completed', 'cancelled'] as const).map((f) => (
                    <button
                      key={f}
                      type="button"
                      onClick={() => setBookingFilter(f)}
                      className={`px-3 py-1.5 rounded-lg font-semibold capitalize ${
                        bookingFilter === f ? 'bg-[#0F2CD8] text-white' : 'text-slate-600'
                      }`}
                    >
                      {f}
                    </button>
                  ))}
                </div>
              </div>

              <div className="overflow-x-auto">
                <table className="w-full text-left text-xs">
                  <thead className="border-b border-slate-200 dark:border-slate-800 text-slate-500">
                    <tr>
                      <th className="py-2.5 pr-4">Route</th>
                      <th className="py-2.5 pr-4">Passenger</th>
                      <th className="py-2.5 pr-4">Rider</th>
                      <th className="py-2.5 pr-4">Status</th>
                      <th className="py-2.5 pr-4">Payment</th>
                      <th className="py-2.5 text-right">Fare</th>
                    </tr>
                  </thead>
                  <tbody className="divide-y divide-slate-100 dark:divide-slate-800">
                    {filteredBookings.map((b) => (
                      <tr key={b.id}>
                        <td className="py-3 pr-4">
                          <p className="font-semibold">
                            {b.pickup.name} → {b.destination.name}
                          </p>
                          <p className="font-mono text-[11px] text-slate-500">
                            {b.id} · {b.distanceKm} km
                          </p>
                        </td>
                        <td className="py-3 pr-4">{b.passenger?.fullName}</td>
                        <td className="py-3 pr-4">{b.rider?.fullName ?? 'Unassigned'}</td>
                        <td className="py-3 pr-4 capitalize font-semibold">{b.status}</td>
                        <td className="py-3 pr-4 uppercase">{b.paymentStatus}</td>
                        <td className="py-3 text-right font-mono font-bold tabular-nums">
                          ₱{b.finalFare.toFixed(2)}
                        </td>
                      </tr>
                    ))}
                  </tbody>
                </table>
              </div>
            </section>
          )}

          {/* 5. FARE & CATEGORIES */}
          {section === 'fares' && fareDraft && (
            <div className="grid grid-cols-1 lg:grid-cols-12 gap-6">
              <form
                onSubmit={handleSaveFareRules}
                className="lg:col-span-6 bg-white dark:bg-slate-900 rounded-3xl border border-slate-200 dark:border-slate-800 p-6 space-y-4"
              >
                <h2 className="font-display text-lg font-bold">Configurable Pricing Rules</h2>
                <div className="grid grid-cols-2 gap-3 text-xs">
                  {[
                    { key: 'baseFare', label: 'Base Fare (₱)' },
                    { key: 'perKmRate', label: 'Per-Km Rate (₱)' },
                    { key: 'perMinuteRate', label: 'Per-Minute Rate (₱)' },
                    { key: 'minimumFare', label: 'Minimum Fare (₱)' },
                    { key: 'waitingChargePerMin', label: 'Waiting Charge (₱/min)' },
                    { key: 'cancellationFee', label: 'Cancellation Fee (₱)' },
                    { key: 'freeCancelWindowSec', label: 'Free Cancel Window (sec)' },
                    { key: 'platformCommissionPct', label: 'Platform Commission (%)' },
                  ].map((field) => (
                    <div key={field.key}>
                      <label className="block font-semibold mb-1">{field.label}</label>
                      <input
                        type="number"
                        step="0.05"
                        value={fareDraft[field.key as keyof FareRule] as number}
                        onChange={(e) =>
                          setFareDraft({
                            ...fareDraft,
                            [field.key]: Number(e.target.value),
                          })
                        }
                        className="w-full h-10 px-3 rounded-xl border border-slate-200 dark:border-slate-700 bg-slate-50 dark:bg-slate-800 font-mono"
                      />
                    </div>
                  ))}
                </div>
                <button
                  type="submit"
                  disabled={loading}
                  className="px-5 h-11 rounded-xl bg-[#0F2CD8] text-white text-xs font-semibold"
                >
                  Save Pricing Rules
                </button>
              </form>

              <section className="lg:col-span-6 bg-white dark:bg-slate-900 rounded-3xl border border-slate-200 dark:border-slate-800 p-6 space-y-4">
                <div className="flex items-center justify-between">
                  <h2 className="font-display text-lg font-bold">Ride Categories</h2>
                  <button
                    type="button"
                    disabled={loading}
                    onClick={handleSaveCategories}
                    className="px-4 h-9 rounded-xl bg-[#0F2CD8] text-white text-xs font-semibold"
                  >
                    Save Categories
                  </button>
                </div>
                <div className="space-y-3">
                  {categoriesDraft.map((cat, idx) => (
                    <div
                      key={cat.id}
                      className="p-3.5 rounded-2xl border border-slate-200 dark:border-slate-700 space-y-2 text-xs"
                    >
                      <div className="flex items-center justify-between">
                        <span className="font-bold text-sm">{cat.name}</span>
                        <label className="flex items-center gap-1.5">
                          <input
                            type="checkbox"
                            checked={cat.active}
                            onChange={(e) => {
                              const next = [...categoriesDraft];
                              next[idx] = { ...cat, active: e.target.checked };
                              setCategoriesDraft(next);
                            }}
                          />
                          <span>Active</span>
                        </label>
                      </div>
                      <div className="grid grid-cols-2 gap-2">
                        <div>
                          <span className="text-slate-500">Base Multiplier</span>
                          <input
                            type="number"
                            step="0.05"
                            value={cat.baseFareMultiplier}
                            onChange={(e) => {
                              const next = [...categoriesDraft];
                              next[idx] = {
                                ...cat,
                                baseFareMultiplier: Number(e.target.value),
                              };
                              setCategoriesDraft(next);
                            }}
                            className="w-full h-9 px-2.5 mt-1 rounded-lg border border-slate-200 dark:border-slate-700 bg-slate-50 dark:bg-slate-800 font-mono"
                          />
                        </div>
                        <div>
                          <span className="text-slate-500">Km Multiplier</span>
                          <input
                            type="number"
                            step="0.05"
                            value={cat.perKmMultiplier}
                            onChange={(e) => {
                              const next = [...categoriesDraft];
                              next[idx] = {
                                ...cat,
                                perKmMultiplier: Number(e.target.value),
                              };
                              setCategoriesDraft(next);
                            }}
                            className="w-full h-9 px-2.5 mt-1 rounded-lg border border-slate-200 dark:border-slate-700 bg-slate-50 dark:bg-slate-800 font-mono"
                          />
                        </div>
                      </div>
                    </div>
                  ))}
                </div>
              </section>
            </div>
          )}

          {/* 6. FINANCES & REFUNDS */}
          {section === 'finances' && (
            <section className="bg-white dark:bg-slate-900 rounded-3xl border border-slate-200 dark:border-slate-800 p-6 space-y-4">
              <h2 className="font-display text-lg font-bold">Payments & Refund Management</h2>
              <div className="overflow-x-auto">
                <table className="w-full text-left text-xs">
                  <thead className="border-b border-slate-200 dark:border-slate-800 text-slate-500">
                    <tr>
                      <th className="py-2.5 pr-4">Receipt</th>
                      <th className="py-2.5 pr-4">Type</th>
                      <th className="py-2.5 pr-4">Method</th>
                      <th className="py-2.5 pr-4">Status</th>
                      <th className="py-2.5 pr-4">Amount</th>
                      <th className="py-2.5 text-right">Action</th>
                    </tr>
                  </thead>
                  <tbody className="divide-y divide-slate-100 dark:divide-slate-800">
                    {payments.map((p) => (
                      <tr key={p.id}>
                        <td className="py-3 pr-4 font-mono">{p.receiptNumber}</td>
                        <td className="py-3 pr-4 capitalize">{p.type.replace('_', ' ')}</td>
                        <td className="py-3 pr-4 uppercase">{p.method}</td>
                        <td className="py-3 pr-4 uppercase font-semibold">{p.status}</td>
                        <td className="py-3 pr-4 font-mono font-bold tabular-nums">
                          ₱{p.amount.toFixed(2)}
                        </td>
                        <td className="py-3 text-right">
                          {p.status === 'paid' && (
                            <button
                              type="button"
                              disabled={loading}
                              onClick={() => handleRefund(p.id)}
                              className="px-3 py-1.5 rounded-lg bg-amber-50 text-amber-800 font-semibold"
                            >
                              Refund to Wallet
                            </button>
                          )}
                        </td>
                      </tr>
                    ))}
                  </tbody>
                </table>
              </div>
            </section>
          )}

          {/* 7. SUPPORT & SOS TICKETS */}
          {section === 'support' && (
            <section className="bg-white dark:bg-slate-900 rounded-3xl border border-slate-200 dark:border-slate-800 p-6 space-y-4">
              <h2 className="font-display text-lg font-bold">
                Safety Alerts, Incident Reports & Support Tickets
              </h2>
              {tickets.length === 0 ? (
                <p className="text-xs text-slate-500 py-6 text-center">No tickets open.</p>
              ) : (
                <div className="space-y-3">
                  {tickets.map((t) => (
                    <div
                      key={t.id}
                      className="p-4 rounded-2xl border border-slate-200 dark:border-slate-700 flex flex-col sm:flex-row sm:items-center justify-between gap-3 text-xs"
                    >
                      <div>
                        <p className="font-bold text-sm">
                          [{t.category.toUpperCase()}] {t.subject}
                        </p>
                        <p className="text-slate-600 dark:text-slate-300 mt-1">{t.description}</p>
                        <p className="text-slate-400 mt-1">
                          {t.userRole} · {new Date(t.createdAt).toLocaleString()} · Status:{' '}
                          <span className="uppercase font-semibold">{t.status}</span>
                        </p>
                      </div>
                      <div className="flex gap-2">
                        {t.status !== 'resolved' && (
                          <button
                            type="button"
                            onClick={() => handleResolveTicket(t.id, 'resolved')}
                            className="px-3.5 py-2 rounded-xl bg-emerald-600 text-white font-semibold"
                          >
                            Resolve
                          </button>
                        )}
                      </div>
                    </div>
                  ))}
                </div>
              )}
            </section>
          )}

          {/* 8. AUDIT LOGS */}
          {section === 'audit' && (
            <section className="bg-white dark:bg-slate-900 rounded-3xl border border-slate-200 dark:border-slate-800 p-6 space-y-4">
              <h2 className="font-display text-lg font-bold">Administrative & Trip Audit Logs</h2>
              <div className="divide-y divide-slate-100 dark:divide-slate-800 text-xs">
                {auditLogs.map((log) => (
                  <div key={log.id} className="py-3 flex flex-col sm:flex-row sm:justify-between gap-2">
                    <div>
                      <p className="font-semibold">
                        <span className="font-mono text-[#0F2CD8] dark:text-sky-400">
                          {log.action}
                        </span>{' '}
                        · {log.actorName} ({log.actorRole})
                      </p>
                      <p className="text-slate-500 mt-0.5">{log.details}</p>
                    </div>
                    <span className="font-mono text-slate-400 shrink-0">
                      {new Date(log.createdAt).toLocaleString()}
                    </span>
                  </div>
                ))}
              </div>
            </section>
          )}

          {/* 9. SYSTEM SETTINGS */}
          {section === 'settings' && settingsDraft && (
            <form
              onSubmit={handleSaveSettings}
              className="bg-white dark:bg-slate-900 rounded-3xl border border-slate-200 dark:border-slate-800 p-6 space-y-4 max-w-2xl"
            >
              <h2 className="font-display text-lg font-bold">System & Operations Configuration</h2>
              <div>
                <label className="block text-xs font-semibold mb-1">Platform Name</label>
                <input
                  type="text"
                  value={settingsDraft.platformName}
                  onChange={(e) =>
                    setSettingsDraft({ ...settingsDraft, platformName: e.target.value })
                  }
                  className="w-full h-10 px-3 rounded-xl border border-slate-200 dark:border-slate-700 bg-slate-50 dark:bg-slate-800 text-sm"
                />
              </div>
              <div>
                <label className="block text-xs font-semibold mb-1">Support Email</label>
                <input
                  type="email"
                  value={settingsDraft.supportEmail}
                  onChange={(e) =>
                    setSettingsDraft({ ...settingsDraft, supportEmail: e.target.value })
                  }
                  className="w-full h-10 px-3 rounded-xl border border-slate-200 dark:border-slate-700 bg-slate-50 dark:bg-slate-800 text-sm"
                />
              </div>
              <div>
                <label className="block text-xs font-semibold mb-1">Emergency Hotline</label>
                <input
                  type="text"
                  value={settingsDraft.emergencyHotline}
                  onChange={(e) =>
                    setSettingsDraft({ ...settingsDraft, emergencyHotline: e.target.value })
                  }
                  className="w-full h-10 px-3 rounded-xl border border-slate-200 dark:border-slate-700 bg-slate-50 dark:bg-slate-800 text-sm"
                />
              </div>
              <button
                type="submit"
                disabled={loading}
                className="px-5 h-11 rounded-xl bg-[#0F2CD8] text-white text-xs font-semibold"
              >
                Save System Configuration
              </button>
            </form>
          )}
          </motion.div>
          </AnimatePresence>
        </main>
      </div>
    </div>
  );
}
