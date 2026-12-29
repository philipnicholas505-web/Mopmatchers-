-- MopMatch shared marketplace schema
-- PostgreSQL. Apply only after provisioning the database and reviewing the migration.
CREATE EXTENSION IF NOT EXISTS pgcrypto;

CREATE TABLE app_users (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  auth_user_id text NOT NULL UNIQUE,
  email text NOT NULL UNIQUE,
  full_name text NOT NULL,
  phone text,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE user_roles (
  user_id uuid NOT NULL REFERENCES app_users(id) ON DELETE CASCADE,
  role text NOT NULL CHECK (role IN ('customer', 'provider', 'admin')),
  created_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (user_id, role)
);

CREATE TABLE provider_profiles (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL UNIQUE REFERENCES app_users(id) ON DELETE CASCADE,
  business_name text NOT NULL,
  description text,
  phone_public text,
  email_public text,
  service_area_postal_codes text[] NOT NULL DEFAULT '{}',
  status text NOT NULL DEFAULT 'draft'
    CHECK (status IN ('draft', 'pending_review', 'active', 'paused', 'suspended')),
  identity_verified_at timestamptz,
  background_check_passed_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE provider_recognition (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  provider_id uuid NOT NULL REFERENCES provider_profiles(id) ON DELETE CASCADE,
  recognition_type text NOT NULL CHECK (recognition_type IN ('standard', 'elite', 'premier')),
  granted_at timestamptz NOT NULL DEFAULT now(),
  revoked_at timestamptz,
  evidence jsonb NOT NULL DEFAULT '{}'::jsonb
);

CREATE TABLE provider_credentials (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  provider_id uuid NOT NULL REFERENCES provider_profiles(id) ON DELETE CASCADE,
  credential_name text NOT NULL,
  issuing_organization text,
  credential_reference text,
  verified_at timestamptz,
  expires_at date,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE services (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  provider_id uuid NOT NULL REFERENCES provider_profiles(id) ON DELETE CASCADE,
  name text NOT NULL,
  description text,
  pricing_model text NOT NULL DEFAULT 'fixed'
    CHECK (pricing_model IN ('fixed', 'hourly', 'quote')),
  base_price_cents integer CHECK (base_price_cents IS NULL OR base_price_cents >= 0),
  currency char(3) NOT NULL DEFAULT 'USD',
  estimated_duration_minutes integer CHECK (estimated_duration_minutes IS NULL OR estimated_duration_minutes > 0),
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE service_addons (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  service_id uuid NOT NULL REFERENCES services(id) ON DELETE CASCADE,
  name text NOT NULL,
  description text,
  price_cents integer NOT NULL CHECK (price_cents >= 0),
  is_active boolean NOT NULL DEFAULT true
);

CREATE TABLE provider_availability (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  provider_id uuid NOT NULL REFERENCES provider_profiles(id) ON DELETE CASCADE,
  weekday smallint NOT NULL CHECK (weekday BETWEEN 0 AND 6),
  start_time time NOT NULL,
  end_time time NOT NULL,
  timezone text NOT NULL DEFAULT 'America/Los_Angeles',
  is_active boolean NOT NULL DEFAULT true,
  CHECK (end_time > start_time)
);

CREATE TABLE provider_blackout_dates (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  provider_id uuid NOT NULL REFERENCES provider_profiles(id) ON DELETE CASCADE,
  starts_at timestamptz NOT NULL,
  ends_at timestamptz NOT NULL,
  reason text,
  CHECK (ends_at > starts_at)
);

CREATE TABLE bookings (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  customer_user_id uuid NOT NULL REFERENCES app_users(id),
  provider_id uuid NOT NULL REFERENCES provider_profiles(id),
  service_id uuid NOT NULL REFERENCES services(id),
  status text NOT NULL DEFAULT 'requested'
    CHECK (status IN ('requested', 'accepted', 'declined', 'cancelled', 'in_progress', 'completed', 'disputed')),
  scheduled_start timestamptz NOT NULL,
  scheduled_end timestamptz NOT NULL,
  service_address jsonb NOT NULL,
  customer_notes text,
  provider_notes text,
  subtotal_cents integer NOT NULL CHECK (subtotal_cents >= 0),
  platform_fee_cents integer NOT NULL CHECK (platform_fee_cents >= 0),
  total_cents integer NOT NULL CHECK (total_cents >= 0),
  currency char(3) NOT NULL DEFAULT 'USD',
  same_day_premium_cents integer NOT NULL DEFAULT 0 CHECK (same_day_premium_cents >= 0),
  holiday_premium_cents integer NOT NULL DEFAULT 0 CHECK (holiday_premium_cents >= 0),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CHECK (scheduled_end > scheduled_start)
);

CREATE TABLE booking_addons (
  booking_id uuid NOT NULL REFERENCES bookings(id) ON DELETE CASCADE,
  addon_id uuid REFERENCES service_addons(id) ON DELETE SET NULL,
  addon_name_snapshot text NOT NULL,
  price_cents integer NOT NULL CHECK (price_cents >= 0),
  PRIMARY KEY (booking_id, addon_name_snapshot)
);

CREATE TABLE payment_records (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  booking_id uuid NOT NULL UNIQUE REFERENCES bookings(id),
  processor text NOT NULL DEFAULT 'stripe',
  processor_payment_id text UNIQUE,
  status text NOT NULL DEFAULT 'pending'
    CHECK (status IN ('pending', 'authorized', 'paid', 'partially_refunded', 'refunded', 'failed')),
  amount_cents integer NOT NULL CHECK (amount_cents >= 0),
  platform_fee_cents integer NOT NULL CHECK (platform_fee_cents >= 0),
  provider_payout_cents integer NOT NULL CHECK (provider_payout_cents >= 0),
  currency char(3) NOT NULL DEFAULT 'USD',
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE provider_payouts (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  provider_id uuid NOT NULL REFERENCES provider_profiles(id),
  processor_payout_id text UNIQUE,
  amount_cents integer NOT NULL CHECK (amount_cents >= 0),
  currency char(3) NOT NULL DEFAULT 'USD',
  status text NOT NULL DEFAULT 'pending'
    CHECK (status IN ('pending', 'paid', 'failed', 'cancelled')),
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE reviews (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  booking_id uuid NOT NULL UNIQUE REFERENCES bookings(id),
  customer_user_id uuid NOT NULL REFERENCES app_users(id),
  provider_id uuid NOT NULL REFERENCES provider_profiles(id),
  rating smallint NOT NULL CHECK (rating BETWEEN 1 AND 5),
  review_text text,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE favorite_providers (
  customer_user_id uuid NOT NULL REFERENCES app_users(id) ON DELETE CASCADE,
  provider_id uuid NOT NULL REFERENCES provider_profiles(id) ON DELETE CASCADE,
  created_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (customer_user_id, provider_id)
);

CREATE TABLE home_cleaning_blueprints (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  customer_user_id uuid NOT NULL UNIQUE REFERENCES app_users(id) ON DELETE CASCADE,
  home_type text,
  bedrooms numeric(3,1),
  bathrooms numeric(3,1),
  approximate_square_feet integer CHECK (approximate_square_feet IS NULL OR approximate_square_feet > 0),
  access_notes text,
  preferences jsonb NOT NULL DEFAULT '{}'::jsonb,
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE verified_clean_reports (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  booking_id uuid NOT NULL UNIQUE REFERENCES bookings(id),
  provider_id uuid NOT NULL REFERENCES provider_profiles(id),
  checklist jsonb NOT NULL DEFAULT '[]'::jsonb,
  before_photo_urls text[] NOT NULL DEFAULT '{}',
  after_photo_urls text[] NOT NULL DEFAULT '{}',
  provider_submitted_at timestamptz,
  customer_acknowledged_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX bookings_customer_schedule_idx ON bookings(customer_user_id, scheduled_start DESC);
CREATE INDEX bookings_provider_schedule_idx ON bookings(provider_id, scheduled_start DESC);
CREATE INDEX services_active_provider_idx ON services(provider_id) WHERE is_active = true;
CREATE INDEX provider_area_gin_idx ON provider_profiles USING gin(service_area_postal_codes);
CREATE INDEX reviews_provider_created_idx ON reviews(provider_id, created_at DESC);
