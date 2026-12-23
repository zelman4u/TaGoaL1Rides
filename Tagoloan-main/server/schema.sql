-- RIDER Platform Relational PostgreSQL Schema & Migrations Reference
-- Covers all 18 core entities with primary keys, foreign keys, indexes, and timestamps.

CREATE TABLE IF NOT EXISTS users (
  id TEXT PRIMARY KEY,
  role TEXT NOT NULL CHECK (role IN ('passenger', 'rider', 'admin')),
  full_name TEXT NOT NULL,
  email TEXT NOT NULL UNIQUE,
  phone TEXT NOT NULL UNIQUE,
  password_hash TEXT NOT NULL,
  avatar_url TEXT NOT NULL,
  status TEXT NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'suspended', 'pending_otp')),
  verified BOOLEAN NOT NULL DEFAULT FALSE,
  permissions JSONB NOT NULL DEFAULT '[]'::jsonb,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS passengers (
  user_id TEXT PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
  wallet_balance NUMERIC(12, 2) NOT NULL DEFAULT 0.00,
  total_trips INTEGER NOT NULL DEFAULT 0,
  rating NUMERIC(3, 2) NOT NULL DEFAULT 5.00
);

CREATE TABLE IF NOT EXISTS saved_locations (
  id TEXT PRIMARY KEY,
  passenger_id TEXT NOT NULL REFERENCES passengers(user_id) ON DELETE CASCADE,
  label TEXT NOT NULL CHECK (label IN ('Home', 'Work', 'Favorite')),
  name TEXT NOT NULL,
  district TEXT NOT NULL,
  address TEXT NOT NULL,
  lat DOUBLE PRECISION NOT NULL,
  lng DOUBLE PRECISION NOT NULL
);

CREATE TABLE IF NOT EXISTS ride_categories (
  id TEXT PRIMARY KEY,
  name TEXT NOT NULL,
  slug TEXT NOT NULL UNIQUE,
  description TEXT NOT NULL,
  base_fare_multiplier NUMERIC(6, 2) NOT NULL DEFAULT 1.00,
  per_km_multiplier NUMERIC(6, 2) NOT NULL DEFAULT 1.00,
  max_passengers INTEGER NOT NULL DEFAULT 4,
  active BOOLEAN NOT NULL DEFAULT TRUE
);

CREATE TABLE IF NOT EXISTS riders (
  user_id TEXT PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
  verification_status TEXT NOT NULL DEFAULT 'pending' CHECK (verification_status IN ('pending', 'approved', 'rejected', 'needs_documents', 'suspended')),
  verification_notes TEXT,
  is_online BOOLEAN NOT NULL DEFAULT FALSE,
  current_lat DOUBLE PRECISION NOT NULL,
  current_lng DOUBLE PRECISION NOT NULL,
  rating NUMERIC(3, 2) NOT NULL DEFAULT 5.00,
  smooth_ride_score INTEGER NOT NULL DEFAULT 98,
  completed_trips INTEGER NOT NULL DEFAULT 0,
  license_number TEXT NOT NULL,
  gov_id_number TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS vehicles (
  id TEXT PRIMARY KEY,
  rider_id TEXT NOT NULL REFERENCES riders(user_id) ON DELETE CASCADE,
  category_id TEXT NOT NULL REFERENCES ride_categories(id),
  make_model TEXT NOT NULL,
  plate_number TEXT NOT NULL UNIQUE,
  color TEXT NOT NULL,
  year INTEGER NOT NULL,
  image_url TEXT NOT NULL,
  seats INTEGER NOT NULL DEFAULT 4
);

CREATE TABLE IF NOT EXISTS rider_documents (
  id TEXT PRIMARY KEY,
  rider_id TEXT NOT NULL REFERENCES riders(user_id) ON DELETE CASCADE,
  doc_type TEXT NOT NULL,
  document_number TEXT NOT NULL,
  file_url TEXT NOT NULL,
  status TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'approved', 'rejected')),
  notes TEXT,
  uploaded_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS fare_configuration (
  id TEXT PRIMARY KEY,
  base_fare NUMERIC(10, 2) NOT NULL,
  per_km_rate NUMERIC(10, 2) NOT NULL,
  per_minute_rate NUMERIC(10, 2) NOT NULL,
  minimum_fare NUMERIC(10, 2) NOT NULL,
  waiting_charge_per_min NUMERIC(10, 2) NOT NULL,
  cancellation_fee NUMERIC(10, 2) NOT NULL,
  free_cancel_window_sec INTEGER NOT NULL,
  platform_commission_pct NUMERIC(5, 2) NOT NULL,
  currency TEXT NOT NULL DEFAULT 'PHP',
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS bookings (
  id TEXT PRIMARY KEY,
  passenger_id TEXT NOT NULL REFERENCES passengers(user_id),
  rider_id TEXT REFERENCES riders(user_id),
  category_id TEXT NOT NULL REFERENCES ride_categories(id),
  ride_mode TEXT NOT NULL DEFAULT 'single',
  passenger_count INTEGER NOT NULL DEFAULT 1,
  pickup_json JSONB NOT NULL,
  destination_json JSONB NOT NULL,
  distance_km NUMERIC(8, 2) NOT NULL,
  estimated_minutes INTEGER NOT NULL,
  final_fare NUMERIC(10, 2) NOT NULL,
  status TEXT NOT NULL CHECK (status IN ('searching', 'assigned', 'arriving', 'arrived', 'started', 'completed', 'cancelled')),
  payment_method TEXT NOT NULL CHECK (payment_method IN ('cash', 'ewallet', 'gateway')),
  payment_status TEXT NOT NULL CHECK (payment_status IN ('unpaid', 'pending_gateway', 'paid', 'refunded', 'failed')),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS payments (
  id TEXT PRIMARY KEY,
  booking_id TEXT REFERENCES bookings(id),
  user_id TEXT NOT NULL REFERENCES users(id),
  type TEXT NOT NULL,
  method TEXT NOT NULL,
  amount NUMERIC(10, 2) NOT NULL,
  status TEXT NOT NULL,
  gateway_session_id TEXT,
  gateway_reference TEXT,
  receipt_number TEXT NOT NULL UNIQUE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  confirmed_at TIMESTAMPTZ
);

CREATE TABLE IF NOT EXISTS transactions (
  id TEXT PRIMARY KEY,
  payment_id TEXT NOT NULL REFERENCES payments(id),
  booking_id TEXT REFERENCES bookings(id),
  user_id TEXT NOT NULL REFERENCES users(id),
  rider_id TEXT REFERENCES riders(user_id),
  direction TEXT NOT NULL CHECK (direction IN ('debit', 'credit')),
  category TEXT NOT NULL,
  amount NUMERIC(10, 2) NOT NULL,
  description TEXT NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS ratings (
  id TEXT PRIMARY KEY,
  booking_id TEXT NOT NULL UNIQUE REFERENCES bookings(id),
  passenger_id TEXT NOT NULL REFERENCES passengers(user_id),
  rider_id TEXT NOT NULL REFERENCES riders(user_id),
  stars INTEGER NOT NULL CHECK (stars BETWEEN 1 AND 5),
  comment TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS notifications (
  id TEXT PRIMARY KEY,
  user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  title TEXT NOT NULL,
  message TEXT NOT NULL,
  kind TEXT NOT NULL,
  read BOOLEAN NOT NULL DEFAULT FALSE,
  related_booking_id TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS support_tickets (
  id TEXT PRIMARY KEY,
  user_id TEXT NOT NULL REFERENCES users(id),
  booking_id TEXT REFERENCES bookings(id),
  category TEXT NOT NULL,
  subject TEXT NOT NULL,
  description TEXT NOT NULL,
  status TEXT NOT NULL DEFAULT 'open',
  resolution_notes TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS audit_logs (
  id TEXT PRIMARY KEY,
  actor_id TEXT NOT NULL REFERENCES users(id),
  actor_role TEXT NOT NULL,
  action TEXT NOT NULL,
  target_type TEXT NOT NULL,
  target_id TEXT NOT NULL,
  details TEXT NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_bookings_status ON bookings(status);
CREATE INDEX IF NOT EXISTS idx_bookings_passenger ON bookings(passenger_id);
CREATE INDEX IF NOT EXISTS idx_bookings_rider ON bookings(rider_id);
CREATE INDEX IF NOT EXISTS idx_notifications_user ON notifications(user_id, read);
CREATE INDEX IF NOT EXISTS idx_audit_logs_created ON audit_logs(created_at DESC);

-- ==================== GAMIFIED REWARDS, TIERS, ACHIEVEMENTS & LEADERBOARDS ====================

CREATE TABLE IF NOT EXISTS membership_tiers (
  id TEXT PRIMARY KEY,
  role TEXT NOT NULL CHECK (role IN ('passenger', 'rider')),
  slug TEXT NOT NULL CHECK (slug IN ('bronze', 'silver', 'gold', 'platinum')),
  name TEXT NOT NULL,
  description TEXT NOT NULL,
  min_points INTEGER NOT NULL DEFAULT 0,
  min_rides INTEGER NOT NULL DEFAULT 0,
  min_rating NUMERIC(3, 2) NOT NULL DEFAULT 0.00,
  points_multiplier NUMERIC(4, 2) NOT NULL DEFAULT 1.00,
  benefits_json JSONB NOT NULL DEFAULT '[]'::jsonb,
  active BOOLEAN NOT NULL DEFAULT TRUE,
  UNIQUE (role, slug)
);

CREATE TABLE IF NOT EXISTS user_reward_accounts (
  user_id TEXT PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
  role TEXT NOT NULL CHECK (role IN ('passenger', 'rider')),
  current_tier_id TEXT NOT NULL REFERENCES membership_tiers(id),
  available_points INTEGER NOT NULL DEFAULT 0,
  lifetime_points INTEGER NOT NULL DEFAULT 0,
  redeemed_points INTEGER NOT NULL DEFAULT 0,
  current_streak INTEGER NOT NULL DEFAULT 0,
  longest_streak INTEGER NOT NULL DEFAULT 0,
  last_ride_date DATE,
  referral_code TEXT NOT NULL UNIQUE,
  referred_by_user_id TEXT REFERENCES users(id),
  referral_rewarded BOOLEAN NOT NULL DEFAULT FALSE,
  monthly_score NUMERIC(10, 2) NOT NULL DEFAULT 0.00,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS reward_transactions (
  id TEXT PRIMARY KEY,
  user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  booking_id TEXT REFERENCES bookings(id),
  tx_type TEXT NOT NULL,
  points_delta INTEGER NOT NULL,
  description TEXT NOT NULL,
  suspicious BOOLEAN NOT NULL DEFAULT FALSE,
  reviewed BOOLEAN NOT NULL DEFAULT FALSE,
  review_notes TEXT,
  idempotency_key TEXT UNIQUE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS achievement_definitions (
  id TEXT PRIMARY KEY,
  role TEXT NOT NULL CHECK (role IN ('passenger', 'rider')),
  slug TEXT NOT NULL UNIQUE,
  name TEXT NOT NULL,
  description TEXT NOT NULL,
  icon_key TEXT NOT NULL,
  bonus_points INTEGER NOT NULL DEFAULT 0,
  limited_time BOOLEAN NOT NULL DEFAULT FALSE,
  active BOOLEAN NOT NULL DEFAULT TRUE
);

CREATE TABLE IF NOT EXISTS user_achievements (
  id TEXT PRIMARY KEY,
  user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  achievement_id TEXT NOT NULL REFERENCES achievement_definitions(id) ON DELETE CASCADE,
  period_key TEXT NOT NULL DEFAULT 'lifetime',
  unlocked_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE (user_id, achievement_id, period_key)
);

CREATE TABLE IF NOT EXISTS reward_vouchers (
  id TEXT PRIMARY KEY,
  role TEXT NOT NULL CHECK (role IN ('passenger', 'rider')),
  title TEXT NOT NULL,
  description TEXT NOT NULL,
  points_cost INTEGER NOT NULL,
  discount_php NUMERIC(10, 2) NOT NULL DEFAULT 0.00,
  min_tier_slug TEXT NOT NULL DEFAULT 'bronze',
  expires_at TIMESTAMPTZ NOT NULL,
  active BOOLEAN NOT NULL DEFAULT TRUE,
  stock INTEGER NOT NULL DEFAULT 100,
  campaign_tag TEXT
);

CREATE TABLE IF NOT EXISTS voucher_redemptions (
  id TEXT PRIMARY KEY,
  voucher_id TEXT NOT NULL REFERENCES reward_vouchers(id),
  user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  code TEXT NOT NULL UNIQUE,
  status TEXT NOT NULL CHECK (status IN ('available', 'used', 'expired')),
  booking_id TEXT REFERENCES bookings(id),
  redeemed_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  expires_at TIMESTAMPTZ NOT NULL
);

CREATE TABLE IF NOT EXISTS gamification_challenges (
  id TEXT PRIMARY KEY,
  role TEXT NOT NULL CHECK (role IN ('passenger', 'rider')),
  cadence TEXT NOT NULL CHECK (cadence IN ('daily', 'weekly', 'monthly')),
  title TEXT NOT NULL,
  description TEXT NOT NULL,
  metric TEXT NOT NULL,
  target_count INTEGER NOT NULL,
  bonus_points INTEGER NOT NULL,
  active BOOLEAN NOT NULL DEFAULT TRUE,
  ends_at TIMESTAMPTZ NOT NULL
);

CREATE TABLE IF NOT EXISTS challenge_progress (
  id TEXT PRIMARY KEY,
  challenge_id TEXT NOT NULL REFERENCES gamification_challenges(id) ON DELETE CASCADE,
  user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  period_key TEXT NOT NULL,
  current_count INTEGER NOT NULL DEFAULT 0,
  completed BOOLEAN NOT NULL DEFAULT FALSE,
  rewarded BOOLEAN NOT NULL DEFAULT FALSE,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE (challenge_id, user_id, period_key)
);

CREATE TABLE IF NOT EXISTS leaderboard_snapshots (
  id TEXT PRIMARY KEY,
  month_key TEXT NOT NULL,
  role TEXT NOT NULL CHECK (role IN ('passenger', 'rider')),
  category TEXT NOT NULL,
  user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  rank INTEGER NOT NULL,
  score NUMERIC(10, 2) NOT NULL,
  metric_value NUMERIC(10, 2) NOT NULL,
  computed_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS monthly_awards (
  id TEXT PRIMARY KEY,
  month_key TEXT NOT NULL,
  award_type TEXT NOT NULL CHECK (award_type IN ('rider_of_the_month', 'passenger_of_the_month')),
  user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  score NUMERIC(10, 2) NOT NULL,
  bonus_points INTEGER NOT NULL DEFAULT 0,
  announced_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE (month_key, award_type)
);

CREATE TABLE IF NOT EXISTS notification_dedup_keys (
  dedup_key TEXT PRIMARY KEY,
  user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_reward_tx_user ON reward_transactions(user_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_leaderboard_month_role ON leaderboard_snapshots(month_key, role, category, rank);

-- ==================== PA-SUGO (BUY & DELIVER) TABLES ====================

CREATE TABLE IF NOT EXISTS pasugo_stores (
  id TEXT PRIMARY KEY,
  name TEXT NOT NULL,
  category TEXT NOT NULL,
  barangay TEXT NOT NULL,
  address TEXT NOT NULL,
  lat DOUBLE PRECISION NOT NULL,
  lng DOUBLE PRECISION NOT NULL,
  map_x DOUBLE PRECISION NOT NULL,
  map_y DOUBLE PRECISION NOT NULL,
  open_hours TEXT NOT NULL DEFAULT '07:00 - 22:00',
  active BOOLEAN NOT NULL DEFAULT TRUE
);

CREATE TABLE IF NOT EXISTS pasugo_config (
  id TEXT PRIMARY KEY DEFAULT 'pasugo_default',
  service_fee NUMERIC(10, 2) NOT NULL DEFAULT 35.00,
  base_delivery_fee NUMERIC(10, 2) NOT NULL DEFAULT 25.00,
  per_km_delivery_rate NUMERIC(10, 2) NOT NULL DEFAULT 10.00,
  group_handling_fee NUMERIC(10, 2) NOT NULL DEFAULT 20.00,
  max_purchase_limit NUMERIC(10, 2) NOT NULL DEFAULT 3000.00,
  rider_commission_pct NUMERIC(5, 2) NOT NULL DEFAULT 15.00,
  permitted_categories JSONB NOT NULL DEFAULT '["Food & Drinks","Groceries","Pharmacy & Medicine","Bakery & Snacks","Convenience Store","Documents & Essentials"]'::jsonb,
  prohibited_keywords JSONB NOT NULL DEFAULT '["weapon","gun","firearm","explosive","ammunition","drug","shabu","marijuana","cocaine","illegal","stolen","firecracker"]'::jsonb,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS pasugo_requests (
  id TEXT PRIMARY KEY,
  customer_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  rider_id TEXT REFERENCES users(id),
  service_mode TEXT NOT NULL DEFAULT 'standard' CHECK (service_mode IN ('standard', 'group')),
  category TEXT NOT NULL DEFAULT 'Food & Drinks',
  store_id TEXT REFERENCES pasugo_stores(id),
  store_name TEXT NOT NULL,
  store_location JSONB NOT NULL,
  delivery_location JSONB NOT NULL,
  customer_contact TEXT NOT NULL,
  delivery_instructions TEXT NOT NULL DEFAULT '',
  preferred_delivery_notes TEXT NOT NULL DEFAULT '',
  scheduled_for TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  max_budget NUMERIC(10, 2) NOT NULL DEFAULT 1000.00,
  allow_rider_contact BOOLEAN NOT NULL DEFAULT TRUE,
  allow_substitutions BOOLEAN NOT NULL DEFAULT TRUE,
  require_approval_for_subs BOOLEAN NOT NULL DEFAULT TRUE,
  distance_km NUMERIC(8, 2) NOT NULL DEFAULT 0.00,
  estimated_items_cost NUMERIC(10, 2) NOT NULL DEFAULT 0.00,
  actual_items_cost NUMERIC(10, 2),
  service_fee NUMERIC(10, 2) NOT NULL DEFAULT 35.00,
  delivery_fee NUMERIC(10, 2) NOT NULL DEFAULT 25.00,
  additional_fee NUMERIC(10, 2) NOT NULL DEFAULT 0.00,
  estimated_total NUMERIC(10, 2) NOT NULL DEFAULT 0.00,
  final_total NUMERIC(10, 2),
  rider_net_earnings NUMERIC(10, 2) NOT NULL DEFAULT 0.00,
  payment_method TEXT NOT NULL CHECK (payment_method IN ('cash', 'ewallet', 'gateway')),
  payment_status TEXT NOT NULL DEFAULT 'unpaid' CHECK (payment_status IN ('unpaid', 'pending_gateway', 'paid', 'refunded', 'failed')),
  status TEXT NOT NULL CHECK (status IN (
    'pending_request','searching_for_rider','rider_assigned','rider_heading_to_store',
    'arrived_at_store','purchasing_items','waiting_for_customer_approval','purchase_completed',
    'heading_to_delivery','arrived_at_customer','delivered','completed',
    'cancelled','failed_purchase','unable_to_complete','refunded'
  )),
  cancellation_reason TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS pasugo_items (
  id TEXT PRIMARY KEY,
  request_id TEXT NOT NULL REFERENCES pasugo_requests(id) ON DELETE CASCADE,
  name TEXT NOT NULL,
  quantity INTEGER NOT NULL DEFAULT 1,
  variant_size TEXT NOT NULL DEFAULT '',
  estimated_price NUMERIC(10, 2) NOT NULL DEFAULT 0.00,
  actual_price NUMERIC(10, 2),
  instructions TEXT NOT NULL DEFAULT '',
  status TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'purchased', 'unavailable', 'substituted'))
);

CREATE TABLE IF NOT EXISTS pasugo_substitutions (
  id TEXT PRIMARY KEY,
  request_id TEXT NOT NULL REFERENCES pasugo_requests(id) ON DELETE CASCADE,
  item_id TEXT NOT NULL REFERENCES pasugo_items(id) ON DELETE CASCADE,
  proposed_name TEXT NOT NULL,
  proposed_price NUMERIC(10, 2) NOT NULL,
  notes TEXT NOT NULL DEFAULT '',
  status TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'approved', 'rejected')),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  responded_at TIMESTAMPTZ
);

CREATE TABLE IF NOT EXISTS pasugo_receipts (
  id TEXT PRIMARY KEY,
  request_id TEXT NOT NULL UNIQUE REFERENCES pasugo_requests(id) ON DELETE CASCADE,
  rider_id TEXT NOT NULL REFERENCES users(id),
  store_name TEXT NOT NULL,
  receipt_image_url TEXT NOT NULL,
  actual_purchase_amount NUMERIC(10, 2) NOT NULL,
  item_breakdown JSONB NOT NULL DEFAULT '[]'::jsonb,
  verified_by_admin BOOLEAN NOT NULL DEFAULT FALSE,
  discrepancy_flagged BOOLEAN NOT NULL DEFAULT FALSE,
  admin_notes TEXT,
  uploaded_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS pasugo_status_history (
  id TEXT PRIMARY KEY,
  request_id TEXT NOT NULL REFERENCES pasugo_requests(id) ON DELETE CASCADE,
  status TEXT NOT NULL,
  note TEXT NOT NULL DEFAULT '',
  actor_id TEXT REFERENCES users(id),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS pasugo_messages (
  id TEXT PRIMARY KEY,
  request_id TEXT NOT NULL REFERENCES pasugo_requests(id) ON DELETE CASCADE,
  sender_id TEXT NOT NULL REFERENCES users(id),
  sender_role TEXT NOT NULL CHECK (sender_role IN ('passenger', 'rider', 'admin')),
  message TEXT NOT NULL,
  message_type TEXT NOT NULL DEFAULT 'text',
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_pasugo_requests_customer ON pasugo_requests(customer_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_pasugo_requests_rider ON pasugo_requests(rider_id, status);
CREATE INDEX IF NOT EXISTS idx_pasugo_messages_request ON pasugo_messages(request_id, created_at ASC);

-- ==================== IN-APP MESSENGER (TEXT & PHOTO ONLY — NO CALLS/VIDEO) ====================

CREATE TABLE IF NOT EXISTS messenger_settings (
  id TEXT PRIMARY KEY DEFAULT 'default',
  photo_sharing_enabled BOOLEAN NOT NULL DEFAULT TRUE,
  max_photo_size_mb NUMERIC(5,2) NOT NULL DEFAULT 5.0,
  allowed_mime_types TEXT[] NOT NULL DEFAULT ARRAY['image/jpeg', 'image/png', 'image/webp'],
  retention_days INTEGER NOT NULL DEFAULT 180,
  rate_limit_per_minute INTEGER NOT NULL DEFAULT 25,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS conversations (
  id TEXT PRIMARY KEY,
  context_type TEXT NOT NULL CHECK (context_type IN ('ride', 'pasugo')),
  context_id TEXT NOT NULL,
  passenger_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  rider_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  title TEXT NOT NULL DEFAULT '',
  subtitle TEXT NOT NULL DEFAULT '',
  status TEXT NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'completed', 'cancelled', 'archived', 'reported')),
  last_message_preview TEXT NOT NULL DEFAULT '',
  last_message_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE(context_type, context_id)
);

CREATE TABLE IF NOT EXISTS conversation_participants (
  conversation_id TEXT NOT NULL REFERENCES conversations(id) ON DELETE CASCADE,
  user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  role TEXT NOT NULL CHECK (role IN ('passenger', 'rider')),
  muted BOOLEAN NOT NULL DEFAULT FALSE,
  archived BOOLEAN NOT NULL DEFAULT FALSE,
  notifications_enabled BOOLEAN NOT NULL DEFAULT TRUE,
  unread_count INTEGER NOT NULL DEFAULT 0,
  last_read_at TIMESTAMPTZ,
  joined_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  PRIMARY KEY (conversation_id, user_id)
);

CREATE TABLE IF NOT EXISTS messages (
  id TEXT PRIMARY KEY,
  conversation_id TEXT NOT NULL REFERENCES conversations(id) ON DELETE CASCADE,
  sender_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  sender_role TEXT NOT NULL CHECK (sender_role IN ('passenger', 'rider', 'system')),
  message_type TEXT NOT NULL CHECK (message_type IN ('text', 'photo', 'emoji', 'system')),
  body TEXT NOT NULL DEFAULT '',
  client_temp_id TEXT,
  delivery_status TEXT NOT NULL DEFAULT 'sent' CHECK (delivery_status IN ('sent', 'delivered', 'read')),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS message_attachments (
  id TEXT PRIMARY KEY,
  message_id TEXT NOT NULL REFERENCES messages(id) ON DELETE CASCADE,
  conversation_id TEXT NOT NULL REFERENCES conversations(id) ON DELETE CASCADE,
  file_path TEXT NOT NULL,
  mime_type TEXT NOT NULL CHECK (mime_type IN ('image/jpeg', 'image/png', 'image/webp')),
  size_bytes INTEGER NOT NULL,
  width INTEGER,
  height INTEGER,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS message_reactions (
  id TEXT PRIMARY KEY,
  message_id TEXT NOT NULL REFERENCES messages(id) ON DELETE CASCADE,
  user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  reaction_key TEXT NOT NULL CHECK (reaction_key IN ('like', 'heart', 'laugh', 'surprised', 'sad', 'angry')),
  emoji TEXT NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE(message_id, user_id)
);

CREATE TABLE IF NOT EXISTS message_read_receipts (
  message_id TEXT NOT NULL REFERENCES messages(id) ON DELETE CASCADE,
  user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  read_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  PRIMARY KEY (message_id, user_id)
);

CREATE TABLE IF NOT EXISTS message_delivery_status (
  message_id TEXT NOT NULL REFERENCES messages(id) ON DELETE CASCADE,
  user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  status TEXT NOT NULL CHECK (status IN ('sent', 'delivered', 'read')),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  PRIMARY KEY (message_id, user_id)
);

CREATE TABLE IF NOT EXISTS conversation_notifications (
  id TEXT PRIMARY KEY,
  conversation_id TEXT NOT NULL REFERENCES conversations(id) ON DELETE CASCADE,
  message_id TEXT NOT NULL REFERENCES messages(id) ON DELETE CASCADE,
  recipient_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  preview TEXT NOT NULL,
  delivered BOOLEAN NOT NULL DEFAULT FALSE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS message_reports (
  id TEXT PRIMARY KEY,
  conversation_id TEXT NOT NULL REFERENCES conversations(id) ON DELETE CASCADE,
  message_id TEXT REFERENCES messages(id) ON DELETE SET NULL,
  reporter_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  reported_user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  reason TEXT NOT NULL,
  details TEXT NOT NULL DEFAULT '',
  status TEXT NOT NULL DEFAULT 'open' CHECK (status IN ('open', 'investigating', 'resolved', 'dismissed')),
  resolution_notes TEXT,
  resolved_by TEXT REFERENCES users(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS conversation_status_history (
  id TEXT PRIMARY KEY,
  conversation_id TEXT NOT NULL REFERENCES conversations(id) ON DELETE CASCADE,
  status TEXT NOT NULL,
  note TEXT NOT NULL DEFAULT '',
  actor_id TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_conversations_passenger ON conversations(passenger_id, updated_at DESC);
CREATE INDEX IF NOT EXISTS idx_conversations_rider ON conversations(rider_id, updated_at DESC);
CREATE INDEX IF NOT EXISTS idx_messages_conversation_created ON messages(conversation_id, created_at ASC);
CREATE INDEX IF NOT EXISTS idx_message_reports_status ON message_reports(status, created_at DESC);
