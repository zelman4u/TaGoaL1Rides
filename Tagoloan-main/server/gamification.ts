import type {
  Booking,
  GamificationChallenge,
  GamificationConfig,
  LeaderboardEntry,
  MembershipTier,
  MembershipTierSlug,
  MonthlyAwardRecord,
  RewardTransaction,
  RewardVoucher,
  UserAchievementRecord,
  UserRewardAccount,
  UserRole,
  VoucherRedemption,
} from '../src/shared/types';
import type { RealtimeHub } from './realtime';
import type { RiderStore } from './store';

const TIER_ORDER: Record<MembershipTierSlug, number> = {
  bronze: 0,
  silver: 1,
  gold: 2,
  platinum: 3,
};

export function currentMonthKey(date = new Date()): string {
  const y = date.getUTCFullYear();
  const m = String(date.getUTCMonth() + 1).padStart(2, '0');
  return `${y}-${m}`;
}

export function currentDayKey(date = new Date()): string {
  return date.toISOString().slice(0, 10);
}

export function currentWeekKey(date = new Date()): string {
  const d = new Date(Date.UTC(date.getUTCFullYear(), date.getUTCMonth(), date.getUTCDate()));
  const day = d.getUTCDay() || 7;
  d.setUTCDate(d.getUTCDate() + 4 - day);
  const yearStart = new Date(Date.UTC(d.getUTCFullYear(), 0, 1));
  const weekNo = Math.ceil(((d.getTime() - yearStart.getTime()) / 86400000 + 1) / 7);
  return `${d.getUTCFullYear()}-W${String(weekNo).padStart(2, '0')}`;
}

export class GamificationEngine {
  constructor(
    private store: RiderStore,
    private hub: RealtimeHub,
  ) {}

  ensureAccount(userId: string, referralCodeInput?: string): UserRewardAccount | null {
    const state = this.store.getState();
    const user = this.store.findUserById(userId);
    if (!user || user.role === 'admin') return null;

    let account = state.rewardAccounts.find((a) => a.userId === userId);
    if (!account) {
      const prefix = user.fullName.replace(/[^A-Za-z]/g, '').slice(0, 4).toUpperCase() || 'TAGO';
      const referralCode = `${prefix}-${user.id.slice(-4).toUpperCase()}`;
      const startTier = this.getOrderedTiers(user.role)[0];
      let referredByUserId: string | undefined;
      if (referralCodeInput && referralCodeInput.trim()) {
        const refAcc = state.rewardAccounts.find(
          (a) =>
            a.referralCode.toLowerCase() === referralCodeInput.trim().toLowerCase() &&
            a.userId !== userId,
        );
        if (refAcc) referredByUserId = refAcc.userId;
      }

      account = {
        userId,
        role: user.role,
        currentTierId: startTier?.id ?? `tier_${user.role === 'passenger' ? 'pas' : 'rdr'}_bronze`,
        currentTierSlug: startTier?.slug ?? 'bronze',
        availablePoints: 0,
        lifetimePoints: 0,
        redeemedPoints: 0,
        currentStreak: 0,
        longestStreak: 0,
        referralCode,
        referredByUserId,
        referralRewarded: false,
        monthlyScore: 0,
        updatedAt: new Date().toISOString(),
      };
      state.rewardAccounts.push(account);
      this.store.save();
    }
    return account;
  }

  getOrderedTiers(role: 'passenger' | 'rider'): MembershipTier[] {
    return this.store
      .getState()
      .membershipTiers.filter((t) => t.role === role && t.active)
      .sort((a, b) => TIER_ORDER[a.slug] - TIER_ORDER[b.slug]);
  }

  private notifyOnce(
    userId: string,
    dedupKey: string,
    title: string,
    message: string,
    relatedBookingId?: string,
  ) {
    const state = this.store.getState();
    if (state.notificationDedupKeys.includes(dedupKey)) return;
    state.notificationDedupKeys.push(dedupKey);
    if (state.notificationDedupKeys.length > 2000) {
      state.notificationDedupKeys.splice(0, state.notificationDedupKeys.length - 2000);
    }
    this.store.addNotification({
      userId,
      title,
      message,
      kind: 'system',
      relatedBookingId,
    });
  }

  private recordTransaction(input: {
    userId: string;
    bookingId?: string;
    txType: RewardTransaction['txType'];
    pointsDelta: number;
    description: string;
    idempotencyKey?: string;
    suspicious?: boolean;
  }): RewardTransaction | null {
    const state = this.store.getState();
    if (input.idempotencyKey) {
      const existing = state.rewardTransactions.find(
        (t) => t.idempotencyKey === input.idempotencyKey,
      );
      if (existing) return null;
    }

    const account = this.ensureAccount(input.userId);
    if (!account) return null;

    const tx: RewardTransaction = {
      id: this.store.createId('rtx'),
      userId: input.userId,
      bookingId: input.bookingId,
      txType: input.txType,
      pointsDelta: input.pointsDelta,
      description: input.description,
      suspicious: Boolean(input.suspicious),
      reviewed: !input.suspicious,
      idempotencyKey: input.idempotencyKey,
      createdAt: new Date().toISOString(),
    };
    state.rewardTransactions.unshift(tx);

    if (input.pointsDelta >= 0) {
      account.availablePoints += input.pointsDelta;
      account.lifetimePoints += input.pointsDelta;
    } else {
      account.availablePoints = Math.max(0, account.availablePoints + input.pointsDelta);
      account.redeemedPoints += Math.abs(input.pointsDelta);
    }
    account.updatedAt = tx.createdAt;
    return tx;
  }

  private isBookingDisputed(bookingId: string): boolean {
    const state = this.store.getState();
    return state.supportTickets.some(
      (t) =>
        t.bookingId === bookingId &&
        t.status !== 'resolved' &&
        ['sos', 'report_rider', 'report_passenger', 'payment_issue'].includes(t.category),
    );
  }

  private detectSuspiciousRapidPair(booking: Booking): boolean {
    if (!booking.riderId) return false;
    const state = this.store.getState();
    const fiveMinMs = 5 * 60 * 1000;
    const refMs = new Date(booking.updatedAt).getTime();
    const recentSamePair = state.bookings.filter(
      (b) =>
        b.id !== booking.id &&
        b.status === 'completed' &&
        b.passengerId === booking.passengerId &&
        b.riderId === booking.riderId &&
        Math.abs(refMs - new Date(b.updatedAt).getTime()) < fiveMinMs,
    );
    return recentSamePair.length >= 2;
  }

  private unlockAchievement(
    userId: string,
    slug: string,
    periodKey = 'lifetime',
  ): UserAchievementRecord | null {
    const state = this.store.getState();
    const def = state.achievementDefinitions.find((a) => a.slug === slug && a.active);
    if (!def) return null;
    const already = state.userAchievements.find(
      (u) => u.userId === userId && u.achievementId === def.id && u.periodKey === periodKey,
    );
    if (already) return null;

    const rec: UserAchievementRecord = {
      id: this.store.createId('uach'),
      userId,
      achievementId: def.id,
      slug: def.slug,
      name: def.name,
      description: def.description,
      iconKey: def.iconKey,
      periodKey,
      limitedTime: def.limitedTime,
      unlockedAt: new Date().toISOString(),
    };
    state.userAchievements.unshift(rec);

    if (def.bonusPoints > 0) {
      this.recordTransaction({
        userId,
        txType: 'achievement_bonus',
        pointsDelta: def.bonusPoints,
        description: `Achievement unlocked: ${def.name} (+${def.bonusPoints} pts)`,
        idempotencyKey: `ach:${userId}:${def.id}:${periodKey}`,
      });
    }

    this.notifyOnce(
      userId,
      `ntf:ach:${userId}:${def.id}:${periodKey}`,
      `Achievement Unlocked: ${def.name}`,
      `Congratulations! You earned the ${def.name} badge${def.bonusPoints > 0 ? ` (+${def.bonusPoints} pts)` : ''}!`,
    );
    return rec;
  }

  private evaluateTierUpgrade(userId: string) {
    const state = this.store.getState();
    const account = this.ensureAccount(userId);
    if (!account) return;

    const tiers = this.getOrderedTiers(account.role);
    if (tiers.length === 0) return;

    const verifiedRides = this.getVerifiedCompletedRideCount(userId, account.role);
    const rating =
      account.role === 'rider'
        ? (state.riders.find((r) => r.userId === userId)?.rating ?? 5.0)
        : (state.passengers.find((p) => p.userId === userId)?.rating ?? 5.0);

    let bestTier = tiers[0];
    for (const t of tiers) {
      if (
        account.lifetimePoints >= t.minPoints &&
        verifiedRides >= t.minRides &&
        rating >= t.minRating
      ) {
        bestTier = t;
      }
    }

    const upgraded = TIER_ORDER[bestTier.slug] > TIER_ORDER[account.currentTierSlug];
    account.currentTierId = bestTier.id;
    account.currentTierSlug = bestTier.slug;

    if (upgraded) {
      const milestoneBonus = TIER_ORDER[bestTier.slug] * 75;
      this.recordTransaction({
        userId,
        txType: 'tier_milestone',
        pointsDelta: milestoneBonus,
        description: `Tier milestone reached: ${bestTier.name}`,
        idempotencyKey: `tier_upgrade:${userId}:${bestTier.slug}`,
      });
      this.notifyOnce(
        userId,
        `ntf:tier:${userId}:${bestTier.slug}`,
        `Membership Upgraded: ${bestTier.name}!`,
        `Congratulations! You've reached ${bestTier.name} status and earned +${milestoneBonus} bonus points!`,
      );
      this.store.addAuditLog({
        actorId: userId,
        actorName: this.store.findUserById(userId)?.fullName ?? userId,
        actorRole: account.role,
        action: 'MEMBERSHIP_TIER_UPGRADED',
        targetType: 'reward_account',
        targetId: userId,
        details: `Upgraded to ${bestTier.name} (${account.lifetimePoints} pts, ${verifiedRides} rides)`,
      });
    } else {
      // Friendly progress nudge if within 3 rides of next tier
      const idx = tiers.findIndex((t) => t.id === bestTier.id);
      const nextTier = idx >= 0 && idx + 1 < tiers.length ? tiers[idx + 1] : null;
      if (nextTier) {
        const ridesAway = Math.max(0, nextTier.minRides - verifiedRides);
        if (ridesAway > 0 && ridesAway <= 3) {
          this.notifyOnce(
            userId,
            `ntf:near_tier:${userId}:${nextTier.slug}:${ridesAway}`,
            `Almost ${nextTier.name}!`,
            `You're only ${ridesAway} completed ride${ridesAway === 1 ? '' : 's'} away from ${nextTier.name}!`,
          );
        }
      }
    }
  }

  private advanceChallenges(
    userId: string,
    role: 'passenger' | 'rider',
    metric: GamificationChallenge['metric'],
    increment = 1,
  ) {
    const state = this.store.getState();
    const now = new Date();
    const matching = state.challenges.filter(
      (c) => c.role === role && c.metric === metric && c.active && new Date(c.endsAt).getTime() > now.getTime(),
    );

    for (const ch of matching) {
      const periodKey =
        ch.cadence === 'daily'
          ? currentDayKey(now)
          : ch.cadence === 'weekly'
            ? currentWeekKey(now)
            : currentMonthKey(now);

      let prog = state.challengeProgress.find(
        (p) => p.challengeId === ch.id && p.userId === userId && p.periodKey === periodKey,
      );
      if (!prog) {
        prog = {
          id: this.store.createId('cpg'),
          challengeId: ch.id,
          userId,
          periodKey,
          currentCount: 0,
          completed: false,
          rewarded: false,
          updatedAt: now.toISOString(),
        };
        state.challengeProgress.push(prog);
      }

      prog.currentCount += increment;
      prog.updatedAt = now.toISOString();

      if (prog.currentCount >= ch.targetCount && !prog.rewarded) {
        prog.completed = true;
        prog.rewarded = true;
        this.recordTransaction({
          userId,
          txType: 'challenge_bonus',
          pointsDelta: ch.bonusPoints,
          description: `Challenge completed: ${ch.title}`,
          idempotencyKey: `challenge:${ch.id}:${userId}:${periodKey}`,
        });
        this.notifyOnce(
          userId,
          `ntf:challenge:${ch.id}:${userId}:${periodKey}`,
          `Challenge Completed: ${ch.title}`,
          `You completed "${ch.title}" and earned +${ch.bonusPoints} bonus points!`,
        );
      }
    }
  }

  getVerifiedCompletedRideCount(userId: string, role: 'passenger' | 'rider', monthKey?: string): number {
    const state = this.store.getState();
    const bookingCount = state.bookings.filter((b) => {
      if (b.status !== 'completed') return false;
      if (this.isBookingDisputed(b.id)) return false;
      if (monthKey && !b.updatedAt.startsWith(monthKey)) return false;
      return role === 'passenger' ? b.passengerId === userId : b.riderId === userId;
    }).length;

    if (!monthKey && role === 'rider') {
      const rider = state.riders.find((r) => r.userId === userId);
      return Math.max(bookingCount, rider?.completedTrips ?? 0);
    }
    if (!monthKey && role === 'passenger') {
      const pas = state.passengers.find((p) => p.userId === userId);
      return Math.max(bookingCount, pas?.totalTrips ?? 0);
    }
    return bookingCount;
  }

  computeRiderPerformanceScore(riderId: string, monthKey?: string): {
    score: number;
    verifiedRides: number;
    rating: number;
    completionRatePct: number;
    safetyScore: number;
  } {
    const state = this.store.getState();
    const cfg = state.gamificationConfig;
    const rider = state.riders.find((r) => r.userId === riderId);
    const verifiedRides = this.getVerifiedCompletedRideCount(riderId, 'rider', monthKey);
    const allRiderBookings = state.bookings.filter(
      (b) => b.riderId === riderId && (!monthKey || b.updatedAt.startsWith(monthKey)),
    );
    const cancelledByRider = allRiderBookings.filter(
      (b) => b.status === 'cancelled' && b.cancelledBy === 'rider',
    ).length;
    const denom = Math.max(1, verifiedRides + cancelledByRider);
    const completionRatePct = Number(((verifiedRides / denom) * 100).toFixed(1));
    const rating = rider?.rating ?? 5.0;
    const safetyIncidents = state.supportTickets.filter(
      (t) =>
        t.category === 'sos' &&
        t.bookingId &&
        allRiderBookings.some((b) => b.id === t.bookingId),
    ).length;
    const safetyScore = Math.max(0, (rider?.smoothRideScore ?? 98) - safetyIncidents * 15);

    const score = Number(
      (
        verifiedRides * cfg.riderScoreWeightRides +
        rating * cfg.riderScoreWeightRating +
        completionRatePct * cfg.riderScoreWeightReliability +
        safetyScore * cfg.riderScoreWeightSafety
      ).toFixed(2),
    );

    return { score, verifiedRides, rating, completionRatePct, safetyScore };
  }

  /**
   * Called strictly when a booking transitions to `completed`.
   * Enforces idempotency, excludes cancelled/disputed trips, computes streaks,
   * referrals, achievements, tiers, and refreshes monthly leaderboards.
   */
  onTripCompleted(booking: Booking) {
    if (booking.status !== 'completed') return;
    if (this.isBookingDisputed(booking.id)) return;

    const state = this.store.getState();
    const cfg = state.gamificationConfig;
    const suspicious = this.detectSuspiciousRapidPair(booking);
    const promoMult = cfg.promoCampaignActive ? cfg.promoCampaignMultiplier : 1.0;

    // ---- 1. PASSENGER REWARDS ----
    const pasAccount = this.ensureAccount(booking.passengerId);
    if (pasAccount) {
      const pasTier = state.membershipTiers.find((t) => t.id === pasAccount.currentTierId);
      const tierMult = pasTier?.pointsMultiplier ?? 1.0;
      const earnedPts = Math.round(cfg.passengerPointsPerRide * tierMult * promoMult);

      const tx = this.recordTransaction({
        userId: booking.passengerId,
        bookingId: booking.id,
        txType: 'ride_earned',
        pointsDelta: earnedPts,
        description: `Completed ride: ${booking.pickup.name} → ${booking.destination.name}`,
        idempotencyKey: `ride_complete:${booking.id}:${booking.passengerId}`,
        suspicious,
      });

      if (tx) {
        this.notifyOnce(
          booking.passengerId,
          `ntf:ride_pts:${booking.id}:${booking.passengerId}`,
          `+${earnedPts} Reward Points Earned!`,
          `You've earned ${earnedPts} reward points from your latest Tagoloan ride!`,
          booking.id,
        );

        // Streak tracking (consecutive dates or consecutive bookings)
        const today = currentDayKey();
        if (pasAccount.lastRideDate !== today) {
          const prevDate = pasAccount.lastRideDate ? new Date(`${pasAccount.lastRideDate}T00:00:00Z`) : null;
          const todayDate = new Date(`${today}T00:00:00Z`);
          const diffDays = prevDate
            ? Math.round((todayDate.getTime() - prevDate.getTime()) / 86400000)
            : 99;
          pasAccount.currentStreak = diffDays === 1 ? pasAccount.currentStreak + 1 : 1;
          pasAccount.lastRideDate = today;
        } else {
          pasAccount.currentStreak = Math.max(1, pasAccount.currentStreak);
        }
        if (pasAccount.currentStreak > pasAccount.longestStreak) {
          pasAccount.longestStreak = pasAccount.currentStreak;
        }
        if (pasAccount.currentStreak >= cfg.streakTargetDays) {
          this.recordTransaction({
            userId: booking.passengerId,
            bookingId: booking.id,
            txType: 'streak_bonus',
            pointsDelta: cfg.streakBonusPoints,
            description: `${pasAccount.currentStreak}-day booking streak bonus`,
            idempotencyKey: `streak:${booking.passengerId}:${today}`,
          });
          this.unlockAchievement(booking.passengerId, 'streak_commuter');
        }

        // Referral reward after referred passenger's first verified ride
        if (pasAccount.referredByUserId && !pasAccount.referralRewarded && !suspicious) {
          pasAccount.referralRewarded = true;
          this.recordTransaction({
            userId: pasAccount.referredByUserId,
            bookingId: booking.id,
            txType: 'referral_bonus',
            pointsDelta: cfg.referralBonusPoints,
            description: `Referral reward: invited passenger completed first verified ride`,
            idempotencyKey: `referral:${booking.passengerId}`,
          });
          this.notifyOnce(
            pasAccount.referredByUserId,
            `ntf:ref:${booking.passengerId}`,
            'Referral Bonus Unlocked!',
            `Your referred friend completed their first ride — you earned +${cfg.referralBonusPoints} bonus points!`,
          );
        }

        this.unlockAchievement(booking.passengerId, 'first_ride_explorer');
        this.advanceChallenges(booking.passengerId, 'passenger', 'completed_rides', 1);
        this.evaluateTierUpgrade(booking.passengerId);
      }
    }

    // ---- 2. RIDER REWARDS ----
    if (booking.riderId) {
      const rdrAccount = this.ensureAccount(booking.riderId);
      if (rdrAccount) {
        const rdrTier = state.membershipTiers.find((t) => t.id === rdrAccount.currentTierId);
        const tierMult = rdrTier?.pointsMultiplier ?? 1.0;
        const earnedPts = Math.round(cfg.riderPointsPerRide * tierMult * promoMult);

        const tx = this.recordTransaction({
          userId: booking.riderId,
          bookingId: booking.id,
          txType: 'ride_earned',
          pointsDelta: earnedPts,
          description: `Verified trip completed: ${booking.pickup.name} → ${booking.destination.name}`,
          idempotencyKey: `ride_complete:${booking.id}:${booking.riderId}`,
          suspicious,
        });

        if (tx) {
          const perf = this.computeRiderPerformanceScore(booking.riderId);
          rdrAccount.monthlyScore = perf.score;

          // Milestone notifications (10, 50, 100, 200 rides)
          for (const milestone of [10, 50, 100, 200]) {
            if (perf.verifiedRides >= milestone) {
              this.notifyOnce(
                booking.riderId,
                `ntf:milestone:${booking.riderId}:${milestone}`,
                `${milestone} Completed Rides Milestone!`,
                `You've completed ${milestone} successful verified rides on Tagoloan Ride!`,
              );
            }
          }

          if (perf.verifiedRides >= 100) {
            this.unlockAchievement(booking.riderId, 'most_completed_rides');
          }
          if (perf.rating >= 4.9) {
            this.unlockAchievement(booking.riderId, 'passenger_favorite');
          }
          if (perf.safetyScore >= 97) {
            this.unlockAchievement(booking.riderId, 'safety_champion');
          }
          if (perf.completionRatePct >= 95 && perf.verifiedRides >= 5) {
            this.unlockAchievement(booking.riderId, 'most_reliable_rider');
          }
          if (perf.verifiedRides >= 3 && perf.rating >= 4.8) {
            this.unlockAchievement(booking.riderId, 'rising_star', currentMonthKey());
          }

          this.advanceChallenges(booking.riderId, 'rider', 'completed_rides', 1);
          this.evaluateTierUpgrade(booking.riderId);
        }
      }
    }

    // Refresh monthly leaderboard snapshots (preserving historical months)
    this.recomputeLeaderboardsForMonth(currentMonthKey());
    this.store.save();

    this.hub.sendToUser(booking.passengerId, 'gamification:updated', { userId: booking.passengerId });
    if (booking.riderId) {
      this.hub.sendToUser(booking.riderId, 'gamification:updated', { userId: booking.riderId });
    }
    this.hub.sendToRole('admin', 'gamification:updated', { bookingId: booking.id });
  }

  onTripRated(booking: Booking) {
    if (!booking.riderId || !booking.passengerRating) return;
    if (booking.status !== 'completed' || this.isBookingDisputed(booking.id)) return;

    const cfg = this.store.getState().gamificationConfig;
    if (booking.passengerRating.stars === 5) {
      const tx = this.recordTransaction({
        userId: booking.riderId,
        bookingId: booking.id,
        txType: 'achievement_bonus',
        pointsDelta: cfg.fiveStarRatingBonus,
        description: '5-star passenger service bonus',
        idempotencyKey: `five_star:${booking.id}`,
      });
      if (tx) {
        this.advanceChallenges(booking.riderId, 'rider', 'five_star_trips', 1);
        const fiveStarCount = this.store
          .getState()
          .bookings.filter(
            (b) => b.riderId === booking.riderId && b.passengerRating?.stars === 5,
          ).length;
        if (fiveStarCount >= 2) {
          this.unlockAchievement(booking.riderId, 'perfect_service');
        }
        this.evaluateTierUpgrade(booking.riderId);
        this.recomputeLeaderboardsForMonth(currentMonthKey());
        this.store.save();
        this.hub.sendToUser(booking.riderId, 'gamification:updated', { userId: booking.riderId });
      }
    }
  }

  recomputeLeaderboardsForMonth(monthKey = currentMonthKey()): void {
    const state = this.store.getState();

    // Passenger categories
    const passengers = state.users.filter((u) => u.role === 'passenger');
    const pasStats = passengers.map((u) => {
      const acc = this.ensureAccount(u.id)!;
      const rides = this.getVerifiedCompletedRideCount(u.id, 'passenger', monthKey);
      const totalRides = this.getVerifiedCompletedRideCount(u.id, 'passenger');
      const monthPts = state.rewardTransactions
        .filter(
          (t) =>
            t.userId === u.id &&
            t.pointsDelta > 0 &&
            !t.suspicious &&
            t.createdAt.startsWith(monthKey),
        )
        .reduce((s, t) => s + t.pointsDelta, 0);
      const rating = state.passengers.find((p) => p.userId === u.id)?.rating ?? 5.0;
      return {
        user: u,
        acc,
        rides: rides > 0 ? rides : totalRides,
        points: monthPts > 0 ? monthPts : acc.lifetimePoints,
        streak: Math.max(acc.currentStreak, acc.longestStreak),
        rating,
      };
    });

    const buildPasBoard = (
      category: string,
      selector: (x: (typeof pasStats)[number]) => number,
      labelFn: (v: number) => string,
    ) => {
      const sorted = [...pasStats].sort((a, b) => selector(b) - selector(a));
      const entries: LeaderboardEntry[] = sorted.map((item, idx) => ({
        monthKey,
        role: 'passenger',
        category,
        userId: item.user.id,
        fullName: item.user.fullName,
        avatarUrl: item.user.avatarUrl,
        tierSlug: item.acc.currentTierSlug,
        rank: idx + 1,
        score: Number(selector(item).toFixed(2)),
        metricValue: Number(selector(item).toFixed(2)),
        metricLabel: labelFn(selector(item)),
        verifiedRides: item.rides,
        rating: item.rating,
      }));
      state.leaderboardSnapshots[`${monthKey}:passenger:${category}`] = entries;
    };

    buildPasBoard('completed_rides', (x) => x.rides, (v) => `${v} rides`);
    buildPasBoard('points_earned', (x) => x.points, (v) => `${v} pts`);
    buildPasBoard('booking_streak', (x) => x.streak, (v) => `${v}-day streak`);

    // Rider categories (only approved riders)
    const approvedRiders = state.riders.filter((r) => r.verificationStatus === 'approved');
    const rdrStats = approvedRiders
      .map((r) => {
        const u = this.store.findUserById(r.userId);
        if (!u) return null;
        const acc = this.ensureAccount(u.id)!;
        const perf = this.computeRiderPerformanceScore(u.id);
        acc.monthlyScore = perf.score;
        return { user: u, acc, perf };
      })
      .filter((x): x is NonNullable<typeof x> => x !== null);

    const buildRdrBoard = (
      category: string,
      selector: (x: (typeof rdrStats)[number]) => number,
      labelFn: (v: number) => string,
    ) => {
      const sorted = [...rdrStats].sort((a, b) => selector(b) - selector(a));
      const entries: LeaderboardEntry[] = sorted.map((item, idx) => ({
        monthKey,
        role: 'rider',
        category,
        userId: item.user.id,
        fullName: item.user.fullName,
        avatarUrl: item.user.avatarUrl,
        tierSlug: item.acc.currentTierSlug,
        rank: idx + 1,
        score: Number(selector(item).toFixed(2)),
        metricValue: Number(selector(item).toFixed(2)),
        metricLabel: labelFn(selector(item)),
        verifiedRides: item.perf.verifiedRides,
        rating: item.perf.rating,
      }));
      state.leaderboardSnapshots[`${monthKey}:rider:${category}`] = entries;
    };

    buildRdrBoard('overall_performance', (x) => x.perf.score, (v) => `${v.toFixed(1)} pts`);
    buildRdrBoard('completed_rides', (x) => x.perf.verifiedRides, (v) => `${v} rides`);
    buildRdrBoard('passenger_satisfaction', (x) => x.perf.rating, (v) => `★ ${v.toFixed(2)}`);
    buildRdrBoard('most_reliable', (x) => x.perf.completionRatePct, (v) => `${v.toFixed(0)}%`);
  }

  getLeaderboard(role: 'passenger' | 'rider', category: string, monthKey?: string) {
    const targetMonth = monthKey || currentMonthKey();
    const state = this.store.getState();
    const key = `${targetMonth}:${role}:${category}`;
    if (!state.leaderboardSnapshots[key] && targetMonth === currentMonthKey()) {
      this.recomputeLeaderboardsForMonth(targetMonth);
      this.store.save();
    }
    const availableMonths = Array.from(
      new Set([
        currentMonthKey(),
        ...Object.keys(state.leaderboardSnapshots).map((k) => k.split(':')[0]),
      ]),
    ).sort((a, b) => b.localeCompare(a));

    return {
      monthKey: targetMonth,
      role,
      category,
      availableMonths,
      entries: state.leaderboardSnapshots[key] ?? [],
    };
  }

  redeemVoucher(userId: string, voucherId: string): {
    redemption: VoucherRedemption;
    account: UserRewardAccount;
  } {
    const state = this.store.getState();
    const account = this.ensureAccount(userId);
    if (!account) throw new Error('Reward account not found.');

    const voucher = state.rewardVouchers.find((v) => v.id === voucherId && v.active);
    if (!voucher) throw new Error('Voucher is unavailable.');
    if (voucher.role !== account.role) {
      throw new Error('This voucher is not eligible for your account role.');
    }
    if (new Date(voucher.expiresAt).getTime() <= Date.now()) {
      throw new Error('This voucher has expired.');
    }
    if (voucher.stock <= 0) {
      throw new Error('This voucher is out of stock.');
    }
    if (TIER_ORDER[account.currentTierSlug] < TIER_ORDER[voucher.minTierSlug]) {
      throw new Error(`Requires ${voucher.minTierSlug.toUpperCase()} membership tier or higher.`);
    }
    if (account.availablePoints < voucher.pointsCost) {
      throw new Error(`Insufficient points. Need ${voucher.pointsCost} pts, available ${account.availablePoints} pts.`);
    }

    voucher.stock -= 1;
    const code = `TR-${voucher.discountPhp.toFixed(0)}-${this.store.createId('v').slice(-6).toUpperCase()}`;
    const redemption: VoucherRedemption = {
      id: this.store.createId('vred'),
      voucherId: voucher.id,
      voucherTitle: voucher.title,
      discountPhp: voucher.discountPhp,
      userId,
      code,
      status: 'available',
      redeemedAt: new Date().toISOString(),
      expiresAt: voucher.expiresAt,
    };
    state.voucherRedemptions.unshift(redemption);

    this.recordTransaction({
      userId,
      txType: 'voucher_redemption',
      pointsDelta: -voucher.pointsCost,
      description: `Redeemed voucher: ${voucher.title} (${code})`,
    });

    this.notifyOnce(
      userId,
      `ntf:redeem:${redemption.id}`,
      'Voucher Redeemed!',
      `Your loyalty has paid off! Voucher "${voucher.title}" (Code: ${code}) is now in your Rewards Wallet.`,
    );

    const user = this.store.findUserById(userId);
    this.store.addAuditLog({
      actorId: userId,
      actorName: user?.fullName ?? userId,
      actorRole: account.role,
      action: 'VOUCHER_REDEEMED',
      targetType: 'voucher',
      targetId: voucher.id,
      details: `Redeemed ${voucher.title} for ${voucher.pointsCost} pts (code=${code})`,
    });
    this.store.save();
    return { redemption, account };
  }

  finalizeMonthlyAwards(
    monthKey: string,
    actor: { id: string; name: string; role: UserRole },
  ): MonthlyAwardRecord[] {
    const state = this.store.getState();
    const cfg = state.gamificationConfig;
    this.recomputeLeaderboardsForMonth(monthKey);

    const created: MonthlyAwardRecord[] = [];
    const now = new Date().toISOString();

    const topRider = (state.leaderboardSnapshots[`${monthKey}:rider:overall_performance`] ?? [])[0];
    if (topRider) {
      const existing = state.monthlyAwards.find(
        (a) => a.monthKey === monthKey && a.awardType === 'rider_of_the_month',
      );
      if (!existing) {
        const award: MonthlyAwardRecord = {
          id: this.store.createId('awd'),
          monthKey,
          awardType: 'rider_of_the_month',
          userId: topRider.userId,
          fullName: topRider.fullName,
          avatarUrl: topRider.avatarUrl,
          tierSlug: topRider.tierSlug,
          score: topRider.score,
          bonusPoints: cfg.monthlyAwardBonusPoints,
          summary: `Weighted Score ${topRider.score} · ${topRider.verifiedRides} verified rides · ★ ${topRider.rating.toFixed(2)}`,
          announcedAt: now,
        };
        state.monthlyAwards.unshift(award);
        this.recordTransaction({
          userId: topRider.userId,
          txType: 'monthly_award',
          pointsDelta: cfg.monthlyAwardBonusPoints,
          description: `Rider of the Month (${monthKey}) Award Bonus`,
          idempotencyKey: `monthly_award:rider:${monthKey}`,
        });
        this.unlockAchievement(topRider.userId, 'rider_of_the_month', monthKey);
        this.notifyOnce(
          topRider.userId,
          `ntf:rotm:${monthKey}:${topRider.userId}`,
          `Rider of the Month (${monthKey})!`,
          `Congratulations! You are ${monthKey}'s Rider of the Month (+${cfg.monthlyAwardBonusPoints} bonus points)!`,
        );
        created.push(award);
      }
    }

    const topPas = (state.leaderboardSnapshots[`${monthKey}:passenger:points_earned`] ?? [])[0];
    if (topPas) {
      const existing = state.monthlyAwards.find(
        (a) => a.monthKey === monthKey && a.awardType === 'passenger_of_the_month',
      );
      if (!existing) {
        const award: MonthlyAwardRecord = {
          id: this.store.createId('awd'),
          monthKey,
          awardType: 'passenger_of_the_month',
          userId: topPas.userId,
          fullName: topPas.fullName,
          avatarUrl: topPas.avatarUrl,
          tierSlug: topPas.tierSlug,
          score: topPas.score,
          bonusPoints: Math.round(cfg.monthlyAwardBonusPoints * 0.7),
          summary: `${topPas.metricLabel} · ${topPas.verifiedRides} verified rides`,
          announcedAt: now,
        };
        state.monthlyAwards.unshift(award);
        this.recordTransaction({
          userId: topPas.userId,
          txType: 'monthly_award',
          pointsDelta: award.bonusPoints,
          description: `Passenger of the Month (${monthKey}) Award Bonus`,
          idempotencyKey: `monthly_award:passenger:${monthKey}`,
        });
        this.unlockAchievement(topPas.userId, 'passenger_of_the_month', monthKey);
        this.notifyOnce(
          topPas.userId,
          `ntf:potm:${monthKey}:${topPas.userId}`,
          `Passenger of the Month (${monthKey})!`,
          `Congratulations! You are ${monthKey}'s Passenger of the Month (+${award.bonusPoints} bonus points)!`,
        );
        created.push(award);
      }
    }

    this.store.addAuditLog({
      actorId: actor.id,
      actorName: actor.name,
      actorRole: actor.role,
      action: 'MONTHLY_AWARDS_FINALIZED',
      targetType: 'monthly_awards',
      targetId: monthKey,
      details: `Finalized ${created.length} monthly award(s) for ${monthKey}`,
    });
    this.store.save();
    this.hub.broadcastAll('gamification:updated', { monthKey });
    return created;
  }

  getUserDashboard(userId: string) {
    const state = this.store.getState();
    const account = this.ensureAccount(userId);
    if (!account) return null;

    const nowMs = Date.now();
    // Auto-expire elapsed redeemed vouchers
    for (const vr of state.voucherRedemptions) {
      if (vr.userId === userId && vr.status === 'available' && new Date(vr.expiresAt).getTime() <= nowMs) {
        vr.status = 'expired';
      }
    }

    const tiers = this.getOrderedTiers(account.role);
    const currentTier = tiers.find((t) => t.id === account.currentTierId) ?? tiers[0];
    const currentIdx = tiers.findIndex((t) => t.id === currentTier.id);
    const nextTier = currentIdx >= 0 && currentIdx + 1 < tiers.length ? tiers[currentIdx + 1] : null;
    const completedRides = this.getVerifiedCompletedRideCount(userId, account.role);

    const progressToNextPct = nextTier
      ? Math.min(
          100,
          Math.round(
            ((account.lifetimePoints - currentTier.minPoints) /
              Math.max(1, nextTier.minPoints - currentTier.minPoints)) *
              100,
          ),
        )
      : 100;

    const monthKey = currentMonthKey();
    const primaryCategory = account.role === 'rider' ? 'overall_performance' : 'points_earned';
    const board = this.getLeaderboard(account.role, primaryCategory, monthKey);
    const myRank = board.entries.find((e) => e.userId === userId)?.rank ?? null;

    const activeChallenges = state.challenges
      .filter((c) => c.role === account.role && c.active)
      .map((c) => {
        const periodKey =
          c.cadence === 'daily'
            ? currentDayKey()
            : c.cadence === 'weekly'
              ? currentWeekKey()
              : monthKey;
        const prog = state.challengeProgress.find(
          (p) => p.challengeId === c.id && p.userId === userId && p.periodKey === periodKey,
        );
        return {
          ...c,
          currentCount: prog?.currentCount ?? 0,
          completed: prog?.completed ?? false,
        };
      });

    const riderPerf =
      account.role === 'rider' ? this.computeRiderPerformanceScore(userId) : null;

    return {
      account,
      currentTier,
      nextTier,
      allTiers: tiers,
      completedRides,
      progressToNextPct,
      pointsToNextTier: nextTier ? Math.max(0, nextTier.minPoints - account.lifetimePoints) : 0,
      ridesToNextTier: nextTier ? Math.max(0, nextTier.minRides - completedRides) : 0,
      currentRank: myRank,
      riderPerformance: riderPerf,
      achievements: state.userAchievements.filter((a) => a.userId === userId),
      allAchievementDefs: state.achievementDefinitions.filter(
        (d) => d.role === account.role && d.active,
      ),
      availableVouchers: state.rewardVouchers.filter(
        (v) => v.role === account.role && v.active && new Date(v.expiresAt).getTime() > nowMs,
      ),
      myVouchers: state.voucherRedemptions.filter((v) => v.userId === userId),
      challenges: activeChallenges,
      transactions: state.rewardTransactions.filter((t) => t.userId === userId).slice(0, 40),
      monthlyAwards: state.monthlyAwards.slice(0, 6),
      promoCampaign: {
        name: state.gamificationConfig.promoCampaignName,
        multiplier: state.gamificationConfig.promoCampaignMultiplier,
        active: state.gamificationConfig.promoCampaignActive,
      },
    };
  }

  getAdminOverview() {
    const state = this.store.getState();
    const monthKey = currentMonthKey();
    this.recomputeLeaderboardsForMonth(monthKey);

    const totalPointsIssued = state.rewardTransactions
      .filter((t) => t.pointsDelta > 0)
      .reduce((s, t) => s + t.pointsDelta, 0);
    const totalPointsRedeemed = state.rewardTransactions
      .filter((t) => t.pointsDelta < 0)
      .reduce((s, t) => s + Math.abs(t.pointsDelta), 0);
    const suspiciousTransactions = state.rewardTransactions.filter((t) => t.suspicious);

    const tierDistribution = state.membershipTiers.map((t) => ({
      tierId: t.id,
      role: t.role,
      name: t.name,
      slug: t.slug,
      memberCount: state.rewardAccounts.filter((a) => a.currentTierId === t.id).length,
    }));

    return {
      monthKey,
      config: state.gamificationConfig,
      tiers: state.membershipTiers,
      vouchers: state.rewardVouchers,
      challenges: state.challenges,
      achievements: state.achievementDefinitions,
      monthlyAwards: state.monthlyAwards,
      analytics: {
        totalPointsIssued,
        totalPointsRedeemed,
        totalVoucherRedemptions: state.voucherRedemptions.length,
        totalAchievementsUnlocked: state.userAchievements.length,
        suspiciousCount: suspiciousTransactions.filter((t) => !t.reviewed).length,
        tierDistribution,
      },
      passengerAccounts: state.rewardAccounts
        .filter((a) => a.role === 'passenger')
        .map((a) => ({
          ...a,
          fullName: this.store.findUserById(a.userId)?.fullName ?? a.userId,
          verifiedRides: this.getVerifiedCompletedRideCount(a.userId, 'passenger'),
        })),
      riderAccounts: state.rewardAccounts
        .filter((a) => a.role === 'rider')
        .map((a) => ({
          ...a,
          fullName: this.store.findUserById(a.userId)?.fullName ?? a.userId,
          performance: this.computeRiderPerformanceScore(a.userId),
        })),
      suspiciousTransactions,
      topRiders: state.leaderboardSnapshots[`${monthKey}:rider:overall_performance`] ?? [],
      topPassengers: state.leaderboardSnapshots[`${monthKey}:passenger:points_earned`] ?? [],
    };
  }
}
